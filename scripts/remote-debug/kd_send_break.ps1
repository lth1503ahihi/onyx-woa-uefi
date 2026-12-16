param([Parameter(Mandatory=$true)][int]$DebuggerPid)
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class KdConsoleBreak {
  public delegate bool Handler(uint code);
  public static Handler KeepAlive = delegate(uint code) { return true; };
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool FreeConsole();
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool AttachConsole(uint processId);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool SetConsoleCtrlHandler(Handler handler, bool add);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool GenerateConsoleCtrlEvent(uint eventId, uint groupId);
}
'@
$log='C:\Users\Administrator\AppData\Local\Temp\opencode\kd_send_break.log'
[KdConsoleBreak]::FreeConsole() | Out-Null
if (-not [KdConsoleBreak]::AttachConsole([uint32]$DebuggerPid)) {
  "AttachConsole failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" | Set-Content $log
  exit 1
}
[KdConsoleBreak]::SetConsoleCtrlHandler([KdConsoleBreak]::KeepAlive, $true) | Out-Null
$ok=[KdConsoleBreak]::GenerateConsoleCtrlEvent(1,0)
"CTRL_BREAK sent=$ok error=$([Runtime.InteropServices.Marshal]::GetLastWin32Error()) debugger=$DebuggerPid" | Set-Content $log
Start-Sleep -Milliseconds 500
[KdConsoleBreak]::FreeConsole() | Out-Null
