-- The ducks on a lake: a few mallards paddling about in company, looking round, tipping up to feed, asleep with their heads
-- tucked away at night; shy of you, off in a hurry from a splash near them. Only there to be watched. Pure: the random
-- source is passed in, and the water is asked of through wet(x, y) (tests/test_ducks.lua); evening.lua finds them a place,
-- draws and voices them.
local M = {}

M.FLOCK = { 3, 6 }           -- how many keep together
M.CRUISE = 0.34              -- m/s: paddling about
M.HURRY = 1.5                -- m/s: away from something
M.SHY_M = 7                  -- m: nearer than this you worry them
M.SPLASH_M = 9               -- m: as near a splash does
M.ALARM_S = { 4, 8 }         -- s they keep going then
M.ROAM_M = 14                -- m from where they were found they wander
M.STAY_S = { 14, 45 }        -- s before they drift on to another place
M.APART_M = 0.9              -- m they keep from each other
M.COMPANY_M = 3.2            -- m: farther from the others than this, one hurries after
M.TURN = 1.1                 -- rad/s a duck turns at its ease (in a hurry: three times that)
M.FEED_S = { 2.2, 4.5 }      -- s tipped up, tail in the air
M.AHEAD_M = 1.0              -- m: the water felt for ahead of it
M.HEAD_AT = { 0.140, 0.065 } -- m ahead of and over its middle: where the head turns (tools/assets/ducks.py's NECK)

local function between(r, rand) return r[1] + (r[2] - r[1]) * rand() end

local function newBird(x, y, z, drake, rand)
  return { x = x, y = y, z = z, h = rand() * 2 * math.pi, v = 0, drake = drake, tip = 0, tuck = 0, yaw = 0, yawTo = 0,
    lookIn = rand() * 3, doing = 'swim', left = 2 + 5 * rand(), feelIn = rand() * 0.4, bob = rand() * 6.28,
    slotX = (rand() * 2 - 1) * 1.6, slotY = (rand() * 2 - 1) * 1.6 }
end

-- A flock round x, y (the water's height z there).
function M.new(x, y, z, rand)
  local n = M.FLOCK[1] + math.floor(rand() * (M.FLOCK[2] - M.FLOCK[1] + 1))
  local f = { x = x, y = y, tx = x, ty = y, moveIn = 5 + 10 * rand(), alarm = 0, quackIn = 6 + 20 * rand(), events = {}, birds = {} }
  for i = 1, n do
    f.birds[i] = newBird(x + (rand() * 2 - 1) * 2.2, y + (rand() * 2 - 1) * 2.2, z, i % 2 == 1, rand)
  end
  return f
end

-- The world moved by d (BeamNG.Earth's origin).
function M.shift(f, d)
  f.x, f.y, f.tx, f.ty = f.x + d.x, f.y + d.y, f.tx + d.x, f.ty + d.y
  for _, b in ipairs(f.birds) do b.x, b.y, b.z = b.x + d.x, b.y + d.y, b.z + d.z end
end

-- Frightened by something at x, y (within m): away from it. True: they heard it.
function M.startle(f, x, y, m, rand)
  for _, b in ipairs(f.birds) do
    if (b.x - x) ^ 2 + (b.y - y) ^ 2 < m * m then
      if f.alarm <= 0 then f.events[#f.events + 1] = { kind = 'quack', x = b.x, y = b.y, z = b.z, loud = 1 } end
      f.alarm, f.fromX, f.fromY = between(M.ALARM_S, rand), x, y
      return true
    end
  end
  return false
end

-- What happened since the last call: { kind = 'quack' | 'dip', x, y, z, loud } ...
function M.takeEvents(f)
  local e = f.events
  f.events = {}
  return e
end

local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- Advance dt s. c: px, py: you; wet(x, y): the water's height there, nil: none to swim in; night: asleep then.
function M.step(f, dt, c, rand)
  if dt <= 0 then return end
  f.alarm = math.max(0, f.alarm - dt)
  if c.px then M.startle(f, c.px, c.py, M.SHY_M, rand) end
  f.moveIn = f.moveIn - dt
  if f.moveIn <= 0 then
    f.moveIn = between(M.STAY_S, rand)
    local a, d = rand() * 2 * math.pi, M.ROAM_M * math.sqrt(rand())
    local x, y = f.x + math.cos(a) * d, f.y + math.sin(a) * d
    if not c.night and c.wet(x, y) then f.tx, f.ty = x, y end
  end
  f.quackIn = f.quackIn - dt
  if f.quackIn <= 0 then
    f.quackIn = 18 + 60 * rand()
    local b = f.birds[1 + math.floor(rand() * #f.birds)]
    if b and not c.night then f.events[#f.events + 1] = { kind = 'quack', x = b.x, y = b.y, z = b.z, loud = 0.5 } end
  end
  local mx, my = 0, 0
  for _, b in ipairs(f.birds) do mx, my = mx + b.x / #f.birds, my + b.y / #f.birds end

  for _, b in ipairs(f.birds) do
    local hurry = f.alarm > 0
    b.left = b.left - dt
    if hurry then b.doing = 'swim' b.left = math.max(b.left, 0.5)
    elseif c.night then b.doing = 'sleep'
    elseif b.left <= 0 or b.doing == 'sleep' then
      local u = rand()
      if b.doing == 'swim' and u < 0.35 then
        b.doing, b.left = 'feed', between(M.FEED_S, rand)
        f.events[#f.events + 1] = { kind = 'dip', x = b.x, y = b.y, z = b.z }
      elseif b.doing == 'swim' and u < 0.7 then b.doing, b.left = 'look', 2 + 5 * rand()
      else b.doing, b.left = 'swim', 3 + 8 * rand() end
    end
    -- where to: its own place in the flock (away from what frightened it), clear of the others
    local wx, wy = f.tx + b.slotX - b.x, f.ty + b.slotY - b.y
    local far = math.sqrt(wx * wx + wy * wy)
    local want = 0
    if hurry then
      wx, wy = b.x - f.fromX, b.y - f.fromY
      want = M.HURRY
    elseif b.doing == 'swim' or b.doing == 'look' then
      local lost = math.sqrt((b.x - mx) ^ 2 + (b.y - my) ^ 2)
      want = b.doing == 'swim' and far > 0.5 and M.CRUISE * math.min(1, far / 1.2) or 0
      if lost > M.COMPANY_M then want = M.CRUISE * 1.7 end
    end
    for _, o in ipairs(f.birds) do
      if o ~= b then
        local dx, dy = b.x - o.x, b.y - o.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < M.APART_M then
          local k = (M.APART_M - d) / math.max(0.05, d) * 3
          wx, wy, want = wx + dx * k, wy + dy * k, math.max(want, 0.12)
        end
      end
    end
    -- the water felt for ahead: land there, and it turns back to where they were found
    b.feelIn = b.feelIn - dt
    if b.feelIn <= 0 then
      b.feelIn = 0.35 + 0.2 * rand()
      b.toZ = c.wet(b.x, b.y) or b.toZ
      b.blocked = want > 0.05 and not c.wet(b.x + math.cos(b.h) * M.AHEAD_M, b.y + math.sin(b.h) * M.AHEAD_M)
    end
    if b.blocked then wx, wy = f.x - b.x, f.y - b.y end
    b.z = b.z + ((b.toZ or b.z) - b.z) * math.min(1, dt * 2)
    if want > 0 and wx * wx + wy * wy > 1e-6 then
      local turn = wrap(math.atan2(wy, wx) - b.h)
      local most = M.TURN * (hurry and 3 or 1) * dt
      b.h = b.h + math.max(-most, math.min(most, turn * math.min(1, dt * 3)))
      if math.abs(turn) > 1.2 then want = want * 0.4 end                 -- (round first, then on)
    end
    if b.blocked then want = math.min(want, 0.15) end
    b.v = b.v + (want - b.v) * math.min(1, dt * (hurry and 3 or 1.2))
    b.x, b.y = b.x + math.cos(b.h) * b.v * dt, b.y + math.sin(b.h) * b.v * dt
    b.bob = b.bob + dt * (1.6 + 5 * b.v)

    -- its pose: tipped up, the head tucked away, the head looking about
    b.tip = b.tip + ((b.doing == 'feed' and 1 or 0) - b.tip) * math.min(1, dt * 4)
    b.tuck = b.tuck + ((b.doing == 'sleep' and 1 or 0) - b.tuck) * math.min(1, dt * 1.2)
    b.lookIn = b.lookIn - dt
    if b.lookIn <= 0 then
      b.lookIn = 0.8 + 3.2 * rand()
      b.yawTo = (b.doing == 'look' and 1.5 or 0.5) * (rand() * 2 - 1)
      if hurry then b.yawTo = 0 end
    end
    b.yaw = b.yaw + (b.yawTo - b.yaw) * math.min(1, dt * 7)
  end
end

return M
