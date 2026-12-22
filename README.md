<img src="assets/icon.svg" width="64" height="64" alt="">

# Rod Trip

Fishing for BeamNG.drive, made for [BeamNG.Earth](https://github.com/TecnaGamer/BeamNG.Earth): fish in the
real-world sea, lakes and rivers that BeamNG.Earth streams in. It also works on any stock map with water.

You get out of the car, take out a low-poly rod with a working reel, and cast. A bite pulls the float under, and you
fight the fish. When you land it, it hangs on your line, a soft-body fish thrashing for its life: take it off the hook
into your hands and put it in your cooler, or it may wriggle free and flop back toward the water. The cooler, the rods,
the bait packs and the camp gear are physical too, in the spirit of *My Summer Car*: carry them, throw them, load them
into a pickup's bed or a car's boot and drive off. Pump up an inflatable boat to reach the deep water. You drive the
catch to a market's stall by the road to sell it, and buy better rods, bait, coolers and camp gear there. Your phone
has the forecast, the way to the market, and every species you caught, including a rare golden variant of each one. The
look and feel aims at the light, low-poly style of *How to Fish*.

| | |
|---|---|
| ![The car by the river at sunset](docs/pictures/arriving.jpg) | ![A pike on the line](docs/pictures/landed.jpg) |
| ![The pike over the cooler](docs/pictures/cooler.jpg) | ![The fishing events on the phone](docs/pictures/events.jpg) |

**It's a beta.** Tell me what breaks, with your `beamng.log`.

## Install

Put `beamng_fishing.zip` from the latest release in the game's `mods` folder (don't unpack it) and restart the game. Then get
out of the car by some water (**F**) and press **1** for the rod.

## Controls

On foot (press **F** to get out of the car):

| Input | |
|---|---|
| **1 – 8** | The hotbar: a rod (in hand; its key again puts it away) or a bait (on the hook). It holds what you have, as in other games: something new goes to the first empty slot, a bait used up or gear set down leaves its slot empty, and an empty slot does nothing. Rearrange it in the inventory (**I**) by dragging. With a fish or a container in your hands, a number packs it into your backpack on that slot, and the number takes it out again. The **mouse wheel** cycles the baits while the line is in. |
| **Left mouse** | Hold to swing (it fills, then holds full), then let go to cast. Click when the float goes under (**Bite!**). Hold to reel in, and let go while the fish runs. With a fish on the line: hold to take it off the hook into your hands; let go with your eyes on the cooler to put it in. |
| **Left mouse** with a spinner on | Hold to work the lure in; stop now and then, since a strike often comes just after you stop |
| **Mouse wheel** with a fish on | The reel's drag: up tighter, down looser. Remembered for each rod. |
| **Looking off to the side** while a fish runs | Side strain: turn the rod the other way from its run (the arrow by the dial) and it tires faster |
| **Q** | Reel the line back in, or call off a swing |
| **Mouse** | Look around (no button needed on foot; turn it off in the phone's settings) |
| **Left mouse** on an item | Hold to carry a fish, a container, a rod, a bait pack, a bag of ice or camp gear; let go to drop it. **Right mouse** throws it, **R + mouse** turns it, the **wheel** holds it nearer or farther. |
| **E** on an item | Take a rod, a bait pack, a bag of ice or camp gear into your backpack; open the cooler or the freezer; take a fish out of the keepnet or the livewell. On what you carry: into the backpack. |
| **E** on a bank stick | With the rod in hand and the line in or out: set the rod in it, hands free; the bell on its tip rings at a bite. **E** again or the **left mouse** on it takes the rod back (on a bite: the strike). |
| **E** on a lantern | Light it or put it out |
| **E** on a minnow trap | Out of the water: take the minnows out, then the trap into your backpack. In the water: hold the **left mouse** on its float to pull it in. |
| **Left mouse** on the bank, hands empty | Hold to dig for worms |
| **E** on a car | Carrying something: put it in (a fish goes into the cooler that's in there). Hands empty: take out the thing you look at in it; the **wheel** chooses another. |
| **E** on the boat's bag, by the water | Pump the boat up. **E** on the boat lets it down into its bag again (take your things out first). |
| **Left mouse** on the boat | Hold to haul it after you |
| **F** by the boat, and in it | Get in; step out onto the bank or into the shallows, when they're near enough |
| In the boat | It drives with your car's own controls: throttle, brake (astern) and steering. The parking brake (**P**) is the anchor. The mouse looks round and the rod works as on foot. |
| **G** | Set down the rod in your hand, or the bait on the hook (its whole pack) |
| **H** | Put the rod away, or take the last one out again |
| **Q** with a fish on the line | Let it go |
| **I** | The inventory: your backpack beside what you stand at (containers, cars, the ground, a market's trader with the day's orders). The game keeps running while it's open. |
| In the inventory | **Drag** a thing to another grid, onto a number, or outside the panels to drop it. **Double click** sends it across. **Right click** lists what can be done with it, and how many. **Shift** + drag asks how many, **Ctrl** + drag takes half. Pointed at a thing: **1 – 8** puts it on that slot, **G** or **Delete** drops it. |
| **K** | The phone: the forecast, the market and its orders, the fishing events, your spots, the species, the goals, the settings and the controls. Its **Map** opens the game's own map (BeamNG.Earth's there). |

The number keys, G, H, I and K belong to the fishing mod only while you're on foot or in the boat. In a car, 1–9 still switch the
camera. The left mouse belongs to the rod while the rod is out, and to the item you look at or carry; otherwise it
still grabs and drags vehicle parts as usual.
You can rebind everything in *Options > Controls > Gameplay* ("Fishing: …").

The **Fishing HUD** shows the hotbar, your money and the cooler whenever you're on foot, and a crosshair with the name
of the item you look at and what the keys do with it. It adds itself to your current
UI layout the first time you take a rod out. If you remove it, it stays removed.

## What's in it

- **22 species and 2 kinds of junk.** What bites depends on the water (sea, lake or river), the depth, the time of
  day, the rain (on BeamNG.Earth) and your bait. Each species has a rarity tier. 3 % of catches are a golden variant
  worth 2.5× as much, and a fish in the top 5 % of its species' weight is a trophy, worth twice as much.
- **The climate** on BeamNG.Earth: cold air or the far north favours trout, salmon, grayling, cod and pollock; warm air
  or the south favours carp, wels, gilthead bream, mullet and tench.
- **Reading the water.** Fish rise and jump where the water is good (a deeper pocket, a drop-off, along the bank or by a
  pier), and they bite sooner there.
- **Rivers run.** The current carries your float downstream: cast upstream and let it run past you. It stops at the
  shallows, at the end of your line or after 35 m.
- **Night.** Light on the water (a car's headlights, high beams reaching farther, or a lantern) draws the night fish and
  brings bites sooner.
- **Gear:**
  - Rods: Willow Starter, Carbon Pro and Deep Sea Master, which differ in cast distance, line strength, reel speed and
    spool size.
  - Baits: worms, bread, shrimp and a bottom rig (a lead with no float, for cod, wels, conger and pollock in deep
    water; the bite shows on the rod tip), under a float or on the bottom; and a spinner you work in.
  - Your own bait: worms dug from the bank (more in the rain and at night; a dug spot gives out for 15 minutes), and
    live minnows from a minnow trap, the best bait for pike, zander, perch and bass.
  - Containers: the cooler in three sizes (bucket, cool box, big cooler), a keepnet (fish stay alive while it's in the
    water), a livewell (they stay alive in it) and a chest freezer (nothing spoils). Each holds so many kg and fish up
    to a size, and is as heavy as what's in it: a full freezer is too heavy to lift. Bags of ice keep a cooler cold.
  - Camp gear: a bank stick with a bite bell (the rod rests in it, your hands are free; walk more than 30 m away and the
    line comes in), a storm lantern (a real light) and the minnow trap. They stand up where you set them down.
- **The fight.** Fish alternate runs and rests and get tired. Big fish need a strong line and a long spool. Set the
  drag with the wheel: loose, the fish takes line and tires slowly; tight, it tires fast but a lunge can snap the line.
  Reeling through a run still snaps it. Fish swing left and right as they run: turn the rod the other way. Junk is just
  dead weight.
- **Stand still with the line out.** Walk off and a warning comes up; after 1.5 s the line comes in (or the fish is
  lost).
- **Pack the car.** Any car or truck you drive holds your things in its real places: the boot or the load bed, the back
  seat and the seat beside the driver, each a grid of cells as big as that place (a Burnside: 8 × 4, 8 × 6 and 3 × 5).
  Every thing takes its own cells, and big things go only where they fit: the boat's bag is too high for that boot, but
  lies on the back seat. You see them standing there, at the places of career mode's cargo boxes, and pick one out by
  looking at it. They're kept with your save, so the car can be reset, wrecked or gone from the map; the inventory gives
  you the things of a car that isn't on the map. Things
  laid in a pickup's bed by hand still ride there as real objects, and now come along when the car is reset. Traffic and
  parked cars aren't yours.
- **The backpack** carries up to 60 kg: tackle, camp gear, fish and even a container. The two shorter rods fold to about
  65 cm, so they fit a boot; the deep-sea rod lies between the seats.
- **Containers save room.** The bucket and the coolers take 2 × 2 cells of a car, hold 10 to 60 kg of fish, and have a
  tackle tray of 12 to 16 cells over it for bait packs, lanterns and bank sticks.
- **The boat.** A 3.2 m inflatable with an outboard ($420), in a 28 kg bag: carry it to the water, or drive it there.
  It floats on the water as drawn, drifts with a river, bobs in the wind and goes about 20 km/h. Its sounder shows the
  depth and how good the water is. What you let go of over it stays on its deck. A lure towed behind it at a walking
  pace fishes (trolling); faster than 3 m/s the line comes in. A fish on the line tows the boat: a big one takes you for
  a ride. It stays where you leave it.
- **Goals.** 23 things to try, each paid once ($10–300): pack the car, sell far from home, fish from a bank stick, catch
  one trolling. The phone shows them. They bar nothing and can be met in any order; what an older save has
  done already is paid when it loads.
- **Markets.** You sell the catch and buy tackle at a market's stall by the road, on foot beside it. Out in the field
  the phone and the inventory show the way to the nearest market (on BeamNG.Earth a button sets the GPS). On
  BeamNG.Earth the markets are real fishmongers, tackle and fly shops, markets, grocers and general stores near you,
  at their own buildings (a fish sign on the wall facing the road); elsewhere, or where BeamNG.Earth has no building
  for the shop, it's a roadside stand of the game's own pieces (Italy's market umbrella, East Coast's produce bin), a
  roadside buyer 1–3 km from where you fish. Look at the shop's wall or the stand and press **E** to sell and buy
  (the same card at the crosshair as for an item). Bring a container within 6 m of it, or lay fish there, to sell,
  or park within 14 m and sell straight from the car;
  what you buy is set down in front of it. A fish sold 5 km or more from where it was caught fetches
  15 % more. Markets stay where they are between sessions. The phone's *Settings › Sell and buy anywhere* brings back selling and
  buying anywhere.
- **Orders.** Each market wants 2–3 kinds of fish a day ("2 × Brown trout, Fresh or fresher, ×1.6"). A matching fish
  pays the multiple until the order is filled. Orders change at the level's midnight, or every 2 hours of play when the
  clock stands still.
- **Fishing events.** Open *Events* on the phone and some are always on: five within 200 km of you, each at a real marina,
  lake, pier or river, and three round the world after real ones held there at this time of the year (cod off Lofoten,
  tagged barramundi in Darwin, carp under the ice of Chagan Lake; the app says what the real one is).
  - *Contests* (the heaviest fish, your best five, or the most): check in at the stand or on the phone for a small fee,
    then fish for 20 minutes against nine others. Each fish counts as you land it. The first three are paid.
  - *Runs* and *stockings*: far more bites of one fish. *Tagged fish*: land one with a tag and it pays. *Bounties* and
    *shore clean-ups*: the stand buys that fish, or old boots and tyres, for many times the price.
  - They last one to seven days of real time. On BeamNG.Earth the app shows the way (its GPS), and puts them among your
    places on the map, where a click also sets the GPS; a switch in the app takes them off. To a far one you travel in
    your own car: book it, then sit down in the car. On other maps a contest and a clean-up are held anywhere on the map.
- **Your containers stay where you left them.** The inventory tells you where one is. Over 150 m away, you can have it brought back for $25.
- **The phone's spots:** where each recent catch was made, and spots you pin (here, or a catch's spot), each with
  distance and direction; on BeamNG.Earth, the GPS to a pin.
- **Physical things.** Landed fish, the cooler, rods and bait packs are small BeamNG vehicles (node cages with the
  models on them): they fall, slide, ride in a car and can be carried, turned and thrown, and they keep their pose as
  you look round. A fish is a soft body (four cross-sections along its spine): it hangs and swings on the line, beats
  its tail and bends. Off the hook and set down, it flops toward the nearest water and is gone if it reaches it.
  Something set down in a car (its boot, a pickup's bed, its roof) is tied to its place there by a soft spring, so it
  rides along; pick it up and it's free. On foot, what you
  buy is set down at your feet; gear you drop stays where it lies until you take it (**E**), and comes back to your
  backpack when the level ends.
- **Freshness.** Out of the water a fish lives a few minutes (a big one longer), weaker as it goes; then it dies and
  starts to spoil, three times as fast every 10 °C warmer (BeamNG.Earth's real temperature there, else the game's): about an
  hour at 20 °C. The bucket is as warm as the air; the cool box and the big cooler keep fish about 5 and 8 times longer
  while they have ice in them (a bag lasts about 8 hours at 20 °C); the chest freezer keeps them for ever. Fresh, Good,
  Stale and Spoiled fetch 100, 85, 50 and 10 % of the price.
- **Animation.** The rod is held in first person and moves on springs: a wind-up and a whip when you cast, a sway as you
  walk, and a shake under strain. Its three segments bend toward the line under tension, and the crank turns while you
  reel. Fish swim and leap during the fight, and the catch dangles and flaps when you lift it out. There are splashes
  and ripples.
- **Sound.** Cast whoosh, plop, nibble blip, splash, reel clicks and line snap (synthesised by
  `tools/make_sounds.py`). The money and catch chimes use the game's own UI sounds.

## How it works

| `mod/beamng_fishing/` | |
|---|---|
| `lua/ge/extensions/beamngFishing/core.lua` | The extension `beamngFishing_core`: phases, input, the rod's animation (`onPreRender`), the HUD's, the inventory's and the phone's data, and BeamNG.Earth's hooks |
| `…/rig.lua` | The rod's pose: hand, bending segments and crank. Pure vector maths. |
| `…/look.lua` | The mouse's look round on foot: undoes the engine's over-counting of a fast-polling mouse (it reports a batch of events as a running total) |
| `…/visuals.lua` | The models as TSStatics (no collision, not saved), moved every frame. Also the line, splashes and ripples. |
| `…/water.lua` | Where the water is: the level's WaterBlock, WaterPlane and River objects, plus BeamNG.Earth's names (`bngEarthSea_…` sea, `bngEarthSea_L…` lake) and its river centrelines |
| `…/species.lua`, `fight.lua`, `gear.lua`, `profile.lua` | What bites, the fight, the shop, and the player's things (saved to `<user folder>/settings/beamngFishing/profile.json`) |
| `…/freshness.lua` | A catch's life out of the water, its spoiling and the price it still fetches |
| `…/containers.lua`, `locate.lua` | The cooler, keepnet, livewell and freezer: what each holds, how cold, its ice; where yours is and getting it back |
| `…/tackle.lua` | A float, a lure or a bottom rig: how each fishes (a lure's bite clock, a lead by the depth) |
| `…/habitat.lua`, `scout.lua`, `drift.lua` | The climate and the water's quality; reading the water (the rises); a float carried down a river |
| `…/lights.lua`, `lanterns.lua` | Light on the water at night: cars' headlights (`core_vehicleBridge`) and the lanterns (real `PointLight`s) |
| `…/spots.lua` | The spot log: where catches were made, pinned spots |
| `…/camp.lua`, `forage.lua` | The bank stick, the lantern and the trap; digging for worms and the trap's minnows |
| `…/market.lua`, `stalls.lua` | The markets' rules (prices, orders, the day, where buyers go) and their stalls (beside roads from `map.getMap`, BeamNG.Earth's places, the models and names) |
| `…/outing.lua` | What `core.lua` calls for the car, the boat and the goals: the keys, the cards at the crosshair, the frame |
| `…/stow.lua`, `trunk.lua` | What's packed in each car (rules, kept in the profile); the cars in the world: which you look at, its room, its name |
| `…/grids.lua` | A car's compartments as grids of cells, and which cells each thing takes: the rule for what fits |
| `…/places.lua`, `props.lua` | Where things stand in a car, from career's cargo boxes and the seats of the car's own parts; the models' sizes (generated) |
| `…/pockets.lua`, `tray.lua` | The backpack (fish and containers in it, the 60 kg); the cooler's tackle tray |
| `…/bag.lua` | The inventory's glue: what's within reach, moving a thing from one place to another, the screen's data |
| `…/phone.lua` | The phone's data: the forecast, the market, the spots |
| `…/boat.lua` | The boat's game side: the water under it, putting it in and stepping out, its deck, the towed line, a fish's pull |
| `…/goals.lua` | The goals: what counts, what each pays |
| `…/events.lua`, `events_world.lua`, `waters.tsv` | The fishing events' rules; the ones round the world and what each is after ([sources](docs/events-sources.md)); 18,667 of the world's marinas, lakes, piers and rivers to hold the others at (`tools/build_waters.py`) |
| `…/happenings.lua` | The events in the game: making them, the marina each is held at, BeamNG.Earth's map and GPS, their stands, a contest under way, travelling |
| `lua/vehicle/controller/bfishBoat.lua` | The boat's own physics (vehicle Lua): floating, the outboard and its sound, the anchor, being hauled and towed |
| `vehicles/bfish_boat/` | The boat's vehicle model (generated by `tools/assets/build_boat.py`) |
| `…/items.lua` | The physical items: spawning, what you look at, carrying, throwing, fish flopping back to the water, containers taking them, camp gear standing up |
| `lua/vehicle/controller/bfishItem.lua` | An item's own physics (vehicle Lua): the carrying spring, throws, a fish's hops, its weight following its contents, standing up |
| `vehicles/bfish_item/` | The items' vehicle model: one part per item (generated by `tools/assets/build_props.py`) |
| `…/sfx.lua` | The sounds |
| `ui/modules/apps/BeamNGFishingHud/` | The HUD, a Vue UI app: hotbar, money, the fight's dial in the bottom-right corner (line tension with a needle, the fish's stamina, the distance; also the swing's power and the bite), the catch card, and the crosshair with the item's name and keys |
| `ui/ui-vue/mods/beamngFishing/` | The inventory (`TackleBox.vue`) and the phone (`Phone.vue`), Vue routes |
| `art/shapes/beamngFishing/`, `art/sound/beamngFishing/` | The models and materials, and the sounds (generated, see below) |

On BeamNG.Earth the mod uses only the public modding API, `beamngEarth_api` v1:

- `place` names where each catch was made.
- `weather` supplies the rain, the air temperature and the wind.
- `places` finds real shops to be markets, and the marina or pier an event is held at; `gpsSet` routes the GPS to a
  market, a pinned spot or an event; `teleport` takes your car to one far away.
- `toGeo` and `toGame`, with `onBeamNGEarthRebased`, keep the float, the fish, the splashes, the stalls and the dug
  spots in place when the world's origin moves.
- `onBeamNGEarthTeleported` and `onBeamNGEarthWorldReady` reset the line, the water and the market you were at.
- `beamngEarth_addon.json` puts difficulty, hints and sounds on Earth's add-on Options tab.

Two things go round the API. It reads the sea module's `rivers()` (their flow and kind), if that module is loaded. And as
the API has no markers, the events go on its map as saved places, added and taken out through `beamngEarth_settings`
(`uiPlaceAdd`, `uiPlaceDelete`; only the mod's own ones, never yours). The cars' lights come from the game's own `core_vehicleBridge`.

## Art and sound

The cooler is Poly Haven's [Plastic Container](https://polyhaven.com/a/plastic_container) (CC0, by PierreB3D),
repainted: `tools/assets/import_cooler.py` (Blender) fetches it and writes it into `vehicles/bfish_item/`. Every other
model is built in code (`tools/assets/shapes.py`), the fish with painted skins (`tools/assets/fish_textures.py`:
each species' shading, scales and markings, and a golden one): one parametric fish generator with settings for each species,
three rods with spinning reels (cork or EVA grips, guides on thread-wrapped feet, a rotor, bail and spool of line;
painted by `tools/assets/rod_textures.py`), the float, the spinner and the lead, the splash and ripple, the junk, the
other containers, the camp gear and the market stall. Blender (5.x, headless) renders the UI icons and saves a `.blend`
of everything for hand edits.

```sh
blender -b --factory-startup --python tools/assets/build.py   # models, materials, icons, tools/assets/out/beamngFishing.blend
python tools/assets/build.py --no-render                       # models and materials only
blender -b --factory-startup --python tools/assets/fish_textures.py   # the fish's skins
blender -b --factory-startup --python tools/assets/rod_textures.py    # the rods' grips, blanks, wraps, reels and line
blender -b --factory-startup --python tools/assets/import_cooler.py   # the cooler (Poly Haven)
python tools/assets/build_props.py                             # the physical items (vehicles/bfish_item), stow_*.dae, props.lua
python tools/assets/build_boat.py                              # the inflatable boat (vehicles/bfish_boat)
python tools/make_sounds.py                                    # the .wav sound effects
```

The events' waters come from [GeoNames](https://www.geonames.org/) (CC BY 4.0), with
[Natural Earth](https://www.naturalearthdata.com/)'s ocean (public domain) to tell which are by the sea.
The trailer's tools are in `tools/trailer/`: `record.py` (the game's window and its sound), `director.lua` and `stage.lua`
(the camera, the props and the driving, in the running game), `film.py` (what a shot's script needs of them), `music.py`
(its music, played by arithmetic), and `shots.json` with `cut.py` (the edit: which clip, from when, for how many bars of the
music, with which words). The clips and the results are left out of the repository: they're gigabytes.

## Building and installing

```sh
python tools/build.py              # dist/beamng_fishing.zip
python tools/install.py            # copy the zip into the game's mods folder
python tools/install.py --link     # or, while developing: link mods/unpacked/beamng_fishing to this repo
python tools/install.py --remove
```

`install.py` finds the user folder from `%LOCALAPPDATA%/BeamNG/BeamNG.drive.ini`. Pass `--user-folder` to use a
different one.

## Tests

The Lua runs in LuaJIT through [lupa](https://pypi.org/project/lupa/). The tests cover:

- species, the fight and the drag, the profile and shop, the things packed in cars, the goals, freshness, the containers, the tackle, the climate and the
  water's quality, river drift, lights, the spot log, camp gear and foraging, the markets and orders, and the rod's
  pose;
- end-to-end runs of `core.lua` against stubbed game globals: cast, bite, fight, landing, the inventory, the
  containers, a lure and a bottom rig, a river at night, the camp gear, a market, and an outing (packing the car, the
  boat, trolling, the goals), and the fishing events on a pretend BeamNG.Earth;
- the events: where and when, the real ones' seasons, a fair contest;
- the boat's physics on its own nodes and weights: how deep and level it floats, its speed and turning, the anchor,
  hauling and towing (283 tests in all).

```sh
pip install lupa
python tests/run.py
```

## Status

Made for BeamNG.drive 0.41 and BeamNG.Earth 1.11.

- **Played in the game (0.41):** casting, bites and the fight, landing and carrying a fish, the cooler and freshness,
  packing a car and its compartments, the inventory (dragging, splitting, dropping, buying and selling), the phone, the
  boat on a lake and a river, river drift, the rod in its bank stick, the lantern at night, the HUD, the look round on foot,
  the markets, the events (check-in at the stand and on the phone, a contest from the fee to the prize, directions, a trip),
  a loose catch lost off a pickup's bed. The 33 real events' places were all visited: there's water to fish at each.
- **Installed as the zip,** without the developer's link: loads, no errors in the log.
- **Covered by tests only, not seen in the game yet:** trolling and a fish towing the boat, the spinner, the drag, the bell
  and a strike from the bank stick, the minnow trap, digging, ice, the livewell, selling to a clean-up's or a bounty's
  stand, a tagged fish.

## Licence

Copyright (C) 2026 napalmigel. Free software under the [GNU General Public License, version 3](LICENSE): play it, pass
it on, change it; what you publish of it, changed or not, comes with its source under the same licence. [NOTICE](NOTICE) has
the permission to run it inside BeamNG.drive, and the parts that aren't the mod's own.
