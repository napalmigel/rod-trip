# Dev test (not part of the mod): focuses the BeamNG window and moves the mouse with SendInput (relative moves: the
# same Windows acceleration as a real mouse), optionally holding the right button. For comparing the game's
# right-button look with the mod's lock (tools/dev/mouseprobe.lua measures the camera).
#   powershell -File mouseswipe.ps1 -Steps 20 -Dx 40 -DelayMs 8 [-Rmb]
param([int]$Steps = 20, [int]$Dx = 40, [int]$DelayMs = 8, [switch]$Rmb, [switch]$NoFocus)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class BfInput2 {
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public MOUSEINPUT mi; }   // (40 bytes on x64: any padding and SendInput rejects it)
  [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  public static void Mouse(int dx, int dy, uint flags) {
    INPUT[] i = new INPUT[1];
    i[0].type = 0; i[0].mi.dx = dx; i[0].mi.dy = dy; i[0].mi.dwFlags = flags;
    if (SendInput(1, i, Marshal.SizeOf(typeof(INPUT))) != 1) throw new Exception("SendInput failed: " + Marshal.GetLastWin32Error());
  }
}
"@

$MOVE = 0x0001; $RDOWN = 0x0008; $RUP = 0x0010
if (-not $NoFocus) {
  $p = Get-Process | Where-Object { $_.MainWindowTitle -like 'BeamNG.drive*' } | Select-Object -First 1
  if ($p) {
    # (Windows lets a background process take the foreground only right after a key event: an Alt tap first)
    [BfInput2]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [BfInput2]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
    [BfInput2]::ShowWindow($p.MainWindowHandle, 9) | Out-Null; [BfInput2]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
    if ([BfInput2]::GetForegroundWindow() -ne $p.MainWindowHandle) { "not focused"; exit 1 }
    # the cursor into the middle of the game window: a click goes where the cursor is
    $r = New-Object BfInput2+RECT
    [BfInput2]::GetWindowRect($p.MainWindowHandle, [ref]$r) | Out-Null
    [BfInput2]::SetCursorPos([int](($r.Left + $r.Right) / 2), [int](($r.Top + $r.Bottom) / 2)) | Out-Null
  }
  Start-Sleep -Milliseconds 400
}
if ($Rmb) { [BfInput2]::Mouse(0, 0, $RDOWN); Start-Sleep -Milliseconds 120 }
for ($k = 0; $k -lt $Steps; $k++) { [BfInput2]::Mouse($Dx, 0, $MOVE); Start-Sleep -Milliseconds $DelayMs }
Start-Sleep -Milliseconds 150
if ($Rmb) { [BfInput2]::Mouse(0, 0, $RUP) }
"done"
