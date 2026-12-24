-- The small pieces of a car, the ones a tuner knows by heart: ECU, intake, long block, final drive, struts, brakes, tyres, steering wheel, roll cage, spoiler ... What
-- units.lua's big units are made of or what is screwed to the body between them (docs/trip/design.md §3): which there are on a car, what each hangs on, where hands get at it, what
-- else fits there, what comes along with a choice, and what it changes, in one line, from the car's own numbers, never a guess.
-- Pure (tests/test_pieces.lua; on every stock car with the game's own loader: tools/dev/jbeam_offline.py --lua tools/dev/pieces_report.lua), but for the last part: that loads a
-- car's data with other parts in it, as the game itself would.
-- A car or a part from a mod may call its slots anything: known.lua says what those are. What it can't tell either, but where a mod's part has a choice, is a piece all the same, of the group
-- 'other', named in the mod's own words: nothing it offers is out of reach.
--   list(tree, model, gone, bare)   -> the pieces of a car, always in the same order: { id = 'brake_F', kind = 'brake', group, name = 'Front brakes', on = 'susp_F' (its unit; 'wheel_F': the wheels
--                                of that axle; nil: the body), at, bolts, path, part ('' = none), slot = the tree's node, paths = { all its slots }, more = how many others fit }
--   of(list, unit)            only what hangs on that unit ('body': on none)
--   stuck(list, units, id, how)   why it can't be got at now, or nil. how: { lifted, bonnet, cabin } (true: up, open)
--   fits(p), place(list, rec, id), swap(p, part), put(model, tree, p, part)    what goes there; where a loose one goes: { id, parts = { [slot path] = a tree or '' } }, or nil and why
--   along(was, is, p)         what else comes off, goes on with it: two lists of slots
--   numbers(d), does(kind, a, b)   a car's data in numbers; the line that says what changed between two
local units = require('beamngFishing/trip/units')
local known = require('beamngFishing/trip/known')
local M = {}

-- id (with _F and _R for one on either axle), name, group, its slots' names (without the model's; Lua patterns, the first that matches), and
--   at      where hands get at it: 'bonnet' (up or off), 'cabin' (a door open or off, or you sit in it), 'jack' (the car lifted), 'wheel' (that axle's wheels off), 'outside',
--           'bench' (what it hangs on lies on the ground: a long block out of an engine that's in the car, no)
--   bolts   s of the gun
--   kg      what it weighs, if the game gives it no metal of its own
--   add     a car may have none, and one can be put on; the others show only where there is one
--   keep    the car can't go without: it comes out for another one only
--   set     one thing for both sides (skirts), for all wheels' arches (flares)
--   no      ... but not these
-- Left out, though there are slots for them: gauges, shifters, grilles, strut bars, mirrors, trims, pedals, engine mounts, hubs (another hub takes other wheels: units.lua's), bulbs, badges.
M.KINDS = {
  { id = 'ecu', name = 'ECU', group = 'engine', slot = { '^ecu$', '^ecu_v%d', '_ecu$', '_ecu_[iv]%d' }, no = { 'speedlimit' }, at = 'bonnet', bolts = 1.2, kg = 0.7, keep = true },
  { id = 'intake', name = 'Intake', group = 'engine', slot = { '^intake$', '^intake_[iv%d]', '_intake$', '^intake_sohc$', '^turbo$', '^intake_cabov' }, no = { 'vent' }, at = 'bonnet', bolts = 3, kg = 6, keep = true },
  { id = 'manifold', name = 'Exhaust manifold', group = 'engine', slot = { '^headers?$', '^headers?_[ivVn]', 'exhmanifold' }, at = 'bonnet', bolts = 3, kg = 7, keep = true },
  { id = 'block', name = 'Long block', group = 'engine', slot = { 'internals$', 'internals_' }, at = 'bench', bolts = 6, kg = 45, keep = true },
  { id = 'oilpan', name = 'Oil pan', group = 'engine', slot = { '^oilpan', '_oilpan$' }, at = 'jack', bolts = 2.5, kg = 3, keep = true },
  { id = 'muffler', name = 'Muffler', group = 'engine', slot = { '^muffler', '_muffler$' }, at = 'jack', bolts = 2, kg = 8, add = true },
  { id = 'flywheel', name = 'Flywheel', group = 'drive', slot = { '^flywheel' }, at = 'bench', bolts = 3, kg = 8, keep = true },
  { id = 'converter', name = 'Torque converter', group = 'drive', slot = { '^converter', '^torqueconverter' }, at = 'bench', bolts = 3, kg = 14, keep = true },
  { id = 'transfer', name = 'Transfer case', group = 'drive', slot = { '^transfer_?case' }, no = { 'shifter' }, at = 'jack', bolts = 4, kg = 24, keep = true },
  { id = 'diff', name = 'differential', group = 'drive', axle = true, slot = { '^differential_' }, at = 'jack', bolts = 4, kg = 22, keep = true },
  { id = 'final', name = 'final drive', group = 'drive', axle = true, slot = { '^finaldrive_' }, at = 'jack', bolts = 3, kg = 7, keep = true },
  { id = 'strut', name = 'struts', group = 'chassis', axle = true, slot = { '^strut_', '^coilover_' }, no = { 'bar', 'brace' }, front = { '^coilover_IFS' }, at = 'wheel', bolts = 4, kg = 12, keep = true },
  { id = 'spring', name = 'springs', group = 'chassis', axle = true, slot = { '^spring_', '^leaf_', '^leafspring_' }, at = 'wheel', bolts = 3, kg = 9, keep = true },
  { id = 'shock', name = 'shocks', group = 'chassis', axle = true, slot = { '^shock_' }, at = 'wheel', bolts = 2.5, kg = 6, keep = true },
  { id = 'swaybar', name = 'sway bar', group = 'chassis', axle = true, slot = { '^swaybar_' }, at = 'jack', bolts = 2.5, kg = 7, add = true },
  { id = 'brake', name = 'brakes', group = 'chassis', axle = true, slot = { '^brake_[FR]$', '^brake_[FR]_%dw$', '^calipers_', '^brake_DX1$' }, rear = { '^brake_DX1$' }, at = 'wheel', bolts = 3, kg = 18, keep = true },
  { id = 'pads', name = 'brake pads', group = 'chassis', axle = true, slot = { '^brakepad_' }, at = 'wheel', bolts = 1.5, kg = 1.2, keep = true },
  { id = 'tyre', name = 'tyres', group = 'chassis', axle = true, slot = { '^tire_' }, at = 'bench', bolts = 4, kg = 9, keep = true },
  { id = 'steering', name = 'Steering rack', group = 'chassis', slot = { '^steering$', '^steeringbox$' }, at = 'jack', bolts = 3, kg = 9, keep = true },
  { id = 'steer', name = 'Steering wheel', group = 'cabin', slot = { '^steer$' }, at = 'cabin', bolts = 1.2, kg = 2, keep = true },
  { id = 'dash', name = 'Dashboard', group = 'cabin', slot = { '^interior$', '^dash$', '^dashboard$', '^interior_hatch$', '^interior_coupe$', '^interior_sedan$', '^dash_wagon$' }, at = 'cabin', bolts = 5, kg = 14, keep = true },
  { id = 'trim', name = 'Upholstery', group = 'cabin', slot = { '^skin_interior$', '^skin_seats$' }, at = 'cabin', bolts = 2, kg = 4, add = true },
  { id = 'cage', name = 'Roll cage', group = 'cabin', slot = { '^rollcage' }, at = 'cabin', bolts = 6, kg = 35, add = true },
  { id = 'spoiler', name = 'Spoiler', group = 'outside', slot = { '^spoiler$', '^spoiler_a$', '^spoiler_sedan$', '^spoiler_hatch$', '^lipspoiler$', '^spoiler_window$', '^spoiler_' }, at = 'outside', bolts = 1.5, kg = 4, add = true },
  { id = 'lip', name = 'Front lip', group = 'outside', slot = { '^lip_F', '^bumper_lip_F$', '^bumper_F_lip$', '^splitter_F$', '^airdam' }, at = 'outside', bolts = 1.5, kg = 2, add = true },
  { id = 'skirts', name = 'Side skirts', group = 'outside', set = true, slot = { '^sideskirts?$', '^sideskirt_[LR]$', '^sideskirt_[LR]_late$', '^runningboard' }, at = 'outside', bolts = 2, kg = 5, add = true },
  { id = 'flares', name = 'Fender flares', group = 'outside', set = true, slot = { '^fenderflare_%w*_?[FR][LR]$', '^fenderflare_[FR][LR]_', '^fenderflares?_R$', '^flare_[FR][LR]$', '^fenderflare_bumper_[FR]$' },
    no = { 'door' }, at = 'outside', bolts = 3, kg = 4, add = true },
  { id = 'lamps', name = 'Extra lamps', group = 'outside', slot = { '^rallylights', '_rallylights$', '^bumper_rallylights', '^bumper_accessory_F$', '^auxlights$', '^foglight$' }, at = 'outside', bolts = 1.5, kg = 4, add = true },
  { id = 'roof', name = 'Roof rack', group = 'outside', slot = { '^roofrack', '^roof_rack$', '^roofbars$', '^roof_accessory', '^roofacc', '^sedan_roof_accessory$', '^lightbar$' }, at = 'outside', bolts = 2, kg = 9, add = true },
  { id = 'bullbar', name = 'Bull bar', group = 'outside', slot = { '^bullbar' }, at = 'outside', bolts = 2.5, kg = 15, add = true },
  { id = 'skid', name = 'Skid plate', group = 'outside', slot = { '^skidplate$', '^skidplate_F$', '^skidplate_rally_M$', '^skidplate_M$', '^undertray$' }, at = 'jack', bolts = 2.5, kg = 9, add = true },
  { id = 'snorkel', name = 'Snorkel', group = 'outside', slot = { '^snorkel$' }, at = 'outside', bolts = 2, kg = 2, add = true },
  { id = 'other', name = 'Other', group = 'other', at = 'outside', bolts = 2, kg = 3, add = true },          -- (a mod's: 'other_' and its slot's name)
}
M.GROUPS = { { 'engine', 'Engine' }, { 'drive', 'Drive' }, { 'chassis', 'Chassis' }, { 'cabin', 'Cabin' }, { 'outside', 'Outside' }, { 'other', 'Other' } }
M.SIDES = { { 'F', 'Front ' }, { 'R', 'Rear ' } }

M.byId = {}
for i, k in ipairs(M.KINDS) do k.order = i M.byId[k.id] = k end
function M.kind(id)
  id = tostring(id)
  return M.byId[id] or (id:find('^other_') and M.byId.other) or M.byId[(id:gsub('_[FR]$', ''))]
end

------------------------------------------------------------------------------------------
-- which there are

local function any(s, patterns)
  for i, p in ipairs(patterns or {}) do if s:find(p) then return i end end
end

-- What a slot is, by its name: its kind, how near the first of its patterns, 'F' or 'R' for one of an axle's.
local function findKind(slot, model)
  local b = units.base(slot, model):gsub('^tograc_', '')              -- (the Vivace's other body)
  for _, k in ipairs(M.KINDS) do
    local n = any(b, k.slot)
    if n and not any(b, k.no) then
      if not k.axle then return k, n end
      return k, n, any(b, k.front) and 'F' or any(b, k.rear) and 'R' or b:match('_([FR])_') or b:match('_([FR])$')
    end
  end
end
local names = {}                                       -- (the same few hundred at every look at a car)
local function kindOf(slot, model)
  local key = slot .. '|' .. tostring(model)
  if not names[key] then names[key] = { findKind(slot, model) } end
  return names[key][1], names[key][2], names[key][3]
end
M.kindOf = kindOf

local function has(list, x)
  for _, e in ipairs(list or {}) do if e == x then return true end end
  return false
end

local function sorted(t)
  local out = {}
  for id in pairs(t or {}) do out[#out + 1] = id end
  table.sort(out)
  return out
end

-- The same part for another place of its set: 'covet_sideskirt_L' for the right: 'covet_sideskirt_R'; nil: there is none.
-- name (known.lua's, for a mod's): by what they call themselves too, 'Left Skirt' and 'Right Skirt'.
local function twin(part, slot, name)
  if has(slot.suitablePartNames, part) then return part end
  local id = (slot.path or ''):match('([^/]+)/$') or ''
  local side = id:match('_([FR][LR])$') or id:match('_([FR][LR])_') or id:match('_([LR])$') or id:match('_([LR])_')
  for _, from in ipairs({ 'FL', 'FR', 'RL', 'RR', 'L', 'R' }) do
    if side and #from == #side then
      local other = part:gsub('_' .. from .. '$', '_' .. side):gsub('_' .. from .. '_', '_' .. side .. '_')
      if other ~= part and has(slot.suitablePartNames, other) then return other end
    end
  end
  if not name then return nil end
  local function plain(n) return (known.plain(name(n)) or ''):gsub('%f[%a]left%f[%A]', ''):gsub('%f[%a]right%f[%A]', ''):gsub('%f[%a]front%f[%A]', ''):gsub('%f[%a]rear%f[%A]', ''):gsub('%s+', '') end
  local mine = plain(part)
  for _, n in ipairs(mine ~= '' and slot.suitablePartNames or {}) do if plain(n) == mine then return n end end
end

-- Where hands get at one nobody knows, by what it hangs on; and words for what's inside.
local BY_UNIT = { engine = 'bonnet', radiator = 'bonnet', n2o = 'bonnet', gearbox = 'jack', exhaust = 'jack', silencer = 'jack', fueltank = 'jack', susp_F = 'jack', susp_R = 'jack', wheel_F = 'bench', wheel_R = 'bench',
  seat_FL = 'cabin', seat_FR = 'cabin', seat_F = 'cabin', seat_R = 'cabin' }
local INSIDE = { 'seat', 'gauge', 'shift', 'pedal', 'radio', 'stereo', 'interior', 'dash', 'carpet', 'headliner', 'console', 'belt', 'armrest', 'hand ?brake', 'parking brake', 'screen$', 'speedo', 'tacho' }
M.HALF = 3                  -- big units hang on it: that's no piece of a car, that's the car
M.NAME = 30                 -- letters of a mod's own name for its slot, no more

local function ownName(id, desc)
  local s = M.nameOf({ name = desc }, id):gsub('%s+', ' '):gsub('^%s', ''):gsub('%s$', '')
  if s == '' then s = id end
  if #s > M.NAME then s = (s:sub(1, M.NAME - 3):match('^(.*)%s%S*$') or s:sub(1, M.NAME - 3):gsub('[\192-\255][\128-\191]*$', '')) .. ' ...' end
  return s:sub(1, 1):upper() .. s:sub(2)
end

-- bare: { [slot path] = '' }: what has been taken out of it (a car record's `parts`): a place that's always filled on such a car, an ECU's, is one all the same with nothing in it.
-- (true instead of '': an empty place, nobody knows since when: one if there's no other of its kind.)
function M.list(tree, model, gone, bare)
  local big, at, places = units.list(tree, model, gone), {}, {}
  for _, u in pairs(big) do
    at[u.path] = u.wheel and 'wheel_' .. u.wheel:sub(1, 1) or u.id
    for _, x in ipairs(u.all or {}) do places[x.path] = true end
  end
  local found, others = {}, {}
  -- (two that could be meant: one emptied by hand, so that it can be filled again; the one with something in it; then the better name)
  local function other(c, id, on, cabin, k)
    local part, n = c.chosenPartName or '', #(c.suitablePartNames or {})
    if not (k and k.mod) or k.never or n == 0 or (n == 1 and part ~= '') then return end
    -- (half a car hangs on it: a body, a frame)
    local hang = 0
    for _, u in pairs(big) do if u.part ~= '' and #u.path > #c.path and u.path:sub(1, #c.path) == c.path then hang = hang + 1 end end
    if hang >= M.HALF then return end
    local words = known.plain(k.desc) or id:gsub('_', ' '):lower()
    others[#others + 1] = { id = 'other_' .. id, kind = 'other', group = 'other', name = ownName(id, k.desc), on = on, at = on and BY_UNIT[on] or (cabin or any(words, INSIDE)) and 'cabin' or 'outside',
      bolts = M.byId.other.bolts, path = c.path, part = part, slot = c, paths = { c.path }, slots = { c }, more = math.max(0, n - (part ~= '' and 1 or 0)), core = k.core or nil }
  end
  local function walk(node, on, cabin, trail)
    for _, id in ipairs(sorted(node.children)) do
      local c = node.children[id]
      if trail[id] and known.of(c) then known.once('loop' .. id, 'a slot inside itself, passed over: ' .. id .. ' of a ' .. tostring(model))
      else
        local here, know, dash = at[c.path], known.of(c), false
        if not here then
          local k, near, axle = kindOf(id, model)
          if not k and know and know.kind then k, near, axle = M.byId[know.kind], know.near or 50, know.axle end
          if k and (axle or not k.axle) then
            dash = k.id == 'dash'
            local part, n = c.chosenPartName or '', #(c.suitablePartNames or {})
            if part ~= '' or (k.add and n > 0) or (k.id == 'diff' and n > 0) or (bare and bare[c.path] and n > 0) then
              local key = axle and k.id .. '_' .. axle or k.id
              local p = { id = key, kind = k.id, group = k.group, name = axle and (axle == 'F' and 'Front ' or 'Rear ') .. k.name or k.name, on = on, at = k.at, bolts = k.bolts, path = c.path, part = part,
                slot = c, paths = { c.path }, slots = { c }, more = math.max(0, n - (part ~= '' and 1 or 0)), near = near + (part ~= '' and 0 or bare and bare[c.path] == '' and -100 or 100), order = k.order + (axle == 'R' and 0.5 or 0) }
              local had = found[key]
              if had and k.set then
                had.paths[#had.paths + 1], had.slots[#had.slots + 1] = c.path, c
                if had.part == '' and part ~= '' then had.part, had.path, had.slot, had.on, had.more = part, c.path, c, on, p.more end
              elseif not had or p.near < had.near then
                found[key] = p
                if had then other(had.slot, had.slot.id or had.path:match('([^/]+)/$'), had.on, cabin, known.of(had.slot)) end
              else other(c, id, on, cabin, know) end
            end
          elseif know and not know.never and not places[c.path] then other(c, id, on, cabin, know) end
        end
        local was = trail[id]
        trail[id] = true
        walk(c, here or on, cabin or dash or (here ~= nil and here:find('^seat') ~= nil), trail)
        trail[id] = was
      end
    end
  end
  walk(tree, nil, false, {})
  local info = known.about(tree)
  -- (a mod's own names for left and right: which go together; and what goes with none is one by itself)
  for _, p in pairs(info and found or {}) do
    for i = #p.paths, 1, -1 do
      if p.paths[i] ~= p.path then
        local slot, some = p.slots[i], false
        for _, n in ipairs(p.slot.suitablePartNames or {}) do
          local t = twin(n, slot, info.name)
          if t then
            p.twins = p.twins or {}
            p.twins[n] = p.twins[n] or {}
            p.twins[n][p.paths[i]], some = t, true
          end
        end
        if not some and known.of(slot) then
          table.remove(p.paths, i) table.remove(p.slots, i)
          other(slot, slot.path:match('([^/]+)/$'), p.on, false, known.of(slot))
        end
      end
    end
  end
  -- (what of a mod's is broken doesn't go anywhere)
  for _, l in ipairs(info and { found, others } or {}) do
    for _, p in pairs(l) do
      for _, n in ipairs(p.slot.suitablePartNames or {}) do
        if n ~= p.part and not known.sound(n, info) then
          p.bad = p.bad or {}
          p.bad[n], p.more = true, p.more - 1
        end
      end
    end
  end
  local out = {}
  -- (one that's the only one of its sort, and always there: nothing to choose, nothing to say. A place for a differential the axle hasn't got is one only where another transfer case
  -- would drive it)
  for _, p in pairs(found) do
    local empty = p.kind == 'diff' and p.part == '' and not (bare and bare[p.path] == '')
    if (p.more > 0 or M.byId[p.kind].add) and (not empty or (found.transfer and found.transfer.more > 0)) then out[#out + 1] = p end
  end
  local ids, names = {}, {}
  for i, p in ipairs(others) do
    local n, m = (ids[p.id] or 0) + 1, (names[p.name] or 0) + 1
    ids[p.id], names[p.name] = n, m
    if n > 1 then p.id = p.id .. '_' .. n end
    if m > 1 then p.name = p.name .. ' ' .. m end
    p.order = M.byId.other.order + i / 1000
    if p.more > 0 then out[#out + 1] = p end
  end
  table.sort(out, function(a, b) return a.order < b.order end)
  for _, p in ipairs(out) do p.near, p.order = nil, nil end
  return out
end

-- inside: of the body's, those you get at from a seat (true), the others (false), all (nil).
function M.of(list, unit, inside)
  local out = {}
  for _, p in ipairs(list) do
    if ((p.on or 'body') == unit or (p.on and unit:sub(1, #p.on) == p.on)) and (inside == nil or inside == (p.at == 'cabin')) then out[#out + 1] = p end
  end
  return out
end

function M.get(list, id)
  for _, p in ipairs(list) do if p.id == id then return p end end
end

------------------------------------------------------------------------------------------
-- how to get at it

local AXLE = { F = 'front', R = 'rear' }
-- list: M.list's, big: units.list's of the same car; how: { lifted, bonnet, cabin }.
function M.stuck(list, big, id, how)
  local p = M.get(list, id)
  if not p then return 'This car has no such thing' end
  how = how or {}
  local u = p.on and big[p.on]
  if p.at == 'bench' then
    if p.on and p.on:find('^wheel_') then
      local a = p.on:sub(-1)
      for _, s in ipairs({ 'L', 'R' }) do if big['wheel_' .. a .. s] and big['wheel_' .. a .. s].part ~= '' then return 'Both ' .. AXLE[a] .. ' wheels come off first' end end
      return nil
    end
    return u and u.part ~= '' and 'The ' .. u.name:lower() .. ' comes out first' or nil
  end
  if p.at == 'bonnet' and not how.bonnet then return 'Open the bonnet first' end
  if p.at == 'cabin' and not how.cabin then return 'Open a door first' end
  if p.at == 'jack' and not how.lifted then return 'Jack it up first' end
  if p.at == 'wheel' then
    if not how.lifted then return 'Jack it up first' end
    local a = p.id:sub(-1)
    for _, s in ipairs({ 'L', 'R' }) do if big['wheel_' .. a .. s] and big['wheel_' .. a .. s].part ~= '' then return 'Both ' .. AXLE[a] .. ' wheels come off first' end end
  end
end

-- Can it be taken off with nothing to go in its place?
function M.keeps(p) return M.byId[p.kind].keep == true or p.core == true end

------------------------------------------------------------------------------------------
-- what fits, and where

-- (not those made for a car with its wheel on the other side)
local function otherHand(part, now)
  local rhd, was = part:find('_rhd') ~= nil, (now or ''):find('_rhd') ~= nil
  return rhd ~= was and (rhd or part:find('_lhd') ~= nil)
end
function M.fits(p)
  local out = {}
  for _, n in ipairs(p.slot.suitablePartNames or {}) do if n ~= p.part and not (p.bad and p.bad[n]) and not otherHand(n, p.part) then out[#out + 1] = n end end
  table.sort(out)
  return out
end

-- What to put into its slots for a part ('' : it comes off): { [slot path] = a tree }. tree: what hangs on the part (a thing's), else its own.
function M.swap(p, part, tree)
  local out = {}
  for i, path in ipairs(p.paths) do
    if part == '' then out[path] = ''
    elseif path == p.path then out[path] = tree or { chosenPartName = part }
    else
      local t = p.twins and p.twins[part] and p.twins[part][path] or twin(part, p.slots[i])
      out[path] = t and { chosenPartName = t } or nil
    end
  end
  return out
end

-- Where a loose piece goes (rec: a thing's record, with rec.piece): { id, parts }, or nil and why. id: the place you look at (nil: its own).
function M.place(list, rec, id)
  local k = M.kind(rec.piece)
  if not k then return nil, 'It goes nowhere on this car' end
  local why
  -- (its own place first; one of a mod's own goes into any that takes it)
  for _, own in ipairs({ true, false }) do
    for _, p in ipairs(list) do
      if p.kind == k.id and (not id or id == p.id) and (p.id == rec.piece) == own then
        local tree, part = rec.tree or { chosenPartName = rec.part }, rec.part
        if k.axle and p.id:sub(-1) ~= rec.piece:sub(-1) then
          tree = units.turn(tree, rec.piece:sub(-1), p.id:sub(-1))
          part = tree.chosenPartName
        end
        if has(p.slot.suitablePartNames, part) then
          if p.part == '' or M.keeps(p) then return { id = p.id, path = p.path, parts = M.swap(p, part, tree), out = p.part ~= '' and p.part or nil } end
          why = 'It fits: take the old one off first'
          if k.id ~= 'other' then return nil, why end
        end
        why = why or 'It is not for this car'
      end
    end
  end
  return nil, why or id and 'It does not go there' or 'It goes nowhere on this car'
end

-- A new piece takes over what big units hung on the old one (an exhaust on its manifold, the seats in an interior), if they fit it; it brings none of its own. new, old: the slot's
-- node with either in it, both filled by the game. new is changed; returns what doesn't fit any more: { units.list's entries }, things of their own from now on.
function M.hang(new, old, model)
  local id = (new.path or old.path or '/x/'):match('([^/]+)/$') or 'x'
  local had, has_ = units.list({ children = { [id] = old } }, model), units.list({ children = { [id] = new } }, model)
  -- (a big unit itself isn't one that hangs on it)
  for _, l in ipairs({ had, has_ }) do for key, u in pairs(l) do if u.path == (new.path or old.path) then l[key] = nil end end end
  local ids, lost, done = sorted(had), {}, {}
  table.sort(ids, function(a, b) return #had[a].path < #had[b].path or (#had[a].path == #had[b].path and a < b) end)
  local function inside(path) for q in pairs(done) do if path:sub(1, #q) == q then return true end end return false end
  for _, k in ipairs(ids) do
    local u, to = had[k], has_[k]
    if u.part ~= '' and not inside(u.path) then
      done[u.path] = true
      if to and has(to.slot.suitablePartNames, u.part) then
        to.slot.chosenPartName, to.slot.children, to.taken = u.part, u.slot.children, true
      else lost[#lost + 1] = u end
    end
  end
  for _, k in ipairs(sorted(has_)) do
    local to = has_[k]
    if not to.taken and not (to.wheel and has_['wheel_' .. to.wheel:sub(1, 1) .. 'L'].taken) then
      local under = false
      for _, x in pairs(has_) do if x.taken and x ~= to and to.path:sub(1, #x.path) == x.path then under = true end end
      if not under then to.slot.chosenPartName, to.slot.children = '', nil end
    end
  end
  return lost
end

------------------------------------------------------------------------------------------
-- what comes along

-- was, is: a car's trees before and after a choice, both filled by the game (a turbo's intake has its own manifold, a slot that isn't there without it). Two lists of { kind, name, part }:
-- what has no place any more, what came with it. Only what a player has a name for: the units and pieces.
function M.along(was, is, model, p)
  local a, b = {}, {}
  local mine = {}
  for _, path in ipairs(p and p.paths or {}) do mine[path] = true end
  local function gather(tree, into)
    for _, x in ipairs(M.list(tree, model)) do if x.part ~= '' and x.kind ~= 'other' and not mine[x.path] and not (p and x.id == p.id) then into[x.id] = x end end
    for id, u in pairs(units.list(tree, model)) do if u.part ~= '' and not mine[u.path] and (not u.wheel or u.wheel:sub(2, 2) == 'L') then into[id] = u end end
  end
  gather(was, a) gather(is, b)
  local lost, new = {}, {}
  for _, id in ipairs(sorted(a)) do if not b[id] then lost[#lost + 1] = a[id] elseif b[id].part ~= a[id].part then lost[#lost + 1] = a[id] new[#new + 1] = b[id] end end
  for _, id in ipairs(sorted(b)) do if not a[id] then new[#new + 1] = b[id] end end
  return lost, new
end

M.LINE = 40                 -- letters a line has on the catalogue's page
local function fit(words, lead)
  local s = lead .. (words[1] or '')
  for i = 2, #words do
    local more = s .. ', ' .. words[i]
    if #more > M.LINE - 4 then return s .. ' ...' end
    s = more
  end
  return s
end
-- ... in one line: 'Brings its own exhaust manifold', or nil.
-- idle (numbers' `idle`): an axle the new transfer case would drive, with nothing there to take it.
function M.needs(lost, new, idle)
  if idle then return 'Needs a ' .. AXLE[idle] .. ' differential too' end
  local function names(t) local out = {} for i, x in ipairs(t) do out[i] = x.name:lower() end return out end
  local own, off = {}, {}
  for _, x in ipairs(lost) do if M.byId[x.kind or ''] then own[#own + 1] = x else off[#off + 1] = x end end
  if #off > 0 then return fit(names(off), 'Not with your ') end                 -- (a big unit that comes off for it)
  if #new > 0 then return fit(names(new), 'Brings its own ') end
  if #own > 0 then return fit(names(own), 'Goes without ') end
end

------------------------------------------------------------------------------------------
-- what it changes

local function n(x) return tonumber(x) end
local function long(s) return #(s:gsub('[\128-\191]', '')) end      -- (letters, not bytes)

-- A car's data (the game's vdata) in the numbers a part can move.
function M.numbers(d, path)
  local e = type(d.mainEngine) == 'table' and d.mainEngine or {}
  local out = { hp = require('beamngFishing/trip/parts').power(d), rpm = n(e.revLimiterRPM), holds = n(e.maxTorqueRating), oilG = n(e.oilpanMaximumSafeG), kg = 0, ratio = {}, diff = {}, driven = {}, brake = {}, pad = {}, grip = {},
    rough = {}, spring = 0, damp = 0, inertia = n(e.inertia) }
  for _, x in pairs(d.nodes or {}) do out.kg = out.kg + (n(x.nodeWeight) or 0) end
  out.blown = type(e.supercharger) == 'string' and type(d[e.supercharger]) == 'table'
  local boost = d.nitrousOxideInjection
  boost = type(e.nitrousOxideInjection) == 'string' and d[e.nitrousOxideInjection] or boost
  out.shot = type(boost) == 'table' and n(boost.addedPower) or nil                       -- (kW)
  -- the way from the engine to each wheel: its gears, its differentials, who is driven
  local by, taken = {}, {}
  for _, r in pairs(d.powertrain or {}) do if type(r) == 'table' and r.name then by[r.name] = r end end
  for _, r in pairs(by) do if r.inputName then taken[r.inputName .. (r.inputIndex or 1)] = true end end
  -- (which of its two ends a thing turns: 1 goes to the back, 2 to the front)
  local TWO = { differential = true, splitShaft = true }
  local function turns(x, i)
    local own = type(d[x.name]) == 'table' and d[x.name] or {}
    local over = x.outputPortOverride or own.outputPortOverride
    if type(over) == 'table' then for _, o in pairs(over) do if n(o) == i then return true end end return false end
    return i == 1 or (i == 2 and TWO[x.type] == true)
  end
  for name, r in pairs(by) do
    local own = type(d[name]) == 'table' and d[name] or {}
    local g, t = n(r.gearRatio) or n(own.gearRatio), r.diffType or own.diffType
    if g and r.type ~= 'manualGearbox' then out.ratio[name] = g end
    if t then out.diff[name] = t end
    if r.type == 'frictionClutch' or r.type == 'torqueConverter' then out.inertia = (out.inertia or 0) + (n(own.additionalEngineInertia) or 0) + (n(own.converterInertia) or 0) end
  end
  if path then
    for _, r in pairs(by) do
      if r.partPath and r.partPath:sub(1, #path) == path and (r.name:find('transfer') or TWO[r.type]) then
        for i, axle in ipairs({ 'R', 'F' }) do if turns(r, i) and not taken[r.name .. i] then out.idle = axle end end
      end
    end
  end
  for _, w in pairs(d.wheels or {}) do
    if type(w) == 'table' and w.name then
      local axle = w.name:sub(1, 1)
      for name, r in pairs(by) do
        local wheel = r.connectedWheel or (type(d[name]) == 'table' and d[name].connectedWheel)
        if wheel == w.name then
          local x, steps = r, 0
          while x and x.type ~= 'combustionEngine' and x.type ~= 'electricMotor' and steps < 30 do
            local from = by[x.inputName]
            x, steps = from and (from.type:find('Engine') or from.type:find('Motor') or turns(from, n(x.inputIndex) or 1)) and from or nil, steps + 1
          end
          if x then out.driven[axle] = true end
        end
      end
      out.brake[axle] = math.max(out.brake[axle] or 0, n(w.brakeTorque) or 0)
      out.pad[axle] = w.padMaterial or out.pad[axle]
      -- (a tyre's grip under its share of the car, as the game reckons it)
      local none, full, slope = n(w.noLoadCoef), n(w.fullLoadCoef), n(w.loadSensitivitySlope)
      local f = n(w.frictionCoef) or 1
      if none and full and slope then f = f * (full + (none - full) * math.exp(-slope * out.kg * 9.81 / 4)) end
      out.grip[axle], out.rough[axle] = math.max(out.grip[axle] or 0, f), n(w.treadCoef)
    end
  end
  -- the piece's own springs and dampers
  if path then
    for _, b in pairs(d.beams or {}) do
      if b.partPath and b.partPath:sub(1, #path) == path then
        local k = math.max(n(b.beamSpring) or 0, 0)
        if k < 4e5 then out.spring, out.damp = out.spring + k, out.damp + math.max(n(b.beamDamp) or 0, n(b.beamDampRebound) or 0) end
      end
    end
    for _, b in pairs(d.torsionbars or {}) do
      if type(b) == 'table' and b.partPath and b.partPath:sub(1, #path) == path then out.twist = (out.twist or 0) + (n(b.spring) or 0) end
    end
  end
  for _, x in pairs(d.hydros or {}) do if type(x) == 'table' and n(x.steeringWheelLock) then out.lock = math.max(out.lock or 0, n(x.steeringWheelLock)) end end
  return out
end

local function signed(x, unit) return string.format('%s%d%s', x > 0 and '+' or '-', math.floor(math.abs(x) + 0.5), unit) end
local function percent(a, b) return a and b and a > 0 and (b / a - 1) * 100 or 0 end
local function first(a, b)                              -- (the one of a table of them that's another now, by name)
  for _, k in ipairs(sorted(b)) do if a[k] ~= b[k] then return a[k], b[k] end end
end
-- deg C a lining's bite is down to four fifths (the game's own curve for each, wheels.lua), and those that bite badly cold
M.FADE = { basic = 415, premium = 505, sport = 620, ['semi-race'] = 810, ['full-race'] = 975, ['carbon-ceramic'] = 1335 }
M.COLD = { ['full-race'] = true, ['carbon-ceramic'] = true }
local DIFFS = { open = 'open', lsd = 'limited slip', locked = 'locked', viscous = 'viscous', torqueVectoring = 'torque vectoring', activeLock = 'locks by itself', dctDifferential = nil }

-- What a player notices of a change, a to b (numbers), in M.LINE letters at most, the weightiest first; nil: nothing that can be told by numbers.
M.LEAST = 3                 -- %: less than this isn't worth a word
M.LEAST_KG = 2              -- kg
M.MUCH = 300                -- %
function M.does(kind, a, b, axle)
  local k = M.kind(kind) or units.byId[kind]
  if not (k and a and b) then return nil end
  axle = axle or (k.axle and tostring(kind):sub(-1)) or nil
  local out = {}
  local function say(s) if s then out[#out + 1] = s end end
  -- (more than MUCH: a racing part against a soft one, no number helps there)
  local function more(x, up, down, much) if much and x > M.MUCH then say(much) elseif math.abs(x) >= M.LEAST then say(string.format('%s %d %%', x > 0 and up or down, math.floor(math.abs(x) + 0.5))) end end
  if a.hp and b.hp and a.hp ~= b.hp then say(signed(b.hp - a.hp, ' hp')) end
  if b.blown and not a.blown then say('supercharged') end                                  -- (how much that gives, parts.power doesn't know)
  if b.shot and b.shot ~= a.shot then say(signed((b.shot - (a.shot or 0)) * 1.341, ' hp on the button')) end
  if k.id == 'ecu' or k.id == 'block' then if a.rpm and b.rpm and math.abs(a.rpm - b.rpm) >= 100 then say(string.format('revs to %d', b.rpm)) end end
  if k.id == 'block' and a.holds and b.holds and a.holds ~= b.holds then say(string.format('takes %d Nm', b.holds)) end
  if k.id == 'oilpan' and a.oilG and b.oilG and a.oilG ~= b.oilG then say(string.format('oil holds in bends to %.1f g', b.oilG)) end
  if (k.id == 'flywheel' or k.id == 'converter') and a.inertia and b.inertia then more(-percent(a.inertia, b.inertia), 'revs quicker by', 'revs slower by') end
  if k.id == 'final' or k.id == 'diff' then
    local s, t = first(a.diff, b.diff)
    if t and s ~= t then say(DIFFS[t]) end
    local x, y = first(a.ratio, b.ratio)
    if x and y then
      say(string.format('%s %d %%', y > x and 'pulls harder by' or 'pulls less by', math.floor(math.abs(percent(x, y)) + 0.5)))
      say(y > x and 'less top speed' or 'more top speed')
    end
  end
  if k.id == 'transfer' then
    local function drives(x) return x.driven.F and x.driven.R and 'drives all wheels' or x.driven.F and 'drives the front' or x.driven.R and 'drives the rear' or nil end
    if drives(a) ~= drives(b) then say(drives(b)) end
  end
  if k.id == 'brake' or k.id == 'pads' then
    more(percent(a.brake[axle], b.brake[axle]), 'brakes harder by', 'brakes less by')
    local lining = b.pad[axle]
    if k.id == 'pads' and a.pad[axle] ~= lining and M.FADE[lining] then
      say(string.format('fades at %d °C', M.FADE[lining]))
      if M.COLD[lining] then say('weak when cold') end
    end
  end
  if k.id == 'tyre' then
    more(percent(a.grip[axle], b.grip[axle]), 'more grip by', 'less grip by')
    local x, y = a.rough[axle], b.rough[axle]
    if x and y and math.abs(x - y) >= 0.1 then say(y > x and 'better off the road' or 'worse off the road') end
  end
  if k.id == 'strut' or k.id == 'spring' then more(percent(a.spring, b.spring), 'stiffer by', 'softer by', 'much stiffer') end
  if k.id == 'shock' then more(percent(a.damp, b.damp), 'damps harder by', 'damps less by', 'damps much harder') end
  if k.id == 'swaybar' then
    -- (some are bars that twist, some a pair of beams: those two can't be told in each other's numbers)
    if a.twist and b.twist then more(percent(a.twist, b.twist), 'leans less, stiffer by', 'leans more, softer by', 'leans much less')
    elseif not a.twist and not b.twist then more(percent(a.spring, b.spring), 'leans less, stiffer by', 'leans more, softer by', 'leans much less') end
    if a.spring == 0 and not a.twist and (b.twist or b.spring > 0) then say('leans less in bends') end
  end
  if k.id == 'steering' and a.lock and b.lock and a.lock ~= b.lock then say(string.format('lock to lock %.1f turns', b.lock * 2 / 360)) end
  local kg = b.kg - a.kg
  if math.abs(kg) >= M.LEAST_KG then say(signed(kg, ' kg')) end
  local s
  for _, x in ipairs(out) do if long(s and s .. ', ' .. x or x) <= M.LINE then s = s and s .. ', ' .. x or x end end
  return s
end

------------------------------------------------------------------------------------------
-- a part's own words

-- Its name as the game writes it (info: its `information`; some are a word to be translated with another in it).
-- set: it's for both sides, 'Left' and 'Right' go.
function M.nameOf(info, part, set)
  local s = info and info.name
  if type(s) == 'table' then
    local x = rawget(_G, 'extensions')
    x = x and x.core_locales
    if s.txt and x and x.contextTranslate then local ok, t = pcall(x.contextTranslate, s.txt, s.ctx) s = ok and t or nil end
  end
  if type(s) == 'string' and s ~= '' and not s:find('^ui%.') then
    if set then s = s:gsub('%f[%a]Left%s', ''):gsub('%f[%a]Right%s', ''):gsub('%f[%a]Front (F[el])', '%1'):gsub('%f[%a]Rear (F[el])', '%1') end
    return s
  end
  return (tostring(part or ''):gsub('^%w+_', ''):gsub('_', ' '))
end

------------------------------------------------------------------------------------------
-- a car with other parts in it, built of the game's own files (nothing in the world changes)

-- A car's data of a configuration (c.partsTree). light: only what its engine is reckoned from, a third of the time. Returns vdata, its tree as the game has filled it.
local HEAVY = { 'nodes', 'beams', 'triangles', 'quads', 'flexbodies', 'props', 'hydros', 'torsionbars', 'slidenodes', 'rails', 'glowMap', 'sounds', 'ropes', 'triggers', 'triggers2', 'triggerEventLinks',
  'triggerEventLinks2', 'events', 'cameraExternal', 'camerasInternal', 'cameraChase', 'occupantSlots', 'pressureWheels', 'controller' }
function M.build(model, c, light)
  local dirs = { '/vehicles/' .. model .. '/', '/vehicles/common/' }
  if not light then
    local b = require('jbeam/loader').loadJbeam(0, nil, dirs, c)
    if not b then return nil end
    return b.vdata, b.config.partsTree
  end
  local slots, vars, io = require('jbeam/slotSystem'), require('jbeam/variables'), require('jbeam/io')
  local ctx = io.startLoading(dirs)
  c.mainPartName = c.mainPartName or io.getMainPartName(ctx)
  c.mainPartPath = '/' .. c.mainPartName
  local d, journal, joined, tree = slots.findParts(ctx, c)
  if not d then return nil end
  for _, k in ipairs(HEAVY) do
    d[k] = nil
    for _, j in ipairs(journal) do j[1][k], j[2][k] = nil, nil end
  end
  d.partOrigin, d.partPath = d.partName, '/' .. d.partName
  local all = vars.getAllVariables(d, journal, c)
  vars.processComponents(d, joined, c, all)
  local done = vars.processParts(d, journal, c, all)
  slots.unifyPartJournal(ctx, journal)
  vars.postProcessVariables(d, done)
  vars.cleanup(d)
  require('jbeam/tableSchema').process(d)
  require('jbeam/sectionMerger').process(d, {})
  return d, tree
end

-- (tests, and the tool that runs this outside the game, put theirs here)
M.configOf = function(model, config, changed)
  local c = require('beamngFishing/trip/cars').configOf({ model = model, config = config, parts = changed })
  return c                                             -- (the configuration alone: its name behind it would be taken for M.build's `light`)
end

-- A car's tree alone, filled by the game: a third of a whole car's time. c: a configuration (it's changed).
function M.fill(model, c)
  local dirs = { '/vehicles/' .. model .. '/', '/vehicles/common/' }
  local ok, out = pcall(function() return require('jbeam/loader').loadJbeamOnlyConfig(dirs, c) end)
  if not ok then known.once('fill' .. tostring(out), 'a ' .. tostring(model) .. ' that does not load: ' .. tostring(out)) end
  return ok and out and out.partsTree or nil
end

local function nodeAt(tree, path)
  for _, c in pairs(tree.children or {}) do
    if c.path == path then return c end
    if path:sub(1, #c.path) == c.path then return nodeAt(c, path) end
  end
end

-- A plan with one more change in it: what was planned beneath the slots that change now is in that change already. (puts: M.put's.)
function M.plan(changed, puts)
  local out = {}
  for path, x in pairs(changed or {}) do
    local under = false
    for q in pairs(puts) do if path:sub(1, #q) == q then under = true end end
    if not under then out[path] = x end
  end
  for path, x in pairs(puts) do out[path] = x end
  return out
end

-- One piece into a car's tree: { [slot path] = a tree or '' } for cars.rebuild or a plan, with what stays on it, and what comes off for it (M.hang's). tree: the car's, filled by the game;
-- p: M.list's of it; part ('': it comes off), own: what hangs on that part itself (a thing's tree; nil: as it's sold).
function M.put(model, tree, p, part, own)
  local out = M.swap(p, part, own)
  if part == '' then
    -- (what big units hung on it are things of their own)
    local lost = M.hang({ path = p.path, chosenPartName = '' }, p.slot, model)
    return out, lost
  end
  local c = { partsTree = deepcopy(tree) }
  local lost, any_ = {}, false
  for path, x in pairs(out) do
    local node = nodeAt(c.partsTree, path)
    node.chosenPartName, node.children = x.chosenPartName, x.children and deepcopy(x.children) or nil
  end
  local filled = M.fill(model, c)
  if not filled then return nil, 'It does not go together' end
  for i, path in ipairs(p.paths) do
    local new = out[path] and nodeAt(filled, path)
    if new then
      for _, u in ipairs(M.hang(new, p.slots[i], model)) do lost[#lost + 1] = u end
      out[path], any_ = units.slim(new), true
    end
  end
  return any_ and out or nil, lost
end

-- What hangs on a big unit that lies on the ground (rec: its record): its pieces, as list() has them, for its own tree is a car's branch cut off, that doesn't know what fits. A car of its
-- model is thought round it. Returns { list, tree (that car's), path (of the unit's slot) }, or nil: no telling. With put(model, it.tree, p, part) its new branch is branch(it, puts).
function M.inside(rec, config)
  local ok, out = pcall(function()
    local c = M.configOf(rec.model, config, {})
    local u = c and units.list(c.partsTree, rec.model)[rec.unit]
    if not u then return nil end
    local node = nodeAt(c.partsTree, u.path)
    node.chosenPartName, node.children = rec.part, rec.tree and deepcopy(rec.tree.children) or nil
    local tree = M.fill(rec.model, c)
    node = nodeAt(tree, u.path)
    if node.chosenPartName ~= rec.part then return nil end                     -- (not one this version could have)
    local list, on = {}, u.wheel and 'wheel_' .. u.wheel:sub(1, 1) or u.id
    -- (its empty places too: what was taken out goes in again)
    for _, p in ipairs(M.list(tree, rec.model, nil, setmetatable({}, { __index = function() return true end }))) do
      if p.path:sub(1, #u.path) == u.path and (p.on == on or p.on == rec.unit) then list[#list + 1] = p end
    end
    return { list = list, tree = tree, path = u.path }
  end)
  return ok and out or nil
end

-- The loose unit's own branch with that change in it: its record's new tree.
function M.branch(it, puts)
  local node = deepcopy(nodeAt(it.tree, it.path))
  for path, x in pairs(puts) do
    local at = path == it.path and node or nodeAt(node, path)
    if at then at.chosenPartName, at.children = type(x) == 'table' and x.chosenPartName or x, type(x) == 'table' and x.children or nil end
  end
  return units.slim(node)
end

-- The power a car would have with these parts in it ({ [slot path] = a tree or '' }): hp (nil: electric, supercharged), and the ms it took: some 40 to 80.
function M.power(model, config, changed)
  local t = os.clock()
  local ok, d = pcall(function() local c = M.configOf(model, config, changed) return c and M.build(model, c, true) end)
  return ok and d and require('beamngFishing/trip/parts').power(d) or nil, (os.clock() - t) * 1000
end

-- What one choice changes on a car as it is planned so far (changed: as above): { line, needs, hp, kg, puts (for the plan: the slots it changes), off (big units that come off for it), tree },
-- and the ms: some 150 to 250. id: a piece's or a big unit's, part: the one to go in ('': none).
local before = nil          -- (the car without it, kept: the next question is about the same one mostly)
function M.what(model, config, changed, id, part)
  local t = os.clock()
  local ok, out = pcall(function()
    local key = model .. '/' .. tostring(config)
    for _, path in ipairs(sorted(changed)) do local x = changed[path] key = key .. path .. (type(x) == 'table' and x.chosenPartName or x) end
    if not before or before.key ~= key then
      local d, tree = M.build(model, (M.configOf(model, config, changed)), false)
      before = { key = key, d = d, tree = tree, list = M.list(tree, model) }
    end
    local p = M.get(before.list, id)
    if not p then
      local u = units.list(before.tree, model)[id]
      if not u then return nil end
      p = { id = u.id, kind = u.id, name = u.name, path = u.path, part = u.part, slot = u.slot, paths = { u.path }, slots = { u.slot } }
    end
    local puts, off = M.put(model, before.tree, p, part)
    if not puts then return nil end
    local c = M.configOf(model, config, M.plan(changed, puts))
    local d, tree = M.build(model, c, false)
    local a, b = M.numbers(before.d, p.path), M.numbers(d, p.path)
    local lost, new = M.along(before.tree, tree, model, p)
    return { line = M.does(p.id, a, b), needs = M.needs(lost, new, b.idle), hp = b.hp, kg = b.kg - a.kg, tree = tree, puts = puts, off = off, lost = lost, new = new }
  end)
  if not ok and log then log('W', 'beamngFishing', 'no answer about ' .. tostring(part) .. ' in a ' .. tostring(model) .. ': ' .. tostring(out)) end
  return ok and out or nil, (os.clock() - t) * 1000
end

-- The book is shut: a whole car's data isn't kept for the next question.
function M.forget() before = nil end

return M
