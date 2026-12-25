# Rod Trip on a BeamMP server

An alpha, for trying out with friends: you see each other fish, hand each other things and share a camp. What you can't do yet:
share a boat, or look into somebody else's cooler.

## Set it up

You need a [BeamMP server](https://docs.beammp.com/server/create-a-server/) (3.9 or newer) for BeamNG.drive 0.41.

1. Unpack `RodTrip-server.zip` over the server's folder. It puts two things there:
   - `Resources/Server/RodTrip/`: the plugin. `main.lua` passes on what the anglers tell each other; `road.lua` keeps the road you share, in `RodTripRoads/<map>.log` beside the server's program. Delete that file for a
     new road.
   - `Resources/Client/beamng_fishing.zip`: the mod. Whoever joins gets it from the server, installed or not.
2. In `ServerConfig.toml`, `MaxCars` counts a player's inflatable boat as a car, and on the road each car that's theirs: 4 or more. One too many is there for its owner only.
3. Leave `IP = "::"` as it is. BeamMP's server 3.9.3 drops everyone who joins when it is bound to an IPv4 address (`0.0.0.0`):
   *bad address cast* in its log.
4. Restart the server. Its console says `Rod Trip 2: anglers can see each other, and hand each other things`.

With [BeamNG.Earth](https://github.com/TecnaGamer/BeamNG.Earth) add its own server files too (*BeamNG.Earth-BeamMP-Server* among its
downloads): every player's world has an origin of its own there, and its plugin sorts out the cars. Rod Trip needs nothing more.

## What each player needs

1. BeamNG.drive 0.41, bought: BeamMP doesn't work with other copies.
2. [BeamMP](https://beammp.com). An account or, where the server allows guests, none.
3. For BeamNG.Earth's planet: its app, running, **in the very version of the server's files**. It is started with the game, as ever.
4. Not Rod Trip: the server sends it. If you have it, any version will do: the server's takes over while you're there, and yours is
   back afterwards.

Then in the game: *More* › *BeamMP* (or *Multiplayer*) › *Direct Connect*, the server's address and port `30814`.

On the planet BeamNG.Earth's server files take whoever joins farther than 3 km from the others to one of them, once. Rod Trip asks instead where you want to begin, and says where each friend is: to leave that to the players, set `G.MEET_M = math.huge` in
`Resources/Server/BeamNGEarth/main.lua`.

**From another house** the server has to be reached first. Either forward its port, **30814, TCP and UDP**, in the router to the server's
computer (that's what BeamMP recommends), or put both ends into a private network such as Tailscale (BeamMP doesn't support those: some
of them lose its UDP).

## What the others see

- Your rod, reel and hands, as you hold them; the cast, the float, the bent blank, the fish on the line.
- Your things on the ground and in your hands: fish, coolers, rods, a pitched tent, a burning fire, a lit lantern.
- What's packed in your car: the rods on the back seat, the cool box in the boot. To look at, not to take.
- You yourself: on foot BeamMP's own figure, in a car the game's, in the seat you took (cars that have seats for it).

Your save stays yours: money, gear and catch are on your PC, as when you play alone.

## Life on the road

One road for everybody on the server. Whoever is first begins it in the window that comes up (easy, fair or hard); everybody else joins, and says where they begin: right here, where the road
began, or by a friend. Whoever comes back stands where they left. The wrecks, the things, the stops and the hour are the road's; your car, your
money and what you took are yours, in a file on your own PC, and there again when you come back. Night goes by when all who are on the road lie down.

## From hand to hand

- **Give:** carry a thing, look at the other angler from up to 3 m, press **E**. It goes into their hands, or to their feet when those are
  full. Fish, rods with their reel, reels, bait, ice, camp gear. Not the cooler: everybody has one of their own.
- **Pick up:** a fish or a bundle of firewood somebody put down is anyone's: a click takes it, as your own things. Their
  gear stays theirs until they hand it to you.
- **Their cooler and their fire:** with a fish in your hands, look at them and click. On the fire you light it, feed it, turn the fish and eat it with **E**.
- **On the road** also car parts, cans and tools, as they are (a part's dents don't come along).
- **Their chair and lantern:** **E**. A burning fire warms everybody near it, and any light draws the night fish.

What others may do with your things is up to you, on the phone under *Settings*: nothing, *Fish & camp* (as above), or everything you put
down but your cooler.

## If it doesn't work

- *"This server doesn't have Rod Trip's plugin"*: `Resources/Server/RodTrip/main.lua` isn't there, or its console shows an error.
- *"This server has another version of Rod Trip"*: the plugin and the mod in `Resources/Client` are of different releases.
- *Your mods are off after playing on a server:* BeamMP turns them off for the session. Rod Trip turns itself on again. For the others, open
  the mod manager.
- *No minimap:* BeamMP has a screen layout of its own, without one. Add the game's *Navigation* app to it in the UI apps editor.
- *Somebody's fish is gone before you could take it:* a live one flops off, faster than you'd think.
- Every 5 seconds the game writes how it goes to `temp/beamngFishing/session.json` in its user folder. Send me that with your `beamng.log`.
