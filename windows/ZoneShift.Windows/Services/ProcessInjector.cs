using System;
using System.Collections;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

namespace ZoneShift.Windows.Services;

public static class ProcessInjector
{
    private const uint CREATE_SUSPENDED = 0x00000004;
    private const uint CREATE_UNICODE_ENVIRONMENT = 0x00000400;
    private const uint MEM_COMMIT = 0x00001000;
    private const uint MEM_RESERVE = 0x00002000;
    private const uint MEM_RELEASE = 0x00008000;
    private const uint PAGE_READWRITE = 0x04;
    private const uint INFINITE = 0xFFFFFFFF;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct STARTUPINFOW
    {
        public int cb;
        public string? lpReserved;
        public string? lpDesktop;
        public string? lpTitle;
        public int dwX;
        public int dwY;
        public int dwXSize;
        public int dwYSize;
        public int dwXCountChars;
        public int dwYCountChars;
        public int dwFillAttribute;
        public int dwFlags;
        public short wShowWindow;
        public short cbReserved2;
        public IntPtr lpReserved2;
        public IntPtr hStdInput;
        public IntPtr hStdOutput;
        public IntPtr hStdError;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PROCESS_INFORMATION
    {
        public IntPtr hProcess;
        public IntPtr hThread;
        public int dwProcessId;
        public int dwThreadId;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateProcessW(
        string? lpApplicationName,
        StringBuilder? lpCommandLine,
        IntPtr lpProcessAttributes,
        IntPtr lpThreadAttributes,
        bool bInheritHandles,
        uint dwCreationFlags,
        IntPtr lpEnvironment,
        string? lpCurrentDirectory,
        ref STARTUPINFOW lpStartupInfo,
        out PROCESS_INFORMATION lpProcessInformation);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr VirtualAllocEx(IntPtr hProcess, IntPtr lpAddress, UIntPtr dwSize, uint flAllocationType, uint flProtect);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool VirtualFreeEx(IntPtr hProcess, IntPtr lpAddress, UIntPtr dwSize, uint dwFreeType);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool WriteProcessMemory(IntPtr hProcess, IntPtr lpBaseAddress, byte[] lpBuffer, UIntPtr nSize, out UIntPtr lpNumberOfBytesWritten);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr GetModuleHandleW(string lpModuleName);

    [DllImport("kernel32.dll", CharSet = CharSet.Ansi, SetLastError = true)]
    private static extern IntPtr GetProcAddress(IntPtr hModule, string procName);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr CreateRemoteThread(IntPtr hProcess, IntPtr lpThreadAttributes, UIntPtr dwStackSize, IntPtr lpStartAddress, IntPtr lpParameter, uint dwCreationFlags, out uint lpThreadId);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint WaitForSingleObject(IntPtr hHandle, uint dwMilliseconds);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint ResumeThread(IntPtr hThread);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool TerminateProcess(IntPtr hProcess, uint uExitCode);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr hObject);

    public static string HookDllPath => Path.Combine(AppContext.BaseDirectory, "ZoneShiftHook.dll");

    public static int LaunchNormal(string executablePath, string? ianaTimeZoneId)
    {
        var psi = new ProcessStartInfo
        {
            FileName = executablePath,
            WorkingDirectory = Path.GetDirectoryName(executablePath) ?? Environment.CurrentDirectory,
            UseShellExecute = false
        };

        psi.Environment.Remove("ZONESHIFT_WINDOWS_TZ");
        if (!string.IsNullOrWhiteSpace(ianaTimeZoneId))
        {
            psi.Environment["TZ"] = ianaTimeZoneId;
        }
        else
        {
            psi.Environment.Remove("TZ");
        }

        var proc = Process.Start(psi) ?? throw new InvalidOperationException($"Failed to launch {executablePath}");
        return proc.Id;
    }

    public static int LaunchWithHook(string executablePath, string windowsTimeZoneId, string ianaTimeZoneId)
    {
        var dllPath = HookDllPath;
        if (!File.Exists(dllPath))
        {
            throw new FileNotFoundException($"ZoneShiftHook.dll was not found beside ZoneShift.exe ({dllPath}).");
        }

        var envPtr = BuildUnicodeEnvironmentBlock(windowsTimeZoneId, ianaTimeZoneId);
        PROCESS_INFORMATION pi = default;

        try
        {
            var si = new STARTUPINFOW { cb = Marshal.SizeOf<STARTUPINFOW>() };
            var cmdLine = new StringBuilder($"\"{executablePath}\"");
            var workDir = Path.GetDirectoryName(executablePath);

            bool created = CreateProcessW(
                executablePath,
                cmdLine,
                IntPtr.Zero,
                IntPtr.Zero,
                false,
                CREATE_SUSPENDED | CREATE_UNICODE_ENVIRONMENT,
                envPtr,
                workDir,
                ref si,
                out pi);

            if (!created)
            {
                throw new Win32Exception(Marshal.GetLastWin32Error(), $"CreateProcessW failed for {Path.GetFileName(executablePath)}.");
            }

            try
            {
                var dllBytes = Encoding.Unicode.GetBytes(dllPath + "\0");
                var remoteMem = VirtualAllocEx(
                    pi.hProcess,
                    IntPtr.Zero,
                    (UIntPtr)dllBytes.Length,
                    MEM_COMMIT | MEM_RESERVE,
                    PAGE_READWRITE);

                if (remoteMem == IntPtr.Zero)
                {
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "VirtualAllocEx failed.");
                }

                try
                {
                    if (!WriteProcessMemory(pi.hProcess, remoteMem, dllBytes, (UIntPtr)dllBytes.Length, out _))
                    {
                        throw new Win32Exception(Marshal.GetLastWin32Error(), "WriteProcessMemory failed.");
                    }

                    var hKernel32 = GetModuleHandleW("kernel32.dll");
                    var loadLibAddr = GetProcAddress(hKernel32, "LoadLibraryW");
                    if (loadLibAddr == IntPtr.Zero)
                    {
                        throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not resolve LoadLibraryW.");
                    }

                    var hRemoteThread = CreateRemoteThread(pi.hProcess, IntPtr.Zero, UIntPtr.Zero, loadLibAddr, remoteMem, 0, out _);
                    if (hRemoteThread == IntPtr.Zero)
                    {
                        throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateRemoteThread failed (process may be elevated or protected).");
                    }

                    try
                    {
                        WaitForSingleObject(hRemoteThread, 15000);
                    }
                    finally
                    {
                        CloseHandle(hRemoteThread);
                    }
                }
                finally
                {
                    VirtualFreeEx(pi.hProcess, remoteMem, UIntPtr.Zero, MEM_RELEASE);
                }

                ResumeThread(pi.hThread);
                return pi.dwProcessId;
            }
            catch
            {
                if (pi.hProcess != IntPtr.Zero)
                {
                    TerminateProcess(pi.hProcess, 1);
                }
                throw;
            }
        }
        finally
        {
            if (envPtr != IntPtr.Zero)
            {
                Marshal.FreeHGlobal(envPtr);
            }
            if (pi.hThread != IntPtr.Zero)
            {
                CloseHandle(pi.hThread);
            }
            if (pi.hProcess != IntPtr.Zero)
            {
                CloseHandle(pi.hProcess);
            }
        }
    }

    private static IntPtr BuildUnicodeEnvironmentBlock(string windowsTz, string ianaTz)
    {
        var map = new SortedDictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (DictionaryEntry entry in Environment.GetEnvironmentVariables())
        {
            if (entry.Key is string k && entry.Value is string v)
            {
                map[k] = v;
            }
        }

        map["ZONESHIFT_WINDOWS_TZ"] = windowsTz;
        map["TZ"] = ianaTz;

        var sb = new StringBuilder();
        foreach (var kv in map)
        {
            sb.Append(kv.Key).Append('=').Append(kv.Value).Append('\0');
        }
        sb.Append('\0');

        var bytes = Encoding.Unicode.GetBytes(sb.ToString());
        var ptr = Marshal.AllocHGlobal(bytes.Length);
        Marshal.Copy(bytes, 0, ptr, bytes.Length);
        return ptr;
    }
}
