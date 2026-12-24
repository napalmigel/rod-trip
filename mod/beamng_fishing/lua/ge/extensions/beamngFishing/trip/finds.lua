-- What lies about at a place, and in a wreck's boot (docs/trip/design.md §6): tables of weights by kind of place, asked with seeded numbers. Pure
-- (tests/test_trip_world.lua). A thing is a record as the bag's (profile.lua: { kind, id, count ... }), or a loose unit { kind = 'part', unit, model, cond } the
-- workshop makes a thing of. What this game has no gear for (another area's, not there yet) is left out of the choice.
local director = require('beamngFishing/trip/director')
local M = {}

-- id: a thing of camp.lua's or tripgear.lua's; bait, ice: the bag's own; part: a unit. n: { least, most } of a pack; of, l: what's in a can and how much (litres, a share
-- of the time none: dry)
M.THINGS = {
  beer = { id = 'beer' }, cigar = { id = 'cigar' }, wood = { id = 'wood' }, lantern = { id = 'lantern' }, chair = { id = 'chair' }, trap = { id = 'trap' }, bowl = { id = 'fire' },
  stick = { id = 'rest' }, debender = { id = 'debender' }, worms = { bait = 'worm', n = { 8, 20 } }, bread = { bait = 'bread', n = { 6, 15 } }, ice = { ice = true },
  fuel = { id = 'jerrycan', of = 'fuel', l = { 2, 11 } }, oil = { id = 'jerrycan', of = 'oil', l = { 1, 4 } }, coolant = { id = 'jerrycan', of = 'coolant', l = { 1.5, 5 } }, can = { id = 'jerrycan' },
  triangle = { id = 'triangle' }, hubcap = { id = 'hubcap' }, radio = { id = 'radio' }, copper = { id = 'copper' }, powerbank = { id = 'powerbank', charge = { 0.15, 0.8 } }, mug = { id = 'mug' },
  vest = { id = 'vest' }, childseat = { id = 'childseat' }, roadsign = { id = 'roadsign' }, catalyst = { id = 'catalyst' }, evcable = { id = 'evcable' },
  jack = { id = 'jack' }, wrench = { id = 'unbolter' }, welder = { id = 'stitcher' }, kit = { id = 'kit' }, gasket = { id = 'gasket' }, brush = { id = 'brush' }, reactor = { id = 'reactor' }, panel = { id = 'panel' },
  wheel = { part = { 'wheel_FL', 'wheel_FR' } }, battery = { id = 'carbattery', charge = { 0.1, 0.9 } }, radiator = { part = { 'radiator' } }, seat = { part = { 'seat_FL', 'seat_FR' } }, door = { part = { 'door_FL', 'door_FR' } },
  gearbox = { part = { 'gearbox' } }, engine = { part = { 'engine' } }, light = { part = { 'headlight_L', 'headlight_R' } }, exhaust = { part = { 'exhaust' } },
}

-- By kind of place: weights.
M.TABLES = {
  station = { fuel = 3, oil = 4, coolant = 4, can = 2, beer = 4, cigar = 3, mug = 4, powerbank = 3, worms = 2, ice = 1, kit = 2, battery = 2, hubcap = 2, evcable = 1.5, vest = 1 },
  yard = { wheel = 5, battery = 3, radiator = 3, light = 2, door = 1.5, seat = 1, gearbox = 1, engine = 0.6, exhaust = 1, oil = 3, can = 2, kit = 3, wrench = 1, jack = 1.5, welder = 0.7,
    copper = 2, hubcap = 2, catalyst = 1.2, vest = 2, beer = 2, cigar = 2, radio = 1.5, debender = 0.4, brush = 1, roadsign = 1 },
  barn = { wheel = 3, fuel = 3, can = 2, wood = 3, lantern = 2, beer = 3, cigar = 1, copper = 2, vest = 1.5, roadsign = 1.5, chair = 1, trap = 1, battery = 1.5, radiator = 1, engine = 0.5,
    brush = 1, bread = 1, childseat = 0.6 },
  camp = { wood = 5, beer = 5, cigar = 2, worms = 3, bread = 2, chair = 1.5, lantern = 1, trap = 1, stick = 1.5, ice = 1.5, bowl = 0.5, mug = 3, powerbank = 2.5, coolant = 1, can = 1,
    childseat = 0.5 },
  boot = { can = 2, fuel = 1.5, oil = 2, coolant = 2, jack = 2, wrench = 1, triangle = 2, vest = 2, beer = 3, cigar = 1.5, worms = 1, stick = 1, powerbank = 2.5, mug = 2, kit = 1.5, radio = 0.4,
    lantern = 0.7, chair = 0.6, childseat = 1.2, evcable = 0.5, ice = 0.2 },
  wreck = { hubcap = 5, can = 3, mug = 2.5, beer = 2, vest = 1, wheel = 1, childseat = 0.8, powerbank = 0.8 },     -- (on the ground by a wreck)
}
-- How many: { a chance for each of so many }.
M.MANY = { station = { 0.9, 0.7, 0.5, 0.3 }, yard = { 1, 0.8, 0.6, 0.45, 0.3 }, barn = { 1, 0.7, 0.4, 0.25 }, camp = { 0.8, 0.5, 0.3 }, boot = { 0.8, 0.5, 0.25 }, wreck = { 0.5, 0.2 } }

-- What was going on by a wreck when it was left: a few of those things, set as they'd have stood. when: the states it fits; w: how often; things: { name in THINGS, m ahead of the car's
-- middle, m to its right, which way it faces: 'car', 'away', a number (rad from the car's own way), or what it stands by (another's number in the list) }. side: may be turned over to the left.
-- 'wheel_off': one of the car's own that's gone (or none).
M.SCENES = {
  { id = 'slept', w = 3, when = { abandoned = true, laidup = true, dead = true }, kinds = { ['end'] = true, roadside = true, camp = true, barn = true },      -- somebody lived in it for a while
    things = { { 'chair', -0.4, 3.0, 2 }, { 'bowl', 0.5, 4.3, 'car' }, { 'beer', -0.9, 2.7, 0 }, { 'mug', -0.1, 2.5, 1 }, { 'wood', 1.6, 4.6, 0.6 } } },
  { id = 'wheel', w = 3, when = { stripped = true, abandoned = true, dead = true },                                                                            -- a wheel was being changed
    things = { { 'jack', 1.5, 1.7, 'car' }, { 'wheel_off', 1.0, 2.6, 0.4 }, { 'hubcap', 0.2, 2.1, 0 }, { 'vest', 2.1, 2.3, 1 } } },
  { id = 'thieves', w = 2, when = { stripped = true, abandoned = true, dead = true }, kinds = { lot = true, roadside = true, station = true, yard = true },    -- they were after what's under it, and ran
    things = { { 'catalyst', 0.6, 1.8, 0.9 }, { 'vest', -0.6, 2.4, 2.1 }, { 'mug', -1.4, 1.9, 0 } } },
  { id = 'thrown', w = 3, when = { crashed = true },                                                                                                           -- what a crash throws out
    things = { { 'childseat', 4.6, 1.6, 2.4 }, { 'hubcap', 6.2, -0.8, 0 }, { 'mug', 3.8, 0.4, 1 }, { 'triangle', -14, 0.6, 'away' } } },
  { id = 'waiting', w = 3, when = { dead = true, crashed = true },                                                                                             -- they sat and waited for somebody to come
    things = { { 'chair', -3.6, 1.2, 'away' }, { 'triangle', -13, 0.8, 'away' }, { 'beer', -3.3, 1.8, 0 }, { 'beer', -3.0, 0.7, 0.8 } } },
  { id = 'unplugged', w = 1.2, when = { abandoned = true, laidup = true }, kinds = { lot = true, station = true, yard = true },                                 -- no power, whatever they tried
    things = { { 'evcable', -2.2, 1.9, 0.3 }, { 'powerbank', -1.6, 1.7, 1 }, { 'can', -2.9, 1.8, 0 } } },
}
M.SCENE = 0.38             -- of the wrecks have one

-- What the director is told of a case: what is known (about), this choice's own, and a key of its own (r: the case's dice).
local function case(r, about, more)
  local c = {}
  for k, v in pairs(about or {}) do c[k] = v end
  for k, v in pairs(more) do c[k] = v end
  c.seed = c.seed or 0
  c.key = tostring(c.key or '') .. ':' .. math.floor(r() * 16777216)
  return c
end

-- Is there gear of that name here? gear: { [id] = true ... } (nil: everything).
local function there(e, gear) return e.bait or e.ice or e.part and (not gear or gear.part) or not gear or gear[e.id] end

-- A scene by a wreck: { { thing (a record), ahead, right, turn (rad from the car's way, or { x, y }: toward that place ahead and right) } ... }, its id; or nil. r: dice, state, kind (of place),
-- off: the units it lacks, model; about: what else the director is told ({ seed, key, mem, ... }).
function M.scene(r, state, kind, off, model, gear, about)
  local list, sum, byId = {}, 0, {}
  for _, s in ipairs(M.SCENES) do if s.when[state] and (not s.kinds or s.kinds[kind]) then list[#list + 1], byId[s.id], sum = { id = s.id, w = s.w }, s, sum + s.w end end
  if sum == 0 then return nil end
  list[#list + 1] = { id = 'none', w = sum * (1 - M.SCENE) / M.SCENE }
  local got = director.pick('wreck_scene', list, case(r, about, { kind = kind, state = state, model = model }))
  got = got and byId[got.id]
  if not got then return nil end                         -- ('none')
  local out, side = {}, r() < 0.5 and 1 or -1
  for _, e in ipairs(got.things) do
    local name, thing = e[1], nil
    if name == 'wheel_off' then
      local gone
      for _, u in ipairs(off or {}) do if u:find('^wheel_') then gone = gone or u end end
      if gone and (not gear or gear.part) then thing = { kind = 'part', unit = gone, model = model, cond = math.floor(r(0.4, 0.8) * 100) / 100 } end
    elseif there(M.THINGS[name], gear) then thing = M.make(name, r) end
    if thing and r() < 0.88 then                         -- (now and then one is gone already)
      local w = e[4]
      if w == 'car' then w = { 0, 0 } elseif w == 'away' then w = math.pi
      elseif type(w) == 'number' and w >= 1 and w == math.floor(w) and got.things[w] and got.things[w] ~= e then w = { got.things[w][2], got.things[w][3] * side } end
      out[#out + 1] = { thing = thing, ahead = e[2] + r(-0.15, 0.15), right = (e[3] + r(-0.15, 0.15)) * side, turn = w }
    end
  end
  return #out > 0 and out or nil, got.id
end


-- n things of a place of this kind: r: a source of numbers (wrecks.lua's dice), gear: what there is, model: the car a loose unit is from (fn(r) -> a model's name), share: how.finds.
function M.roll(kind, r, gear, share, model, about)
  local t, out, had = M.TABLES[kind], {}, {}
  if not t then return out end
  local names = {}
  for k in pairs(t) do if M.THINGS[k] and there(M.THINGS[k], gear) then names[#names + 1] = k end end
  table.sort(names)
  for _, chance in ipairs(M.MANY[kind] or {}) do
    if r() < chance * (share or 1) then
      local options = {}
      for i, k in ipairs(names) do options[i] = { id = k, w = t[k] / (1 + 3 * (had[k] or 0)) } end      -- (one more of the same is less likely)
      local got = director.pick('find', options, case(r, about, { table = kind, nth = #out + 1 }))
      local what = got and got.id
      if what then
        had[what] = (had[what] or 0) + 1
        out[#out + 1] = M.make(what, r, model)
      end
    end
  end
  return out
end

-- The record of a thing by its name in THINGS.
function M.make(what, r, model)
  local e = M.THINGS[what]
  if not e then return nil end
  if e.bait then return { kind = 'bait', id = e.bait, count = math.floor(r(e.n[1], e.n[2] + 0.99)) } end
  if e.ice then return { kind = 'ice', id = 'ice', count = 1 } end
  if e.part then
    return { kind = 'part', unit = e.part[1 + math.floor(r() * #e.part)], model = model and model(r) or 'covet', cond = math.floor(r(0.35, 0.95) * 100) / 100 }
  end
  local rec = { kind = 'camp', id = e.id }
  if e.charge then
    rec.charge = math.floor(r(e.charge[1], e.charge[2]) * 100) / 100
    if e.id == 'carbattery' then rec.cond = math.floor(r(0.4, 0.95) * 100) / 100 end
  end
  if e.of then rec.of, rec.l = e.of, math.floor(r(e.l[1], e.l[2]) * 2 + 0.5) / 2 end
  return rec
end

return M
