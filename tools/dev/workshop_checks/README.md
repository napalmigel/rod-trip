# Checks of the workshop, in a test game

Run from this folder, with the window taken first (`python tools/dev/slot.py take NAME`); `RT_NAME=NAME` if you aren't *Workshop*. Every one stops when somebody plays in that window (exit code 3).

| | |
|---|---|
| `g.py -c 'lua'` or `g.py FILE.lua` | the game's Lua; `vlua.py FILE.lua car`: a car's own (the car `wsCar`); `ui.py 'js'`: the interface |
| `stage.lua` | a car (`wsModel`, `wsConfig`) on flat ground at `wsAt` before you, a road on; `wsCar` is it |
| `robo.lua` | the robot: `R.pick`, `R.stand`, `R.off`, `R.E`, `R.hold`, `R.hand` ...; `wsPlay(function() ... end)` starts one, `wsLog` is what it saw |
| `jack.py MODEL 'FL FR RL RR' 0 5` | wheels off, down onto its blocks and up again five times: broken and bent joints, where it stands (1: on `wsSlope`) |
| `gear.py MODEL 'lua'` | made anew once after that Lua in the car (left in 2nd gear, lamps on): what tears |
| `turn.py`, `engine_on.py` | the same with the joints that move, and with the engine running |
| `four_sides.sh MODEL "'gearbox'" true` | a part off, in from each of the car's four sides, bolted on from the last |
| `frame_by_frame.lua` | what a car made anew does in its first 90 frames, for one part's joints: how the gear lever's fault was found |
| `what_tore.lua` | `wsD`: every car made anew, with the parts whose joints tore; `torn.lua`: the joints that are torn now |
| `legran.lua`, `go_on.sh` | a car of your own on the road, the road put away and gone on with |
| `no_wheels.lua`, `belly.lua`, `ekey.lua`, `onoff.lua` | a car without wheels on its belly; its jack by the real E; wheels on again and driven off |
| `start_window.lua`, `map_again.sh` | what the start window says; the map loaded anew, till it's up |
| `begin_play.py STEP ...` | *Where do you begin?* on the planet with real clicks: the map and back, a place picked there, a surprise, here, the question |
| `dented.lua`, `weak_list.lua`, `arm.lua` | a road begun with a first car of a kind, its old dent on it; the joints torn now, with what each bears; the arms the game draws to a length, how far each is bent |
| `first_frames.lua` | the first 160 frames of a car of yours as its road goes on: what's torn, the greatest load, how it stands |
