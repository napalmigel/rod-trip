# Restarts the game with BeamNG.Earth and waits until its world is there: for new actions and key bindings (a Lua reload
# can leave Earth stuck on "waiting for the server"). Quits a running game through its MCP server, starts the newest
# Earth launcher, presses "Launch" in the game's own launcher, starts the beamng_earth level and closes the main menu.
#   powershell -File tools/dev/restart.ps1 [-Earth <the folder of BeamNG.Earth's .exe>]
# (without it: the folder of the one that's running)
param([string]$Earth)
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot)
$tmp = Join-Path $env:TEMP 'bfish_restart.lua'

Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class BfWin {
  public delegate bool Cb(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(Cb cb, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, Cb cb, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  static string Text(IntPtr h) { var s = new StringBuilder(256); GetWindowText(h, s, 256); return s.ToString(); }
  // presses the first child whose text holds `button` in a window whose title holds `title`
  public static bool Press(string title, string button) {
    bool done = false;
    EnumWindows((h, l) => {
      var t = Text(h);
      if (t.StartsWith("BeamNG") && t.Contains(title)) EnumChildWindows(h, (c, m) => {
        if (!done && Text(c).Contains(button)) { PostMessage(c, 0x00F5, IntPtr.Zero, IntPtr.Zero); done = true; }
        return !done; }, IntPtr.Zero);
      return !done; }, IntPtr.Zero);
    return done;
  }
}
'@

function Invoke-GameLua([string]$code) {
  Set-Content -Path $tmp -Value $code -Encoding ascii
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'SilentlyContinue'
  $out = (& cmd /c "python `"$(Join-Path $repo 'tools/dev/mcp.py')`" lua `"$tmp`" 2>nul") -join "`n"
  $ErrorActionPreference = $old
  return $out
}
function Wait-Until([int]$seconds, [scriptblock]$test) {
  for ($i = 0; $i -lt $seconds; $i++) { if (& $test) { return $true } Start-Sleep -Seconds 1 }
  return $false
}

if (-not $Earth) {
  $Earth = Get-Process 'BeamNG.Earth*' -ErrorAction SilentlyContinue | Where-Object Path | Select-Object -First 1 | ForEach-Object { Split-Path $_.Path }
  if (-not $Earth) { throw 'BeamNG.Earth is not running: say where it is with -Earth' }
}
if (Get-Process 'BeamNG.drive.x64' -ErrorAction SilentlyContinue) {
  [void](Invoke-GameLua 'shutdown(0) return 1')
  if (-not (Wait-Until 40 { -not (Get-Process 'BeamNG*' -ErrorAction SilentlyContinue) })) { throw 'The game or the launcher is still running' }
}
$exe = Get-ChildItem (Join-Path $Earth 'BeamNG.Earth-*.exe') | Sort-Object LastWriteTime | Select-Object -Last 1
Start-Process $exe.FullName -WorkingDirectory $exe.DirectoryName
if (-not (Wait-Until 90 { [BfWin]::Press('Launcher', 'Launch') })) { 'No launcher window: going on' }
if (-not (Wait-Until 180 { (Invoke-GameLua 'return freeroam_freeroam and "up" or "no"') -match 'up' })) { throw 'The game did not come up' }
Start-Sleep -Seconds 6
[void](Invoke-GameLua "if getCurrentLevelIdentifier() ~= 'beamng_earth' then freeroam_freeroam.startFreeroamByName('beamng_earth', 'spawn_default') end return 1")
if (-not (Wait-Until 180 { (Invoke-GameLua 'return tostring(beamngEarth_api and beamngEarth_api.ready())') -match 'true' })) { throw 'The world did not load' }
Start-Sleep -Seconds 3
[void](Invoke-GameLua "guihooks.trigger('MenuHide', false) guihooks.trigger('ChangeState', {state='play'}) return 1")
'The game is up, in the world'
