# Helping with Rod Trip

Bug reports, ideas, fixes, translations and fishing spots are welcome.

**Something broke?** Open an issue with what you did, what happened, and `beamng.log` from the game's user folder.

**A fix or something new?** For anything bigger than a small fix, open an issue first, so that nobody works for nothing.

1. Fork the repository and change it there, in a branch.
2. Run the tests: `python -m venv .venv`, `.venv/Scripts/python.exe -m pip install lupa`, `.venv/Scripts/python.exe tests/run.py`. Add one for what you fixed.
3. Try it in the game: `python tools/install.py --link` loads the mod from your folder.
4. Open a pull request: what it changes, why, and what you tried in the game. One thing at a time.

**What to know about the code.** Rules live in modules without the engine in them, so that they can be tested; `core.lua` and its
neighbours connect them to the game. Models, textures and sounds are made by scripts in `tools/`: change those, not the files they
write. Please say so if part of what you send was made by an AI, and don't send anything taken from other games or mods.

**The terms.** Rod Trip is free with open source for everything but commercial use, CC BY-NC-SA 4.0: [LICENSE](LICENSE). What you send in
stays yours; by sending it you let the author use and publish it with Rod Trip, commercially too. You're named in the release notes.

## Checking a download

The mod has no web address in it, opens no connection of its own, and starts no program. Online it talks only through BeamMP, to the
server you're on. You don't have to believe that: the source is here, and the download can be compared with it.

    git checkout v0.3.0                                  # the version you downloaded
    python tools/verify.py path/to/beamng_fishing.zip    # every file in it, against the source

The launcher is a program of its own: it asks GitHub for the releases, and starts the game. Its source and its check are in
[launcher](launcher/README.md).
