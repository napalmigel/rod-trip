# Rod Trip's launcher

![The launcher in its terminal window: Rod Trip, BeamNG.Earth and BeamMP with boxes to tick, their versions and downloads, and Play](../docs/pictures/launcher.png)

One small program, `RodTripLauncher.exe` from the [releases](https://github.com/napalmigel/rod-trip/releases). Double-click it: a terminal
window opens, it puts the newest Rod Trip into BeamNG.drive, starts the game and closes.

**The first time** you choose, with the arrow keys and Enter:

- **BeamNG.Earth** and **BeamMP:** ticked, they're started with the game. If one isn't on your PC, the launcher fetches it from its makers.
- **Versions:** Stable, or Beta too.

From then on it goes straight to work. Any key in the first three seconds brings the list back. The list also has what's new, the mods folder,
and *Remove Rod Trip*.

**Windows warns about it** (*Windows protected your PC*), because it isn't signed: *More info*, then *Run anyway*. Below is how to check it first.

## What it does, and what it doesn't

- **In the game's mods folder it changes one file,** `beamng_fishing.zip`. The new one is downloaded beside it, its size and SHA-256 are compared
  with GitHub's, then it takes the old one's place. If anything fails, the old one is still there. Other mods, saves and settings are never opened.
- **BeamNG.Earth and BeamMP are other people's work.** They're only fetched if you tick them and don't have them, unchanged, from their makers'
  own releases, and checked the same way. Yours are found and used as they are: never moved, changed or updated. Both load their updates
  themselves.

  | | By | From | To |
  |---|---|---|---|
  | [BeamNG.Earth](https://github.com/TecnaGamer/BeamNG.Earth) (MIT) | TecnaGamer | its latest release on GitHub | `%LOCALAPPDATA%\RodTrip\BeamNG.Earth` |
  | [BeamMP](https://beammp.com)'s [launcher](https://github.com/BeamMP/BeamMP-Launcher) (AGPL-3.0) | BeamMP | its latest release on GitHub | `%APPDATA%\BeamMP-Launcher`, where its own installer puts it |

- **It talks to GitHub and to nobody else:** `api.github.com` (which versions there are), `github.com` and `*.githubusercontent.com` (the
  files). It refuses every other address. It sends nothing about you or your PC.
- **Its own folder** is `%LOCALAPPDATA%\RodTrip`: what you ticked, GitHub's last answer, and BeamNG.Earth if the launcher fetched it. You can delete it at
  any time.
- It never asks for an administrator, never starts by itself, leaves nothing running, and doesn't update itself: it tells you when there's a newer
  one.
- **No connection:** it starts the game all the same.
- **The game is running:** it waits until you close it.
- **You work on the mod** and have it in `mods\unpacked\beamng_fishing`, or have it from BeamNG's repository: then it installs nothing.

What Play starts: BeamNG.Earth, if it's ticked (it starts the game, and BeamMP before it); else BeamMP; else BeamNG.drive, through Steam.

## Check it

The source is these seven files, some 1400 lines of C#: [Program](Program.cs), [Launcher](Launcher.cs), [Screen](Screen.cs), [Places](Places.cs),
[Releases](Releases.cs), [Installer](Installer.cs), [Notes](Notes.cs). There are no packages and no libraries but Windows' own.

Build it with the compiler that is part of Windows 10 and 11; nothing has to be installed:

    launcher\build.cmd                                      makes dist\RodTripLauncher.exe

Is a download what this source makes? (Needs Python.)

    git checkout v0.4.0                                     the version it came with
    python launcher/verify.py path/to/RodTripLauncher.exe

GitHub's checksum shows that a download arrived whole. It can't show that nobody changed the release itself: for that there's
[tools/verify.py](../tools/verify.py), which compares the mod with its source.

## For tests

| | |
|---|---|
| `--selftest DIR` | Installs the newest version into `DIR` as if that were the mods folder. It asks nothing, starts nothing and leaves nothing else behind. Exit code 0, or 1 if it failed |
| `--dry` | Changes nothing and starts nothing: says what it would do |
| `--beta` | Beta versions too |
| `--mods DIR` | This is the mods folder |
| `--home DIR` | Stands in for the PC: `DIR\Local` for `%LOCALAPPDATA%`, `DIR\Roaming`, `DIR\Desktop`, `DIR\Downloads` |
| `--api URL` | Stands in for `https://api.github.com`; then no other server is asked for anything |
| `--keys A\|B` | Presses these keys (`DownArrow`, `Enter`, `=text`) |

With `--mods`, `--home` or `--api` only programs inside `--home` are started. `python -m unittest tests/test_launcher.py` runs everything against
a small server and made-up folders; `tools/dev/launcher_shots.py` takes the pictures.
