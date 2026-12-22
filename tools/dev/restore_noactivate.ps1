# Dev helper: un-minimise the BeamNG window without focusing it (a minimised window doesn't render: no screenshots).
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class BfWin { [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h); }
"@
$p = Get-Process | Where-Object { $_.MainWindowTitle -like 'BeamNG.drive*' } | Select-Object -First 1
if ($p -and [BfWin]::IsIconic($p.MainWindowHandle)) { [BfWin]::ShowWindow($p.MainWindowHandle, 4) | Out-Null; "restored" } else { "not minimised" }
