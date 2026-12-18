#include <windows.h>
#include <timezoneapi.h>
#include <MinHook.h>
#include <cwchar>
#include <string>

namespace {

using FnGetTimeZoneInformation = DWORD(WINAPI*)(LPTIME_ZONE_INFORMATION);
using FnGetDynamicTimeZoneInformation = DWORD(WINAPI*)(PDYNAMIC_TIME_ZONE_INFORMATION);
using FnGetTimeZoneInformationForYear = BOOL(WINAPI*)(USHORT, PDYNAMIC_TIME_ZONE_INFORMATION, LPTIME_ZONE_INFORMATION);
using FnGetLocalTime = VOID(WINAPI*)(LPSYSTEMTIME);
using FnSystemTimeToTzSpecificLocalTime = BOOL(WINAPI*)(const TIME_ZONE_INFORMATION*, const SYSTEMTIME*, LPSYSTEMTIME);
using FnTzSpecificLocalTimeToSystemTime = BOOL(WINAPI*)(const TIME_ZONE_INFORMATION*, const SYSTEMTIME*, LPSYSTEMTIME);

FnGetTimeZoneInformation g_origGetTimeZoneInformation = nullptr;
FnGetDynamicTimeZoneInformation g_origGetDynamicTimeZoneInformation = nullptr;
FnGetTimeZoneInformationForYear g_origGetTimeZoneInformationForYear = nullptr;
FnGetLocalTime g_origGetLocalTime = nullptr;
FnSystemTimeToTzSpecificLocalTime g_origSystemTimeToTzSpecificLocalTime = nullptr;
FnTzSpecificLocalTimeToSystemTime g_origTzSpecificLocalTimeToSystemTime = nullptr;

thread_local bool g_inHook = false;

struct HookGuard {
    bool active;
    HookGuard() : active(!g_inHook) {
        if (active) {
            g_inHook = true;
        }
    }
    ~HookGuard() {
        if (active) {
            g_inHook = false;
        }
    }
};

INIT_ONCE g_tzInitOnce = INIT_ONCE_STATIC_INIT;
bool g_hasTargetTZ = false;
DYNAMIC_TIME_ZONE_INFORMATION g_targetDTZI = {};

BOOL CALLBACK InitTargetTimeZoneCallback(PINIT_ONCE, PVOID, PVOID*) {
    wchar_t tzEnv[256] = {};
    DWORD len = GetEnvironmentVariableW(L"ZONESHIFT_WINDOWS_TZ", tzEnv, 256);
    if (len == 0 || len >= 256) {
        g_hasTargetTZ = false;
        return TRUE;
    }

    DYNAMIC_TIME_ZONE_INFORMATION candidate = {};
    for (DWORD idx = 0;; ++idx) {
        DWORD res = EnumDynamicTimeZoneInformation(idx, &candidate);
        if (res == ERROR_NO_MORE_ITEMS) {
            break;
        }
        if (res != ERROR_SUCCESS) {
            continue;
        }
        if (_wcsicmp(candidate.TimeZoneKeyName, tzEnv) == 0) {
            g_targetDTZI = candidate;
            g_hasTargetTZ = true;
            break;
        }
    }
    return TRUE;
}

bool EnsureTargetTZLoaded() {
    InitOnceExecuteOnce(&g_tzInitOnce, InitTargetTimeZoneCallback, nullptr, nullptr);
    return g_hasTargetTZ;
}

bool BuildTziForYear(USHORT year, TIME_ZONE_INFORMATION* outTzi) {
    if (!EnsureTargetTZLoaded() || !outTzi) {
        return false;
    }
    if (g_origGetTimeZoneInformationForYear &&
        g_origGetTimeZoneInformationForYear(year, &g_targetDTZI, outTzi)) {
        return true;
    }
    ZeroMemory(outTzi, sizeof(TIME_ZONE_INFORMATION));
    outTzi->Bias = g_targetDTZI.Bias;
    wcsncpy_s(outTzi->StandardName, g_targetDTZI.StandardName, _TRUNCATE);
    outTzi->StandardDate = g_targetDTZI.StandardDate;
    outTzi->StandardBias = g_targetDTZI.StandardBias;
    wcsncpy_s(outTzi->DaylightName, g_targetDTZI.DaylightName, _TRUNCATE);
    outTzi->DaylightDate = g_targetDTZI.DaylightDate;
    outTzi->DaylightBias = g_targetDTZI.DaylightBias;
    return true;
}

DWORD ComputeCurrentDstState(const TIME_ZONE_INFORMATION& tzi) {
    if (tzi.StandardDate.wMonth == 0 || tzi.DaylightDate.wMonth == 0) {
        return TIME_ZONE_ID_UNKNOWN;
    }
    SYSTEMTIME utc = {};
    GetSystemTime(&utc);
    SYSTEMTIME local = {};
    if (!g_origSystemTimeToTzSpecificLocalTime ||
        !g_origSystemTimeToTzSpecificLocalTime(&tzi, &utc, &local)) {
        return TIME_ZONE_ID_STANDARD;
    }

    FILETIME ftUtc = {};
    FILETIME ftLocal = {};
    SystemTimeToFileTime(&utc, &ftUtc);
    SystemTimeToFileTime(&local, &ftLocal);

    ULARGE_INTEGER uUtc = {};
    uUtc.LowPart = ftUtc.dwLowDateTime;
    uUtc.HighPart = ftUtc.dwHighDateTime;

    ULARGE_INTEGER uLocal = {};
    uLocal.LowPart = ftLocal.dwLowDateTime;
    uLocal.HighPart = ftLocal.dwHighDateTime;

    LONGLONG diff100ns = static_cast<LONGLONG>(uUtc.QuadPart) - static_cast<LONGLONG>(uLocal.QuadPart);
    LONG effectiveBiasMinutes = static_cast<LONG>(diff100ns / 600000000LL);

    if (effectiveBiasMinutes == (tzi.Bias + tzi.DaylightBias)) {
        return TIME_ZONE_ID_DAYLIGHT;
    }
    return TIME_ZONE_ID_STANDARD;
}

DWORD WINAPI Hook_GetDynamicTimeZoneInformation(PDYNAMIC_TIME_ZONE_INFORMATION lpTimeZoneInformation) {
    HookGuard guard;
    if (!guard.active || !lpTimeZoneInformation || !EnsureTargetTZLoaded()) {
        return g_origGetDynamicTimeZoneInformation(lpTimeZoneInformation);
    }
    *lpTimeZoneInformation = g_targetDTZI;

    SYSTEMTIME utc = {};
    GetSystemTime(&utc);
    TIME_ZONE_INFORMATION tzi = {};
    BuildTziForYear(utc.wYear, &tzi);
    lpTimeZoneInformation->Bias = tzi.Bias;
    lpTimeZoneInformation->StandardDate = tzi.StandardDate;
    lpTimeZoneInformation->StandardBias = tzi.StandardBias;
    lpTimeZoneInformation->DaylightDate = tzi.DaylightDate;
    lpTimeZoneInformation->DaylightBias = tzi.DaylightBias;

    return ComputeCurrentDstState(tzi);
}

DWORD WINAPI Hook_GetTimeZoneInformation(LPTIME_ZONE_INFORMATION lpTimeZoneInformation) {
    HookGuard guard;
    if (!guard.active || !lpTimeZoneInformation || !EnsureTargetTZLoaded()) {
        return g_origGetTimeZoneInformation(lpTimeZoneInformation);
    }
    SYSTEMTIME utc = {};
    GetSystemTime(&utc);
    BuildTziForYear(utc.wYear, lpTimeZoneInformation);
    return ComputeCurrentDstState(*lpTimeZoneInformation);
}

BOOL WINAPI Hook_GetTimeZoneInformationForYear(
    USHORT wYear,
    PDYNAMIC_TIME_ZONE_INFORMATION pdtzi,
    LPTIME_ZONE_INFORMATION ptzi
) {
    HookGuard guard;
    if (guard.active && pdtzi == nullptr && EnsureTargetTZLoaded()) {
        return g_origGetTimeZoneInformationForYear(wYear, &g_targetDTZI, ptzi);
    }
    return g_origGetTimeZoneInformationForYear(wYear, pdtzi, ptzi);
}

VOID WINAPI Hook_GetLocalTime(LPSYSTEMTIME lpSystemTime) {
    HookGuard guard;
    if (!guard.active || !lpSystemTime || !EnsureTargetTZLoaded()) {
        g_origGetLocalTime(lpSystemTime);
        return;
    }
    SYSTEMTIME utc = {};
    GetSystemTime(&utc);
    TIME_ZONE_INFORMATION tzi = {};
    if (BuildTziForYear(utc.wYear, &tzi) &&
        g_origSystemTimeToTzSpecificLocalTime &&
        g_origSystemTimeToTzSpecificLocalTime(&tzi, &utc, lpSystemTime)) {
        return;
    }
    g_origGetLocalTime(lpSystemTime);
}

BOOL WINAPI Hook_SystemTimeToTzSpecificLocalTime(
    const TIME_ZONE_INFORMATION* lpTimeZoneInformation,
    const SYSTEMTIME* lpUniversalTime,
    LPSYSTEMTIME lpLocalTime
) {
    HookGuard guard;
    if (guard.active && lpTimeZoneInformation == nullptr && lpUniversalTime != nullptr && EnsureTargetTZLoaded()) {
        TIME_ZONE_INFORMATION tzi = {};
        if (BuildTziForYear(lpUniversalTime->wYear, &tzi)) {
            return g_origSystemTimeToTzSpecificLocalTime(&tzi, lpUniversalTime, lpLocalTime);
        }
    }
    return g_origSystemTimeToTzSpecificLocalTime(lpTimeZoneInformation, lpUniversalTime, lpLocalTime);
}

BOOL WINAPI Hook_TzSpecificLocalTimeToSystemTime(
    const TIME_ZONE_INFORMATION* lpTimeZoneInformation,
    const SYSTEMTIME* lpLocalTime,
    LPSYSTEMTIME lpUniversalTime
) {
    HookGuard guard;
    if (guard.active && lpTimeZoneInformation == nullptr && lpLocalTime != nullptr && EnsureTargetTZLoaded()) {
        TIME_ZONE_INFORMATION tzi = {};
        if (BuildTziForYear(lpLocalTime->wYear, &tzi)) {
            return g_origTzSpecificLocalTimeToSystemTime(&tzi, lpLocalTime, lpUniversalTime);
        }
    }
    return g_origTzSpecificLocalTimeToSystemTime(lpTimeZoneInformation, lpLocalTime, lpUniversalTime);
}

template <typename T>
void InstallHookPreferred(LPCSTR procName, LPVOID detour, T* originalOut) {
    if (MH_CreateHookApi(L"kernelbase.dll", procName, detour, reinterpret_cast<LPVOID*>(originalOut)) == MH_OK) {
        return;
    }
    MH_CreateHookApi(L"kernel32.dll", procName, detour, reinterpret_cast<LPVOID*>(originalOut));
}

void InstallAllHooks() {
    if (MH_Initialize() != MH_OK) {
        return;
    }
    InstallHookPreferred("GetTimeZoneInformation", &Hook_GetTimeZoneInformation, &g_origGetTimeZoneInformation);
    InstallHookPreferred("GetDynamicTimeZoneInformation", &Hook_GetDynamicTimeZoneInformation, &g_origGetDynamicTimeZoneInformation);
    InstallHookPreferred("GetTimeZoneInformationForYear", &Hook_GetTimeZoneInformationForYear, &g_origGetTimeZoneInformationForYear);
    InstallHookPreferred("GetLocalTime", &Hook_GetLocalTime, &g_origGetLocalTime);
    InstallHookPreferred("SystemTimeToTzSpecificLocalTime", &Hook_SystemTimeToTzSpecificLocalTime, &g_origSystemTimeToTzSpecificLocalTime);
    InstallHookPreferred("TzSpecificLocalTimeToSystemTime", &Hook_TzSpecificLocalTimeToSystemTime, &g_origTzSpecificLocalTimeToSystemTime);
    MH_EnableHook(MH_ALL_HOOKS);
}

void RemoveAllHooks() {
    MH_DisableHook(MH_ALL_HOOKS);
    MH_Uninitialize();
}

} // namespace

BOOL APIENTRY DllMain(HMODULE hModule, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        DisableThreadLibraryCalls(hModule);
        InstallAllHooks();
    } else if (reason == DLL_PROCESS_DETACH) {
        RemoveAllHooks();
    }
    return TRUE;
}
