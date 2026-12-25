-- The player's fishing life, kept in the user folder (PATH): money, the rods owned and the one in hand, the reel on each
-- (p.mounted: another than it came with) and those in the bag (p.reels: how many), baits, the cooler and what is in it, the other containers (keepnet, livewell, freezer) and theirs, bags of ice, the journal
-- (each species: how many, the heaviest, a golden one found, its trophies) and the totals.
-- The cooler's catch is p.cooler; its ice and temperature p.boxes.cooler; the other containers p.boxes[kind] =
-- { owned, items } (containers.lua has their rules). What's packed in the cars is p.cars (stow.lua), the goals reached
-- p.goals (goals.lua), the fishing events p.events (events.lua). Everything but load / save is pure (tests/test_profile.lua,
-- tests/test_containers.lua).
local M = {}
local gear = require('beamngFishing/gear')
local freshness = require('beamngFishing/freshness')
local containers = require('beamngFishing/containers')
local stow = require('beamngFishing/stow')
local goals = require('beamngFishing/goals')
local hearth = require('beamngFishing/hearth')
local pockets = require('beamngFishing/pockets')

M.PATH = '/settings/beamngFishing/profile.json'
M.FORMAT = 3
M.FREEZER_REFUND = 1200     -- $ back for a saved chest-freezer cooler (level 4 before format 3): 1800 less the big
                            -- cooler's 600 (the freezer is a thing of its own now)
M.RECENT = 30           -- the recent catches kept for the journal's list
M.SLOTS = 8             -- the hotbar's slots (keys 1..8): what you have, as games keep it (syncHotbar)

local function emptyHotbar()
  local out = {}
  for i = 1, M.SLOTS do out[i] = false end
  return out
end

local function gearExists(kind, id)
  if kind == 'rod' then return gear.rod(id) ~= nil end          -- (a reel goes on a rod, not on the hotbar)
  if kind == 'bait' then return gear.bait(id) ~= nil end
  if kind == 'camp' then return require('beamngFishing/camp').gear(id) ~= nil end
  return kind == 'ice' or kind == 'packed'
end

local function newBoxes()
  local b = { cooler = { ice = 0 } }
  for _, kind in ipairs(containers.KINDS) do
    if kind ~= 'cooler' then b[kind] = { owned = false, items = {} } end
  end
  return b
end

function M.new()
  local baits = {}
  for id, n in pairs(gear.START_BAITS) do baits[id] = n end
  local p = { format = M.FORMAT, money = gear.START_MONEY, rods = { starter = true }, rod = 'starter', baits = baits,
    reels = {}, mounted = {},
    hotbar = emptyHotbar(), had = {}, places = {}, drag = {},
    bait = 'worm', coolerLevel = 1, cooler = {}, boxes = newBoxes(), ice = 0, journal = {}, recent = {}, dropped = {},
    dropSeq = 0, camp = {}, pack = {}, market = {}, cars = {}, goals = { done = {}, n = {} }, totals = { fish = 0, kg = 0, junk = 0, lost = 0, earned = 0, gold = 0, trophy = 0 } }
  M.syncHotbar(p)
  return p
end

local function catches(list)
  local out = {}
  for _, c in ipairs(type(list) == 'table' and list or {}) do
    if type(c) == 'table' and type(c.id) == 'string' then out[#out + 1] = freshness.normalize(c) end
  end
  return out
end

-- Fill in what an older or damaged file lacks; drop what no longer exists.
function M.normalize(p)
  local fresh = M.new()
  if type(p) ~= 'table' then return fresh end
  local old = tonumber(p.format) or 1
  p.money = tonumber(p.money) or fresh.money
  p.coolerLevel = tonumber(p.coolerLevel) or 1
  for k, v in pairs(fresh) do
    if type(p[k]) ~= type(v) then p[k] = v end
  end
  for k, v in pairs(fresh.totals) do p.totals[k] = tonumber(p.totals[k]) or v end
  p.format = M.FORMAT
  p.money = math.max(0, math.floor(tonumber(p.money) or 0))
  p.ice = math.max(0, math.floor(tonumber(p.ice) or 0))
  M.returnDropped(p)                                   -- (a new session: what lay about is back in the bag)
  if not next(p.rods) then p.rods.starter = true end
  if not (gear.rod(p.rod) and p.rods[p.rod]) then p.rod = 'starter' end
  if not gear.bait(p.bait) then p.bait = 'none' end
  for id, n in pairs(p.reels) do                       -- (reels in the bag; the one on each rod: known ones)
    n = math.floor(tonumber(n) or 0)
    p.reels[id] = gear.reel(id) and n > 0 and n or nil
  end
  for rod, reel in pairs(p.mounted) do
    if not (gear.rod(rod) and gear.reel(reel)) then p.mounted[rod] = nil end
  end
  -- the chest freezer was the cooler's 4th level: the big cooler now, the difference paid back, the catch kept (as
  -- cold as it was, warming from there)
  if old < 3 and p.coolerLevel == 4 then
    p.coolerLevel = 3
    p.money = p.money + M.FREEZER_REFUND
    p.boxes.cooler = { ice = 0, temp = gear.box('freezer').temp }
  end
  p.coolerLevel = math.max(1, math.min(#gear.COOLERS, math.floor(tonumber(p.coolerLevel) or 1)))
  p.cooler = catches(p.cooler)
  p.boxes.cooler = containers.normalize(p.boxes.cooler)
  for _, kind in ipairs(containers.KINDS) do
    if kind ~= 'cooler' then
      local b = type(p.boxes[kind]) == 'table' and p.boxes[kind] or {}
      p.boxes[kind] = { owned = b.owned == true, items = catches(b.items) }
    end
  end
  stow.normalize(p)
  pockets.normalize(p)
  require('beamngFishing/tray').normalize(p)
  goals.normalize(p)
  hearth.normalize(p)
  require('beamngFishing/events').normalize(p)
  local hotbar = {}                                    -- (8 slots: an item that exists, or false)
  for i = 1, M.SLOTS do
    local s = p.hotbar[i]
    hotbar[i] = type(s) == 'table' and gearExists(s.kind, s.id) and { kind = s.kind, id = s.id } or false
  end
  p.hotbar = hotbar
  for key, n in pairs(p.places) do
    if not (type(key) == 'string' and tonumber(n) and n >= 1 and n <= M.SLOTS) then p.places[key] = nil end
  end
  M.syncHotbar(p)                                      -- (an old layout's places kept for what you have)
  for id, v in pairs(p.drag) do                        -- (each rod's drag: a number, for a rod that exists)
    if not (gear.rod(id) and tonumber(v)) then p.drag[id] = nil else p.drag[id] = tonumber(v) end
  end
  return p
end

-- The reel on a rod (its id; nil: on the one in hand): the one put on it, else the one it came with.
function M.reelOn(p, rodId)
  local rod = gear.rod(rodId or p.rod)
  return p.mounted[rod.id] or rod.comes
end

-- The tackle on a rod (nil: the one in hand): gear.setup of it and its reel.
function M.setup(p, rodId)
  return gear.setup(gear.rod(rodId or p.rod), gear.reel(M.reelOn(p, rodId)))
end

-- A reel from the bag onto a rod of yours (nil: the one in hand), the one that was on it into the bag: true and its id, or
-- false and why.
function M.mountReel(p, reelId, rodId)
  rodId = rodId or p.rod
  if not (gear.rod(rodId) and p.rods[rodId]) then return false, 'Rod not in the backpack' end
  if not gear.reel(reelId) or (p.reels[reelId] or 0) <= 0 then return false, 'Reel not in the backpack' end
  local was = M.reelOn(p, rodId)
  if was == reelId then return false, 'Same reel already on the rod' end
  p.reels[reelId] = p.reels[reelId] > 1 and p.reels[reelId] - 1 or nil
  p.reels[was] = (p.reels[was] or 0) + 1
  p.mounted[rodId] = reelId
  return true, was
end

-- The drag the player set on a rod's reel (fight.lua's units), or nil: never set.
function M.dragOf(p, rodId) return tonumber(p.drag[rodId]) end
function M.setDrag(p, rodId, v) if gear.rod(rodId) then p.drag[rodId] = tonumber(v) end end

-- Whether an item is in the bag now, to go on the hotbar: a rod you own, a bait with some left (the bare hook always),
-- camp gear, ice; or a fish or a container in the backpack (pockets.lua).
local function has(p, kind, id)
  if kind == 'rod' then return p.rods[id] == true end
  if kind == 'bait' then return id == 'none' or (tonumber(p.baits[id]) or 0) > 0 end
  if kind == 'camp' then return (tonumber(p.camp and p.camp[id]) or 0) > 0 end
  if kind == 'ice' then return (tonumber(p.ice) or 0) > 0 end
  return kind == 'packed' and pockets.get(p, id) ~= nil
end

-- The slot of what's in your hands (core.lua's M.home; nil: none): nothing else goes there by itself meanwhile.
local kept = nil
function M.keepSlot(n) kept = tonumber(n) end

-- The hotbar kept to what you have, as Minecraft, Rust or Valheim keep theirs: what runs out or leaves the bag (set
-- down, used up) leaves its slot empty, and what is newly in the bag goes to the slot it had last (p.places: a jack
-- taken off the car is where you left it), else to the first empty one (rods first, the bare hook last). What you took
-- off the bar yourself stays off while you have it (p.had: what the bag held last time). True if the bar changed.
function M.syncHotbar(p)
  local changed = false
  p.places = type(p.places) == 'table' and p.places or {}
  for i = 1, M.SLOTS do
    local s = p.hotbar[i]
    if s and not has(p, s.kind, s.id) then
      if not (s.kind == 'packed' and s.id:match('^[fk]%d+$')) then p.places[s.kind .. ':' .. s.id] = i end   -- (a fish has no name of its own)
      p.hotbar[i], changed = false, true
    end
  end
  local had, now = type(p.had) == 'table' and p.had or {}, { camp = true }
  local function consider(kind, id)
    if not has(p, kind, id) then return end
    local key = kind .. ':' .. id
    now[key] = true
    if had[key] or M.slotOf(p, kind, id) then return end
    if (kind == 'camp' or kind == 'ice') and not had.camp then return end    -- (a save from before they went there by themselves)
    local to = p.places[key]
    if to and (p.hotbar[to] or to == kept) then to = nil end
    for i = 1, to and 0 or M.SLOTS do if not (to or p.hotbar[i] or i == kept) then to = i end end
    if to then p.hotbar[to], p.places[key], changed = { kind = kind, id = id }, nil, true end
  end
  for _, r in ipairs(gear.RODS) do consider('rod', r.id) end
  for _, b in ipairs(gear.BAITS) do if b.id ~= 'none' then consider('bait', b.id) end end
  consider('bait', 'none')
  for _, e in ipairs(p.pack or {}) do consider('packed', e.id) end
  for _, g in ipairs(require('beamngFishing/camp').GEAR) do consider('camp', g.id) end
  consider('ice', 'ice')
  p.had = now
  return changed
end

-- Lay out the hotbar: slot n gets the item (kind, id), or is emptied (kind nil). An item already in another slot moves
-- (that slot takes what n had: a swap); else what n had goes to the first empty one, or off the bar (it's in the bag
-- still). Returns true, or false and why.
function M.setSlot(p, n, kind, id)
  n = tonumber(n)
  if not (n and n >= 1 and n <= M.SLOTS and n == math.floor(n)) then return false, 'No such slot' end
  if not kind then p.hotbar[n] = false return true end
  local from = M.slotOf(p, kind, id)
  if from then p.hotbar[n], p.hotbar[from] = p.hotbar[from], p.hotbar[n] return true end
  if not gearExists(kind, id) then return false, 'No such item' end
  if not has(p, kind, id) then return false, 'Not in the backpack' end
  local was = p.hotbar[n]
  p.hotbar[n] = { kind = kind, id = id }
  for i = 1, was and M.SLOTS or 0 do
    if not p.hotbar[i] then p.hotbar[i] = was break end
  end
  return true
end

-- The slot holding an item, or nil.
function M.slotOf(p, kind, id)
  for i = 1, M.SLOTS do
    local s = p.hotbar[i]
    if s and s.kind == kind and s.id == id then return i end
  end
end

-- Gear set down in the world (dropped from the bag, or bought on foot and not picked up yet): p.dropped, records
-- { key, kind 'rod' | 'reel' | 'bait' | 'ice', id, count, reel (a rod's: the one on it) }. Not in the bag until taken; what still lies about when the game
-- ends comes back to the bag on the next load (a bag of ice too: p.ice, the bags you have).
local function record(p, kind, id, count)
  p.dropSeq = (tonumber(p.dropSeq) or 0) + 1
  local rec = { key = p.dropSeq, kind = kind, id = id, count = count, reel = kind == 'rod' and M.reelOn(p, id) or nil }
  p.dropped[#p.dropped + 1] = rec
  return rec
end
M.record = record             -- (camp.lua's gear set down: kind 'camp')

local function lying(p, kind, id)
  for _, rec in ipairs(p.dropped) do
    if rec.kind == kind and rec.id == id then return rec end
  end
end

local function apply(p, rec)
  if rec.kind == 'rod' and gear.rod(rec.id) then
    p.rods[rec.id] = true
  elseif rec.kind == 'reel' and gear.reel(rec.id) then
    p.reels[rec.id] = (tonumber(p.reels[rec.id]) or 0) + 1
  elseif rec.kind == 'bait' and gear.bait(rec.id) then
    p.baits[rec.id] = (p.baits[rec.id] or 0) + (tonumber(rec.count) or 0)
  elseif rec.kind == 'ice' then
    p.ice = (tonumber(p.ice) or 0) + (tonumber(rec.count) or 1)
  elseif require('beamngFishing/camp').keeps(rec) then           -- (a thing with a state of its own: itself, in the backpack)
    require('beamngFishing/pockets').keep(p, rec)
  elseif rec.kind == 'camp' and type(rec.id) == 'string' then   -- (camp.lua's gear; a trap brings its minnows)
    p.camp = type(p.camp) == 'table' and p.camp or {}
    p.camp[rec.id] = (tonumber(p.camp[rec.id]) or 0) + 1
    local n = math.floor(tonumber(rec.minnows) or 0)
    if n > 0 and gear.bait('minnow') then p.baits.minnow = (p.baits.minnow or 0) + n end
    -- (a fire bowl: the wood still in it, whole bundles; the fish on its grate back in the cooler. A tent comes down)
    if rec.id == 'fire' then
      local wood = math.floor((tonumber(rec.fuel) or 0) / hearth.LOG_S + 0.3)
      if wood > 0 then p.camp.wood = (tonumber(p.camp.wood) or 0) + wood end
      local g = type(rec.grill) == 'table' and rec.grill.c
      if type(g) == 'table' and type(g.id) == 'string' and type(p.cooler) == 'table' then p.cooler[#p.cooler + 1] = g end
    end
    rec.up, rec.fuel, rec.lit, rec.since, rec.grill = nil, nil, nil, nil, nil
  end
end

-- Set down a rod (not the last one: no fishing without), a bait's whole stack or a bag of ice: its record, or nil and
-- why.
function M.drop(p, kind, id, n)
  if kind == 'rod' then
    if not p.rods[id] then return nil, 'Not yours' end
    local other
    for _, r in ipairs(gear.RODS) do
      if r.id ~= id and p.rods[r.id] and not other then other = r.id end
    end
    if not other then return nil, "Can't put down your last rod" end
    p.rods[id] = nil
    if p.rod == id then p.rod = other end
    return record(p, 'rod', id)
  elseif kind == 'reel' then
    if (p.reels[id] or 0) <= 0 then return nil, 'Not in the backpack' end
    p.reels[id] = p.reels[id] > 1 and p.reels[id] - 1 or nil
    return record(p, 'reel', id)
  elseif kind == 'bait' then
    local all = p.baits[id] or 0
    if id == 'none' or all <= 0 then return nil, 'Nothing to drop' end
    n = math.max(1, math.min(all, math.floor(tonumber(n) or all)))
    p.baits[id] = all - n
    return record(p, 'bait', id, n)
  elseif kind == 'ice' then
    if (p.ice or 0) <= 0 then return nil, 'No ice in the backpack' end
    p.ice = p.ice - 1
    return record(p, 'ice', 'ice', 1)
  end
  return nil, 'Nothing to drop'
end

-- Things that lie in the world and are nobody's yet (trip/world.lua's finds): key -> record. Taken as dropped gear is; never saved, never given back by itself.
M.finds = {}

-- Pick up the dropped gear with that key: into the bag. Returns its record, or nil (not lying about).
function M.take(p, key)
  local found = key and M.finds[key]
  if found then
    M.finds[key] = nil
    found.key, found.find = nil, nil
    apply(p, found)
    if found.kind == 'bait' and M.bait(p).id == 'none' then p.bait = found.id end
    return found
  end
  for i, rec in ipairs(p.dropped) do
    if rec.key == key then
      table.remove(p.dropped, i)
      apply(p, rec)
      if rec.kind == 'bait' and M.bait(p).id == 'none' then p.bait = rec.id end   -- (a bare hook: baited)
      return rec
    end
  end
end

-- Everything lying about back in the bag (its things in the world are gone: a new session, the level left).
-- A record gone for good (a log burnt): not back in the bag.
function M.forget(p, key)
  local found = key and M.finds[key]
  if found then M.finds[key] = nil return found end
  for i, rec in ipairs(p.dropped) do
    if rec.key == key then return table.remove(p.dropped, i) end
  end
end

function M.returnDropped(p)
  for _, rec in ipairs(p.dropped) do
    if type(rec) == 'table' then apply(p, rec) end
  end
  p.dropped = {}
end

-- The containers (kind: 'cooler', 'keepnet', 'livewell', 'freezer'): its rules (containers.spec), its catch (the
-- cooler's is p.cooler), its state (ice, temperature), whether it's yours, the kg in it and what it weighs.
function M.boxSpec(p, kind) return containers.spec(kind, p.coolerLevel) end
function M.contents(p, kind)
  if kind == nil or kind == 'cooler' then return p.cooler end
  return p.boxes[kind] and p.boxes[kind].items or {}
end
function M.boxState(p, kind) return p.boxes[kind or 'cooler'] end
function M.owns(p, kind)
  return kind == nil or kind == 'cooler' or (p.boxes[kind] ~= nil and p.boxes[kind].owned == true)
end
function M.boxLoad(p, kind)
  kind = kind or 'cooler'
  return containers.load(M.contents(p, kind), kind == 'cooler' and p.boxes.cooler or nil)
end
function M.boxMass(p, kind)
  kind = kind or 'cooler'
  return containers.mass(M.boxSpec(p, kind), M.contents(p, kind), kind == 'cooler' and p.boxes.cooler or nil)
    + (kind == 'cooler' and require('beamngFishing/tray').kg(p) or 0)
end

function M.capacity(p) return gear.COOLERS[p.coolerLevel].cap end                       -- (kg)
function M.coolerFull(p) return M.boxLoad(p, 'cooler') >= M.capacity(p) - 1e-9 end
function M.rod(p) return gear.rod(p.rod) end

-- The bait on the hook now: the selected one while there is some, else the bare hook.
function M.bait(p)
  local b = gear.bait(p.bait)
  if b and (b.id == 'none' or (p.baits[b.id] or 0) > 0) then return b end
  return gear.bait('none')
end

-- A bait used up (a bite taken, or a lure lost with the line). Returns what was used.
function M.useBait(p, lost)
  local b = M.bait(p)
  if b.id == 'none' or (b.durable and not lost) then return b end
  p.baits[b.id] = math.max(0, (p.baits[b.id] or 0) - 1)
  return b
end

-- A catch: c = { id, name, kg, gold, trophy, junk, value, tier, time, place, water }: recorded in the journal and the
-- totals (recordCatch: { new (the first of its species), best (heavier than any before) }), and kept (storeCatch)
-- when it goes in the cooler.
function M.recordCatch(p, c)
  local out = { new = false, best = false }
  local j = p.journal[c.id]
  if not j then
    j = { count = 0, bestKg = 0, gold = false, first = c.time }
    p.journal[c.id] = j
    out.new = not c.junk
  end
  j.count = j.count + 1
  if c.kg > (j.bestKg or 0) then
    out.best = j.count > 1 and not c.junk
    j.bestKg = c.kg
    j.bestPlace = c.place
  end
  if c.gold then j.gold, p.totals.gold = true, p.totals.gold + 1 end
  if c.trophy and not c.junk then
    j.trophies, p.totals.trophy = (tonumber(j.trophies) or 0) + 1, p.totals.trophy + 1
  end
  if c.junk then p.totals.junk = p.totals.junk + 1
  else p.totals.fish, p.totals.kg = p.totals.fish + 1, p.totals.kg + c.kg end
  table.insert(p.recent, 1, c)
  while #p.recent > M.RECENT do table.remove(p.recent) end
  return out
end

-- Into a container (kind; nil: the cooler), a fish put on its physical thing (items.lua): true, or false and why:
-- 'big' (bigger than its largest fish), 'full', 'none' (not yours). force: in whatever its size (no physical fish to
-- carry loose instead).
function M.storeCatch(p, c, kind, force)
  kind = kind or 'cooler'
  if not M.owns(p, kind) then return false, 'none' end
  local list = M.contents(p, kind)
  if not force then
    local ok, why = containers.fits(M.boxSpec(p, kind), list, kind == 'cooler' and p.boxes.cooler or nil, c)
    if not ok then return false, why end
  end
  if kind == 'freezer' then c.alive = 0 end            -- (frozen: no longer alive)
  list[#list + 1] = c
  return true
end

-- Take a catch out of a container by hand (the i-th; nil: the last one put in): its record, or nil.
function M.takeOut(p, kind, i)
  local list = M.contents(p, kind)
  i = tonumber(i) or #list
  local c = list[i]
  if c then table.remove(list, i) end
  return c
end

-- A bag of ice put into a container (kind; nil: the cooler). key: the bag lying in the world (its p.dropped record
-- goes with it); nil: one of the bags you have (p.ice). True, or false and why: 'noice' (it can't take ice), 'full',
-- 'none' (no bag).
function M.addIce(p, kind, key)
  kind = kind or 'cooler'
  if kind ~= 'cooler' then return false, 'noice' end
  local at
  if key ~= nil then
    for i, rec in ipairs(p.dropped) do if rec.key == key and rec.kind == 'ice' then at = i end end
  elseif (p.ice or 0) <= 0 then
    return false, 'none'
  end
  local ok, why = containers.addIce(M.boxSpec(p, 'cooler'), p.cooler, p.boxes.cooler, gear.ICE.kg)
  if not ok then return false, why end
  if at then table.remove(p.dropped, at) elseif key == nil then p.ice = p.ice - 1 end
  return true
end

-- Why a fish (its record c) or a bag of ice, let go of over a container of kind, wouldn't go in (storeCatch's and addIce's word); nil: it would.
function M.wontHold(p, kind, what, c)
  if what == 'ice' then
    if kind ~= 'cooler' then return 'noice' end
    local box = {}
    for k, v in pairs(p.boxes.cooler) do box[k] = v end  -- (tried on a copy)
    local ok, why = containers.addIce(M.boxSpec(p, 'cooler'), p.cooler, box, gear.ICE.kg)
    return not ok and (why or 'full') or nil
  end
  if not M.owns(p, kind) then return 'none' end
  local ok, why = containers.fits(M.boxSpec(p, kind), M.contents(p, kind), kind == 'cooler' and p.boxes.cooler or nil, c)
  return not ok and (why or 'full') or nil
end

-- Both at once (no physical fish: straight into the cooler).
function M.addCatch(p, c)
  local out = M.recordCatch(p, c)
  out.stored = M.storeCatch(p, c)
  return out
end

function M.lost(p) p.totals.lost = p.totals.lost + 1 end

-- dt seconds pass for everything in the containers, the air at air (°C): the cooler's ice melts and it chills or
-- warms, the catch spoils as cold as it's kept, or stays alive (containers.age). wet: kind -> true for a container in
-- the water (the keepnet).
function M.age(p, dt, air, wet)
  for _, kind in ipairs(containers.KINDS) do
    local list = M.contents(p, kind)
    if #list > 0 or kind == 'cooler' then
      containers.age(M.boxSpec(p, kind), M.boxState(p, kind), list, dt, air, wet and wet[kind])
    end
  end
end

-- Money made selling: a catch sold from a container (sell), or a loose fish handed over at a stall.
function M.earn(p, v)
  v = math.max(0, math.floor(tonumber(v) or 0))
  p.money = p.money + v
  p.totals.earned = p.totals.earned + v
  return v
end

-- Sell the i-th catch (1-based) in a container (kind; nil: the cooler): the money it made (price: what the market
-- pays, else as fresh as it still is), or nil.
function M.sell(p, i, kind, price)
  local list = M.contents(p, kind)
  local c = list[i]
  if not c then return nil end
  table.remove(list, i)
  return M.earn(p, price or freshness.price(c))
end

-- Sell everything in a container (kind; nil: the cooler; golden ones too unless keepGold): the money made and how many
-- went.
function M.sellAll(p, keepGold, kind)
  local total, n, keep = 0, 0, {}
  for _, c in ipairs(M.contents(p, kind)) do
    if keepGold and c.gold then keep[#keep + 1] = c
    else total, n = total + freshness.price(c), n + 1 end
  end
  if kind == nil or kind == 'cooler' then p.cooler = keep
  elseif p.boxes[kind] then p.boxes[kind].items = keep end
  p.money = p.money + total
  p.totals.earned = p.totals.earned + total
  return total, n
end

-- Buy: kind 'rod' | 'reel' | 'bait' | 'cooler' | 'box' | 'ice', id (a cooler: its level; a box: keepnet, livewell, freezer).
-- toWorld: a rod, a bait pack or a bag of ice is set down in the world (bought on foot: picked up with take) instead
-- of going in the bag (a box is yours either way: core.lua sets it down). Returns true (and the record of what was set
-- down), or false and why.
function M.buy(p, kind, id, toWorld)
  local price, give
  if kind == 'rod' then
    local r = gear.rod(id)
    if not r then return false, 'No such rod' end
    if p.rods[id] or lying(p, 'rod', id) then return false, 'Already owned' end
    price, give = r.price, function()
      p.mounted[id] = nil                              -- (with the reel it's sold with)
      if toWorld then return record(p, 'rod', id) end
      p.rods[id] = true
      p.rod = id
    end
  elseif kind == 'reel' then
    local r = gear.reel(id)
    if not r or r.price <= 0 then return false, 'Not for sale' end
    price, give = r.price, function()
      if toWorld then return record(p, 'reel', id) end
      p.reels[id] = (p.reels[id] or 0) + 1
    end
  elseif kind == 'bait' then
    local b = gear.bait(id)
    if not b or b.pack <= 0 then return false, 'Not for sale' end
    price, give = b.price, function()
      if toWorld then return record(p, 'bait', id, b.pack) end
      p.baits[id] = (p.baits[id] or 0) + b.pack
      p.bait = id
    end
  elseif kind == 'cooler' then
    local lvl = tonumber(id)
    local c = lvl and gear.COOLERS[lvl]
    if not c then return false, 'No such cooler' end
    if lvl ~= p.coolerLevel + 1 then return false, lvl <= p.coolerLevel and 'Already owned' or 'Buy the smaller one first' end
    price, give = c.price, function() p.coolerLevel = lvl end
  elseif kind == 'box' then
    local b = gear.box(id)
    if not b then return false, 'Not for sale' end
    if M.owns(p, id) then return false, 'Already owned' end
    price, give = b.price, function() p.boxes[id].owned = true end
  elseif kind == 'ice' then
    price, give = gear.ICE.price, function()
      if toWorld then return record(p, 'ice', 'ice', 1) end
      p.ice = (p.ice or 0) + 1
    end
  else
    return false, 'Not for sale'
  end
  if p.money < price then return false, 'Not enough money' end
  p.money = p.money - price
  return true, give()
end

function M.equipRod(p, id)
  if not (gear.rod(id) and p.rods[id]) then return false end
  p.rod = id
  return true
end

function M.selectBait(p, id)
  local b = gear.bait(id)
  if not b then return false end
  p.bait = id
  return true
end

function M.load()
  local ok, data = pcall(jsonReadFile, M.PATH)
  return M.normalize(ok and data or nil)
end

function M.save(p)
  local ok, err = pcall(jsonWriteFile, M.PATH, p, true)
  if not ok and log then log('W', 'beamngFishing', 'could not save the profile: ' .. tostring(err)) end
  return ok
end

return M
