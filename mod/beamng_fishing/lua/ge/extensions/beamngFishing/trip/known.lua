-- What a slot of a car is when its name says nothing. units.lua and pieces.lua know the slots of the game's own cars by their names; a modded car, or a mod that gives a car a slot more, may
-- call its things anything. For a slot a mod has something to do with, and only for one the name hasn't settled, in this order: its name behind another first word ('covet_engine' in a car
-- that isn't called covet), the slot's own description ("Engine Management"), what the part in it holds (an ECU sets where the engine stops revving, brake pads name a lining, a gearbox has
-- gears), where it hangs. No car of the game's own is read otherwise than by its names (tests/test_known.lua; on all of them with every name taken away: tools/dev/known_report.lua).
--   mark(tree, model, info)     reads a car's tree once; info: what's known of the model's parts (nil: the game's own, M.info)
--   of(node)                    what a slot was found to be: { unit = 'engine' } or { unit = 'wheel_F' } (both of an axle), { kind = 'strut', axle = 'F' } (pieces.lua's), { never = true } (a number
--                               plate), {}: no telling; with desc (its own words), mod = true (a mod's part fits it, or it's a mod's slot), core (it must have something in it). nil: a slot of the
--                               game's own, or a big unit by its name
--   unit(name, description, part, on)   one slot by itself: a unit's id ('wheel_F', 'wheel_R' for an axle's wheels), or nil. part: the part in it as the game reads it (a table), or nil
--   finder(tree, model)         for units.list: those that are big units
--   sound(name, info)           false: that part of a mod's is broken so that a car with it would not load
--   info(model)                 { slot(part, slot id) -> its description, core; name(part); mod(part) -> true: a mod's; raw(part) -> all of it }; nil: no mod has to do with it
-- Pure but for info(). A mod may be broken: whatever can't be read is passed over, said once in the log.
local units = require('beamngFishing/trip/units')
local M = {}

------------------------------------------------------------------------------------------
-- words

-- Never a part of ours, by name or by description: plates, paints, letters, bulbs, sounds, who sits there.
M.NEVER = { 'licen[sc]e ?plate', 'number ?plate', 'paint ?design', '%f[%a]skins?%f[%A]', 'lettering', 'badge', 'emblem', 'logo', 'decal', 'sticker', 'branding', 'bulb', 'filament', 'led unit', 'soundscape', 'occupant',
  '[ _]space$', '^horns?$', ' horns?$', 'signal', 'marker light', 'digidash', 'plaque' }

-- Description (small letters, tyres for tires) -> what it is. The first that matches; no: ... but not with these in it. A unit's begin with '='; which side, which axle is
-- read from the words too. '': none of those. late: of two of a kind rather the other.
M.WORDS = {
  { '^body$', '' }, { '^frame$', '' }, { '^chassis$', '' }, { '^cab$', '' }, { '^cabin$', '' }, { '^body style$', '' }, { 'fifth wheel', '' }, { 'wheel hubs?$', '' },
  { ' hubs?$', '' },
  { 'long block', 'block' }, { 'short block', 'block' }, { 'engine internals', 'block' }, { '^internals$', 'block' },
  { 'engine management', 'ecu' }, { 'engine control', 'ecu' }, { 'engine computer', 'ecu' }, { '^ecu', 'ecu' }, { ' ecu$', 'ecu' }, { '^e%.?c%.?u%.?$', 'ecu' },
  { 'exhaust manifold', 'manifold' }, { 'exhaust header', 'manifold' }, { '^headers?$', 'manifold' },
  { 'oil ?pan', 'oilpan' }, { 'oil sump', 'oilpan' }, { 'nitrous', '=n2o' }, { '^n2o', '=n2o' }, { '^nos$', '=n2o' }, { 'flywheel', 'flywheel' },
  { 'torque converter', 'converter' },
  { 'transfer ?case', 'transfer', no = { 'shift', 'lever' } }, { 'cent[re][re] differential', 'transfer' }, { 'interaxle differential', 'transfer', no = { 'switch' } },
  { 'final ?drive', 'final' }, { 'axle ratio', 'final' }, { 'differential', 'diff', no = { 'switch', 'cover', 'control' } },
  { 'brake pads?', 'pads' }, { 'brake shoes?', 'pads' }, { 'brake lining', 'pads' }, { 'brake calipers?', 'brake' },
  { 'brakes$', 'brake', no = { 'control', 'line', 'hand', 'park' } }, { 'brake dis[ck]s?$', 'brake' }, { 'brake rotors?$', 'brake' },
  { 'sway ?bar', 'swaybar' }, { 'anti ?roll ?bar', 'swaybar' }, { 'stabili[sz]er bar', 'swaybar' },
  { 'coil ?overs?', 'strut' }, { 'struts?$', 'strut', no = { 'gas', 'trunk', 'hood', 'cab', 'tailgate' } }, { 'springs?$', 'spring' }, { 'springs & airbags', 'spring' },
  { 'shocks?$', 'shock' }, { 'shock absorbers?', 'shock' }, { 'dampers?$', 'shock' },
  { 'steering wheel', 'steer' }, { 'steering rack', 'steering' }, { 'steering box', 'steering' }, { '^steering$', 'steering' },
  { 'roll ?cage$', 'cage' }, { 'roll ?bars?$', 'cage' }, { '^dashboard$', 'dash' }, { '^dash$', 'dash' }, { '^interior$', 'dash', late = true },
  { 'interior colou?r', 'trim' }, { 'interior design', 'trim' }, { 'interior style', 'trim' }, { 'seat colou?r', 'trim' }, { 'upholstery', 'trim' },
  { 'mufflers?$', '=silencer' }, { 'silencers?$', '=silencer' },
  { 'spoiler$', 'spoiler' }, { 'rear wing$', 'spoiler' }, { 'duck ?tail', 'spoiler' }, { 'front lip$', 'lip' }, { 'splitter$', 'lip' }, { 'air ?dam$', 'lip' },
  { 'side ?skirts?$', 'skirts' }, { 'running boards?$', 'skirts' },
  { 'fender flares?$', 'flares' }, { 'door flares?$', 'flares', late = true }, { 'over ?fenders?$', 'flares' }, { 'wide ?body', 'flares' },
  { 'rally .*lights?$', 'lamps' }, { 'auxiliary lights?$', 'lamps' }, { 'bumper accessory$', 'lamps' }, { 'fog ?lights?$', 'lamps', late = true },
  { 'driving lights?$', 'lamps' },
  { 'roof ?rack$', 'roof' }, { 'roof bars$', 'roof' }, { 'roof rails$', 'roof' }, { 'roof accessory$', 'roof' }, { 'light ?bar$', 'roof', late = true },
  { 'bull ?bar$', 'bullbar' }, { 'push ?bar$', 'bullbar' },
  { 'rear skid ?plate$', 'skid', late = true }, { 'skid ?plate$', 'skid' }, { 'under ?tray$', 'skid' }, { 'snorkel$', 'snorkel', no = { 'intake' } },
  { 'turbo ?charger', 'intake' }, { 'super ?charger', 'intake' }, { 'carburett?ors?', 'intake' }, { '^intake$', 'intake' }, { 'intake manifold', 'intake' },
  { 'intake & exhaust', 'intake' }, { 'intake and exhaust', 'intake' }, { 'air intake$', 'intake' },
  { 'tyres?$', 'tyre', no = { 'spare' } },
  { '^engine$', '=engine' }, { '^motor$', '=engine' }, { 'engine swap', '=engine' }, { '^engine block$', '=engine' }, { '^powerplant$', '=engine' },
  { 'transmission$', '=gearbox' }, { 'gear ?box$', '=gearbox' }, { 'transaxle$', '=gearbox' },
  { '^radiators?$', '=radiator' }, { '^oil cooler$', '=radiator' }, { '^exhaust$', '=exhaust' }, { '^exhaust system$', '=exhaust' }, { '^exhaust pipes?$', '=exhaust' },
  { '^downpipe$', '=exhaust' }, { 'fuel ?tank$', '=fueltank' }, { '^fuel cell$', '=fueltank' },
  { 'suspension$', '=susp', no = { 'cab', 'seat' } }, { '^front axle$', '=susp' }, { '^rear axle$', '=susp' },
  { 'wheels?$', '=wheel', no = { 'steering', 'spare', 'fifth', 'fly', 'training' } }, { ' rims?$', '=wheel' },
  { '^hood$', '=bonnet' }, { '^bonnet$', '=bonnet' }, { '^hood panel$', '=bonnet' }, { '^trunk$', '=boot' }, { '^trunk lid$', '=boot' }, { '^boot lid$', '=boot' },
  { '^tailgate$', '=boot' }, { '^deck ?lid$', '=boot' }, { '^hatch$', '=boot' },
  { 'door$', '=door', no = { 'gas', 'fuel', 'cabinet' } }, { 'bumper$', '=bumper' }, { 'fender$', '=wing', no = { 'inner' } }, { 'left wing$', '=wing' },
  { 'right wing$', '=wing' },
  { 'driver seat$', '=seat' }, { 'passenger seat$', '=seat' }, { 'left seat$', '=seat' }, { 'right seat$', '=seat' }, { 'front bench$', '=seat' },
  { '^front seats', '=seat' }, { '^rear seats?$', '=seat' }, { '^2nd row seats?$', '=seat' }, { '^rear bench', '=seat' }, { '^back seats?$', '=seat' },
  { 'left head ?lights?$', '=headlight' }, { 'right head ?lights?$', '=headlight' }, { 'left tail ?lights?$', '=taillight' }, { 'right tail ?lights?$', '=taillight' },
  { '^windshield$', '=windscreen' }, { '^windscreen$', '=windscreen' },
}

-- A description's words, plain: { txt = 'ui.vehicleconfig.frontStruts' } and the like too.
function M.plain(s)
  if type(s) == 'table' then s = s.txt or s.description end
  if type(s) ~= 'string' then return nil end
  if s:find('^ui%.') then s = s:match('([^%.]+)$') or s end
  s = s:gsub('(%l)(%u)', '%1 %2'):gsub('[_%-]+', ' '):lower():gsub('%f[%a]tire', 'tyre'):gsub('%s*%b()', ''):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
  return s ~= '' and s or nil
end

local function any(s, list)
  for _, p in ipairs(list or {}) do if s:find(p) then return true end end
  return false
end
function M.never(name, desc)
  local d = M.plain(desc)
  local n = tostring(name or ''):gsub('_+', ' '):lower()
  return any(n, M.NEVER) or (d ~= nil and any(d, M.NEVER))
end

local function sides(s, id)
  local axle = (s:find('front') and 'F') or ((s:find('rear') or s:find('back') or s:find('2nd')) and 'R') or nil
  if s:find('front') and (s:find('rear') or s:find('back')) then axle = nil end
  local side = (s:find('left') and 'L') or (s:find('right') and 'R') or (s:find('driver') and 'L') or (s:find('passenger') and 'R') or nil
  id = tostring(id or '')
  local tag = id:match('_([FR][LR])%f[^%w]') or id:match('_([FR][LR])$')
  axle = axle or (tag and tag:sub(1, 1)) or id:match('_([FR])_') or id:match('_([FR])$')
  side = side or (tag and tag:sub(2, 2)) or id:match('_([LR])$')
  return axle, side
end

-- A unit's id from its sort and side: 'susp', 'F' -> 'susp_F'; nil: there's no telling which.
local function named(what, axle, side)
  if what == 'susp' or what == 'bumper' or what == 'wheel' then return axle and what .. '_' .. axle end
  if what == 'wing' or what == 'headlight' or what == 'taillight' then return side and what .. '_' .. side end
  if what == 'door' then return side and 'door_' .. (axle or 'F') .. side end
  if what == 'seat' then
    if axle == 'R' then return 'seat_R' end
    return side and 'seat_F' .. side or axle and 'seat_F' or nil
  end
  return what
end

-- By its description: { unit = id } or { kind, axle }, or nil. id: the slot's name (a side may be in it that isn't in the words).
function M.byWords(desc, id)
  local s = M.plain(desc)
  if not s then return nil end
  for _, w in ipairs(M.WORDS) do
    if s:find(w[1]) and not any(s, w.no) then
      local axle, side = sides(s, id)
      if w[2]:sub(1, 1) == '=' then
        local u = named(w[2]:sub(2), axle, side)
        -- (which side the driver sits on is the car's to say)
        return u and { unit = u, seat = w[2] == '=seat' and not s:find('left') and not s:find('right') and side ~= nil } or nil
      end
      return { kind = w[2] ~= '' and w[2] or nil, axle = axle, late = w.late }
    end
  end
end

------------------------------------------------------------------------------------------
-- what a part holds

local function dict(raw, k) return type(raw[k]) == 'table' and raw[k] or {} end
local function rows(raw, k)                            -- (a table of the game's: rows, and { key = value } between them)
  local out, opts = {}, {}
  for _, r in ipairs(type(raw[k]) == 'table' and raw[k] or {}) do
    if type(r) == 'table' then
      if r[1] ~= nil then out[#out + 1] = r end
      for key, x in pairs(r) do if type(key) == 'string' then opts[key] = opts[key] or {} table.insert(opts[key], x) end end
    end
  end
  return out, opts
end

-- (a number, or a variable's name: something is set there)
local function set(list, least)
  for _, x in ipairs(list or {}) do
    if type(x) == 'string' and x ~= '' and x ~= 'FLT_MAX' then return true end
    if tonumber(x) and tonumber(x) > least then return true end
  end
  return false
end

-- Where its metal is: the middle (x left, y to the rear), how many nodes.
local function where(nodes)
  local x, y, n = 0, 0, 0
  for _, r in ipairs(nodes) do
    if tonumber(r[2]) and tonumber(r[3]) then x, y, n = x + tonumber(r[2]), y + tonumber(r[3]), n + 1 end
  end
  if n == 0 then return 0, 0, 0 end
  return x / n, y / n, n
end

-- By what the part holds: { unit = id } or { kind, axle }, or nil; weak: it might be another thing just as well. raw: a part as the game reads it; on: the unit it hangs on, id: its slot's name.
function M.byContents(raw, on, id)
  if type(raw) ~= 'table' then return nil end
  local e, types, devices = dict(raw, 'mainEngine'), {}, {}
  for _, r in ipairs((rows(raw, 'powertrain'))) do if r[1] ~= 'type' then types[tostring(r[1])] = true devices[#devices + 1] = tostring(r[2]) end end
  local nodes = rows(raw, 'nodes')
  local beams, opts = rows(raw, 'beams')
  local _, wheels = rows(raw, 'pressureWheels')
  local x, y, n = where(nodes)
  local axle = select(1, sides('', id)) or (on and (on:match('^susp_([FR])$') or on:match('^wheel_([FR])$'))) or nil
  local place = axle or (n > 0 and (y < 0 and 'F' or 'R')) or nil
  local function geared(k) return k:find('Gearbox$') or k == 'electricMotorGearbox' end

  -- (an axle may have a motor of its own beside its differential)
  if types.combustionEngine or (types.electricMotor and not types.differential) or e.torque or e.burnEfficiency then return { unit = 'engine' } end
  for k in pairs(types) do if geared(k) then return { unit = 'gearbox' } end end
  if dict(raw, 'gearbox').gearRatios then return { unit = 'gearbox' } end
  if (raw.n2o or e.nitrousOxideInjection) and n < 30 then return { unit = 'n2o' } end
  for _, r in ipairs((rows(raw, 'energyStorage'))) do if r[1] == 'fuelTank' or r[1] == 'electricBattery' then return { unit = 'fueltank' } end end
  if e.radiatorArea or e.radiatorEffectiveness then return { unit = 'radiator' } end
  if e.oilpanMaximumSafeG or e['oilpanNodes:'] or e.deformGroups_oilPan then return { kind = 'oilpan' } end
  if e.torqueModIntake or e.turbocharger or e.supercharger or raw.turbocharger or raw.supercharger or dict(raw, 'soundConfig')['$+intakeMuffling'] then return { kind = 'intake' } end
  if e.torqueModExhaust or (type(raw.soundConfigExhaust) == 'table' and n > 0) then return { unit = on == 'exhaust' and 'silencer' or 'exhaust' } end
  if #nodes == 0 and #beams == 0 then
    if (type(raw.mainEngine) == 'table' and not next(e) and on == 'engine') or e['$*maxTorqueRating'] or e['$*friction'] or e['$*inertia'] or e['$*maxOverTorqueDamage'] then return { kind = 'block' } end
    if e.revLimiterRPM or e['$+revLimiterRPM'] or e.revLimiterType then return { kind = 'ecu' } end
  end
  if dict(raw, 'torqueConverter').stallTorqueRatio or dict(raw, 'torqueConverter').converterDiameter then return { kind = 'converter' } end
  if dict(raw, 'clutch').clutchMass or dict(raw, 'clutch').additionalEngineInertia then return { kind = 'flywheel' } end
  if next(types) then
    for _, d in ipairs(devices) do if d:lower():find('transfer') then return { kind = 'transfer' } end end
    if types.splitShaft or types.rangeBox then return { kind = 'transfer' } end
    if types.differential then
      local a
      for _, d in ipairs(devices) do a = a or d:match('^differential_?([FR])') end
      a = a or place
      return a and { kind = 'diff', axle = a } or nil
    end
  end
  -- (a final drive is nothing but another ratio for a differential that's there)
  if #nodes == 0 and #beams == 0 then
    for k, s in pairs(raw) do
      if type(s) == 'table' and s.gearRatio and k ~= 'gearbox' then
        local a = tostring(k):match('_?([FR])$') or axle
        return a and { kind = 'final', axle = a } or nil
      end
    end
  end
  if wheels.padMaterial and #nodes == 0 then return axle and { kind = 'pads', axle = axle } or nil end
  if wheels.hubRadius or wheels.hubNodeWeight then return axle and { unit = 'wheel_' .. axle } or nil end
  if wheels.wheelTreadBeamDeform or wheels.wheelTreadBeamSpring or wheels.pressurePSI then return axle and { kind = 'tyre', axle = axle } or nil end
  if (wheels.brakeDiameter or wheels.brakeTorque) and #nodes == 0 then return axle and { kind = 'brake', axle = axle } or nil end
  if (wheels.brakeDiameter or wheels.brakeTorque) and n > 6 then return { unit = 'susp_' .. (y < 0 and 'F' or 'R') } end
  if type(raw.hydros) == 'table' and (raw.input or raw.rails or raw.slidenodes) and #nodes > 0 then return { kind = 'steering' } end
  local props = rows(raw, 'props')
  if #props > 1 and #nodes == 0 and #beams == 0 then
    for _, r in ipairs(props) do if r[1] == 'steering' then return { kind = 'steer' } end end
  end
  if raw.triggers2 and raw.soundscape and #props > 1 then return { kind = 'dash' } end
  if type(raw.torsionbars) == 'table' and not wheels.numRays and n > 0 and n < 24 and on and on:find('^susp') then
    local a = axle or place
    return a and { kind = 'swaybar', axle = a, weak = true } or nil
  end
  -- (a spring that only pushes, a damper that only brakes it, or the two in one)
  if on and on:find('^susp') and #beams > 0 and #beams <= 24 and n < 8 and not raw.triangles then
    local spring = set(opts.beamSpring, 1000)
    local damp = set(opts.beamDamp, 200) or set(opts.beamDampRebound, 200) or set(opts.beamDampFast, 100)
    if axle and (spring or damp) then return { kind = spring and damp and 'strut' or spring and 'spring' or 'shock', axle = axle, weak = true } end
  end
  -- a lid: it has a latch, and where it is says which
  local latch = false
  for _, r in ipairs((rows(raw, 'controller'))) do if r[1] == 'advancedCouplerControl' then latch = true end end
  if latch and raw.triangles and n > 5 then
    if math.abs(x) > 0.45 then return { unit = 'door_' .. (y < 0.4 and 'F' or 'R') .. (x > 0 and 'L' or 'R') } end
    if y < -0.7 then return { unit = 'bonnet' } end
    if y > 0.9 then return { unit = 'boot' } end
  end
  -- a seat: somebody can sit in it
  for _, r in ipairs(raw.flexbodies and n >= 5 and n < 20 and dict(raw, 'slots2') or {}) do
    local takes = type(r) == 'table' and (type(r.allowTypes) == 'table' and r.allowTypes or { r.type }) or {}
    for _, t in ipairs(takes) do
      if t == 'seat_occupant' then
        if y > 0.7 then return { unit = 'seat_R' } end
        return { unit = math.abs(x) > 0.15 and 'seat_F' .. (x > 0 and 'L' or 'R') or 'seat_F' }
      end
    end
  end
end

------------------------------------------------------------------------------------------
-- a car's tree

-- (what units.lua finds in one slot, by its name)
local function byName(id, model)
  local u = units.unitOf(id, model)
  return u and (u.axle and 'wheel_' .. u.axle or u.id) or nil
end
local function pieces() return require('beamngFishing/trip/pieces') end

-- One slot by itself: a unit's id, or nil.
function M.unit(name, description, part, on)
  if M.never(name, description) then return nil end
  local w = M.byWords(description, name)
  if w then return w.unit end
  local c = M.byContents(part, on, name)
  return c and c.unit or nil
end

M.DEEP = 60                 -- slots inside slots: deeper is a loop (the game gives up at 50)
M.ASK = 40                  -- of the parts that fit a slot so many are asked whether they're a mod's
M.FAMILY = 5                -- so many slots that begin with the same word: that's the car's own name
local warned = {}
local function once(key, s)
  if warned[key] then return end
  warned[key] = true
  if log then log('W', 'beamngFishing', s) end
end
M.once = once
-- (what somebody else's file says may be anything: asked for so that it can't stop us)
local function ask(what, f, a, b)
  local ok, x, y = pcall(f, a, b)
  if ok then return x, y end
  once(what .. tostring(a), 'passed over, its ' .. what .. ' cannot be read: ' .. tostring(a) .. ' (' .. tostring(x) .. ')')
end

-- (beside the trees, not in them: what's in a car's own tree is saved with it)
local marks = setmetatable({}, { __mode = 'k' })
local read = setmetatable({}, { __mode = 'k' })
function M.of(node) return marks[node] end
function M.about(tree) return read[tree] end          -- (what's known of its parts, once it has been read: nil on a car no mod has to do with)

-- Would the game itself stumble over it? (Its loader does, over a part without information, over a section that's a word.)
local TABLES = { 'slots2', 'slots', 'nodes', 'beams', 'triangles', 'quads', 'flexbodies', 'props', 'powertrain', 'pressureWheels', 'mainEngine', 'gearbox', 'controller', 'variables', 'hydros', 'torsionbars',
  'energyStorage', 'components', 'sounds', 'slidenodes', 'rails', 'glowMap', 'triggers2' }
function M.sound(name, info)
  if not info or ask('maker', info.mod, name) ~= true then return true end
  info.sane = info.sane or {}
  if info.sane[name] == nil then
    local ok, raw = pcall(info.raw, name)
    local why = not ok and tostring(raw) or type(raw) ~= 'table' and 'not there' or type(raw.information) ~= 'table' and 'no information' or nil
    for _, k in ipairs(not why and TABLES or {}) do if raw[k] ~= nil and type(raw[k]) ~= 'table' then why = k .. ' is no table' end end
    if why then once('sound' .. name, "a mod's part that is broken, left out: " .. name .. ' (' .. why .. ')') end
    info.sane[name] = why == nil
  end
  return info.sane[name]
end

function M.mark(tree, model, info)
  if type(tree) ~= 'table' or read[tree] then return tree end
  info = info or M.info(model)
  if not info then return tree end
  read[tree] = info
  info.seen = info.seen or {}
  local kindOf, byId = pieces().kindOf, pieces().byId
  -- the words most of its slots begin with
  local first, family = {}, {}
  local function count(node, depth)
    for id, c in pairs(node.children or {}) do
      local w = type(id) == 'string' and id:match('^(%w+)_')
      if w then first[w] = (first[w] or 0) + 1 end
      if type(c) == 'table' and depth < M.DEEP then count(c, depth + 1) end
    end
  end
  count(tree, 1)
  for w, n in pairs(first) do if n >= M.FAMILY then family[w] = true end end

  local function find(id, c, desc, on)
    if M.never(id, desc) then return { never = true } end
    local w = id:match('^(%w+)_')
    if w and family[w] then
      local bare = id:sub(#w + 2)
      local u = byName(bare)
      if u then return { unit = u } end
      local k, near, axle = kindOf(bare)
      if k and (axle or not k.axle) then return { kind = k.id, axle = axle, near = near } end
    end
    local part = c.chosenPartName
    if not part or part == '' then part = (c.suitablePartNames or {})[1] end
    -- (a slot without a word may have a part that says what it is)
    local words = M.plain(desc) or part and M.plain(ask('name', info.name, part))
    local k = M.byWords(words, id)
    -- (of two spoilers the plain "Spoiler")
    if k then
      k.near = 50 + #words / 100 + (k.late and 5 or 0)
      if k.seat and part then
        local x, _, n = where(rows(ask('contents', info.raw, part) or {}, 'nodes'))
        if n > 0 and math.abs(x) > 0.1 then k.unit = 'seat_F' .. (x > 0 and 'L' or 'R') end
      end
    else
      info.held = info.held or {}
      local key = tostring(part) .. '|' .. id .. '|' .. tostring(on)
      if part and info.held[key] == nil then
        info.held[key] = ask('contents', function() return M.byContents(info.raw(part), on, id) end, part) or false
      end
      k = part and info.held[key] or nil
      -- (what calls itself something we've no word for isn't what it only looks like)
      if k and k.weak and M.plain(desc) then k = nil end
      k = k and { unit = k.unit, kind = k.kind, axle = k.axle, near = 60 } or {}
    end
    -- (one within an exhaust is a piece of it: units.lua)
    if k.unit == 'silencer' and on == 'exhaust' then k.unit, k.kind = nil, 'muffler' end
    local kind = k.kind and byId[k.kind]
    if not kind then k.kind, k.axle = nil, nil
    elseif not kind.axle then k.axle = nil
    elseif not k.axle then k.axle = on and (on:match('^susp_([FR])$') or on:match('^wheel_([FR])$')) or nil end
    return k
  end

  local function walk(node, on, depth)
    if depth > M.DEEP then return once('deep' .. tostring(model), 'slots without end in a ' .. tostring(model)) end
    for id, c in pairs(node.children or {}) do
      if type(c) == 'table' and type(id) == 'string' then
        local here = byName(id, model)
        -- (the same question about the same slot is asked for every car, at every look at it)
        local key = tostring(node.chosenPartName) .. '|' .. id .. '|' .. tostring(c.chosenPartName) .. '|' .. tostring(on) .. '|' .. tostring(c.suitablePartNames and #c.suitablePartNames)
        local known = not here and info.seen[key]
        if known then marks[c], here = known, known.unit
        elseif not here and known == nil then
          local mod = ask('maker', info.mod, node.chosenPartName) == true or ask('maker', info.mod, c.chosenPartName) == true
          local fits = type(c.suitablePartNames) == 'table' and c.suitablePartNames or {}
          for i = 1, math.min(#fits, M.ASK) do mod = mod or ask('maker', info.mod, fits[i]) == true end
          if mod then
            local desc, core = ask('slots', info.slot, node.chosenPartName, id)
            local k = kindOf(id, model) and {} or find(id, c, desc, on)
            k.desc, k.mod, k.core = desc, true, core
            marks[c], here = k, k.unit
          end
          info.seen[key] = marks[c] or false
        end
        walk(c, here or on, depth + 1)
      end
    end
  end
  walk(tree, nil, 1)
  return tree
end

-- For units.list: a slot of this tree -> what units.unitOf would say to its name, if that said something. nil: no mod has to do with the car.
function M.finder(tree, model)
  M.mark(tree, model)
  if not read[tree] then return nil end
  return function(node)
    local u = marks[node] and marks[node].unit
    local axle = u and u:match('^wheel_([FR])$')
    return axle and { axle = axle } or u and units.byId[u] or nil
  end
end

------------------------------------------------------------------------------------------
-- the game's own knowledge of a model's parts

local lately, none = {}, {} -- { { model, info } }: the last few asked for; { [model] = true }: no mod in it
M.KEPT = 4
-- Whose a file is: a mod's come from the player's folder (the game's own word for it, modName, knows no unpacked ones).
local function modFile(file)
  if not (FS and FS.getFileRealPath and FS.getUserPath) then return false end
  local function plain(s) return tostring(s or ''):gsub('\\', '/'):lower() end
  local mine, at = plain(FS:getUserPath()), plain(FS:getFileRealPath(file))
  return mine ~= '' and at:sub(1, #mine) == mine
end
M.modFile = modFile

function M.info(model)
  if none[model] then return nil end
  for _, e in ipairs(lately) do if e[1] == model then return e[2] end end
  local ok, out = pcall(function()
    local io = require('jbeam/io')
    local dirs = { '/vehicles/' .. tostring(model) .. '/', '/vehicles/common/' }
    -- (none of its files a mod's: nothing to ask about)
    local files = {}
    for _, dir in ipairs(dirs) do for _, file in ipairs(FS:findFiles(dir, '*.jbeam', -1, false, false)) do if modFile(file) then files[file] = true end end end
    if not next(files) then return false end
    local ctx = io.startLoading(dirs)
    local all, whose = io.getAvailableParts(ctx), {}
    return {
      slot = function(part, id)
        local s = part and all[part] and all[part].slotInfoUi and all[part].slotInfoUi[id]
        if s then return s.description, s.coreSlot == true end
      end,
      name = function(part) return all[part] and all[part].description end,
      mod = function(part)
        if not part or not all[part] then return false end
        if whose[part] == nil then whose[part] = files[select(2, io.getPart(ctx, part)) or ''] == true end
        return whose[part]
      end,
      raw = function(part) return (io.getPart(ctx, part)) end,
    }
  end)
  if ok and out then
    table.insert(lately, 1, { model, out })
    lately[M.KEPT + 1] = nil
  else none[model] = true end
  if not ok and rawget(_G, 'be') then once('info' .. tostring(model), 'the parts of a ' .. tostring(model) .. ' cannot be read: ' .. tostring(out)) end
  return ok and out or nil
end
-- A mod is switched on or off: asked anew (core.lua).
function M.forget() lately, none = {}, {} end

return M
