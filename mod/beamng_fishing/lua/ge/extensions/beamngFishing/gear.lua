-- The tackle shop: rods, reels, baits, coolers, the other containers and ice, what they cost and what they do. Pure data
-- (and a few lookups).
local M = {}
local fight = require('beamngFishing/fight')

-- A rod always has a reel on it: the one it comes with, or another of yours (profile.mountReel). Any reel goes on any
-- rod; what they do together is M.setup's.
-- cast: the longest cast (m); strength: what it holds (fight.lua's tension is pull / strength; fight.holds: in kg of fish);
-- give: s it forgives at breaking point (a soft one bends with it); comes: the reel it's sold with; id: its models,
-- art/shapes/beamngFishing/rod_<id>_*.dae.
M.RODS = {
  { id = 'starter', name = 'Willow Starter', price = 0, cast = 24, strength = 1.0, give = 0.7, comes = 'penny',
    desc = 'A bamboo rod in four pieces: soft, so it forgives a slip. Fine for roach and perch; a big carp will test it.' },
  { id = 'carbon', name = 'Carbon Pro', price = 260, cast = 34, strength = 1.45, give = 0.5, comes = 'swift',
    desc = 'Telescopic: folds to 68 cm. Light, stiff and long-casting: pike and salmon stop being a gamble.' },
  { id = 'cat', name = 'Cat Stick', price = 480, cast = 28, strength = 1.75, give = 0.8, comes = 'ox',
    desc = 'Thick fibreglass in three pieces. It bends to the grip before it lets a big carp or a catfish go.' },
  { id = 'deepsea', name = 'Deep Sea Master', price = 950, cast = 42, strength = 2.1, give = 0.5, comes = 'brass',
    desc = 'A heavy one-piece boat rod. Made for catfish, conger and cod.' },
  { id = 'titan', name = 'Titan Stand-Up', price = 2400, cast = 26, strength = 2.6, give = 0.5, comes = 'titan',
    desc = 'Short, as thick as a thumb, with a gimbal butt. For the one fish everybody talks about.' },
}

-- kind: 'spin' (a spinning reel: hangs under the rod) or 'drum' (a drum reel: sits on top of it, the rod turned over);
-- strength: what its gears and drag hold; speed: how fast it brings line in (m/s); line: what the spool holds (m); stick: how
-- much over its drag a still spool holds (x: fight.DRAG_STICK; near 1: smooth, a lunge doesn't break the line); cast: x of
-- the rod's; turn: m of line a turn of the handle brings in; tone: how high it purrs; id: its models, reel_<id>_*.dae
-- (tools/assets/reels.py).
M.REELS = {
  { id = 'penny', kind = 'spin', name = 'Penny 2000', price = 0, strength = 1.0, speed = 2.2, line = 50, stick = 1.3, cast = 1.0,
    turn = 0.70, tone = 1.0, desc = 'Tin and red paint. Little line, and a drag that sticks before it gives.' },
  { id = 'swift', kind = 'spin', name = 'Swift 3000', price = 120, strength = 1.45, speed = 3.2, line = 90, stick = 1.12, cast = 1.1,
    turn = 0.92, tone = 1.25, desc = 'High-geared and light: the fastest there is, for lures and for fish that turn back at you.' },
  { id = 'ox', kind = 'spin', name = 'Ox 8000', price = 240, strength = 1.75, speed = 2.2, line = 220, stick = 1.15, cast = 1.05,
    turn = 0.95, tone = 0.8, desc = 'A big spinning reel with a power knob and 220 m of line. Slow, and it does not mind.' },
  { id = 'brass', kind = 'drum', name = "Captain's Brass", price = 420, strength = 2.1, speed = 2.5, line = 300, stick = 1.08, cast = 1.0,
    turn = 0.75, tone = 0.7, desc = 'A brass drum reel with a star drag, older than you. Sits on top of the rod.' },
  { id = 'titan', kind = 'drum', name = 'Titan Two-Speed', price = 1300, strength = 2.6, speed = 2.8, line = 500, stick = 1.03, cast = 0.85,
    turn = 0.85, tone = 0.6, desc = 'Half a kilometre of line and a lever drag as smooth as oil. Two kilos of it.' },
}

-- pack: how many come in one purchase; rate: how keen the fish are on it (the bite wait is divided by it);
-- likes: species id -> how much likelier that fish bites on it; others: the rest's share (a lure: predators only).
-- durable: lost only with the line (a lure), not on each bite. lure: fished by winding it in, no float (tackle.lua:
-- the strikes come while it moves). bottom: a lead takes it to the bottom, no float; deep: the species that like it
-- most in deep water.
M.BAITS = {
  { id = 'none', name = 'Bare hook', price = 0, pack = 0, rate = 0.5, likes = {}, others = 1,
    desc = 'Nothing on the hook. Something might still bite.' },
  { id = 'worm', name = 'Earthworms', price = 6, pack = 10, rate = 1.0, others = 0.8,
    likes = { roach = 1.6, perch = 1.6, bream = 1.5, tench = 1.7, chub = 1.4, btrout = 1.4, rtrout = 1.3,
      grayling = 1.8, flounder = 1.8, cod = 1.3, wels = 1.2 },
    desc = 'Every fish eats worms. Best for perch, bream, tench and flatfish.' },
  { id = 'bread', name = 'Bread', price = 4, pack = 12, rate = 1.1, others = 0.4,
    likes = { carp = 2.6, bream = 2.0, roach = 1.8, tench = 1.6, chub = 1.8, mullet = 3.0, bream_s = 1.4 },
    desc = 'Carp and mullet love it. Predators ignore it.' },
  { id = 'spinner', name = 'Spinner lure', price = 18, pack = 1, rate = 0.9, others = 0.25, durable = true, lure = true,
    likes = { pike = 3.0, perch = 2.0, zander = 2.4, rtrout = 2.0, btrout = 2.0, salmon = 3.0, bass = 2.8,
      mackerel = 2.6, garfish = 2.4, pollock = 2.2 },
    desc = 'A flashing lure for predators. You only lose it if the line breaks.' },
  { id = 'shrimp', name = 'Shrimp', price = 10, pack = 8, rate = 1.1, others = 0.7,
    likes = { bass = 1.8, bream_s = 2.2, cod = 2.0, conger = 2.4, flounder = 1.6, pollock = 1.5, mullet = 1.2,
      wels = 1.6 },
    desc = 'Sea bait: bream, cod, bass and conger come for it.' },
  { id = 'sinker', name = 'Bottom rig', price = 14, pack = 6, rate = 0.9, others = 0.45, bottom = true,
    likes = { cod = 2.8, wels = 2.6, conger = 2.8, pollock = 2.2, flounder = 1.8, bream = 1.3, tench = 1.3, carp = 1.2,
      mackerel = 0.15, garfish = 0.1, mullet = 0.3 },
    deep = { cod = true, wels = true, conger = true, pollock = true },
    desc = 'A lead and a strip of fish on the bottom, no float. Cod, wels, conger, pollock: the deeper, the better.' },
  -- (not sold: caught in a minnow trap, camp.lua / forage.lua)
  { id = 'minnow', name = 'Live minnows', price = 0, pack = 0, rate = 1.2, others = 0.3,
    likes = { pike = 3.4, zander = 3.0, perch = 2.6, bass = 2.8, wels = 2.0, salmon = 1.6, btrout = 1.8, rtrout = 1.5,
      cod = 1.8, pollock = 1.8, conger = 1.6 },
    desc = 'Small live fish from your minnow trap. Pike, zander, perch and bass can\'t resist them.' },
}

-- The cooler, one of these (its level): cap: kg it holds (fish and ice); maxFish: kg of the largest fish that goes in
-- (a bigger one is carried loose); mass: kg empty (its physical weight: that and what's in it); temp: °C it keeps on
-- ice (nil: no ice, always the air's); warmS: s for it to warm two thirds of the way to the air once the ice is gone
-- (its insulation; containers.lua). freshness.lua spoils a catch slower the colder.
M.COOLERS = {
  { level = 1, name = 'Bucket', cap = 10, maxFish = 3, mass = 1.0, price = 0 },
  { level = 2, name = 'Cool box', cap = 25, maxFish = 8, mass = 4.0, price = 90, temp = 5, warmS = 5400 },
  { level = 3, name = 'Big cooler', cap = 60, maxFish = 20, mass = 7.0, price = 340, temp = 1, warmS = 9000 },
}

-- The other places a catch is kept, each a physical thing bought once (containers.lua has their rules): cap, maxFish,
-- mass and temp as for the coolers; alive: a live fish stays alive in it (its time out of the water stops), always
-- (true) or only while it's in the water ('wet').
M.BOXES = {
  { id = 'keepnet', name = 'Keepnet', cap = 30, maxFish = 10, mass = 1.5, price = 45, alive = 'wet',
    desc = 'A long net you set in the water at the bank: fish in it stay alive while you fish on. Take them out by '
      .. 'hand.' },
  { id = 'livewell', name = 'Livewell', cap = 15, maxFish = 6, mass = 18, price = 380, alive = true,
    desc = 'An aerated tank of water for a pickup bed: fish stay alive in it while you drive to the market.' },
  { id = 'freezer', name = 'Chest freezer', cap = 150, maxFish = 40, mass = 45, price = 950, temp = -18,
    desc = 'Heavy: put it in a pickup bed or leave it somewhere. Nothing in it ever spoils.' },
}

-- A bag of ice: put in a cool box or a big cooler, it holds it at its temperature until it melts (containers.lua).
M.ICE = { name = 'Bag of ice', price = 5, kg = 2.5,
  desc = 'Put it in the cool box or the big cooler to keep the catch cold. Melts faster the hotter it is.' }

M.START_MONEY = 40
M.START_BAITS = { worm = 10 }

local byId = { rod = {}, reel = {}, bait = {}, box = {} }
for _, r in ipairs(M.RODS) do byId.rod[r.id] = r end
for _, r in ipairs(M.REELS) do byId.reel[r.id] = r end
for _, b in ipairs(M.BAITS) do byId.bait[b.id] = b end
for _, b in ipairs(M.BOXES) do byId.box[b.id] = b end

function M.rod(id) return byId.rod[id] end
function M.reel(id) return byId.reel[id] end

-- A rod and a reel together, as a fight and a cast have them: { strength, cast, give, speed, line, stick, turn, tone, weak }:
-- as strong as the weaker of the two (weak: 'rod', 'reel', or nil: a match).
function M.setup(rod, reel)
  return { rod = rod, reel = reel, strength = math.min(rod.strength, reel.strength), cast = rod.cast * reel.cast, give = rod.give,
    speed = reel.speed, line = reel.line, stick = reel.stick, turn = reel.turn, tone = reel.tone,
    weak = rod.strength < reel.strength and 'rod' or reel.strength < rod.strength and 'reel' or nil }
end

-- The heaviest fish (kg, a round number) tackle this strong holds: an ordinary fight. Twice that takes patience and line.
function M.holdsKg(strength)
  local kg = fight.holds(strength)
  local step = kg < 5 and 0.5 or kg < 20 and 1 or 5
  return math.floor(kg / step + 0.5) * step
end
function M.bait(id) return byId.bait[id] end
function M.box(id) return byId.box[id] end

-- How likely a species bites on a bait, against its plain share (species.pick multiplies the weights by it).
function M.baitFactor(bait, speciesId, junk)
  if junk or not bait then return 1 end
  return bait.likes[speciesId] or bait.others or 1
end

return M
