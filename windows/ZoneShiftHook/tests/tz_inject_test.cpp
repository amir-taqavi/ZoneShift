#include <windows.h>
#include <cstdio>
#include <string>

int wmain(int argc, wchar_t* argv[]) {
    if (argc < 4) {
        fwprintf(stderr, L"Usage: tz_inject_test <exe_path> <dll_path> <windows_tz_key>\n");
        return 1;
    }

    std::wstring exePath = argv[1];
    std::wstring dllPath = argv[2];
    std::wstring tzKey = argv[3];

    SetEnvironmentVariableW(L"ZONESHIFT_WINDOWS_TZ", tzKey.c_str());

    STARTUPINFOW si = {};
    si.cb = sizeof(si);
    PROCESS_INFORMATION pi = {};

    std::wstring cmdLine = L"\"" + exePath + L"\"";
    if (!CreateProcessW(
            exePath.c_str(),
            cmdLine.data(),
            nullptr,
            nullptr,
            TRUE,
            CREATE_SUSPENDED,
            nullptr,
            nullptr,
            &si,
            &pi)) {
        fwprintf(stderr, L"CreateProcessW failed: %lu\n", GetLastError());
        return 2;
    }

    size_t byteLen = (dllPath.size() + 1) * sizeof(wchar_t);
    LPVOID remoteMem = VirtualAllocEx(pi.hProcess, nullptr, byteLen, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (!remoteMem) {
        TerminateProcess(pi.hProcess, 1);
        return 3;
    }

    if (!WriteProcessMemory(pi.hProcess, remoteMem, dllPath.c_str(), byteLen, nullptr)) {
        TerminateProcess(pi.hProcess, 1);
        return 4;
    }

    HMODULE hKernel32 = GetModuleHandleW(L"kernel32.dll");
    auto loadLib = reinterpret_cast<LPTHREAD_START_ROUTINE>(GetProcAddress(hKernel32, "LoadLibraryW"));
    HANDLE hThread = CreateRemoteThread(pi.hProcess, nullptr, 0, loadLib, remoteMem, 0, nullptr);
    if (!hThread) {
        TerminateProcess(pi.hProcess, 1);
        return 5;
    }

    DWORD waitRes = WaitForSingleObject(hThread, 15000);
    DWORD remoteModule = 0;
    GetExitCodeThread(hThread, &remoteModule);
    CloseHandle(hThread);
    VirtualFreeEx(pi.hProcess, remoteMem, 0, MEM_RELEASE);
    if (waitRes != WAIT_OBJECT_0 || remoteModule == 0) {
        fwprintf(stderr, L"LoadLibraryW failed in target (wait=%lu, hModule=%lu)\n", waitRes, remoteModule);
        TerminateProcess(pi.hProcess, 6);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
        return 6;
    }

    ResumeThread(pi.hThread);
    WaitForSingleObject(pi.hProcess, 15000);

    DWORD exitCode = 0;
    GetExitCodeProcess(pi.hProcess, &exitCode);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return static_cast<int>(exitCode);
}
