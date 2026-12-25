-- Doors, bonnets, boot lids and tailgates by hand, on any car in a trip (yours, a wreck). On a handle it's the game's own way (core/vehicleTriggers.lua: its
-- dot, its prompt, the left mouse), and what it lets go of or draws to, the car's side takes on from there: it opens all the way and stays, it shuts and
-- catches (handled). Ours is for where the game has no handle in reach: E on a lid's own metal opens it and shuts it, whatever is in your hands, and in a
-- seat Y does it with the door beside you. The swinging, the holding and the latching are the car's (lua/vehicle/extensions/bfishLids.lua); here: what is
-- known of every car's lids and what your eyes rest on. fluids.lua sets it up, loads it into the cars round you and passes the answers on.
-- For the others (ctx.area('fluids').lids):
--   state(vid, which)    'shut', 'open', 'gone', or nil: it has none, or isn't known yet. which: 'bonnet', 'boot', 'tailgate', 'door_FL' .. 'door_RR', or 'engine':
--                        the lid over the engine, wherever that is
--   use(vid, which, open)   open it (true), shut it (false), the other way (nil)
--   list(vid)            { { id, kind, name, state, engine, tied, tris = { node ids, three a triangle } } ... }
--   hit(from, way, m)    the lid a ray meets first within m: { car, lid, d }, or nil
-- A sound lid that something holds up isn't forced: the car tells whom it touched, and a line says what is in the way.
local items = require('beamngFishing/items')
local trunk = require('beamngFishing/trunk')

local M = {}

M.REACH = 2.3               -- m from the eyes to a lid's metal
M.NEAR_M = 8                -- m to a car's middle: farther, it isn't asked
M.AFTER_S = 0.1             -- s after a handle was used the car is asked to go on with it (the game's own latch and its sound first)

local cx, tell, nameOf      -- the area's context, its tell(vid, lua), its name for a car
local cars = {}             -- vid -> { its lids }
local made = {}             -- vid -> the car's data as it was when they came: a car made anew under the same id has other nodes under the same numbers, and
                            -- its old lids would hang about it like ghosts (a boot across a door, 24 December 2026)

function M.setup(c, t, n) cx, tell, nameOf = c, t, n end

------------------------------------------------------------------------------------------
-- what is known (pure)

local function dataOf(id)
  local cv = rawget(_G, 'core_vehicle_manager')
  local d = cv and cv.getVehicleData and cv.getVehicleData(id)
  return d and d.vdata or nil
end

-- Its lids, if they are still those of the car that stands there.
local function lidsOf(id)
  if cars[id] and made[id] ~= dataOf(id) then cars[id], made[id] = nil, nil end
  return cars[id]
end

local function find(id, which)
  for _, l in ipairs(lidsOf(id) or {}) do if l.id == which or (which == 'engine' and l.engine) then return l end end
end

-- What holds a lid up, in a line. who: what the lid touched, { 'you' | 'engine', 'Bruckell Moonhawk' ... } (none: a wall, or nobody knows).
function M.heldLine(lid, who)
  local what = lid:lower()
  for _, w in ipairs(who) do if w == 'you' then return 'Step back: you block the ' .. what end end
  return who[1] and string.format('The %s blocks the %s', who[1], what) or 'Something blocks the ' .. what
end

-- By their vehicles' ids; the one nearest to the lid first.
local function names(id, lid, ids)
  local you, o, out = getPlayerVehicle and getPlayerVehicle(0), be:getObjectByID(id), {}
  local at = vec3(0, 0, 0)
  for i = 1, #lid.tris do at = at + o:getNodePosition(lid.tris[i]) end
  at = vec3(o:getPosition()) + at / math.max(1, #lid.tris)
  for _, k in ipairs(ids or {}) do
    local x = be:getObjectByID(k)
    if x and k ~= id then
      local it = items.get(k)
      local thing = it and (it.data and it.data.name or require('beamngFishing/sharing').title(it.kind, it.data))
      local name = you and you:getId() == k and 'you' or thing and thing:sub(1, 1):lower() .. thing:sub(2) or nameOf(k)
      out[#out + 1] = { name, (vec3(x:getPosition()) - at):length() }
    end
  end
  table.sort(out, function(a, b) return a[2] < b[2] end)
  for i, e in ipairs(out) do out[i] = e[1] end
  return out
end

-- (held: { id = a lid's, who = { vehicle ids } })
function M.heldUp(id, held)
  local l = find(id, held.id)
  if not (l and be:getObjectByID(id)) then return end
  cx.sfx.play('thud', 0.35)
  local ok, who = pcall(names, id, l, held.who)
  cx.banner(M.heldLine(l.name, ok and who or {}))
end

-- A car's words on its lids: the triangles come once, the states often.
function M.says(id, list)
  local had = {}
  for _, l in ipairs(lidsOf(id) or {}) do had[l.id] = l end
  for _, l in ipairs(list) do
    l.tris, l.hinge = l.tris or had[l.id] and had[l.id].tris, l.hinge or had[l.id] and had[l.id].hinge
    l.prop = had[l.id] and had[l.id].tris == l.tris and had[l.id].prop or nil
    if not l.tris then return end                      -- (its triangles aren't here yet: they come with the next words)
  end
  cars[id], made[id] = list, dataOf(id)
end

function M.state(id, which)
  local l = find(id, which)
  return l and l.state or nil
end
function M.list(id) return lidsOf(id) or {} end
function M.get(id, which) return find(id, which) end
function M.known(id) return lidsOf(id) ~= nil end
function M.drop(id) cars[id], made[id] = nil, nil end
function M.clear() cars, made = {}, {} end

-- Something stands up out of the boot: its lid comes down on that and stays ajar, rad: so far (0: nothing in its way). It follows from what lies there (outing.lua, ajar.lua).
function M.prop(id, which, rad)
  local l = find(id, which)
  if not l or l.state == 'gone' then return end
  l.prop = rad > 0 and rad or nil
  tell(id, string.format('bfishLids.prop(%q,%.3f)', l.id, rad))
end

function M.use(id, which, open)
  local l = find(id, which)
  if not l or l.state == 'gone' then return false end
  if open == nil then open = l.state == 'shut' end
  tell(id, string.format('bfishLids.use(%q,%s)', l.id, tostring(open)))
  l.state = open and 'open' or 'shut'
  return true
end

------------------------------------------------------------------------------------------
-- the eyes

function M.hit(from, way, reach)
  local best
  for id in pairs(cars) do
    local list = lidsOf(id) or {}
    local o = be:getObjectByID(id)
    local base = o and #list > 0 and vec3(o:getPosition())
    if base and (base - from):length() < M.NEAR_M and not (trunk.own and not trunk.own(id)) then
      local at = {}
      local function p(n)
        local q = at[n]
        if not q then q = base + o:getNodePosition(n) at[n] = q end
        return q
      end
      for _, l in ipairs(list) do
        local t = l.tris
        if l.state ~= 'gone' then
          for i = 1, #t - 2, 3 do
            local d = intersectsRay_Triangle(from, way, p(t[i]), p(t[i + 1]), p(t[i + 2]))
            if d and d > 0.1 and d < reach and (not best or d < best.d) then best = { car = id, lid = l, d = d } end
          end
        end
      end
    end
  end
  -- (only the first metal the eyes meet: a lid behind another panel, or behind a wall, isn't looked at)
  if best and M.blocked and M.blocked(from, from + way * best.d) then return nil end
  return best
end

-- Is one of the game's own handles under the screen's middle? Then it is its turn, and ours steps aside. (It aims with the cursor while the mouse looks
-- round, but the mod holds that in the middle.)
function M.handle()
  local vt = rawget(_G, 'core_vehicleTriggers')
  local s = vt and vt.state
  return s ~= nil and s.crosshairHasTarget == true and s.allowInteraction ~= false
end

-- The latches a car's action works on, by the names in it ("controller.getControllerSafe('trunkCoupler').toggleGroup()").
function M.latchesIn(command)
  local out = {}
  for name in tostring(command or ''):gmatch("[gG]etController%a*%(%s*['\"]([%w_%-]+)['\"]") do out[#out + 1] = name end
  return out
end

-- One was used (the game's hook onVehicleTriggersExecuteLink; value 1: pressed): the car goes on with the lid that latch is on.
local due = {}
function M.handled(lnk, value, id)
  if value ~= 1 or not cars[id] or type(lnk) ~= 'table' then return end
  local d = core_vehicle_manager and core_vehicle_manager.getVehicleData(id)
  local action = d and d.vdata and d.vdata.inputActions and d.vdata.inputActions[lnk.inputAction]
  for _, name in ipairs(M.latchesIn(action and action.onDown)) do due[#due + 1] = { id = id, name = name, s = M.AFTER_S } end
end

function M.update(dt)
  for i = #due, 1, -1 do
    due[i].s = due[i].s - dt
    if due[i].s <= 0 then
      tell(due[i].id, string.format('bfishLids.handled(%q)', due[i].name))
      table.remove(due, i)
    end
  end
end

M.looker = { order = 25 }
function M.looker.look(camPos, camFwd, carrying)
  if not (cx and cx.active()) or (not carrying and M.handle()) then return nil end
  local h = M.hit(camPos, camFwd, M.REACH)
  if not h then return nil end
  local l, bare = h.lid, not carrying
  if l.kind == 'door' and l.state == 'shut' and require('beamngFishing/outing').shutTo(h.car) then return nil end      -- (for sale: beside it there's hardly anything but doors, and its price is what's wanted there)
  local what = l.name:lower()
  if l.state == 'shut' then
    local s = { name = bare and l.name or nil, detail = nameOf(h.car) .. (l.ajar and ' · ajar' or ''), keys = { { key = 'E', text = 'Open ' .. what } }, lid = l,
      use = function() M.use(h.car, l.id, true) end }
    local a = bare and M.push and M.push.at(camPos, camFwd, h.car)       -- (its end, to be leaned on)
    return a and M.push.add(s, a) or s
  end
  local function shut() M.use(h.car, l.id, false) end
  return { name = bare and l.name or nil, detail = nameOf(h.car), lid = l, keys = { { key = 'E', text = 'Close ' .. what } }, use = shut,
    grab = bare and function(down) if down then shut() end end or nil }
end

-- The door nearest to a point (state: only one in it), within m; or nil.
function M.door(id, from, m, state)
  local o = be:getObjectByID(id)
  local best, bestD
  for _, l in ipairs(o and M.list(id) or {}) do
    if l.kind == 'door' and l.state ~= 'gone' and (not state or l.state == state) and l.tris[1] then
      local c = vec3(0, 0, 0)
      for i = 1, #l.tris do c = c + o:getNodePosition(l.tris[i]) end
      local d = (vec3(o:getPosition()) + c / #l.tris - from):length()
      if d < m and (not bestD or d < bestD) then best, bestD = l, d end
    end
  end
  return best
end

-- You got in: the door beside you shuts behind you.
function M.entered(id, from)
  local l = M.door(id, from, 3, 'open')
  if l then M.use(id, l.id, false) end
end

return M
