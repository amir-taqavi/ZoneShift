#include <windows.h>
#include <timezoneapi.h>
#include <cstdio>

int wmain() {
    DYNAMIC_TIME_ZONE_INFORMATION dtzi = {};
    DWORD state = GetDynamicTimeZoneInformation(&dtzi);

    SYSTEMTIME local = {};
    GetLocalTime(&local);

    SYSTEMTIME utc = {};
    GetSystemTime(&utc);

    wprintf(
        L"TZ_KEY=%ls|BIAS=%ld|STATE=%lu|LOCAL=%04u-%02u-%02u %02u:%02u:%02u|UTC=%04u-%02u-%02u %02u:%02u:%02u\n",
        dtzi.TimeZoneKeyName,
        dtzi.Bias,
        state,
        local.wYear, local.wMonth, local.wDay, local.wHour, local.wMinute, local.wSecond,
        utc.wYear, utc.wMonth, utc.wDay, utc.wHour, utc.wMinute, utc.wSecond
    );
    return 0;
}
