-- The tackle shop: rods, baits, coolers, the other containers and ice, what they cost and what they do. Pure data (and
-- three lookups).
local M = {}

-- cast: the longest cast (m); strength: the line's breaking strength (fight.lua's tension is pull / strength); reel:
-- how fast the reel brings line in (m/s); line: what the spool holds (m); id: its models,
-- art/shapes/beamngFishing/rod_<id>_*.dae.
M.RODS = {
  { id = 'starter', name = 'Willow Starter', price = 0, cast = 24, strength = 1.0, reel = 2.2, line = 50,
    desc = 'A bamboo rod in four pieces and a cheap reel. Fine for roach and perch; a big carp will test it.' },
  { id = 'carbon', name = 'Carbon Pro', price = 260, cast = 34, strength = 1.45, reel = 2.7, line = 80,
    desc = 'Telescopic: folds to 68 cm. Light, long-casting, quick to reel: pike and salmon stop being a gamble.' },
  { id = 'deepsea', name = 'Deep Sea Master', price = 950, cast = 42, strength = 2.1, reel = 2.5, line = 150,
    desc = 'A heavy one-piece boat rod with a brass reel. Made for catfish, conger and cod.' },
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

local byId = { rod = {}, bait = {}, box = {} }
for _, r in ipairs(M.RODS) do byId.rod[r.id] = r end
for _, b in ipairs(M.BAITS) do byId.bait[b.id] = b end
for _, b in ipairs(M.BOXES) do byId.box[b.id] = b end

function M.rod(id) return byId.rod[id] end
function M.bait(id) return byId.bait[id] end
function M.box(id) return byId.box[id] end

-- How likely a species bites on a bait, against its plain share (species.pick multiplies the weights by it).
function M.baitFactor(bait, speciesId, junk)
  if junk or not bait then return 1 end
  return bait.likes[speciesId] or bait.others or 1
end

return M
