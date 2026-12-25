-- No. 7: a machine that drove this road before you. Its words are in the lunchboxes (tins.lua); at the end of the first road stands its car, the better
-- engine still thinking in it, the door gone, a folding chair beside it: it went on on foot, and says so in the boxes of the roads after. The car is one of the
-- world's wrecks (world.lua streams it as any other), the best one of the trip, and yours if you want it.
-- Pure (tests/test_career.lua) but for M.put, which writes it into the world's books.
local M = {}

M.ID = 'no7'
M.NEAR = { 14, 230 }        -- m from the last stop's middle the car stands
M.APART = 9                 -- m from any other wreck
M.KINDS = { lot = 60, ['end'] = 40, roadside = 0, camp = 30, station = -40 }     -- a place's kind is worth so many m nearer

-- The first road's words, by the stop (they go round if a road is longer); the last one of it: LAST (WET: with water by it).
M.FIRST = {
  'I was told there is water at the end of this road. I was also told the car was fine.',
  'Left you a beer. It is not for you, it is for the hammer. You will understand.',
  'The first time it boils you panic. The second time you fish. Bring worms to every breakdown.',
  'Traded the engine for a better one and a goose. The goose left. The engine is still thinking about it.',
  'If you find my door, keep it. It never closed anyway.',
  'Plugged myself into the lighter last night. In the morning we were both flat. That is friendship.',
}
M.LAST = 'This is the end of the road. I looked. There is another one behind it. The car stays here, it has earned it. Take it if you like. I go on on foot.'
M.WET = 'There is water. They did not lie about that. I sat by it for a day and nothing broke. The car stays here, it has earned it. Take it if you like. I go on on foot.'
-- ... and of all the roads after it
M.LATER = {
  'On foot now. You see more. Mostly how slow you are.',
  'A man with a tow truck gave me a ride. He did not say a word all the way. Good man.',
  'Rain. I squeaked so loudly that the fish left. Carry oil.',
  'A crow has been following me for two days. I think it wants the battery.',
  'Found a car today, better than ours. Looked at it for an hour and walked on. I do not know why. It is still there.',
  'Slept in a barn. Somebody had slept there before me. We are all on the same road, only not at the same time.',
  'Caught nothing all day. Best day so far.',
  'If you read these in the wrong order: so did I.',
}
M.LATER_LAST = { 'Water again. There is always water, if you go long enough. I am not far ahead.', 'I sat here till the stars were out. One of them was a satellite. I waved.',
  'End of another road. I have stopped counting. You should start: somebody has to.' }

-- The word in the box at stop n of a road (roads: which road of the trip, 1 the first; last: its end; wet: with water; read: how many words of the later roads were read).
function M.word(n, last, wet, roads, read)
  if (roads or 1) <= 1 then return last and (wet and M.WET or M.LAST) or M.FIRST[(n - 1) % #M.FIRST + 1] end
  if last then return M.LATER_LAST[(roads - 2) % #M.LATER_LAST + 1] end
  return M.LATER[(read or 0) % #M.LATER + 1]
end

-- Where its car stands: the best of places (spots.lua's: { x, y, z, dx, dy, kind, car }) near a stop, clear of the wrecks there are ({ x, y } ...); nil: nowhere.
function M.spot(stop, places, wrecks)
  local best, bestS
  for _, p in ipairs(places) do
    local d = math.sqrt((p.x - stop.x) ^ 2 + (p.y - stop.y) ^ 2)
    local ok = p.car and M.KINDS[p.kind] ~= nil and not p.inside and d >= M.NEAR[1] and d <= M.NEAR[2]
    for _, w in ipairs(wrecks or {}) do ok = ok and (w.x - p.x) ^ 2 + (w.y - p.y) ^ 2 > M.APART ^ 2 end
    if ok then
      local s = d - M.KINDS[p.kind]
      if not bestS or s < bestS then best, bestS = p, s end
    end
  end
  return best
end

-- The car itself: a record of the world's (wrecks.lua's kind).
function M.car(p)
  local units = {}
  for _, u in ipairs({ 'engine', 'gearbox', 'radiator', 'exhaust', 'fueltank', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'susp_F', 'susp_R', 'bonnet', 'boot', 'door_FR', 'bumper_F', 'bumper_R',
    'wing_L', 'wing_R', 'seat_FL', 'seat_FR', 'headlight_L', 'headlight_R', 'windscreen' }) do units[u] = { cond = 0.82, km = 412000 } end
  units.engine, units.radiator.cond = { cond = 0.88, km = 86000 }, 0.9          -- (not its first)
  units.door_FL = { cond = 0, km = 412000, gone = true }
  return { id = M.ID, model = 'covet', config = '15zxi_M', owner = 'world', must = true, name = "No. 7's Covet", full = "No. 7's Covet", year = 1991, state = 'abandoned', how = 'parked', off = { 'door_FL' },
    units = units, km = 412000, looks = 0.45, good = 'engine', habit = 'greets', seed = 7,
    paint = { baseColor = { 0.42, 0.10, 0.06, 1 }, metallic = 0, roughness = 0.8, clearcoat = 0.05, clearcoatRoughness = 0.9 },
    fluids = { fuel = 0.45, oil = 0.85, coolant = 0.8, water = 0.1, battery = 0.55 }, engine = { gasket = false, rings = false, bearings = false, km = 86000 },
    dress = { hits = {}, flat = {}, open = {} }, place = { id = M.ID, kind = p.kind, site = M.ID, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, ux = p.ux, uy = p.uy, uz = p.uz } }
end

-- What it left beside it, on the side of the missing door: { { id, x, y, dx, dy } ... } (camp gear).
function M.beside(p)
  local lx, ly = -p.dy, p.dx
  return { { id = 'chair', x = p.x + lx * 2.6, y = p.y + ly * 2.6, dx = lx, dy = ly }, { id = 'beer', x = p.x + lx * 2.9 + p.dx * 0.6, y = p.y + ly * 2.9 + p.dy * 0.6, dx = 1, dy = 0 },
    { id = 'rest', x = p.x + lx * 3.4, y = p.y + ly * 3.4, dx = lx, dy = ly } }
end

-- Into the world's books (world: that area's state): true when it stands there now (or did already).
function M.put(world, stop, places)
  if type(world) ~= 'table' or type(world.wrecks) ~= 'table' or type(world.finds) ~= 'table' then return false end
  if world.wrecks[M.ID] then return true end
  local at = {}
  for _, r in pairs(world.wrecks) do if r.place then at[#at + 1] = r.place end end
  local p = M.spot(stop, places, at)
  if not p then return false end
  world.wrecks[M.ID] = M.car(p)
  for i, t in ipairs(M.beside(p)) do
    local id = M.ID .. ':' .. i
    world.finds[id] = { id = id, x = t.x, y = t.y, z = p.z, dx = t.dx, dy = t.dy, thing = { kind = 'camp', id = t.id }, by = M.ID, site = M.ID, feel = true }
  end
  return true
end

return M
