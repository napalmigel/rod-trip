# Engine notes: BeamNG.drive 0.41 and BeamNG.Earth

Facts found or measured while building this mod. Each one cost at least one debugging round, and several damaged the
player's scene or save. Check here before using an engine API in a new way, and add what you find. Date anything you
measured, since game updates can change it.

The game's own Lua is the reference: `lua/` in the game's folder (search it, e.g. how career mode or `gameplay_walk` does a
thing). BeamNG.Earth's code: `mods/unpacked/beamng_earth/` in the user folder.
In the running game you can list an object's methods through the MCP's `run_lua`. That's how the canvas's cursor
methods were found.

## Extensions and reloading

- **Order.** Extensions update in name order. Anything drawn relative to the camera has to run after it: hence
  `M.dependencies = { 'core_camera' }` in `core.lua`, with the drawing in `onPreRender`. Without it the rod lagged a
  frame behind the view.
- **`reload_lua` (Ctrl+L) is heavy.** It puts the walker back at its stored position, makes BeamNG.Earth re-stream its
  tiles and leaves old item vehicles behind (`items.clearOrphans` deletes them). Prefer `tools/dev/hot_reload.lua`,
  which reloads only this mod. Both delete every item in the world.
- **Don't rescan mods from the console.** `core_modmanager.initDB()` once made a stale duplicate `beamng_earth.zip`
  win over the current unpacked Earth, and Earth then crashed with a "Fatal Lua Error" (missing `spaceclouds`).
  Restart the game instead.
- **A game update can remove the dev link.** 0.41's folder clean-up deleted the junction
  `mods/unpacked/beamng_fishing` on 15 Dec 2026, so the game ran without the mod until it was linked again
  (`python tools/install.py --link`). If the mod seems gone, look there first.
- **Lua's limits:** 200 locals in a file's main chunk and 60 upvalues in a function. `core.lua` is close to the first and its
  `onUpdate` to the second ("function at line … has more than 60 upvalues"): put new code in a module hung on `M`.
- **An "Invalid ZIP file" popup** can come from any broken zip in the mods folder: read which one before you suspect ours.
- **An unloaded extension can be called once more.** Unloaded from within a hook, its other functions are still called in that frame when the
  game is just building the hook's list (`hookFast` goes through the old list of modules). What it does then stays: ours signed itself up
  with BeamMP again and lived on beside its successor. `onExtensionUnloaded` takes its own `on...` functions out of the module at the end.

## Input

- **Context action maps.** These follow career mode's pattern:
  `core_input_actionFilter.setGroup(name, createActionTemplate({...}))`, then `addAction(0, name, true/false)`.
- **Stock keys that clash on foot:**
  - 1–9 are `camera_1..10`. Each press switched the remembered car camera and its transition jerked the view, so they're
    blocked while walking.
  - Left mouse drives the node grabber and vehicle triggers.
  - Q is only the car's shifter mode, so it's free on foot.
  - BeamNG binds many Alt+letter keys itself.
- **Mouse axes** are bound `onRelative` with `isCentered`. Camera yaw is `fov × value / 4500` degrees, and `TURN_RATE`
  for turning items is set to feel the same.
- **The node grabber (Ctrl + LMB):**
  - Ctrl calls `core_nodegrabberGamepad.setMouseActive(true)`. That pushes the stock `Nodegrabber` map (LMB grab,
    wheel strength, middle button hang) and turns on node rendering.
  - `be.nodeGrabber:onMouseButton(true/false)` grabs and lets go. It picks the node under the cursor. With our
    mouse lock that's the crosshair, but only while the window has focus: unfocused, the cursor is wherever the OS
    mouse is.
  - `be.nodeGrabber:renderNodes(false)` hides the dots. The game turns them back on in `onNodegrab`, so hide them every
    frame.
- **Binding files hot-reload.** The game reloads action and inputmap JSON when the files change (`onFileChanged`), so a
  new action needs no Lua reload.
- **`Input.injectControl` doesn't start mouse-look.** It reaches the key-binding layer only, not the 3D view's look mode.
  `setForwardRawEvents` only feeds the controls screen.

- **The right mouse button never reaches the key bindings on its own.** The 3D view (`GameViewportCtrl`) takes it for its
  look before the action maps see it, with `alwaysHandleMouseButtons` on or off; the stock game binds nothing to
  `button1` on the mouse. An action map pushed with `pushActionMapHighestPriority(name)` comes before the view and gets
  it (measured 23 Dec 2026 with `tools/dev/mouseclick.ps1`). Push it only while it's needed: it comes before the UI too.
- **A call to the mod's function is no test of its key.** The throw had only ever been tested by `core.throw()` and never
  worked for a player. Press the real button (`mouseclick.ps1`, `keypress.ps1`).

## Mouse-look without the right button (measured 26 Nov 2026)

- **The mod's lock** is `Canvas:hideAndLockCursor()` plus the canvas field `alwaysHandleMouseButtons = 1`, exactly what
  holding the right button does. The camera turns 0.086° per unit the mouse actions give it, and nothing turns it
  without input.
- **The engine over-counts a fast-polling mouse** (found 26 Nov 2026 with `tools/dev/mouseburst.ps1` and
  `mouseprobe3.lua`). While the mouse is locked it reports each event as the cursor's distance from the screen's middle
  so far, and puts the cursor back only once per batch of events. So equal moves arrive as 3, 6, 9, 12 …: 3× too much
  at 13 events a batch, 12× at 44, and a 4 kHz mouse sent up to 70 a frame. It felt like a wild acceleration, worse
  on one USB connection than another.
  - Without a button the batches are long. With one held (the right button's look, or the left) the engine merges the
    moves into fewer events and over-counts less (about 2×), which is why "the right button works".
  - A new batch shows as a pause of 2 ms or more, or as the value falling back. The first value after the window gets
    focus again is the cursor's whole way back to the middle (−1280).
  - **An action map that binds the mouse's axes must be off whenever the cursor is free.** Bound in the walk map
    (on all the time on foot), they swallowed the mouse's moves in the Esc menu: no cursor, nothing clickable. Hence
    a map of their own, pushed only while the mod holds the mouse.
  - Fix: on foot, the mod's look map takes `xaxis` / `yaxis` (`beamngFishing_lookX` / `lookY`) from the game's
    `rotate_camera_hz_mouse` / `vt_mouse` and passes each event's own move to `core_camera` (`look.lua`). Measured: a
    burst of 40 moves (about 120 units) reached the camera as 585 before, 125 after.
  - Slow `SendInput` swipes (1–2 events a frame) don't show it, so the first measurements wrongly blamed Windows'
    "Enhance pointer precision".
  - What a 4 kHz mouse really produces: each frame starts with one merged value (the moves made while the
    game was busy, about −50), then short runs that start again from the middle every 1–4 events (−3, −6, −9). A
    hand slows before it turns back, so a value dropping to about one event's move is the cursor put back, while a
    slow fall that stays far out is a turn back (`look.lua` keeps a recent event's move for this).
  - **Each mouse event costs the engine about 145 µs** to hand to Lua (the mod's own part is under 3 µs). At 4 kHz
    that is 25 events and about 3.6 ms a frame: the frame rate dips while the mouse moves, with or without the mod.
    In play 2 kHz was fine and 4 kHz jittery even with the correction: recommend 2 kHz or less for BeamNG.
- **`Canvas:showAndUnlockCursor()` unlocks but can leave the cursor hidden** (measured with the Esc menu open: the
  cursor moved but `getCursorVisible()` stayed false, so there was nothing to click with). Show it with
  `setCursorVisible(true)`, and hide it with `setCursorVisible(false)` on locking, as `client/canvas` `showCursor` /
  `hideCursor` do.
- **Career mode has no mouse-look code of its own.** It uses the same `play` route as freeroam.
- **One `SendInput` call with many moves is merged by Windows** into one. To act like a fast-polling mouse, send them
  one by one in a spin loop (`mouseburst.ps1`).
- **The early "jumps" were the mod's bugs:**
  - The number keys also fired the camera actions.
  - It re-locked on every click. `Canvas:isLocked()` is the editor's object lock, not the mouse: it's always false.
- **Releasing the right button unlocks the mouse even while the mod holds it.** Take it back on the next frame from
  `onMouseLocked`.
- **The engine won't lock the mouse while the window isn't focused.** Take the lock only on the player's own input, never by polling.
  `Engine.isProgramFocused()` says whether the game has the focus (the stock `gameplay/lowPerformance.lua` asks it too).
- **A press may never get its release:** a menu takes the mouse, the window loses its focus. `core.lua`'s `unpress()` ends every press of ours then,
  and `hands.lua` gives a tool its `release()` wherever it is by that time. Don't rely on a button coming up.
- **Vehicle door and boot clicks still work** while the mouse is locked: they use crosshair mode.

## Particles (measured 23 December 2026)

- **From Lua:** `createObject('ParticleData')`, `createObject('ParticleEmitterData')` with `setField`, `registerObject(name)`,
  then a `ParticleEmitterNode` with the datablock `lightExampleEmitterNodeData1` (`motes.lua`). An emitter throws along its
  node's z. `active` 0 stops it; what it threw lives on.
- **Pictures:** the game's `art/shapes/particles/`: `Particle_spray.dds`, `sea_splash2.dds`, `afterfire_orange_flame.dds`,
  `particle_smoke_soft_02.dds`, and `firefly.png`, a plain round glow. `Sparkparticle` is a streak.
- **Four keys:** `sizes`, `colors` (r g b a) and `times` have indices 0–3. `softnessDistance` is how far from a surface they
  fade: 0.1 for a hand's smoke, over 1 for mist.
- **Mist needs a picture of its own.** The game's smoke pictures are round puffs, and on a lake they look like cotton, however
  faint. `mist_texture.py` draws one low, wide sheet; its particles never spin, so it stays level. Look at it with the sun
  behind you too: what's right against the light is a sandstorm with it.
- **Particle definitions outlive a hot reload:** `motes.clear()`, delete `bfish_<kind>_emitter` and `_particle`, then
  `motes.forget()`, or new numbers aren't read.

## The walker and the camera

- On foot the player's vehicle is `unicycle` (`gameplay_walk`). Its camera reports mode `orbit`, but it's the game's
  forced first-person view.
- `gameplay_walk.getInVehicle(v)` seats the player. `gameplay_walk.isVehicleBlacklisted(id)` tells you whether the
  walker can enter a vehicle.
- **Sitting:** `controller.getControllerSafe('playerController')` in the walker's Lua has `crouch(-1 / 1)` (the eyes go to
  1.15 m) and `setFreeze(1 / 0)`. A reset lets a frozen walker go: freeze it again now and then.
- **The game's fade screen** (`ui_fadeScreen`) shows a loading picture of a car: a night's sleep is a black layer of our HUD.
- Setting the walker camera's rotation only turns it sideways and keeps it level. To aim a test down, tilt it the way
  the mouse does.

## Physical items (vehicles)

- **Spawning** (`core_vehicles.spawnNewVehicle`):
  - It runs a safe-position search unless `safeSpawn = false`, which pushes an item spawned onto a car off beside it.
  - Without `cling = false`, a spawn on BeamNG.Earth can land at the map origin.
  - Every spawn shows the "Switch to next vehicle" hint unless `switch_next_vehicle` is blocked during the call.
- **Spawned along `dir`, a model's front is the other way** (its +y is −`dir`, as the game's cars are built).
- **A new mesh in `bfish_item.dae` isn't found until the game is restarted** ("unable to create flexmesh"): the shape is cached.
  To see it without a restart, copy the folder (`vehicles/bfish_itemt`), set `beamngFishing_core._items.MODEL` to it, and
  delete it afterwards. Under that name an item counts as a car (`NOT_CARS`), so camp gear won't stand up.
- **A part on another part's nodes** (a reel on a rod: `bfish_on_<reel>` in the slot `bfish_item_reel`) needs only a flexbody
  with the parent's node group. The number of nodes stays the same, so `items.frame` still reads it as a box.
- **BeamNG.Earth's snow is soft:** things sink about 15 cm into it. `bfishItem.lua`'s `floor()` carries the items on the height
  the game engine tells it.
- **Keeping items out of the player's way:** `veh.playerUsable = false` (a real boolean) keeps them out of Tab-switching
  and the walker's F-enter. Items also go on the walker's blacklist (`gameplay_walk.addVehicleToBlacklist`); if the
  player still ends up in one, they're put straight back on foot.
- **An item spawned inside a car's body can wreck the car** (a crushed roof, a door open). `items.lua` lifts spawn
  points out of car boxes (`getSpawnWorldOOBB`) unless the item is meant to go inside.
- **Driving a test car:** throttle is ignored on an unseated vehicle. Seat the player with `gameplay_walk.getInVehicle`,
  then `controller.mainController.setGearboxMode("arcade")`. In arcade mode, braking at a standstill means reverse:
  a careless test drove the truck into a tree.
- **Node numbering:** nodes are numbered alphabetically by name, not in jbeam order. The fish's sections are
  `fs<i>b, fs<i>l, fs<i>r, fs<i>t` (bottom, left, right, top), and `items.lua`'s frame code relies on that order.
- **Cages:**
  - A flat 7-node cage failed flexbody binding with "VY node not found". It needs a 3D cage (at least 8 corners).
  - Light nodes with about 7 stiff beams each went unstable and the game deleted the item. Scale spring and damping
    with node mass.
  - Only nodes collide. A mesh reaching past its cage sinks into the ground, which is why the fish cage now runs nose
    to tail fin at the outline.
- **JBeam:** `$=` expressions and spawn-time variables work in node positions and flexbody `scale` (`"$=$len"`). One fish
  part fits every catch size.
- **Vehicle Lua side:** `obj:applyForceVectorTime` and per-node mass, position and velocity are all available. The game
  engine side calls the controller with `veh:queueLuaCommand('controller.getControllerSafe("bfishItem").hold(...)')`.
- **A thing that touches nothing:** `obj:setGhostEnabled(true)` on the vehicle (game side). Measured with a 119 kg engine held in the middle of a Covet: as it was, the car went 18 mm and the engine stuck 0.60 m short of its place;
  as a ghost the car didn't move and it came to within 1 mm. Our items lie on the ground as before with it on (let be for 1.5 s: 0.00 m lower). Turn it off only when it's clear of everything (`items.lua`'s `air`): born inside a car, a 4 kg
  exhaust flew 125 m.
- **Resting depth:** items, cars and the walker all rest about 5 cm under `getSurfaceHeightBelow`. That's normal.

## Things in cars (measured December 2026)

- **Career's cargo boxes are parts** (`*cargo_load_box_<S|M|L|XL>_*` slots). `jbeam/io`'s `getAvailableSlotNameMap(ioCtx)`
  lists what would go in each empty slot, and `getPart` gives its `slots2` with `nodeMove`/`nodeOffset`: the boot's, bed's
  or bay's floor, without fitting anything (fitting respawns the car). `places.lua` reads them.
- **Seats:** `core_vehicle_manager.getVehicleData(id).vdata.occupantSlots(ById)` has each occupant's `nodeMove`.
- **The jbeam's frame** is x to the left, y to the rear, z up. The reference node gives its origin in the world.
- **TSStatics follow a car without lag** when they are placed in `onPreRender` from the car's position and
  direction vectors, read that frame.
- **An empty Lua table** reaches the UI as `{}`, not `[]`: check with `Array.isArray`.

## The boat (written December 2026; its physics tested outside the game only)

- **Drawn lakes aren't flat.** Earth's lake tiles are planes tilted a little (surface z 968.5–969.9 m within 60 m on Lake
  Siskiyou), while the water that things float on is one flat 256 m block round the player, up to a metre off. So the hull
  has no collision triangles for the engine to float: `bfishBoat.lua` floats it on the drawn surface, which `boat.lua`
  sends every frame, smoothed over the seams between tiles.
- **Vehicle axes:** a model's bow is −Y, its left +X. To spawn it with its bow along `dir`:
  `quatFromDir(vec3(-dir.x, -dir.y, 0), vec3(0, 0, 1))`. `getPosition()` is the reference node.
- **Inputs without a main controller:** the game loads `controller/dummy.lua`, and `input.lua` still fills
  `electrics.values.throttle_input`, `brake_input`, `steering_input` (right is positive) and `parkingbrake_input`. The
  jbeam's `input.steeringWheelLock` sets how far a real wheel turns to full lock (degrees each way).
- **F (`toggleWalkingMode`)** enters any vehicle within 2 m by itself, unless `playerUsable == false`. Its way out puts
  you beside the vehicle, in the water for a boat, so it is blocked while seated there and the mod steps you out:
  `gameplay_walk.setWalkingMode(true, pos, rot, true)` works even with the action blocked.
- **Camera rates:** the `onboard.driver` camera turns 10° a unit of `yawRelative`, the walker's 7°: scale by 0.7.
- **A vehicle's sound loop:** `obj:createSFXSource(file, 'AudioDefaultLoop3D', name, node)`, then
  `obj:setVolumePitch(id, volume, pitch)`.

## Water and BeamNG.Earth

- **The public API is `beamngEarth_api` v1:** `place`, `weather`, `toGeo` and `toGame`; the mod also uses `places`,
  `gpsSet` and `has` (`api.lua` documents the rest, `teleport` among them). Its events are
  `onBeamNGEarthRebased`, `onBeamNGEarthTeleported`, `onBeamNGEarthWorldReady` and `onBeamNGEarthAddonOptions`, with
  `beamngEarth_addon.json` for the add-on's options. The API says nothing about water.
- **Water objects** are named `bngEarthSea_…` (sea), `bngEarthSea_L…` (lakes), `bngEarthSeaPhys` (the physics copy under
  the player, not drawn) and `bngEarthRiver_…`. `getObjectsByClass` works on them. Earth's sea module `rivers()` gives
  river centrelines with widths.
- **River polygons are wider than the channel,** and their edge lies under the bank. The water probe looks for ground
  from 2 m above the surface. A fish 1 m over the bank once counted as "in the water".
- **Earth keeps hundreds of rivers loaded,** so the scan keeps only those within 400 m and runs every 3 s.
- **Air temperature:** Earth reports the real local temperature. It matched the game environment (15.2 °C = 288 K at
  Castella).
- **River direction:** Earth's river nodes are listed downstream; stock maps' River nodes also run downhill (checked in
  Italy, Utah, Jungle Rock Island, East Coast and West Coast). A stock River's `flowMagnitudePhysics` is a push strength
  (2–8), not m/s. Earth's canals count as still water.
- **Places (`beamngEarth_api.places`) carry Overture's basic categories, and they are coarse.** Round Mount Shasta: a
  fly shop is `sporting_goods_store`, a supermarket `food_and_beverage_store`, a general store `convenience_store`;
  there were no `grocery_*`, `supermarket*` or `seafood*` at all. Match these by category and the place's name
  (`market.PLACE_BY_NAME`). `cachedOnly = true` with categories searches 25 km of cells already on disk, cheaply.
- **`api.places` works anywhere on the globe,** not only round you: marinas, beaches and lakes 150 km off came back in
  2 to 8 s. `api.towns` doesn't (only what's on disk: 45 round the player, none at 120 km).
- **The API has no markers or map layers** (1.14). What a mod can do without touching the map is add saved places:
  `beamngEarth_settings.uiPlaces()`, `uiPlaceAdd(name, 'lat, lon')` and `uiPlaceDelete(id)`, each returning
  `{ ok, error, places = { { id, name, lat, lon } ... } }`. They show as pins while the map's Places panel is open (it is by
  default) and a click sets the GPS. They're the player's own list (`settings/beamngEarth_places.json`): remove only what
  you added, matched by id, name and point.
- **A shop's building:** `api.buildings(lat, lon, { radius }, cb)` (public API 1.4) gives footprints
  `{ outline = { { lat, lon } ... }, height, class, name }`. At Ammirati's Market the shop was a 13-corner `retail`
  footprint 4.2 m high, beside the gas station's `roof` canopy. The mod trusts only the shapes (the one round the
  shop's point, else the nearest within 40 m), asks once a session and never stores them, so a later Earth that builds
  differently is followed; with no answer it falls back to a stand.
- **Other levels' art loads on BeamNG.Earth:** `/levels/italy/...`, `/levels/east_coast_usa/...` shapes are
  mounted (`FS:fileExists` true), so stock props can be reused anywhere. Read a shape's size with a `TSStatic`'s
  `getObjBox()` (placed out of sight, then deleted).
- **A free camera for a screenshot:** `commands.setFreeCamera()`, `core_camera.setPosition/setRotation`; back with
  `commands.setGameCamera()`, which leaves the walker on the orbit camera: `core_camera.setByName(0, 'unicycle')`.
- **Earth's road graph** (`map.getMap()`) covers only about 450 m round the player. Each link is stored on both of its
  nodes. `map.findClosestRoad` searches 200 m by default and measures in 3D, so the height matters.
- **`api.teleport(lat, lon)` froze the game once,** with the window minimised: about 1.2 s after the teleport, every
  thread waiting, the log cut off mid-line, the MCP silent. Nothing came back in 10 minutes and the game had to be killed.
  The mod's stall would have been created right then (a new TSStatic, its shape imported for the first time). Not
  understood yet: teleport only with the window restored, and suspect a first shape import while minimised.
- **Teleporting for a test:** `beamngEarth_core.teleport(lat, lon, nil, { record = false })` stays out of the player's
  recent places (`api.teleport` goes in them). The water of the last place lingers up to half a minute, and new water
  needs 30 to 90 s: check that its height is near yours before you believe a reading.
- **Earth 1.11.6 (dev 776) hung building Germany's roads,** at both places tried (Düsseldorf's cell `14/8499/5469`,
  Vallendar's `14/8537/5529`): its workers sat in `germanroads.py`, matching the road survey, for 45 minutes. All of them
  end up waiting on that cell, so no other place gets its roads, trees or water until the game is restarted. The sign is
  `plans still being made after 60 s` in `%LOCALAPPDATA%/beamng-earth/logs/server.log`, with *Loading* stuck short of
  100% in the game. Don't teleport there for a test.
- **A solid `TSStatic` that's deleted or moved stays solid where it was, unseen, until `be:reloadCollision()`** (stock levels; done a frame later, some 70 ms on Utah).
  A player drove into a market stand that was long gone. `castRayStatic` finds such a ghost: a grid of rays straight down shows its shape.
- **A `TSStatic` collides only after `be:reloadCollision()`.** Earth rebuilds collision itself every few seconds as it
  streams and has quiet times, so don't call it there.
- **A world label:** `debugDrawer:drawTextAdvanced(pos, String(text), ColorF, true, false, ColorI)` (it shows through
  walls).
- **`getObjectByClass`, `getObjectsByClass` and `scenetree.findClassObjects` go through every object of the level each time:** 1.8 ms on Utah, 6.5 ms on West Coast USA. Never every frame: keep the object's id and ask
  `scenetree.findObjectById(id)` (0.001 ms), and look again when that's gone (`daytime.lua`).
- **What a car costs in memory:** some 220 MB each in the whole process (private), most of it back when it's deleted; measured over half an hour on Utah with 5 to 11 cars about (`tools/dev/memory.py`). Without the mod, one car
  and 22 km: 9.69 GB at the start, 9.66 at the end.
- **Freeroam has no day counter,** only `core_environment`'s time of day.
- **A car's lights:** read `lights_state` (0 off, 1 low, 2 high) through `core_vehicleBridge.registerValueChangeNotification`
  and `getCachedVehicleData`, as career's tutorial reads the throttle. The `lowbeam` / `highbeam` booleans are never
  reported false again, so they can't be used.
- **A light of our own** is made as the relative camera makes its light: `createObject('PointLight')`, its intensity in
  lumens, a radius, `postApply()`.

- **Changing an item's weight live** (career's `interactCargoContainers.lua` does it): `obj:setNodeMass` on every
  node and `obj:setBeamSpringDamp(cid, spring, damp, -1, -1)` on every beam, scaled from `obj:getOriginalNodeMass`.
  - Doing both in the same frame blew the item apart: the stiffer springs took hold before the heavier masses.
  - So stage it across frames. Getting heavier: masses first, springs the next frame. Getting lighter: springs first.
    (`bfishItem.lua` `stepMass`.)
- **Stiffness of an all-pairs cage:** each node's stiffness is (n - 1) times one beam's, so more nodes means a
  stiffer node. A 3 x 3 x 2 grid (18 nodes) at 3e5 per kg a beam reached about 1.1 rad per 2 kHz step and went
  unstable at spawn. `build_props.py` scales each beam by 7 / (n - 1), so every box keeps the 8-corner cage's node
  stiffness.
- **Trees from Lua:** `scenetree.findClassObjects('Forest')`, each `:getData():getItemsCircle(pos, m)`, an item's
  `getWorldBox()`. On BeamNG.Earth there are some 380 of them (one a tile); asking all takes 1.5 ms. Keep names, not objects.
- **BeamNG.Earth's clock:** `beamngEarth_settings.get('skyMode')` is `manual` when the hour is the player's to set; else it
  follows the real one, and setting it by `core_environment.setTimeOfDay` would turn that off.
- **BeamNG pauses the game on an instability.** One exploding test item pauses the sim, and every reading after that
  (velocities, "it's stable") is taken on a paused world.
  - Check `simTimeAuthority.get()` (1 = running) after a test.
  - `getVelocity()` reads nonsense (around 1e27) on a paused vehicle. Items measure their own speed from their
    nodes' positions instead.

- **A place's roads come 15 to 55 s after its ground** (measured 24 December 2026: Annecy cold 53 s, warm 20; Iowa under 28; Skye 31). Till then
  `map.getMap()` still has the roads of the place you were at before, in coordinates that mean something else now: `map.findClosestRoad` answers with
  them. `onNavgraphReloaded` says when the new ones are in (`trip/planet.lua`); the node table itself stays the same table.
- **A vehicle that sleeps (`setActive(0)`) isn't carried along when the origin moves:** `setClusterPosRelRot` does nothing on it, silently. Awake and moved
  in one frame, asleep in the next: that works. Awake, moved and asleep in the same frame doesn't. (docs: `trip/planet.lua`, `carry`.)
- **Everything else survives a move of the origin to the millimetre:** a car on the jack, a thing in your hands, things on the ground. The origin moves every
  15 km; `beamngEarth_core.setRebaseDistance(2000)` or `.rebaseTo(lat, lon, 'rebase')` does it for a test.
- **When the level goes, `toGeo` is gone already:** what is to be kept by latitude has to be converted while you play, not in a save at the end.
- **A house is drawn before it has walls, and may never get them:** `roads.lua` makes a tile's houses solid only when nobody's car (or you on foot) is within 3 m of any of their boxes; the boxes lie along the
  map's axes, so a slanting house's reaches out into the street. Till then every ray goes through, and `api.collisionReady(nil, nil, 20)` stays false: a first car was put into a living room. Don't wait for it
  without an end; ask `api.loadedBuildings(x, y, r, 1)` (what's drawn) besides the rays (`trip/planet.lua`, `house`). Its trees too are drawn before they're solid, and a ray goes past a thin trunk (`tree`).
- **What it makes solid while you're there** (read in 1.14's `roads.lua` and `trees.lua`, 24 December 2026): a wall or a deck is kept back while the player (only the one vehicle that's theirs, the walker on foot) is
  within 3 m of its box, a kerb only while the car's middle is over it, a tree, a post or a rock not at all as far as we could find. So a parked car may get a wall through it, a rolling one a kerb under a wheel.
  Each time it's `be:reloadCollision()` for everything: 328 times in three hours of a player's evening, some 4 s apart, 41 of them at least while they were rolling. Its own note there: wheels that roll on the
  terrain block in that moment may be caught in it, 28 cm deep, the car stopped dead (`ROLL_MIN_MS`, `ROLL_DEFER_S`: it waits up to 30 s while you roll, but not when something is urgent).
  On Utah `be:reloadCollision()` alone did nothing to a Moonhawk rolling at 5 and at 14 m/s (25 December 2026): it's the planet's ground block, or luck.
- **What it costs to keep a car's shape in memory** (`bfishShop.lua`, `mind`; a Moonhawk of 5,300 joints): 0.04 ms a frame, 1.8 ms at worst. All of it at once is 13 to 27 ms, and `partCondition.getConditions()` alone 4 to 8.
- **`onBeamNGEarthContentChanged(info)`** (`info.kinds.collision`, a box `x0, y0, x1, y1`) comes at most every 3 s, up to 3 s late, and not for trees: it's a hint, no proof. A ray that was free and isn't now is one
  (`trip/wayout.lua`). It slows a car itself before a bridge that isn't there yet (`deckguard.lua`) and before the edge of the loaded ground (`edgeguard.lua`).
- **It writes down its own freezes:** `perf hitch 588 ms ... | engine: Lua 561.9, RenderShadows 1.2 ... | doing: ...` in `beamng.log`: whose fault one is. The ground block's own move costs 100 to 280 ms every few hundred
  metres ("ground block swap"): that's not ours.
- **There is ground to stand on some 400 to 700 m round you.** A car made farther off falls: 46 m in 3 s. Ask `getSurfaceHeightBelow` first.
- **Petrol stations:** not in the level's facilities (`freeroam_facilities`), but in `gameplay_rawPois.getRawPoiListByLevel('beamng_earth')`: type `gasStation`,
  `data.facility.pumps[i][1]` is an area right at a pump, `energyTypes` has `electricEnergy` for a charger. They come and go with the country.
- **`api.gpsRoute()`** has the road's own length (`dist`) and its `steps`; a ferry is a step of km at walking pace (5187 m in 1500 s). To a town 14 km off as
  the crow flies it was 25 km in Iowa.
- **Its autodrive** (`require('beamngEarth/gps').setAutodrive(true)`) drives your car along the phone's route: a long drive for a test. In snow and in tight
  streets it leaves the road.
- **Memory:** its server alone took 12 GB in the middle of a town (Annecy), 2.5 to 5 GB with `maxRamGb` = 4, the game 7 GB. `tools/dev/planet.py` starts one for a test
  window with that limit, and `watch` stops it before anything else suffers.

## UI (CEF and Vue)

- **What works:** Vue UI apps (`app.json` + `app.vue`) and Vue routes (`ui/ui-vue/mods/.../index.js`). Absolute
  `/ui/...` image paths work. `ui_appLayouts.addApp` adds the HUD to the player's layout. The event bus unsubscribes
  on unmount.
- **Esc closes a route by the game's own hand:** the router goes to the route's `backTarget`, whatever is on the screen, and the page's own `keydown` may never hear the key (seen with keys posted to an
  unseen window). So what Esc means is told by the screen's going (`onUnmounted`), not by the key: `first.lua`'s `opened(false)`. `ui_router.getCurrent()` has the name in `resolved.name`; after a change
  of route the old screen says it's gone a frame or two later.
- **A picture without the interface** (`trip/lastlook.lua`): a render view of its own (`RenderViewManagerInstance:getOrCreateView`, as in `render/renderViews.lua`, but without hiding the interface: it isn't in it),
  written with `view:saveToDisk(path)` after three frames; `.jpg` writes a JPEG (960 x 540: 60 kB, 8 to 9 ms). `takeScreenshot(...)` always writes a PNG, whatever its name says, and hides the interface meanwhile.
  The interface shows it from the user folder: `/settings/...jpg?<time>`.
- **App layout:**
  - `ui_appLayouts.addApp` writes the file and leaves the layout on the screen as it was (another table, read before): `setCurrentLayout(filename)` after it. A game state has a layout of its own (`beammp`, BeamNG.Earth's `beamngEarth`).
  - It ignores `calc()`. `left: 50%` centres by ratio.
  - The app host clips overflow, so use `<Teleport to="body">` for a crosshair overlay.
  - Every ancestor has `pointer-events: none`, so a taller HUD doesn't block clicks.
- **Routes show the game's top and info bars by default.** Hide them, or they draw over the menu and can lead out of it.
- **`reload_ui` is risky.** It can time BeamNG.Earth's UI out (about 30 s), leaving "UI error while loading"; a second
  reload with the window up fixed it. A minimised window makes it very slow. The MCP's `ui_eval` is async: it answers
  "dispatched" first (`tools/dev/mcp.py ui` handles that).
- **Fonts:** the game's own fonts are Roboto and Noto Sans.
- **The game's map from Lua:** `freeroam_bigMapMode.enterBigMap()`. BeamNG.Earth redirects it to its own map. Close your
  own screen first and open it a moment later (0.25 s), or the routes fight.
- **A UI question to Lua** (`bngApi.engineLua(cmd, callback)`) is answered through `guihooks.trigger(name, id, value)`. If
  every callback gets `null`, something wrapped `trigger` and drops its second argument.
- **`ui_eval` takes an expression,** not statements. `BngIcon` puts a glyph in `textContent`: match text with `includes`.
- **Page drag and drop is unreliable in CEF:** the inventory drags with pointer events and `elementsFromPoint`.

## Models, materials, textures

- **Colours:** `baseColorFactor` takes linear values, not sRGB (Earth's tools say so too). sRGB values look washed out.
- **Textures are read by file suffix:** `*.color.png` for sRGB colour, `*.normal.png` for normal maps and `*.data.png`
  for roughness and AO. A plain `.png` base colour renders washed out.
- **Blender 5.3 has no Collada exporter,** even though `hasattr(bpy.ops.wm, 'collada_export')` is True.
  `tools/assets/dae.py` and `import_cooler.py` write the `.dae` files themselves.
- **Materials:** foam uses `opacityFactor` plus `translucent`. Vehicle materials are prefixed `bfishv_` so they can't
  clash with other materials.
- **A vehicle see-through and tinted, without another model:** `veh:prepareTranslucentPermutations()` (false: not ready yet, ask again), `veh:setMeshAlpha(0.45, mesh, false)` for each mesh, then
  `veh:setRenderPass(0, material, meshes, false, true)`; back with alpha 1 and `clearRenderPass(0)`, `clearRenderPass(3)`. **Only materials that were there when the game started draw:** `VehicleHighlightMat` (the parts menu's
  orange) and `vehicleGhost` (grey) do; one made at runtime logs "pipelineBindFailed" and "no descriptor set data" and draws nothing. It shows through the panels in front of it.
- **A mod can't borrow another vehicle's meshes** without copying its assets. Stock box props don't take paint.
- **Free fish models:** there are no usable CC0 multi-species ones. Poly Haven has no fish, and the good packs are paid.

## Sound

- The game's UI sound events (`event:>UI>Career>Buy_01`, ...) play from Lua.
- An `SFXEmitter` takes an `SFXProfile` name through `track`. The mod ships its profiles in
  `art/sound/beamngFishing/beamngFishing.datablocks.json`.
- **A loop:** an `SFXEmitter` with `fileName`, `isLooping`, `is3D`, `referenceDistance` and `maxDistance`; `volume` can be set
  while it plays (`sfx.loop`: asked for every frame it should be heard, faded out when it isn't).
- **How loud:** record the game (`tools/trailer/record.py`) and compare each band with the seconds around it. The game's
  wind is loudest under 300 Hz: a sound has to stand out above that.

## Windows and dev tooling

- **`SendInput`:** the `INPUT` struct is 40 bytes on x64. At 48, every call was silently rejected.
- **Focus:** a background process can take the foreground only right after a key event, so tap Alt first
  (`mouseswipe.ps1`).
- **Recording:** ffmpeg 8.1's `gfxcapture` takes the game's window alone at 60 fps, whatever is in front of it (not
  minimised); AMD's encoder needs `vpp_amf=format=nv12` after it. With Windows in HDR the game draws in HDR too: its
  own screenshots come out grey and an ordinary capture burnt out. `output_fmt=rgbaf16` gives the true light, and
  `tools/trailer/look.py` makes an ordinary picture of it. Windows' process loopback gives the game's sound alone
  (`tools/trailer/gamesound.ps1`; `Test-Path` on a named pipe uses up its connection).
- **Picture and sound of a recording go through two ffmpegs** (`record.py`): fed to one, it holds the picture up whenever the
  sound is behind, and a third of the frames are lost. A cap on the game's own frame rate (`CppSettings.fpsLimit`,
  `fpsLimitEnabled`: this session only, nothing saved) leaves the graphics card room for the recorder.
- **A steering wheel sends its angle every frame,** over any `input.event('steering', ...)`: a car driven by a
  script goes where the wheel points (into the river). `input.setAllowedInputSource('steering', 'local', false)` in the
  vehicle shuts it out; `input.event`'s 7th argument is the source. Steering + is right. The gearbox may be in realistic
  mode, in neutral: `controller.mainController.setGearboxMode('arcade')`.
- **The MCP's `ui_eval` answers a call with the last one's result,** and then doesn't run the new code: read the answer off
  before you send the next (`film.fire`). The minimap draws itself, whatever the page's styles say:
  `ui_apps_minimap_minimap.hide()`.
- **Minimised window:** it doesn't render, so screenshots fail. `tools/dev/restore_noactivate.ps1` brings it back without
  taking focus.
- **The game's own screenshot leaves ImGui out:** the minimap's arrows are missing from it. `tools/trailer/look.py` takes the
  window as you see it, in true colours.
- **Close the pause menu with Esc,** as the player does. Sending the UI to its `play` state leaves the game's menu action map
  on (`core_input_bindings.getMenuActionMapEnabled()`): the mouse stays free and the crosshair hidden. Esc twice heals it.
- **The game may have been left paused,** and then a bot just spins. Check `bullettime.getPause()`, unpause with
  `simTimeAuthority.pause(false)` for the test and pause again afterwards.
- **The game MCP's `load_file`** reads only the game's own file system. Send code with `run_lua` (`tools/dev/mcp.py lua`).
- **Shell heredocs mangled scripts several times** (`\n`, quotes). Write scripts to files and run them.
- **Line endings:** Python's `write_text` on Windows writes CRLF. The repo is LF, so pass `newline='\n'`.

## BeamMP (client 4.23.2, server 3.9.3; read from its source)

- **Every vehicle you spawn is sent to the server,** props too, and counts towards `MaxCars`; one too many is deleted *on your side*.
  `session.keepOut()` wraps `MPVehicleGE.onVehicleSpawned` and calls `extensions.hookUpdate('onVehicleSpawned')`, or the old hook is
  still called. The walker is a vehicle as well (the first is free), so others see you on foot without any work.
- **Joining turns off every mod of yours** and mounts the server's (`mods/multiplayer/<zip>`, named `multiplayer<zip>`); leaving deletes
  those and turns nothing back on. The Lua that runs isn't swapped. `swap.lua` does both, called from `onModActivated` and
  `onModDeactivated`; `core_modmanager.deleteMod` calls no hook.
- **Events:** `TriggerServerEvent(name, text)`, `AddEventHandler(name, fn, source)`; on the server `MP.RegisterEvent(name, 'aGlobal')` and
  `MP.TriggerClientEvent(id, name, text)`. TCP, in order. The launcher aborts on a packet over 500 bytes with `Zp` in it (`wire.safe`).
- **`AddEventHandler` can leave two handlers of one name** (4.23.2): it means to replace the one of the same source, but where that is the
  event's only one it keeps it and adds the second; both are called. Call `RemoveEventHandler` first (`session.lua`'s `handlers`).
- **The game's MCP server is off in a session,** on purpose: BeamMP wraps its `onUpdate`. Leave it off. `temp/beamngFishing/session.json`
  tells how it goes, and `tools/dev/script.lua` runs a scenario loaded before joining, which writes its own log and pictures.
- **An `IP` of `0.0.0.0` or `127.0.0.1` in `ServerConfig.toml` drops everyone who joins** (server 3.9.3: *bad address cast*, `to_v6()` of an
  IPv4 address). `::` takes IPv4 as well; only this PC: `::ffff:127.0.0.1`.
- **A game closed while on a server keeps all its mods off,** in `mods/db.json`, and the mod manager writes that file once more on the way
  out (BeamMP deletes the server's mods in `onExit`): correcting the file isn't enough. `core_modmanager.getModDB(name)` gives its own
  record, not a copy: `swap.lua` keeps that one's `active` true too, and asks `FS:isMounted(fullpath)` for the truth.
- **An extension that's loaded isn't loaded again** from a server's copy: the mod manager's `loadManualUnloadExtensions` skips it. The
  `modScript.lua` of the new copy runs before that, and puts away a version that can't make way by itself.
- **Guests need no account:** `MPCoreNetwork.login({ Guest = 'name' })` gives a `guest1234567`; two launchers, two guests.
- **Whose is the next vehicle?** BeamMP keeps one flag, "the next one that comes up is somebody else's", while it loads one (4.23.2). Keys are
  listened to meanwhile: get out of a car in that second and your walker takes the flag, isn't sent, and theirs is sent under your name.
  `session.lua` (`inTurn`) lets yours wait. Theirs are told by the options of `spawn.spawnVehicle` (`vehicleName = 'multiplayerVehicle'`).
- **Seats (0.41):** `gameplay_seatOccupants.getPlayerPresence(0)` says which seat you're in; `setDummyOccupant(vehicle, seat)` shows the game's
  figure in one, with its weight, without respawning the car. BeamMP uses neither: `session.lua` (`seatThem`) does.
- **BeamNG.Earth:** every player has an origin of their own. Send latitude and longitude (`toGeo`, `toGame`), never metres.
- **Two games on one PC** (about 3 GB of memory each on a small map): `tools/dev/two_games.py` starts them with a user folder and an
  MCP port of their own (`-nosteam -userpath F -enablemcp -mcpport N`); `tools/dev/relay.py` runs the real plugin and
  `tools/dev/together.lua` joins each game to it, no BeamMP needed. The game tidies a new user folder at its first start and takes
  links in `mods/unpacked` away: copy the mod in, never link it. With BeamMP each needs a launcher of its own (`--port 4454
  --user-path F --no-launch`, in a folder of its own) and the setting `launcherPort`: both games connect to theirs.
- **BeamMP's client without a server:** `tools/dev/beammp_here.py` speaks to it as its launcher does (4 bytes of length, then the packet; the port in `launcherPort` for `MPCoreNetwork`, the next one for `MPGameNetwork`). The client gives up
  looking for a launcher some 20 s after the game's start: `MPCoreNetwork.connectToLauncher(true)`. `leaveServer(false)` at a scenario's end, or the game's MCP stays off and only ending the game helps.
- **In a session `core_gamestate.state.state` is `multiplayer`,** and who joins has no vehicle: `getPlayerVehicle(0)` is nil till something is spawned or `gameplay_walk.setWalkingMode(true, pos, rot, true)`.
- **A car made anew** (`respawn`) makes BeamMP send its whole configuration 15 s later, and every copy of it is made anew. Not calling its `onVehicleSpawned` holds that back; the new car still needs
  `extensions.loadModulesInDirectory('lua/vehicle/extensions/BeamMP')`. `MPVehicleGE.sendVehicleEdit(id)` sends at once. The parts go as a flat list laid over the copy's configuration: a key that's gone there stays here.
- **One car too many** (`MaxCars`) is spawned and deleted again on your side in the same moment, with you in it.
- **A shape on a running car** (`bfishLook.lua`): nodes, then lengths, then `obj:commitLoad()`; without it a third of the joints tears. A wheel's axle left out, or the wheel stays behind.
- **One game, two anglers:** `beamngFishing_core.company.echo(2, 2)` plays you back to yourself, 2 m east and 2 m north, through the
  whole of the wire's format; `echo()` ends it.
- **BeamNG.Earth's ground is solid for 250 m round the player only** (a block of 1024 m that moves with them). Farther off `getSurfaceHeightBelow` still finds ground, but a car falls through it: whatever
  stands awake out there is lost. `setActive(0)` before that (career.lua: 210 m, world.lua: 245 m), and make a car only within it.
- **Two games on BeamNG.Earth's planet** need a world server each (one serves one user folder): `BeamNG.Earth-....exe --no-game --no-beammp
  --keep-mod --user-dir F/b/current --cache-dir F/cache_b -- --port 47614`, and the game `-bngeport 47614` (`two_games.py` gives it).
  About 25 GB of memory for all of it: with less than 2 GB left the world servers' workers die, and the water is gone.
  **BeamNG.Earth's app remembers both folders** for its next start (`gameUserDir`, `cacheDir` in `%LOCALAPPDATA%/beamng-earth/app.json`):
  note them before, put them back after, or the real game gets no ground.
- **The walker's origin is 0.62 m over the ground,** at its middle; its eyes are 0.8 m over that.

## Cars: bending, parts, wear (0.41, tried on 23 December 2026 for the debender and a survival mode)

- **Bent metal is beams with another rest length.** `obj:getBeamRestLength(cid)` against `obj:getBeamRefLength(cid)`: the reference is the
  length the beam was made with, its preload in it, except beams with a `beamPrecompressionTime` (theirs: ref × `beamPrecompression`).
  On a new car the two agree on every beam (covet, pickup, etk800, van, semi). `obj:setBeamLength(cid, l)` a little at a time and the
  car's physics moves the metal back. Leave alone: wheel beams (`wheelID`), pressured ones (type 3), hydros (`v.data.hydros[i].beamCID`).
- **Lengths aren't all of it: an arm can pop through** into a second position, its beams as long as ever, and the wheel stands 14 degrees
  off on a "straight" car. `obj:getOriginalNodePositionRelative(cid) - obj:getNodePositionRelative(cid)` (the model's axes: left +x,
  back +y) says where a node belongs. Pushes that cancel out, about 1 kN, bring it home; 5 kN on each node tore the car apart.
- **How to tell a repair works:** roll the car hands-off at 40 km/h and measure how far it turns (`thrusters.applyVelocity`). New: 0 degrees in
  15 m; a front corner into a wall at 60 km/h: 50 degrees; after 40 s of the debender: 2 degrees.
- **A broken beam can't be joined again in a running car.** `obj:setBeam` un-breaks it, and the whole car flies to pieces a moment later,
  even when it's called on a whole beam with its own values.
- **Moving a wrecked car repairs it:** `setPositionRotation` and `setPositionNoPhysicsReset` both do. `setClusterPosRelRot(refNode, x, y, z,
  0, 0, 0, 1)` doesn't.
- **Any part can be a thing of its own:** `spawnNewVehicle(model, { config = { format = 3, model = m, mainPartName = 'covet_door_L', parts = {} } })`:
  doors, bonnets, seats, bumpers, an engine with its exhaust (0.1 to 0.16 s each). A few don't come up (the radiator: no reference nodes).
- **Changing a part respawns the car where it stands,** new again (0.35 to 0.5 s). Its shape can be put back by the nodes' names
  (`obj:setNodePosition`, `setBeamLength`, `breakBeam`, `obj:commitLoad()`): the dents were back, but its doors had sprung open.
- **Wear, without a crash:** `partCondition.initConditions(nil, odometer_m, integrity, visual)`; `beamstate.getPartDamageData()` tells what is damaged.
- **A vehicle's own mesh hidden:** `o:setMeshAlpha(0, '')`, and `1` to show it; its physics go on (the debender in your hands is drawn in parts).
- **Textures must be powers of two** on each side (1024 x 256, not 1024 x 300), or the model wears the words *COOK FAILED*.
- **The game is silent while its window isn't the front one** (its title ends in *background*): record and judge sound with it in front.

## The fast clock, and the physics without the game (0.41, measured 25 December 2026 on a Ryzen 5 7600X, another game running beside)

- **`be:setSimulationTimeScale(x)` over 1 is a fast motion:** more physics steps for each frame drawn, never coarser ones (always 2000 a second of the game's). `simTimeAuthority.set` stops at 1: call `be`.
  **A frame never gets more than 50 ms of it,** whatever is asked: so many times real time are at most the frames a second x 0.05. The game's own limit of 30 frames (`CppSettings.fpsLimitEnabled`) has to go first.
- **What it gives is bounded by the cars,** not by the pictures: each car's physics and Lua fill one core. Simulated seconds a second of the wall, on Utah, all cars awake:

  | Clock | 1 car | 3 cars | 10 cars | a frame's step |
  |---|---|---|---|---|
  | as a test window always ran (30 frames a second) | 0.9 | 1.0 | 1.0 | 33 ms |
  | time scale 2 | 2.1 | 2.0 | 2.0 | 11 / 11 / 34 ms |
  | 3 | 3.1 | 3.0 | 2.0 | 13 / 16 / 50 ms |
  | 5 | 5.0 | 4.0 | 1.9 | 24 / 50 / 50 ms |
  | 10 | 6.0 | 3.9 | 1.8 | 50 ms |
  | speed factor 5 (below) | 6.3 | not measured | 1.8 | 5 x 50 ms |
  With no car, only you and things in your hands, on the bare grid: 6 to 15.
- **`be:setPhysicsSpeedFactor(n)`** draws one picture for every n steps of 50 ms: a car's Lua (`updateGFX`) still hears of each 50 ms, the game's side gets `dtSim` = n x 0.05 at once. A whole number; 0 is off. `setPhysicsDeterministic(true)` sets it to 1.
  It gains next to nothing: the pictures weren't what took the time.
- **The same end.** A Covet driven 14 s by one list of inputs, and one driven into a parked pickup, three times on each clock: 89.3 to 89.7 m ahead in real time, 88.5 to 90.9 on the others; 74, 75, 74 joints torn in the crash in real time, 70 to 85
  on the others. Real time doesn't agree with itself any better. With every frame at the full 50 ms (time scale 10) three runs were the same to the last digit: that's the clock for finding a fault that comes and goes.
- **What runs on which time:** the cars, `dtSim` and what counts by it: fast. `dtReal`, `os.clockhp()`, `core_jobsystem`'s `job.sleep`, the screens: the wall's. In the mod these are on the wall's clock: the dark before the world changes and the wait before the road
  begins (`mode.lua`), the backpack's double click, a fish's stun, a thing's way into its place (`items.lua`), who rests (`rest.lua`), banners. `tools/dev/bench/clock.lua` gives both the simulated time while it runs, so they keep step.
- **The bare grid** (`smallgrid`) loads in 1.4 s, Utah in 8; a road works on it too (`career.can` says no: it has no road to go, `trip.start` doesn't mind), with no wrecks and no places.
- **The game's physics without the game:** `Bin64/console.x64.exe -userpath FOLDER file SCRIPT.lua`. `initBeamEngine(2000)`, `require('jbeam/loader').loadVehicleStage1(id, 'vehicles/covet/', config)`, `E:spawnObject2(id, dir, lpack.encode(bundle), Vector3(x, y, z))`,
  `E:update(dt, dt)`: a stock car with all its Lua, and whatever lies in FOLDER/current/lua beside it, on a flat floor at 0. 90 to 140 MB, no window, up in 0.3 s, 3 to 5 times real time. What it can: `queueLuaCommand` in,
  `obj:queueGameEngineLua` out, `deleteAllObjects`, `instabilityDetected`; what it can't: move or delete one car, say where it is (the car has to). What it prints comes out only at its end: write a file.
  It is the same physics: the cars torn by 0.4.0-alpha.1's faults tear here with the same numbers as in the game (a D-Series 65 and 12 joints, a Covet in gear 16). Not the same: a Lansdale's sliding doors and a Scintilla's right one,
  which open and shut in the game and don't here. `tools/dev/bench/cars.py`: 254 runs, 2370 s of cars, in 166 s with six programs side by side.

## Trip mode (0.41, measured 24 December 2026)

- **Everything that repairs, turns upright or flies a car ends in `spawn.safeTeleport`:** the pause menu's *Repair vehicle*, the radial menu, the map's fast travel, the game's own catch of a car whose
  physics blew up (that one with only three arguments). So does getting *out* of a car: the walker is put beside it with the same call. `doors.lua` tells them apart by the distance and the 8th argument.
- **An action filter blocks silently.** To say why, bind the same controls in an action map of your own on top: `ActionMap(name .. 'ActionMap')` makes one at any time, `:bind(...)` as
  `core/input/bindings.lua` does, the player's keys from `core_input_bindings.bindings`. The game empties every map when bindings change: bind again in `onInputBindingsChanged`.
- **The pause menu's pages** are routes: `onUiChangedState(name)` tells of each, `ui_router.navigate('play')` leaves it at once.
- **A car put away:** `veh:setActive(0)`: not drawn, not simulated, still there as it was with `setActive(1)`. It's still among `be:getObject(i)`: ask `getActive()`.
- **A quaternion for `spawnNewVehicle`:** `quatFromDir(forward, up)` of a car gives it back facing the same way; its `q * vec3(0, 1, 0)` is forward. A spawn sphere's: `quat(o:getRotation()) * quat(0, 0, 1, 0)`.
- **`spawn.safeTeleport(veh, pos, rot, nil, nil, nil, nil, false)`** moves a wreck as it is (118 torn joints before and after).
- **The hour:** `core_environment.setTimeOfDay({ time, play = true, dayLength = s })`; `getTimeOfDay()` gives the same table every time: copy it.
- **Utah's road graph** has 3502 nodes; a road over nine places takes 54 ms to plan (nine times all distances from one node).
- **A car in the world costs** 0.4 to 0.8 s to spawn (jbeam about half of it, its meshes the rest; a second of the same model little less), 175 MB of memory, and standing still 0.45 ms of a frame (0.2 ms GPU). Put away with `setActive(0)` it
  costs nothing but the memory, and `setActive(1)` takes 0.03 ms, dents and all: make cars early, show them late. `o:setMeshAlpha(0, '')` hides one while it settles.
  **Moved as it is:** `o:setClusterPosRelRot(-1, x, y, z, qx, qy, qz, qw)` (all its pieces; the turn is relative: `quatFromDir(its forward, its up):inversed() * quatFromDir(forward, up)`), then
  `o:applyClusterVelocityScaleAdd(-1, 0, 0, 0, 0)`: 0.004 ms, its nodes within 1 to 3 cm of where they were in its own frame (measured on a dented van). One that sleeps isn't moved, now or later: wake it first (unseen), move it a frame later.
  **A bumper that still hangs on after a crash is a cluster of its own,** its last joints don't count: moved by the car's reference node alone it stayed at the wall, 25 joints torn (a Covet, 25 December 2026). `-1` takes every piece along, a
  wheel 60 m back too; `o:getNodeClusterId(i)` tells which node is whose, and `setClusterPosRelRot(node, ...)` puts that node there and turns its piece about it (`career.lua`, `hangsOn`).
- **A dent without a crash:** `obj:setNodePosition` for the nodes in a ball, `obj:setBeamLength(cid, rest * new / old)` for their beams, `obj:breakBeam` for the worst, `obj:commitLoad()`; then `beamstate.triggerDeformGroup(beam.deformGroup)` breaks the
  glass there. It looks as after a crash and holds still at once (`bfishWreck.lua`).
- **A bonnet up:** the latches are controllers of the same names on every car (`hoodLatchCoupler`, `hoodCatchCoupler`; `trunkCoupler`, `tailgateCoupler`; `door_FL_coupler` or `door_L_coupler`): `controller.getController(n).detachGroup()`, then a push at its
  free nodes, 2.4 times its weight for a second and 1.15 times after, holds it.
- **Old cars are mint green:** the game's ageing of paint (`partCondition`, visual under 1) adds 0.2 to red and 0.3 to green and blue: take that off the colour first. Real old paint is in the parts: `paint_design` = `<model>_skin_old`, `_oldpaint`, `_rust`,
  `_rusty`, `_beater` (twelve models).
- **Raycasts are cheap:** `castRayStatic` and `be:getSurfaceHeightBelow` together about 2 us each: 75 000 looks at a whole level in 1.6 s. Small forest rocks and bushes are not in them.
- **What a building is:** `scenetree.findClassObjects('TSStatic')`, each `shapeName` and `getWorldBox()` (6000 on Utah: 50 ms). Shapes under a folder of signs are signs, whatever they're called.
- **BeamNG.Earth's road graph stops 450 m from you:** its last nodes look like ends of tracks.
- **`gameplay_walk.setWalkingMode(true, pos, rot, true)` does nothing when you walk already:** move the walker with `setPositionRotation`.
- **Seeded numbers need a stir that isn't linear.** `h * 33 + c` and a linear congruential step leave the rolls of one name a fixed step apart: a car's model and its year always agree. `spots.hash` (murmur's steps with `bit.bxor`).
- **The walker's speed:** `debug.getupvalue` works in a car's Lua, `debug.setupvalue` is "not allowed by sandbox". `playerController`'s own functions can be replaced in its table, though (the input calls them by name). A run is slowed by its speed coefficient
  (`setSpeedCoef`: how long the walk vector is makes no difference to it), a walk by a shorter walk vector. Measured: 1.5 m/s to 1.1, 0.65, 0.5; 4.7 to 3.5, 2.5, 1.5 (`bfishRobot.lua`).
- **A walker put somewhere else** reports hundreds of m/s for a moment: leave out what no legs can do.
- **What hangs in the way:** `core_vehicle_manager.getVehicleData(id).vdata.triangles` with `veh:getNodePosition(cid)` gives a car's panels as they are now, on the game engine's side: a ray against a LeGran's 1085 triangles takes 0.08 ms, reading its nodes 1.7 ms.
  `beamstate.isTriangleBroken(cid)` (in the car) tells the torn ones, only for triangles with a `beamCount`; `beamstate.deformGroupsTriggerBeam[group]` the broken windows.
  On the game engine's side a triangle has no `cid`: its key in the table is the one the car itself uses. A door may hold its window's triangles for its own, the pane none (Pessima, pickup, Miramar; not the Covet):
  they're those between the pane's nodes, in the upper half (`bfishSight.lua`).
- **Out of the main menu again** by script: `freeroam_freeroam.startFreeroam(level)`. `core_levels.startLevel` brings the level without what freeroam loads (`gameplay_walk`, `core_vehicleBridge`), so nobody can walk.
- **Career's cargo boxes say where a boot is, not how big:** they stand clear of its walls and up to 13 cm over or under its floor (Vivace, Pessima). The real floor
  is in the car's own data: `getVehicleData(id).vdata.triangles` (`id1..id3`, `partOrigin`) over `vdata.nodes[..].pos`, as it was built, shut lids and all.
  `floors.lua` follows it from the boxes, 5 cm at a time, in 10 to 60 ms a version of a car: 1.05 m² for a LeGran's 0.71, 3.07 for a pickup's 1.35. Triangles with
  no part's name are wheels; `occupant_generic` are the dummies in the seats; a lid and the roof leave a seam up to 20 cm wide with nothing over it.
- **Weight put into a car** (`bfishLoad.lua`): `obj:setNodeMass(cid, kg)` in the vehicle's Lua, at any time, on the nodes nearest to the load; the car sinks by itself in a second or two, and drives and brakes
  with it. A reset gives the nodes their old mass back: put on again in `onReset`.
- **A ghost** (`obj:setGhostEnabled(true)` in the vehicle's Lua) collides with no other vehicle, whatever it overlaps. Made a thing again inside another one it's thrown out with all its force: only when nothing's box is in its own.
- **A thing spawned in a car is moved out of it** (onto its roof, its open lid) unless `items.spawn` is told it belongs there (its fifth argument).
- **Career's cargo boxes are higher than the boot's lid:** a zone's `top` is no place to look at from outside, 8 to 20 cm over its floor is.
- **Colours in the game's light:** orange (#d9651a) comes out red and faded blue as navy: go lighter and yellower than the picture in your head. Metals over 0.6 reflect the ground and look black against the sun. A display's digits need some 2600 nits by day.
- **`shapes.lathe` turns its faces away from the axis:** a bezel or a door's frame (a ring with an inside) gets holes. `trip_robot.py`'s `donut` turns them away from the ring's own middle.
- **An engine's coolant and oil** are local tables of its thermals (`combustionEngineThermals.lua`): `debug.getupvalue(engine.thermals.reset, i)` finds `fluidReservoirs`, `fluidLeakRates` and
  `constants` by name, and what you write there counts (`fluidReservoirs.oil.currentMass`, kg). Temperatures are plain fields (`thermals.coolantTemperature`). Under 1.5 kg of coolant the game
  takes it for empty; filled to exactly the first mass it keeps the heat capacity of the empty one: stay a hair under.
- **`partCondition.initConditions` fills a car up** and makes its engine good again: read fluids and faults before, set them after (`bfishFluids.lua` wraps it).
- **A starter with less torque:** `engine.starterTorque` may be written any time. At 0.6 of it a covet starts as ever, at 0.52 it never catches; what feels like a tired battery is
  `engine.starterThrottleKillTimer` made longer. `starterDisabled = true` ends the arcade mode's endless tries.
- **Lights dim** by scaling `electrics.values` (`lowbeam`, `brakelights` ...) in an extension's `updateGFX`: it runs after the electrics and before the lamps are drawn.
- **A lid's hinge** needs no knowledge of the car: of the nodes that hang together with the latch's own node (whole beams, not types 2 and 7), the edge farthest from the latch. Opened by a turn about
  it, its weight taken (`applyForceVectorTime` on every node by its mass), it holds to 0.02 rad. Shut, draw the latch's node to its partner, all nodes alike: many bonnets (the Wendover's) and gas struts
  are no plain hinge. The post a bonnet catches on is often a node of the bonnet's own part. A lid stops at whoever stands in its way, the walker too.
- **Never name a global of a test `_tr`:** it's the game's translate function; its minimap dies of it and the window with it.

- **Making a car costs 0.6 to 1.2 s in one frame, moving one costs nothing.** So the game's own traffic makes a fixed number at the start and only moves them after (`gameplay/traffic.lua`, `respawnVehicle`), and so
  does BeamNG.Earth (`parking.lua`); our wrecks do too (`world.lua`, `hand`). A car that sleeps is woken, put there in the next frame with `setClusterPosRelRot(-1, ...)`, and comes to rest unseen in 3.2 s.
- **A thing of ours (`bfish_item`) costs 0.08 to 0.17 s** (its own Lua machine), but a loose part of a car 0.4 to 0.6 s the first time: the game reads all files of that model for its meshes. Of a model that stands about already it's
  as cheap as any thing. So a loose part is off a car that's there (`world.offOneHere`).
- **Another colour while it stands there:** `core_vehicle_colors.setVehiclePaint(1..3, paint, id)` changes what the game says the colour is, and nothing you see on a car that was made old: `partCondition.initConditions` gives
  each part a paint of its own. (It also unlocks the achievement for a changed vehicle, `VEHICLE_MODIFIED`, on the player's own account: `partmgmt.mergeConfig`. Use `core_vehicle_manager.liveUpdateVehicleColors` and
  `getVehicleData(id).config.paints`.) In the car's Lua, `partCondition.setAllPartPaints({ p, p, p }, metres of age)` paints those (`bfishShop.paint`); up to 8e8 m the paint fades. Looked at, on a Sunburst with the aged skin and a D-Series.

### A car made anew in place (`trip/cars.lua`, `bfishShop.lua`; measured 24 December 2026)

- **Two frames.** `setConfigOfVehicle(o, config, true)` returns in 1 ms; a command queued in the same frame still reaches the old Lua, one of the
  next frame is lost, the one after reaches the new car before its first physics step. Send it every frame until it answers, with a token the old
  car knows.
- **Build hooks:** `onJbeamLoadingPhase1` (before the wheels are made: a wheel row with `numRays = 0` isn't, so one wheel of an axle can be missing) and
  `onJbeamLoadingPhase2` (before the meshes: `vehicle.flexbodies` and `vehicle.directoriesLoaded` may be written, so any item can wear another car's
  meshes) get the car's data and its config. The game caches a built car by its whole config: what a hook depends on must be in the config.
- **Latches are asked for at birth,** by `advancedCouplerControl`'s init, before anything of ours runs; neither `detachCoupler` nor `stopLatching` calls that
  off. A lid put back open is then tied to its catch over a metre and tears the car apart in 0.1 s. Take `couplingStartRadius` out of its `couplerNodes` in
  phase 1. `commitLoad()` opens all latches and tells no controller: `attachLocalCoupler` again for the shut ones, in the same call.
  The controllers go on saying 'attached': whether a lid is held shows only in a pull at it (`applyForceVectorTime` of 350 N on the catch's node for half a
  second: held 0.000 m, let go up to 0.8).
- **An unstable car is set back whole:** the game calls `onInstabilityDetected(vid, { instabilityHandled })`, then resets it. Set the flag and deal with it yourself; a reset in the middle
  of our work comes as `onReset`. Seen once in a log, on a car made anew with a piece 376 m away and its hubcaps' names mixed up; which of the two did it wasn't found out.
- **A part with a motor** (`v.data.hydros[i].partOrigin`: a spoiler that rises) put back where it stood is pulled to its motor's own place in one step, and may break what it hangs on.
- **A springy car without its engine jumps:** hold it (`applyClusterLinearAngularAccel`) and let go over a second.
- **A car has several slots of a kind, one of them filled** (an exhaust for each of its engines); `partsTree` lists them all, the empty ones with `chosenPartName = ''`.
- **Hubcaps' nodes have neither a name nor a `wheelID`** (Pessima, Miramar), only the `node1`, `node2` of the axle they're on. Numbered over the whole car, their names move on with a wheel gone.
- **A gearbox's wear is kept by the number of the gear** in `partCondition`'s tables: through JSON they come back as text, and the first gear ends the car's Lua. Make them numbers again.
- **A rear wheel's `torqueArm` may be on the body:** where a hub hangs, ask `node1`, `node2`, `nodeArm`.
- **`breakCollisionTriangle` can be undone** by `setTriangle` with its own number, but each one counts anew in `getTriangleCount()` (1045 became 1065): past what the car was made with. Left alone.
- **`setMeshAlpha(0, mesh, false)`** hides one wheel alone: the second mesh of a name gets a D behind it (`ibishu_wheel_11a_13x5D`).
- **How the arms of an axle hang is not in its beams' lengths.** Its nodes' places alone, taken in the air and put back as "dents", set its frame 4 cm too high:
  its own six bolts tore.
- **A node may belong to another part when its own is gone,** at another place (a pickup's front without its left light: 10 cm). Keep a shape as
  distances from the model's places, not as places.
- **Nodes stand at the edge of what the physics bears:** the sum of a node's beam springs times dt squared over its mass is 4 to 6 on a covet's hubs, strut
  towers and roof. Any spring or damping of our own on them, however soft, shakes them to pieces. To hold or move a whole car use
  `obj:applyClusterLinearAngularAccel(refNode, linear, angular)` in `onPhysicsStep`: 28 cm up, steady to 0.1 mm.
- **A new axle with no wheel on it tears its arms off** when its springs start at full strength: bring `setBeamSpringDamp` up over a second or two.
- **A shape on a car just spawned:** wait 0.35 s, the game is still moving it to its place (set at once, it exploded).
- **Facing:** `quatFromDir(o:getDirectionVector(), o:getDirectionVectorUp())` spawns a car the way it stood.
- **`partCondition.getConditions()` / `initConditions()`** carry each part's kilometres, paint and engine wear over it; the second `initConditions` on a car logs
  "twice" for every part and is harmless.
- **`be:getSurfaceHeightBelow` sees vehicles and items too,** `castRayStatic` only the ground.
- **The handles on a car** (`core/vehicleTriggers.lua`): `core_vehicleTriggers.state.crosshairHasTarget` says one is under the screen's middle; the hook `onVehicleTriggersExecuteLink(lnk, value,
  vehicleId, player)` tells of each use, and `vdata.inputActions[lnk.inputAction].onDown` names the latch's controller. In a window in the background they aim with the cursor: for a test let
  `core_camera.getLastCameraMovementType` answer `'absolute'`, then `core_vehicleTriggers.onActionEvent(0, 1, 0)` is the left mouse. Put it back after.
- **A latch holds for one more step.** `obj:detachCoupler(node, 0)` and moving its lid in the same frame costs glass and hinges (33 torn joints on a Miramar with a door open); with a frame between, none.
- **A joint the game moves (the steering's `hydros`, a spoiler's, a tipper's) isn't bent when its length differs:** `getBeamRestLength` has the turn of the wheel in it. Put back with `setBeamLength` it becomes straight ahead,
  for good: the hydro multiplies the beam's own length by its `state` (`setBeamLengthRefDeformedRatio`) and does nothing while `state` is what's asked for. Write `state` down apart, the length without it
  (`bfishShop.lua`, `turn`). Measure it as toe: the front axles (`wheels.wheels[i].node1`, `node2`) against `obj:getDirectionVector()`.
- **`commitLoad()` opens a car's own couplers too, not only its latches** (nodes with `couplerTag` and `couplerStartRadius`; the other half has that `tag`): a Bolide's and a Scintilla's subframes, a Sunburst's struts, a semi's tail
  lamps, a limousine's halves. `beamstate.attachedCouplers` goes on listing them. In the console's physics that alone, with nothing moved, tears a Bolide apart, and closed again in the same call nothing tears: `bfishCouple.lua`. In the
  game itself a Bolide and a Scintilla without dents mostly come out well (12 of 14 at the first go), so the console is harsher; a dented Bolide's "Instability detected" (24 December 2026) hasn't come back since: 11 of them, hit up to full strength, each made anew twice in the game, none in the log.
- **A latch may have several places to be in** (`cid2` a list: the seven notches of a semi's fifth wheel, 24 cm apart, 13 MN): take the nearest, not the first within reach.
- **A car made anew under its driver leaves them in no vehicle at all** (`setConfigOfVehicle`, `autoEnterVehicle` false): nobody in a seat while `cars.busy(id)`.
- **`obj:commitLoad()` opens every latch and tells no controller:** `getGroupState()` goes on saying `attached`. Ask how far its two nodes are apart. Such a latch never catches again by itself: `obj:detachCoupler` for both nodes and the
  controller's own `onCouplerDetached(node, objId, node2, 0)`, then `attachLocalCoupler`. Before letting go of a latch, `detachCoupler` too: one still being drawn together (`autoCoupling`) holds as well.
- **A sliding door has one latch controller with two pairs** (front and back), on two pieces of metal of the same part. Its rails take a push along the car, backwards, at 6 m/s2; pushed outwards, or relieved of its weight, a bent one leaves them and
  flies.
- **Two cars on one rope** need no coupler (`attachExternalCoupler` exists, but the game then takes the pair for a car and its trailer): the game side works out one pull a frame from both hooks' places, each car puts it on
  its own nodes with `applyForceVectorTime(node, force, dt)`. A frame or two of lag is fine as long as damping x lag stays well under the lighter car's mass; between light cars the spring has to be softer.
- **A car steered from outside** (`input.event('steering', x, FILTER_DIRECT)`) by the angle to a point ahead snakes from 50 km/h on: halve the steering at 9 m/s and take off how fast its nose already turns.
- **`obj:applyClusterLinearAngularAccel` lasts one step of the physics,** not the frame: to push a car from `updateGFX`, `applyForceVectorTime(node, a * mass, dt)` on every node.
- **What a car's node ids belong to is one making of it.** The workshop makes a car anew under the same vehicle id, and the numbers mean other nodes: keep `getVehicleData(id).vdata` beside them and compare.
- **LuaJIT writes a number near nothing as nonsense:** `string.format('%.0f', 1e-307)` is `404813718669845023`, in the game and outside. `electrics.values.rpm` of a standing engine ends there: use `%g`, or round first.
- **Arms and struts with `beamPrecompressionTime` are drawn to their length by the game** in a car's first half second: `beamstate.update` calls `obj:setPrecompressionRatio(cid, 1 + (beamPrecompression - 1) * t)`, by the
  model's length and over any `setBeamLength` of yours. A bent arm put back as it was is pulled straight: a Covet's, 17.6 mm short, tore at 40 kN each time. Set the beam's own `beamPrecompression` in `v.data.beams` to
  your length by its reference length, its time to nearly nothing, and give both back after the longest of those times (a reset goes by them).
- **A car spawned where a walker stands** is broken by it in its first frame, from inside: a LeGran's windshield, 16 joints. Put the player beside it first.
- **A lid moved to its place in one step** (`setNodePosition` on an open door, its triangles gone or not) tears what's round it: 70 joints on a Covet, a tail light's among them. Swung there in 0.9 s: none.
- **A beam said to be bent is a blow to what it belongs to:** `beamstate.onBeamDeformed` counts for its `deformGroup`, and `powertrain.lua` hands what's more than last time to each device's `applyDeformGroupDamage`
  (friction of an engine, a leak in a radiator). Without that function on the device the count is taken as heard and nothing happens: taken away while a car's shape is put back, given back after.
- **`partCondition.getConditions()` has the engine's friction in it,** whoever added it: a wear of our own on top was added again in every car made from it. Since 24 December 2026 there is none: an engine's km and its damage are the game's, set as what they are (`bfishFluids.lua`).
- **What stiffens an engine by heat or without oil** (`scaleFriction`, `scaleFrictionInitial`) is not in its part's condition: `getPartCondition` saves `damageFrictionCoef`, not `friction`. And `powertrain`'s setPartCondition
  with a plain number for integrity makes a rough idle of it that no engine survives beside an odometer: 0.75 at 160,000 km stalls within a minute. Give it the table, or 1.
  `debug.setupvalue` is shut in a car's Lua (reading with `getupvalue` is not), and the error ends that car: an engine's own functions can be given to it anew instead (`bfishFluids.lua`'s listen).
- **An engine without coolant** does die in the game: the walls' heat goes into the block and the oil. Measured from warm, for minutes, not from cold for six: a cold one needs five just to get warm.
- **An odometer makes an engine idle unevenly** (`wearIdleAVReadErrorRangeCoef`, 1 to 10 from 30,000 to 500,000 km) and drags a little (to 1.5 at a million). By that alone all our first cars idle on, cold too, up to
  500,000 km; at 25 frames a second it wanders more than at 60 (`tools/dev/idle_report.lua` runs the game's own engine outside the game).
- **An empty slot stays empty,** a `coreSlot` too, if the configuration says `''`: the default comes only where nothing is said.
- **One handle of a car out of the way:** `veh:getTrigger(row.abid)`, then `setBoxSize` and `setSphereSize` to next to nothing and `visibleDistance = 0`. The rows of `vdata.triggers` carry their `partPath`; what a handle
  works is in `vdata.triggerEventLinksDict[row.cid]`, by `inputAction`. (From the game's own code, `jbeam/sections/events.lua`.)
- **An engine switched off** (`powertrain.getDevice('mainEngine'):disable()`) doesn't even turn its starter; `isDisabled` is true for one that has seized too.
- **One mesh of a car hidden:** `veh:setMeshAlpha(0, 'miramar_battery', false)`; `getMeshAlpha(name)` tells. It comes back with every new picture of the car: ask again now and then.

### Any car's parts, outside the game (`tools/dev/jbeam_offline.py`, `trip/pieces.lua`; 24 December 2026)

- **The game's own part loader is plain Lua** (`lua/common/jbeam`): it runs in our LuaJIT with a dozen stand-ins (files out of the vehicles' zips, `profilerPushEvent`, `Engine`). Two things of the game's LuaJIT are its own: a buffer's
  `jsondecode` (its earlier reader, `ljson.lua`, still lies there) and `peekdecode`. All 32 cars load without an error; the tree of a version takes 0.05 to 0.15 s, the whole data 0.1 to 0.2 s. Don't name a global `load`:
  the loader's expressions need Lua's.
- **A slot nobody says anything about takes its default** (`fillSlots_rec`): a part put into a tree without its `children` comes with the parts it's drawn with, and what the car had there is gone. Say every branch.
- **The horsepower without the car's metal:** `slotSystem.findParts`, then `variables`, `unifyPartJournal`, `tableSchema.process`, with nodes, beams, meshes and wheels taken out of the parts first: half the time, the same number on
  83 choices of nine cars.
- **`slots2` tables name their first column `name` or `type`.** `coreSlot` says the game's own screen won't leave it empty.
- **The way of the drive** (`vdata.powertrain`): a device's end 1 goes to the back, 2 to the front (`inputIndex` of the next); a `shaft` has only end 1 unless `outputPortOverride` says else; `differential` and `splitShaft` have both. An
  all-wheel-drive case with nothing at its back end drives the front alone.
- **A tyre's grip** under N newtons: `frictionCoef * (fullLoadCoef + (noLoadCoef - fullLoadCoef) * exp(-loadSensitivitySlope * N))`. **Brake linings** (`padMaterial`) have a curve over their heat in `wheels.lua`: down to four fifths at 415 deg C
  (basic), 505, 620 (sport), 810, 975 (full race), 1335 (carbon); the last two bite badly cold.

- **What a slot is for in words** isn't in a car's tree but in the part list: `jbeam/io`.getAvailableParts(ctx)[the part above].slotInfoUi[slot].description (a string, or `{ txt, ctx }` to be translated).
- **Whose a part is:** the list's `modName` is only filled if `jbeam/io` was loaded as an extension, and knows no unpacked mod. `io.getPart(ctx, name)` gives the part's file as its second value; `FS:getFileRealPath(file)` under
  `FS:getUserPath()` is a mod's (not yet seen in the game).
- **What breaks the game's loader:** a part without `information` stops the whole folder from loading, for the game too; a section that's a word instead of a table stops the car that has the part. Bad JSON and a part without a
  `slotType` it passes over; a slot that fits itself it follows 50 deep.

### A catalogue of a car's parts (`trip/catalogue.lua`, `trip/book.lua`; read and run outside the game, 24 December 2026)

- **What fits a slot:** `config.partsTree`'s nodes have it (`suitablePartNames`); for a slot the car hasn't got yet `jbeam/io`'s `getCompatiblePartNamesForSlot(ctx, slot, getAvailableSlotNameMap(ctx))`, `ctx = io.startLoading({ '/vehicles/<model>/',
  '/vehicles/common/' })`: no car needed. `getPart(ctx, name)` decodes one part each time: keep it.
- **Names:** `getAvailableParts(ctx)[name].description` is translated already, also where the file has `{ txt, ctx }`.
- **A part's own default isn't the car's:** a Pessima's 5-speed comes with the four-wheel drive's transfer case by default. Take what the version (`.pc`) has in the slots inside it.
- **Prices:** of 17,431 stock parts in places a player knows, 14 have none; mods leave them out. `information.value` of a wheel is for both of an axle.
- **`cars.configOf` returns two values** (the config, its name): in brackets, as an argument.
- **A long job in Lua without a stop:** a coroutine that yields when its few ms are over (`book.lua`'s `toil`): 625 parts of a Pessima in 46 frames, the longest 48 ms (a version's own config is loaded in one go).
- **Seen in the game:** a Covet's page there after 1.4 s, no frame longer than 14 ms while it's read; a line on what a part changes 120 to 150 ms; a stock model's first config 77 to 137 ms, a mod's of 157 files 0.9 s, once.
- **A nameless mod isn't nameless to the game:** `core_vehicles.getModel(m).model.Name` is the folder's name then, `preview` is `/ui/images/appDefault.png`.
- **A texture's sides must be powers of two,** or it isn't loaded (log: *TextureCooker ... was not imported*) and the thing is orange or bare.
- **`spawnNewVehicle`'s `pos` is where the first ref node goes,** not the middle: one of our parts (a box, its ref node a corner) lies half its size off. Its back looks along the `rot`'s forward.
- **A piece of another map or of the garage** (`/levels/<other>/art/...`, `/art/shapes/garage_and_dealership/...`) is orange till its folder's `main.materials.json` is loaded (`loadJsonMaterialsFile`), before the piece is made.
- **A screen drawn without the game:** `tools/dev/vue_shot.py` (the game ships Vue with its compiler, `ui/lib/ext/vue3/vue.global.js`); with `book_offline.lua` from the module's real data.


### BeamNG.Earth's GPS as a planner (1.11, read in its mod and asked on 24 December 2026)

- **A route without setting the GPS:** `require('beamngEarth/net').send({ type = 'route', id, lat0, lon0, lat1, lon1, via = { { lat, lon } ... } (10 at most), download = 'off' })`, the answer some 0.1 to 2 s later by
  `beamngEarth_core.takeRoute(id)`: `{ points, dist, dur, legs = { { m, s } ... } (with `via` only), steps = { { leg, type, distance, duration, name } ... } }`. `core.requestRoute` does the same, but has the server fetch the country along it.
- **There's always an answer.** To a place without a road the route ends where the last road does: 554 m off on South Georgia, on another island for St Kilda. Compare its end with the place.
- **A ferry** is a step of type `notification`, one where you get on and one where you get off (Raasay 5.2 km, Armadale to Mallaig 8.4 km). Nothing else says so.
- **Roads are 1.1 to 2.3 times the crow's way** between villages (Skye, Maine, Savoy), most about 1.5.
- **`api.towns` knows only what's on the PC's disk:** 267 places round Portree, 0 in Swabia and Nevada before anybody has been there (`complete` false, and it stays so with a wide radius).
- **Petrol stations within 25 km:** `beamngEarth_finder.send(lat, lon, 25, { 'fuel' }, 'near')`, then `.take(id)`.

### Tyres, the planet's Go, signs, paint (`trip/career.lua` and its own)

- **A tyre let down by its pressure alone stays round** (`obj:setGroupPressure` to the game's flat 108 kPa: the hub sinks 2 cm): its rubber carries the car. `beamstate.deflateTire` also softens it: tread and periphery
  beams to a tenth, side and reinforcement beams to 0 (hub down 10 cm). Going back the same way, it stands up again (`bfishTyre.lua`).
- **BeamNG.Earth's map Go** (read in 1.11's code): in one frame the origin changes (`onBeamNGEarthRebased`, `info.purpose == 'teleport'`) and the player's vehicle is held over the new place; every other vehicle keeps its
  numbers, so it would stand in the new place's ground or air: put it away in that event. Some frames later `spawn.safeTeleport(veh, pos, ..., true)` sets the player down, repaired; then `onBeamNGEarthTeleported`.
  Whoever wraps `safeTeleport` must let that through (its caller is under `beamngEarth/`: `debug.traceback()`), or the player falls.
- **BeamNG.Earth's own map as a place to pick on** (`trip/whereto.lua`): `beamngEarth_settings.navigate(beamngEarth_settings.MAP_ROUTE)` puts the flat one up (its key may bring the round one, by the player's setting);
  `isMapOpen()` and `beamngEarth_map3d.isActive()` say whether one is up; both close by themselves after a Go, and between the two there's a moment with neither. `api.ready()` is false from the Go till you're set down.
  The towns round a new place are on this PC some seconds after you came there (`complete`), not before. No question of the API tells of a lake that has no beach or pier.
- **The challenges' signs in the world** go away with `gameplay_markerInteraction.setMarkersVisibleTemporary(false)`, no setting touched; the game turns it on again after each thumbnail it renders. A challenge that's on:
  `gameplay_missions_missionManager.getForegroundMissionId()`.
- **Paint ages lighter:** `partCondition.initConditions(nil, m, 1, looks)` with `looks` 0.35 turns a pure dark red into salmon. A red that should look old wants some green and blue in it (about 0.30, 0.10, 0.07, linear).
- **What stays behind** is counted by `tools/dev/tidy.py NAME [ending ...]`: vehicles, models, lights, sounds, action maps, blocked actions, wrapped functions, clock, camera, files, Lua memory, before and after rounds of every way the road, the mod or
  the level can end. Found with it on 24 December 2026:
  - **Never keep `getVehicleData(id)` (or its `vdata`) in a table of your own:** it's megabytes a car, and the car's deletion doesn't free what you hold: 10 MB every time the road went off and on. Hold it weakly (`setmetatable({ d }, { __mode = 'v' })`)
    if you only compare it.
  - A `TSStatic` that's only hidden is still in the scene. `visuals.lua` deletes what hasn't been drawn for 1800 frames.
  - After `scenetree.findObjectById(id)` ask whether the id is really yours: for -1 the game gives an object of its own, and its deletion ends the game.
- **A thing held by a spring takes the straight way** to where it should be: turned about at a run, through the player's body. Aim it round him (`items.round`), farther out than it's held, or it cuts the corner.
- **A car's mesh in another material:** `veh:setFlexmeshMaterial(mesh, name)` takes only materials the car knew when it was built: any other, a stock one too, makes the mesh vanish (put the old one back and it's there again).
  `getSwitchableMaterial(material, material, mesh)` with `switchMaterial` is the same: names have to be shown to it while the car loads (the game's `occupantFaces.lua` does). To mark a part on a car that stands there, use a light.
- **A PointLight with `castShadows` 1** under a shut bonnet comes out through the real gaps and the grille; without it, it lights the cabin and the ground through the metal. Put it over the engine, not into it: its own mesh holds the
  light in. By day a small light can't be seen at any strength; additive particles can.
- **Never delete a `ParticleData` or `ParticleEmitterData` that a node still uses:** the game goes down a moment later. A changed size of ours is seen after a restart (`motes.lua` takes the ones from before a reload).
- **A tyre's air** (25 December 2026): `v.data.wheels[i].pressurePSI` is what its part was made with; `obj:getGroupPressure(group)` is absolute (less 101325) and not what was set: a tyre grows as it fills, so 1.0 set from flat
  reads 0.88, one as made 0.96. Read it, don't add it up. `o:setPositionRotation` resets a car's Lua (`onReset`) and its tyres to full: what a tow moves has to get its flat ones back.
- **Any ground, anywhere, for a measurement:** `be:setGroundModel(name, core_environment.groundModels.SNOW.cdata)` for every name in `core_environment.groundModels` makes the whole map snow at once; each one's own `cdata` puts it back.
- **`partCondition.initConditions` on a car that has conditions** writes an error for each part; `setResetSnapshotKey(nil)` and `reset()` first, and it's quiet (bfishShop.lua's `M.condition`).
