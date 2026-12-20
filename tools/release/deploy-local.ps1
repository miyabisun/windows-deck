param(
    [string]$SourceExe = '',
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\windows-deck'),
    [switch]$Build,
    [switch]$CheckUpdate
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not ('WindowsDeckInteractiveLauncher' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class WindowsDeckInteractiveLauncher
{
    private const uint CREATE_BREAKAWAY_FROM_JOB = 0x01000000;
    private const uint EXTENDED_STARTUPINFO_PRESENT = 0x00080000;
    private const uint PROCESS_CREATE_PROCESS = 0x0080;
    private const uint DESKTOP_READOBJECTS = 0x0001;
    private const uint DESKTOP_ENUMERATE = 0x0040;
    private const string DEFAULT_DESKTOP = "WinSta0\\Default";
    private static readonly IntPtr PROC_THREAD_ATTRIBUTE_PARENT_PROCESS = (IntPtr)0x00020000;

    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct STARTUPINFO
    {
        public int cb;
        public string lpReserved;
        public string lpDesktop;
        public string lpTitle;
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
    private struct STARTUPINFOEX
    {
        public STARTUPINFO StartupInfo;
        public IntPtr lpAttributeList;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PROCESS_INFORMATION
    {
        public IntPtr hProcess;
        public IntPtr hThread;
        public int dwProcessId;
        public int dwThreadId;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr hObject);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool InitializeProcThreadAttributeList(
        IntPtr lpAttributeList, int dwAttributeCount, int dwFlags, ref IntPtr lpSize);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool UpdateProcThreadAttribute(
        IntPtr lpAttributeList, uint dwFlags, IntPtr Attribute, IntPtr lpValue,
        IntPtr cbSize, IntPtr lpPreviousValue, IntPtr lpReturnSize);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern void DeleteProcThreadAttributeList(IntPtr lpAttributeList);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool CreateProcessW(
        string lpApplicationName,
        string lpCommandLine,
        IntPtr lpProcessAttributes,
        IntPtr lpThreadAttributes,
        bool bInheritHandles,
        uint dwCreationFlags,
        IntPtr lpEnvironment,
        string lpCurrentDirectory,
        ref STARTUPINFOEX lpStartupInfo,
        out PROCESS_INFORMATION lpProcessInformation);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool CreateProcessW(
        string lpApplicationName,
        string lpCommandLine,
        IntPtr lpProcessAttributes,
        IntPtr lpThreadAttributes,
        bool bInheritHandles,
        uint dwCreationFlags,
        IntPtr lpEnvironment,
        string lpCurrentDirectory,
        ref STARTUPINFO lpStartupInfo,
        out PROCESS_INFORMATION lpProcessInformation);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr OpenDesktop(string lpszDesktop, uint dwFlags, bool fInherit, uint dwDesiredAccess);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool CloseDesktop(IntPtr hDesktop);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool EnumDesktopWindows(IntPtr hDesktop, EnumWindowsProc lpfn, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    public static int Launch(string exePath, string workingDir, int parentPid)
    {
        string cmdLine = "\"" + exePath + "\"";
        if (parentPid > 0)
        {
            int pid = TryLaunchWithParent(exePath, cmdLine, workingDir, parentPid);
            if (pid > 0)
            {
                return pid;
            }
        }
        int breakawayPid = TryLaunchSimple(exePath, cmdLine, workingDir, CREATE_BREAKAWAY_FROM_JOB);
        if (breakawayPid > 0)
        {
            return breakawayPid;
        }
        int fallbackPid = TryLaunchSimple(exePath, cmdLine, workingDir, 0);
        if (fallbackPid > 0)
        {
            return fallbackPid;
        }
        throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateProcessW failed for " + exePath);
    }

    public static long FindVisibleWindowOnDefaultDesktop(int[] pids)
    {
        HashSet<uint> targetPids = new HashSet<uint>();
        foreach (int p in pids)
        {
            if (p > 0)
            {
                targetPids.Add((uint)p);
            }
        }
        if (targetPids.Count == 0)
        {
            return 0;
        }
        IntPtr hDesk = OpenDesktop("Default", 0, false, DESKTOP_READOBJECTS | DESKTOP_ENUMERATE);
        if (hDesk == IntPtr.Zero)
        {
            return 0;
        }
        long found = 0;
        try
        {
            EnumDesktopWindows(hDesk, (hWnd, lParam) =>
            {
                uint pid;
                GetWindowThreadProcessId(hWnd, out pid);
                if (targetPids.Contains(pid) && IsWindowVisible(hWnd))
                {
                    found = hWnd.ToInt64();
                    return false;
                }
                return true;
            }, IntPtr.Zero);
        }
        finally
        {
            CloseDesktop(hDesk);
        }
        return found;
    }

    private static int TryLaunchWithParent(string exePath, string cmdLine, string workingDir, int parentPid)
    {
        IntPtr parentHandle = OpenProcess(PROCESS_CREATE_PROCESS, false, parentPid);
        if (parentHandle == IntPtr.Zero)
        {
            return 0;
        }
        IntPtr attrList = IntPtr.Zero;
        IntPtr parentHandlePtr = IntPtr.Zero;
        bool listInitialized = false;
        try
        {
            IntPtr size = IntPtr.Zero;
            InitializeProcThreadAttributeList(IntPtr.Zero, 1, 0, ref size);
            if (size == IntPtr.Zero)
            {
                return 0;
            }
            attrList = Marshal.AllocHGlobal(size);
            if (!InitializeProcThreadAttributeList(attrList, 1, 0, ref size))
            {
                return 0;
            }
            listInitialized = true;
            parentHandlePtr = Marshal.AllocHGlobal(IntPtr.Size);
            Marshal.WriteIntPtr(parentHandlePtr, parentHandle);
            if (!UpdateProcThreadAttribute(
                attrList,
                0,
                PROC_THREAD_ATTRIBUTE_PARENT_PROCESS,
                parentHandlePtr,
                (IntPtr)IntPtr.Size,
                IntPtr.Zero,
                IntPtr.Zero))
            {
                return 0;
            }

            STARTUPINFOEX si = new STARTUPINFOEX();
            si.StartupInfo.cb = Marshal.SizeOf(typeof(STARTUPINFOEX));
            si.StartupInfo.lpDesktop = DEFAULT_DESKTOP;
            si.lpAttributeList = attrList;
            PROCESS_INFORMATION pi;
            uint flags = EXTENDED_STARTUPINFO_PRESENT | CREATE_BREAKAWAY_FROM_JOB;
            bool ok = CreateProcessW(exePath, cmdLine, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, workingDir, ref si, out pi);
            if (!ok)
            {
                flags = EXTENDED_STARTUPINFO_PRESENT;
                ok = CreateProcessW(exePath, cmdLine, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, workingDir, ref si, out pi);
            }
            if (!ok)
            {
                return 0;
            }
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
            return pi.dwProcessId;
        }
        finally
        {
            if (listInitialized)
            {
                DeleteProcThreadAttributeList(attrList);
            }
            if (parentHandlePtr != IntPtr.Zero)
            {
                Marshal.FreeHGlobal(parentHandlePtr);
            }
            if (attrList != IntPtr.Zero)
            {
                Marshal.FreeHGlobal(attrList);
            }
            CloseHandle(parentHandle);
        }
    }

    private static int TryLaunchSimple(string exePath, string cmdLine, string workingDir, uint flags)
    {
        STARTUPINFO si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
        si.lpDesktop = DEFAULT_DESKTOP;
        PROCESS_INFORMATION pi;
        if (!CreateProcessW(exePath, cmdLine, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, workingDir, ref si, out pi))
        {
            return 0;
        }
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
        return pi.dwProcessId;
    }
}
'@
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

function Get-ReportedVersion {
    param([Parameter(Mandatory = $true)][string]$ExePath)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ExePath
    $psi.Arguments = '--version'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    try {
        $stdout = $proc.StandardOutput.ReadToEnd()
        if (-not $proc.WaitForExit(15000)) {
            $proc.Kill()
            throw "--version timed out for $ExePath"
        }
        $text = $stdout.Trim()
        if ($proc.ExitCode -ne 0 -or $text -notmatch '^windows-deck \d+\.\d+\.\d+$') {
            throw "Unexpected --version output from ${ExePath}: '$text' (exit $($proc.ExitCode))"
        }
        return $text
    }
    finally {
        $proc.Dispose()
    }
}

function Start-DetachedResident {
    param([Parameter(Mandatory = $true)][string]$ExePath)

    $taskDeadline = (Get-Date).AddSeconds(2)
    while ($true) {
        $task = Get-ScheduledTask -TaskName 'windows-deck' -ErrorAction SilentlyContinue
        if ($null -eq $task) {
            break
        }
        $actions = @($task.Actions)
        if ($actions.Count -ne 1 -or $actions[0].Execute -ine $ExePath) {
            break
        }
        if ($task.State -eq 'Ready') {
            Start-ScheduledTask -TaskName 'windows-deck'
            return 'scheduled-task'
        }
        if ((Get-Date) -ge $taskDeadline) {
            break
        }
        Start-Sleep -Milliseconds 100
    }

    # Explicitly target WinSta0\Default and reparent under the current session's explorer.exe
    # so the panel renders on the real interactive desktop (not an isolated runner desktop)
    # and does not inherit the caller's Job Object.
    $workingDir = Split-Path -Parent $ExePath
    $currentSession = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
    $explorer = @(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $currentSession }) | Select-Object -First 1
    $parentPid = if ($null -ne $explorer) { $explorer.Id } else { 0 }
    $launchedPid = [WindowsDeckInteractiveLauncher]::Launch($ExePath, $workingDir, $parentPid)
    return "interactive-default-desktop(pid=$launchedPid)"
}

function Wait-ForDefaultDesktopWindow {
    param(
        [Parameter(Mandatory = $true)][int[]]$ProcessIds,
        [int]$TimeoutSeconds = 5
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $hwnd = [WindowsDeckInteractiveLauncher]::FindVisibleWindowOnDefaultDesktop($ProcessIds)
        if ($hwnd -ne 0) {
            return $hwnd
        }
        Start-Sleep -Milliseconds 250
    }
    return [long]0
}

function Wait-ForRunningPanel {
    param([int]$TimeoutSeconds = 10)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $procs = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
        if ($procs.Count -gt 0) {
            return $procs
        }
        Start-Sleep -Milliseconds 250
    }
    return @()
}

function Stop-RunningPanels {
    param([int]$TimeoutSeconds = 10)
    $running = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
    if ($running.Count -eq 0) {
        return
    }
    foreach ($proc in $running) {
        Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue
    }
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $still = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
        if ($still.Count -eq 0) {
            return
        }
        Start-Sleep -Milliseconds 200
    }
    $remaining = @(Get-Process -Name 'windows-deck' -ErrorAction SilentlyContinue)
    foreach ($proc in $remaining) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 300
}

function Remove-FileWithRetry {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [int]$Retries = 20
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }
    for ($i = 0; $i -lt $Retries; $i++) {
        try {
            Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
            return
        }
        catch {
            Start-Sleep -Milliseconds 250
        }
    }
    throw "Could not remove $Path"
}

Push-Location $repoRoot
try {
    if ($Build) {
        & cargo build --release --locked
        if ($LASTEXITCODE -ne 0) {
            throw 'cargo build --release --locked failed'
        }
    }

    if ([string]::IsNullOrWhiteSpace($SourceExe)) {
        $SourceExe = Join-Path $repoRoot 'target\release\windows-deck.exe'
    }
    if (-not (Test-Path -LiteralPath $SourceExe)) {
        throw "Source executable not found: $SourceExe"
    }

    $sourceVersion = Get-ReportedVersion -ExePath $SourceExe
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    $destExe = Join-Path $InstallDir 'windows-deck.exe'
    $stagedExe = "$destExe.new"
    $oldExe = "$destExe.old"

    Copy-Item -LiteralPath $SourceExe -Destination $stagedExe -Force
    try {
        $stagedVersion = Get-ReportedVersion -ExePath $stagedExe
        if ($stagedVersion -ne $sourceVersion) {
            throw "Staged version mismatch: got '$stagedVersion', expected '$sourceVersion'"
        }
    }
    catch {
        Remove-Item -LiteralPath $stagedExe -Force -ErrorAction SilentlyContinue
        throw
    }

    Stop-RunningPanels
    Remove-FileWithRetry -Path $oldExe

    $hadPrevious = Test-Path -LiteralPath $destExe
    if ($hadPrevious) {
        Move-Item -LiteralPath $destExe -Destination $oldExe -Force
    }

    try {
        Move-Item -LiteralPath $stagedExe -Destination $destExe -Force
    }
    catch {
        if ($hadPrevious -and (Test-Path -LiteralPath $oldExe)) {
            Move-Item -LiteralPath $oldExe -Destination $destExe -Force
        }
        Remove-Item -LiteralPath $stagedExe -Force -ErrorAction SilentlyContinue
        throw
    }

    $launchMode = Start-DetachedResident -ExePath $destExe
    $started = @(Wait-ForRunningPanel -TimeoutSeconds 10)
    if ($started.Count -eq 0) {
        if ($hadPrevious -and (Test-Path -LiteralPath $oldExe)) {
            Remove-FileWithRetry -Path $destExe
            Move-Item -LiteralPath $oldExe -Destination $destExe -Force
            $null = Start-DetachedResident -ExePath $destExe
        }
        throw 'New windows-deck process did not start; rolled back to previous executable.'
    }

    $startedIds = @($started | ForEach-Object { [int]$_.Id })
    $visibleHwnd = Wait-ForDefaultDesktopWindow -ProcessIds $startedIds -TimeoutSeconds 5

    Remove-FileWithRetry -Path $oldExe

    $installedVersion = Get-ReportedVersion -ExePath $destExe
    if ($installedVersion -ne $sourceVersion) {
        throw "Installed version mismatch: got '$installedVersion', expected '$sourceVersion'"
    }

    $pids = $startedIds -join ', '
    if ($visibleHwnd -ne 0) {
        $hwndHex = ('0x{0:X}' -f $visibleHwnd)
        Write-Host "Deployed $installedVersion to $destExe ($launchMode, PID: $pids, WinSta0\Default HWND: $hwndHex)"
    }
    else {
        Write-Warning "windows-deck started ($launchMode, PID: $pids) but no visible window was detected on WinSta0\Default within 5s (monitor may be disconnected or waiting for windows-link)."
        Write-Host "Deployed $installedVersion to $destExe ($launchMode, PID: $pids)"
    }

    if ($CheckUpdate) {
        & $destExe --check-update | Out-Null
        Write-Host 'Triggered --check-update on the running panel.'
    }
}
finally {
    Pop-Location
}
