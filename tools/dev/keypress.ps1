# Dev test (not part of the mod): a key tap (and optional relative mouse moves) sent to the BeamNG window, brought to
# the front first; -Restore gives the foreground back to the window that had it before (saved by -Save).
#   powershell -File keypress.ps1 -Key 0x1B [-Moves 20 -Dx 10] [-Save] [-Restore] [-Of 'BeamNG_two\b']   (-Of: the game started so)
param([string]$Key = '', [int]$Moves = 0, [int]$Dx = 10, [int]$Dy = 0, [switch]$Save, [switch]$Restore, [string]$Of = '')

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class BfKey {
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public MOUSEINPUT mi; }   // (40 bytes on x64)
  [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  public static void Move(int dx, int dy) {
    INPUT[] i = new INPUT[1];
    i[0].type = 0; i[0].mi.dx = dx; i[0].mi.dy = dy; i[0].mi.dwFlags = 0x0001;
    SendInput(1, i, Marshal.SizeOf(typeof(INPUT)));
  }
}
"@

$saveFile = Join-Path $env:TEMP 'bfish_prev_window.txt'
if ($Save) { [string][BfKey]::GetForegroundWindow() | Set-Content $saveFile }
$ids = @(Get-CimInstance Win32_Process -Filter "Name='BeamNG.drive.x64.exe'" | Where-Object { $_.CommandLine -like "*$Of*" } | ForEach-Object { $_.ProcessId })
$p = Get-Process | Where-Object { $_.MainWindowTitle -like 'BeamNG.drive*' -and $ids -contains $_.Id } | Select-Object -First 1
if (-not $p) { "game not running"; exit 1 }
if ($Restore) {
  $prev = [IntPtr][long](Get-Content $saveFile)
  [BfKey]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [BfKey]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
  [BfKey]::SetForegroundWindow($prev) | Out-Null
  "focus given back"
  exit 0
}
if ([BfKey]::IsIconic($p.MainWindowHandle)) { [BfKey]::ShowWindowAsync($p.MainWindowHandle, 9) | Out-Null; Start-Sleep -Milliseconds 300 }
if ([BfKey]::GetForegroundWindow() -ne $p.MainWindowHandle) {
  [BfKey]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [BfKey]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
  [BfKey]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
  Start-Sleep -Milliseconds 600
}
if ($Key) {
  $vk = [byte][Convert]::ToInt32($Key, 16)
  [BfKey]::keybd_event($vk, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 60; [BfKey]::keybd_event($vk, 0, 2, [UIntPtr]::Zero)
}
for ($k = 0; $k -lt $Moves; $k++) { [BfKey]::Move($Dx, $Dy); Start-Sleep -Milliseconds 15 }
"sent" + $(if ($Key) { " key $Key" } else { '' }) + $(if ($Moves) { ", $Moves moves" } else { '' })
