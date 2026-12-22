# Dev test (not part of the mod): many small relative mouse moves sent one by one in a tight loop (SpacingUs apart), as
# a fast-polling mouse (4–8 kHz) sends them, several within one frame; optionally with a button held.
# tools/dev/mouseprobe3.lua records what the camera gets per event.
#   powershell -File mouseburst.ps1 -Count 30 -Dx 4 -SpacingUs 200 [-Button r|l] [-Focus] [-Pattern "4x20,-4x10,4x20"]
# -Pattern: moves of dx, count of them, in turn (a hand going back and forth within a frame); it replaces Count and Dx.
# -Focus brings the game forward first (an Alt tap lets a background process do it), puts the cursor in its middle,
# and gives the foreground back to the window that had it afterwards. (One SendInput call with many moves doesn't do:
# Windows merges them into one.)
param([int]$Count = 30, [int]$Dx = 4, [int]$SpacingUs = 200, [string]$Button = '', [switch]$Focus,
  [string]$Pattern = '')

Add-Type @"
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class BfBurst {
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public MOUSEINPUT mi; }   // (40 bytes on x64)
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  public static void Mouse(int dx, int dy, uint flags) {
    INPUT[] i = new INPUT[1];
    i[0].type = 0; i[0].mi.dx = dx; i[0].mi.dy = dy; i[0].mi.dwFlags = flags;
    SendInput(1, i, Marshal.SizeOf(typeof(INPUT)));
  }
  // count moves of dx, spacingUs apart (a spin wait: Sleep can't go under a millisecond)
  public static void Burst(int count, int dx, int spacingUs) { Moves(new int[] { dx }, new int[] { count }, spacingUs); }
  // runs of moves: counts[i] moves of dxs[i], one after another, spacingUs apart
  public static void Moves(int[] dxs, int[] counts, int spacingUs) {
    Stopwatch w = Stopwatch.StartNew();
    int k = 0;
    for (int r = 0; r < dxs.Length; r++) {
      for (int c = 0; c < counts[r]; c++, k++) {
        long due = (long)k * spacingUs * Stopwatch.Frequency / 1000000;
        while (w.ElapsedTicks < due) { }
        Mouse(dxs[r], 0, 0x0001);
      }
    }
  }
}
"@

$p = Get-Process | Where-Object { $_.MainWindowTitle -like 'BeamNG.drive*' } | Select-Object -First 1
$before = [BfBurst]::GetForegroundWindow()
if ($p -and $Focus -and $before -ne $p.MainWindowHandle) {
  [BfBurst]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [BfBurst]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
  [BfBurst]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
  $r = New-Object BfBurst+RECT
  [BfBurst]::GetWindowRect($p.MainWindowHandle, [ref]$r) | Out-Null
  [BfBurst]::SetCursorPos([int](($r.Left + $r.Right) / 2), [int](($r.Top + $r.Bottom) / 2)) | Out-Null
  Start-Sleep -Milliseconds 600                        # (the game takes the mouse back a moment later)
}
if (-not $p -or [BfBurst]::GetForegroundWindow() -ne $p.MainWindowHandle) { "the game isn't in front: not sent"; exit 1 }
$down = @{ r = 0x0008; l = 0x0002 }[$Button]
$up = @{ r = 0x0010; l = 0x0004 }[$Button]
if ($down) { [BfBurst]::Mouse(0, 0, $down); Start-Sleep -Milliseconds 150 }
if ($Pattern) {
  $runs = $Pattern.Split(',') | ForEach-Object { $a = $_.Trim().Split('x'); , @([int]$a[0], [int]$a[1]) }
  [BfBurst]::Moves([int[]]($runs | ForEach-Object { $_[0] }), [int[]]($runs | ForEach-Object { $_[1] }), $SpacingUs)
  $Count = ($runs | ForEach-Object { $_[1] } | Measure-Object -Sum).Sum
  $Dx = ($runs | ForEach-Object { $_[0] * $_[1] } | Measure-Object -Sum).Sum
} else {
  [BfBurst]::Burst($Count, $Dx, $SpacingUs)
}
Start-Sleep -Milliseconds 150
if ($up) { [BfBurst]::Mouse(0, 0, $up); Start-Sleep -Milliseconds 100 }
if ($Focus -and $before -ne $p.MainWindowHandle) {
  [BfBurst]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [BfBurst]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
  [BfBurst]::SetForegroundWindow($before) | Out-Null
}
"sent $Count moves of $Dx, $SpacingUs us apart" + $(if ($Button) { ", $Button held" } else { '' })
