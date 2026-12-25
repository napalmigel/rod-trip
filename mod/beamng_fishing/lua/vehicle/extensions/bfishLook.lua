-- How a car's metal is bent, for the others on a server: BeamMP sends where a car is, and which of its joint groups tore, never a dent. A player's own car tells its shape in a few kB (trip/convoy.lua
-- sends it, when the car has come to rest), a friend's copy of it takes it on where it stands. Only what stays bent counts: metal whose joints have another length for good, not a spring that's down.
--   tell()       answers beamngFishing_core.session.cars.says(id, '<json>'): { n = { [node's name] = { x, y, z } (mm off where the model has it) }, t = { torn joints: 'a|b' } }
--   take(json)   that shape onto this car
local couple = require('bfishCouple')
local M = {}

M.OFF_M = 0.01              -- m a node is off its place: less isn't told
M.BENT = 0.004              -- a joint's length changed by this share of what it was made: it's bent for good
M.FULL = 14500              -- letters that go into one message: the smallest dents are left out of a longer one
M.MOST_M = 1.5              -- m: farther off, it's no dent but a piece that has come off

-- What carries it and drives it stays as BeamMP has it: hardly seen, and a hub 2 cm off lost its wheel on the copy.
local BELOW = { 'suspension', '_ifs', 'control_arm', 'lowerarm', 'upperarm', 'hub', 'strut', 'steer', 'axle', 'halfshaft', 'driveshaft', 'differential', 'wheel', 'tire', 'spring', 'shock', 'coilover', 'leaf', 'swaybar', 'brake', 'engine', 'transmission', 'transfer', 'exhaust' }
local function below(part)
  part = tostring(part):lower()
  for _, w in ipairs(BELOW) do if part:find(w, 1, true) then return true end end
  return false
end

local moved = {}            -- this copy: the names of the nodes that aren't where the model has them, by us

local function shop()
  if not bfishShop then extensions.load('bfishShop') end
  return bfishShop
end
local function plain(k) return not k:find('^[wc]:') end       -- (a tyre's, a hubcap's: they turn)

-- Metal that keeps its length: no spring, no tyre, nothing the game itself draws longer and shorter.
local function metal(b, turns) return (b.beamType or 0) == 0 and not b.wheelID and not turns[b.cid] and not b.beamPrecompressionTime end
local function turning()
  local out = {}
  for _, x in ipairs(hydros and hydros.hydros or {}) do if x.beamCID then out[x.beamCID] = true end end
  return out
end

function M.shape()
  local s = shop()
  local name, turns, bent, torn = s.nameNodes(), turning(), {}, {}
  for _, e in ipairs(s.nameBeams(name)) do
    local b = e[2]
    if plain(name[b.id1]) and plain(name[b.id2]) and not below(b.partOrigin) then
      if obj:beamIsBroken(b.cid) then torn[#torn + 1] = e[1]
      elseif metal(b, turns) then
        local made = obj:getBeamRefLength(b.cid)
        if made > 0.01 and math.abs(obj:getBeamRestLength(b.cid) / made - 1) > M.BENT then bent[b.id1], bent[b.id2] = true, true end
      end
    end
  end
  -- (with something bent, all that stands elsewhere is told: what a bent wing pushed aside is as straight as it was)
  local list, hubs = {}, {}
  for _, w in pairs(v.data.wheels or {}) do for _, k in ipairs({ 'node1', 'node2', 'nodeArm', 'torqueArm' }) do if w[k] then hubs[w[k]] = true end end end
  local f, base = next(bent) and s.stands(), obj:getPosition()
  for c, k in pairs(f and name or {}) do
    local n, p = v.data.nodes[c], obj:getNodePosition(c)
    local x, y, z = s.toCar(f, p.x + base.x, p.y + base.y, p.z + base.z)
    x, y, z = x - n.pos.x, y - n.pos.y, z - n.pos.z
    local d = math.sqrt(x * x + y * y + z * z)
    if d > M.OFF_M and d < M.MOST_M and plain(k) and not hubs[c] and not below(n.partOrigin) then list[#list + 1] = { d, k, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5), math.floor(z * 1000 + 0.5) } end
  end
  table.sort(list, function(a, b) if a[1] ~= b[1] then return a[1] > b[1] end return a[2] < b[2] end)
  table.sort(torn)
  local n, t, long = {}, {}, 20
  for _, e in ipairs(list) do
    long = long + #e[2] + 22
    if long < M.FULL * 0.75 then n[e[2]] = { e[3], e[4], e[5] } end
  end
  long = math.min(long, M.FULL * 0.75)
  for _, k in ipairs(torn) do
    long = long + #k + 3
    if long < M.FULL then t[#t + 1] = k end
  end
  return { n = n, t = t }
end

function M.tell()
  local json = jsonEncode(M.shape())
  obj:queueGameEngineLua(string.format('if beamngFishing_core and beamngFishing_core.session.cars then beamngFishing_core.session.cars.says(%d,%q) end', obj:getId(), json))
end

function M.take(json)
  local ok, t = pcall(jsonDecode, json)
  if not ok or type(t) ~= 'table' or type(t.n) ~= 'table' then return 0 end
  local s = shop()
  local name, cid = s.nameNodes()
  local f, base = s.stands(), obj:getPosition()
  if not f then return 0 end
  s.deafen()                                           -- (a shape put on is no blow to its engine)
  local shut, lids = {}, s.latches()                   -- (what holds together now does so after)
  for _, e in ipairs(couple.pairs(v.data.nodes)) do if obj:nodeLength(e[1], e[2]) <= e.start then shut[#shut + 1] = e end end
  local off, n = {}, 0
  for k in pairs(moved) do if cid[k] then off[cid[k]] = { 0, 0, 0 } end end         -- (pulled straight since)
  moved = {}
  for k, d in pairs(t.n) do
    local c = plain(k) and cid[k]
    local x, y, z = tonumber(d[1]), tonumber(d[2]), tonumber(d[3])
    if c and x and y and z and x * x + y * y + z * z < (M.MOST_M * 1000) ^ 2 then off[c], moved[k], n = { x / 1000, y / 1000, z / 1000 }, true, n + 1 end
  end
  local at, set = {}, {}
  for c in pairs(name) do local p = obj:getNodePosition(c) at[c] = { p.x, p.y, p.z } end
  for c, d in pairs(off) do
    local p = v.data.nodes[c].pos
    local x, y, z = s.toWorld(f, p.x + d[1], p.y + d[2], p.z + d[3])
    set[c] = { x - base.x, y - base.y, z - base.z }
  end
  for c, p in pairs(set) do at[c] = p obj:setNodePosition(c, vec3(p[1], p[2], p[3])) end
  local torn, turns = {}, turning()
  for _, k in ipairs(type(t.t) == 'table' and t.t or {}) do torn[k] = true end
  for _, e in ipairs(s.nameBeams(name)) do
    local b = e[2]
    if obj:beamIsBroken(b.cid) then                    -- (torn already, by BeamMP's word or ours)
    elseif torn[e[1]] then obj:breakBeam(b.cid)
    elseif (set[b.id1] or set[b.id2]) and (b.beamType or 0) ~= 3 and not b.wheelID and not turns[b.cid] then
      -- (it rests where it is now, or it would tear)
      local p, q = at[b.id1], at[b.id2]
      local is = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
      if (b.beamType or 0) ~= 7 or is < obj:getBeamRestLength(b.cid) then obj:setBeamLength(b.cid, is) end
    end
  end
  couple.commit(shut)
  s.catch(lids, {})
  return n
end

return M
