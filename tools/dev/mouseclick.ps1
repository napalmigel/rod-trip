# Dev test (not part of the mod): real mouse buttons in the game (SendInput), to see that a press reaches the mod: a
# call to the mod's own function skips the engine, which keeps some presses for itself. It waits until the keyboard and
# the mouse have been idle, takes the game's window to the front, plays the presses, and brings the window that was in
# front back.
#   powershell -File mouseclick.ps1 -Seq "L+ 600 R+ 120 R- 500 L-" [-IdleS 8]
# Seq: L or R, + (down) or - (up); a number: ms to wait.
param([string]$Seq = "R+ 120 R-", [int]$IdleS = 8, [int]$WaitS = 90)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class BfClick {
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public MOUSEINPUT mi; }
  [StructLayout(LayoutKind.Sequential)] public struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
  [DllImport("user32.dll")] public static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  public static double Idle() {
    LASTINPUTINFO i = new LASTINPUTINFO(); i.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO)); GetLastInputInfo(ref i);
    return unchecked((uint)Environment.TickCount - i.dwTime) / 1000.0;
  }
  public static void Button(uint flags) {
    INPUT[] i = new INPUT[1];
    i[0].type = 0; i[0].mi.dwFlags = flags;
    if (SendInput(1, i, Marshal.SizeOf(typeof(INPUT))) != 1) throw new Exception("SendInput failed: " + Marshal.GetLastWin32Error());
  }
}
"@

$p = Get-Process | Where-Object { $_.MainWindowTitle -like 'BeamNG.drive*' } | Select-Object -First 1
if (-not $p) { "not running"; exit 1 }
$left = $WaitS
while ([BfClick]::Idle() -lt $IdleS) { Start-Sleep -Seconds 1; $left--; if ($left -le 0) { "in use: not tried"; exit 1 } }
$game = $p.MainWindowHandle
$before = [BfClick]::GetForegroundWindow()
function Set-Front($h) {
  # (Windows lets a background process take the foreground only right after a key event: an Alt tap first)
  [BfClick]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [BfClick]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
  [BfClick]::SetForegroundWindow($h) | Out-Null
}
if ([BfClick]::IsIconic($game)) { [BfClick]::ShowWindow($game, 9) | Out-Null }
Set-Front $game
Start-Sleep -Milliseconds 300
if ([BfClick]::GetForegroundWindow() -ne $game) { "not focused"; exit 1 }
$r = New-Object BfClick+RECT
[BfClick]::GetWindowRect($game, [ref]$r) | Out-Null
[BfClick]::SetCursorPos([int](($r.Left + $r.Right) / 2), [int](($r.Top + $r.Bottom) / 2)) | Out-Null
Start-Sleep -Milliseconds 400
$flags = @{ 'L+' = 0x0002; 'L-' = 0x0004; 'R+' = 0x0008; 'R-' = 0x0010 }
$down = @{}
try {
  foreach ($s in $Seq.Split(' ', [StringSplitOptions]::RemoveEmptyEntries)) {
    if ($flags.ContainsKey($s)) { [BfClick]::Button($flags[$s]); $down[$s.Substring(0, 1)] = $s.EndsWith('+') }
    else { Start-Sleep -Milliseconds ([int]$s) }
  }
} finally {
  # (never a button left down)
  foreach ($b in @($down.Keys)) { if ($down[$b]) { [BfClick]::Button($flags["$b-"]) } }
  if ($before -ne [IntPtr]::Zero -and $before -ne $game) { Set-Front $before }
}
"done"
