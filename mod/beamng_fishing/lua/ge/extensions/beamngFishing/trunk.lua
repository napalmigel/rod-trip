-- The cars in the world as places to keep things (stow.lua has the rules, the profile the contents): which car you are
-- looking at, how much room it has, what it is called, and where a car of a kind is. Any car of yours will do, whole
-- or wrecked; traffic and parked cars are other people's. (core.lua does the putting in and taking out.)
local M = {}
local stow = require('beamngFishing/stow')

M.REACH = 1.7               -- m from the eyes to the car's side: near enough to reach in
M.SELL_M = 14               -- m: a car parked this close to a market's stall sells from its boot
M.HERE_M = 60               -- m: a car this close is one you can walk to
M.SKIP = { unicycle = true, bfish_item = true, bfish_boat = true }
M.keys = nil                -- fn(id): the key of a car that isn't one of its model's like any other (a trip's: its record's), or nil

-- A car's key in p.cars: its model, or its own.
function M.keyOf(o) return M.keys and M.keys(o:getId()) or o:getJBeamFilename() end

local names = {}            -- vehicle id -> { key, name, room }

local function theirs(id)                              -- (traffic, parked cars)
  local t, k = rawget(_G, 'gameplay_traffic'), rawget(_G, 'gameplay_parking')
  local td = t and t.getTrafficData and t.getTrafficData()
  if type(td) == 'table' and td[id] then return true end
  local kd = k and k.getParkedCarsData and k.getParkedCarsData()
  return type(kd) == 'table' and kd[id] ~= nil
end

-- Is this vehicle one to keep things in?
function M.usable(o)
  local model = o and o.getJBeamFilename and o:getJBeamFilename()
  return model ~= nil and not M.SKIP[model] and o.getSpawnWorldOOBB ~= nil and o.playerUsable ~= false
    and not (o.getActive and not o:getActive())        -- (put away: a trip's on, traffic's spare ones)
    and not theirs(o:getId())
end

-- A car: { id, key (its model), name ('Burnside Special'), room (litres) }.
function M.car(o)
  local id = o:getId()
  local key = M.keyOf(o)
  local c = names[id]
  if c and c.key == key then return c end
  local name
  local cv = rawget(_G, 'core_vehicles')
  if cv and cv.getVehicleDetails then
    local ok, d = pcall(cv.getVehicleDetails, id)
    local m = ok and type(d) == 'table' and d.model
    if type(m) == 'table' and m.Name then name = (m.Brand and m.Brand ~= '' and (m.Brand .. ' ') or '') .. m.Name end
  end
  local h = o:getSpawnWorldOOBB():getHalfExtents()
  c = { id = id, key = key, name = name or key, room = stow.room(2 * h.y, 2 * h.x, 2 * h.z) }
  names[id] = c
  return c
end

-- The car the view rests on, from camPos along camFwd, within REACH of its box (reach: m, else): M.car's, or nil.
function M.lookAt(camPos, camFwd, reach)
  if not (be and be.getObjectCount) then return nil end
  local best, bestT
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if M.usable(o) then
      local bb = o:getSpawnWorldOOBB()
      local d, h = camPos - bb:getCenter(), bb:getHalfExtents()
      local t0, t1 = 0, reach or M.REACH
      for a, half in ipairs({ h.x, h.y, h.z }) do
        local ax = bb:getAxis(a - 1)
        local s, v = d:dot(ax), camFwd:dot(ax)
        if math.abs(v) < 1e-6 then
          if math.abs(s) > half then t0, t1 = 1, 0 break end
        else
          local e0, e1 = (-half - s) / v, (half - s) / v
          if e0 > e1 then e0, e1 = e1, e0 end
          t0, t1 = math.max(t0, e0), math.min(t1, e1)
          if t0 > t1 then break end
        end
      end
      if t0 <= t1 and (not bestT or t0 < bestT) then best, bestT = o, t0 end
    end
  end
  return best and M.car(best) or nil
end

-- The cars within m of pos by their sides, the nearest first (M.car's).
function M.near(pos, within)
  local out = {}
  if not (be and be.getObjectCount) then return out end
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if M.usable(o) then
      local bb = o:getSpawnWorldOOBB()
      local d, h, sum = pos - bb:getCenter(), bb:getHalfExtents(), 0
      for a, half in ipairs({ h.x, h.y, h.z }) do sum = sum + math.max(0, math.abs(d:dot(bb:getAxis(a - 1))) - half) ^ 2 end
      if sum <= within * within then out[#out + 1] = { d = sum, o = o } end
    end
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  for i, e in ipairs(out) do out[i] = M.car(e.o) end
  return out
end

-- The nearest car of a model (key) to pos: the vehicle, m away, the way to it (vec3); nil: none in the world. On a server yours
-- before somebody else's of that model.
M.own = nil                  -- fn(id): is it yours (session.lua)
function M.find(key, pos)
  if not (be and be.getObjectCount) then return nil end
  local best, bestD, bestV, bestOwn
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if o and o.getJBeamFilename and M.keyOf(o) == key and M.usable(o) then
      local v = vec3(o:getPosition()) - pos
      local own = not M.own or M.own(o:getId())
      if not bestD or (own and not bestOwn) or (own == bestOwn and v:length() < bestD) then best, bestD, bestV, bestOwn = o, v:length(), v, own end
    end
  end
  return best, bestD, bestV
end

function M.forget() names = {} end

return M
