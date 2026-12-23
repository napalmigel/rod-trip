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
- **The engine won't lock the mouse while the window isn't focused,** and Lua has no window-focus API. Take the lock
  only on the player's own input, never by polling.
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
- **A `TSStatic` collides only after `be:reloadCollision()`.** Earth rebuilds collision itself every few seconds as it
  streams and has quiet times, so don't call it there.
- **A world label:** `debugDrawer:drawTextAdvanced(pos, String(text), ColorF, true, false, ColorI)` (it shows through
  walls).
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

## UI (CEF and Vue)

- **What works:** Vue UI apps (`app.json` + `app.vue`) and Vue routes (`ui/ui-vue/mods/.../index.js`). Absolute
  `/ui/...` image paths work. `ui_appLayouts.addApp` adds the HUD to the player's layout. The event bus unsubscribes
  on unmount.
- **App layout:**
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
- **One game, two anglers:** `beamngFishing_core.company.echo(2, 2)` plays you back to yourself, 2 m east and 2 m north, through the
  whole of the wire's format; `echo()` ends it.
- **Two games on BeamNG.Earth's planet** need a world server each (one serves one user folder): `BeamNG.Earth-....exe --no-game --no-beammp
  --keep-mod --user-dir F/b/current --cache-dir F/cache_b -- --port 47614`, and the game `-bngeport 47614` (`two_games.py` gives it).
  About 25 GB of memory for all of it: with less than 2 GB left the world servers' workers die, and the water is gone.
  **BeamNG.Earth's app remembers both folders** for its next start (`gameUserDir`, `cacheDir` in `%LOCALAPPDATA%/beamng-earth/app.json`):
  note them before, put them back after, or the real game gets no ground.
- **The walker's origin is 0.62 m over the ground,** at its middle; its eyes are 0.8 m over that.
