# Dev helper: is the user playing right now? Prints "playing" when the BeamNG window is in the foreground, "away"
# when another window is, "minimised" when it's minimised (no rendering: screenshots fail; tools/dev/restore_noactivate.ps1
# brings it back without taking focus) and "not running". Spawning, reloading or running a bot is only safe when it's
# not "playing".
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class BfFocus { [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h); }
"@
$p = Get-Process | Where-Object { $_.MainWindowTitle -like 'BeamNG.drive*' } | Select-Object -First 1
if (-not $p) { "not running"; exit }
if ([BfFocus]::IsIconic($p.MainWindowHandle)) { "minimised"; exit }
if ([BfFocus]::GetForegroundWindow() -eq $p.MainWindowHandle) { "playing" } else { "away" }
