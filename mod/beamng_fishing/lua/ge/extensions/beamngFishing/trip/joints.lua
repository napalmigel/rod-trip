-- What you do to your own joints: the oil bottle (a diner's ketchup bottle; each squeeze a drop where it squeaks; filled at the reactor's tap, or from a can of engine
-- oil) and the wire brush (rust off, arm by arm). Tools, as the debender is (hands.lua): picked up they stay in your hands, the left mouse
-- held works them, the right puts them down. An oil bottle's record: it.data.l.
local items = require('beamngFishing/items')
local sfx = require('beamngFishing/sfx')
local M = {}

M.CAN_L = 0.25              -- l an oil bottle holds
M.SQUEEZE_S = 0.42          -- s between squeezes, held
M.SQUEEZE_L = 0.018         -- l a squeeze gives: a dry you is a dozen of them
M.BRUSH_S = 9               -- s of brushing from rusted through to shiny
M.STROKE_S = 0.38
M.REST = { 0.24, 0.62, -0.26 }   -- m right, ahead, up: held at rest
M.WORK = { 0.03, 0.50, -0.25 }   -- ... and at work, at your own elbow

local cx, robot
local down, t, beat = false, 0, 0
local work = 0              -- 0 .. 1: brought to your joint
local oiler, brush

function M.setup(c, r) cx, robot = c, r end

local function say(text, sound, volume, pitch)
  if text then cx.st().banner = text end
  if sound then sfx.play(sound, volume, pitch) end
  cx.send()
end

local function litres(it) return math.max(0, math.min(M.CAN_L, tonumber(it.data.l) or 0)) end

-- An oil bottle (its item id) filled from the reactor's jar (r: its state). True: done here.
function M.fill(id, r)
  local it = items.get(id)
  local room = M.CAN_L - litres(it)
  local x = math.min(room, r.jar or 0)
  if x < 0.002 then say(room < 0.002 and 'It is full' or 'The jar is empty', 'fail') return true end
  it.data.l, r.jar = litres(it) + x, r.jar - x
  cx.save()
  say(string.format('%.2f l in the bottle', it.data.l), 'oilPump', 0.7, 0.8)
  return true
end

-- Oil poured into a bottle that lies there (l): what went in. (The engine's can: fluids.lua.)
function M.pour(id, l)
  local it = items.get(id)
  if not (it and it.kind == 'oiler') then return 0 end
  local x = math.min(M.CAN_L - litres(it), math.max(0, l or 0))
  it.data.l = litres(it) + x
  return x
end

-- Where it is held: beside you, or brought to your elbow (busy).
local function pose(dt, camPos, camFwd, busy)
  work = math.max(0, math.min(1, work + (busy and 1 or -1) * dt / 0.18))
  local right = camFwd:cross(vec3(0, 0, 1))
  right = right:length() > 1e-3 and right:normalized() or vec3(1, 0, 0)
  local up = right:cross(camFwd)
  local a, b, k = M.REST, M.WORK, work * work * (3 - 2 * work)
  local function mix(i) return a[i] + (b[i] - a[i]) * k end
  return camPos + right * mix(1) + camFwd * mix(2) + up * mix(3), right, up, k
end

local function keysOf(kind, doing, idle)
  return function(id, carrying)
    local it = items.get(id)
    if not (it and it.kind == kind) then return nil end
    if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
    return { { key = 'LMB', text = down and doing or idle }, { key = 'RMB', text = 'Put it down', extra = true }, { key = 'Z', text = 'Put it away', extra = true } }
  end
end

local function put(tool)                                 -- (out of your hands: they're yours again)
  if tool.had and not cx.hands.held(tool) then
    tool.had, down, work = nil, false, 0
    items.setWork(nil)
  end
end

oiler = { kinds = { oiler = true },
  press = function()
    local _, it = cx.hands.held(oiler)
    local s = robot.state()
    if not s then return end
    if litres(it) <= 0 then say('Empty: the reactor makes some, an engine\'s can has some', 'fail') return end
    if s.oil > 0.985 then say('You turn like new', 'fail') return end
    down, beat = true, 0
  end,
  release = function()
    if down then cx.save() end
    down = false
  end,
  update = function(dt, camPos, camFwd)
    local id, it = cx.hands.held(oiler)
    if not id then put(oiler) return end
    oiler.had = true
    local s = robot.state()
    if down and s then
      t, beat = t + dt, beat - dt
      if beat <= 0 then
        beat = M.SQUEEZE_S
        it.data.l = litres(it) - robot.oilMe(math.min(M.SQUEEZE_L, litres(it)))
        sfx.play('oilPump', 0.55, 0.92 + 0.16 * cx.rand())
        if it.data.l <= 0.0005 then
          it.data.l, down = 0, false
          say('That was the last of it')
        elseif s.oil > 0.985 then
          down = false
          say('You turn like new', 'goal', 0.4)
        end
        cx.send()
      end
    end
    local pos, right, up, k = pose(dt, camPos, camFwd, down)
    local push = down and 0.02 * math.sin(math.min(1, (M.SQUEEZE_S - beat) / M.SQUEEZE_S) * math.pi) or 0
    items.setWork(pos - up * push, (camFwd * (1 - 0.7 * k) - right * (0.75 * k) - up * (0.12 + 0.55 * k)):normalized())
  end,
  keys = keysOf('oiler', 'keep squeezing', 'hold: oil your joints'),
  card = function(id)
    local it = items.get(id)
    if not (it and it.kind == 'oiler') or cx.hands.held(oiler) == id then return nil end
    return { name = 'Oil bottle', detail = litres(it) > 0 and string.format('%.2f l', litres(it)) or 'Empty' }
  end,
  info = function()
    local _, it = cx.hands.held(oiler)
    local s = robot.state()
    return { name = 'Oil bottle', detail = (litres(it) > 0 and string.format('%.2f l', litres(it)) or 'Empty')
      .. (s and string.format(' · your joints %d %%', math.floor(100 * s.oil + 0.5)) or '') }
  end,
  hud = function(st) if cx.hands.held(oiler) then st.tool = st.tool or { on = true } end end,
  forget = function() down, work, oiler.had = false, 0, nil end,
}

brush = { kinds = { brush = true },
  press = function()
    local s = robot.state()
    if not s then return end
    if s.rust <= 0.01 then say('Nothing to brush off', 'fail') return end
    down, beat = true, 0
  end,
  release = function()
    if down then cx.save() end
    down = false
  end,
  update = function(dt, camPos, camFwd)
    if not cx.hands.held(brush) then put(brush) return end
    brush.had = true
    if down and robot.state() then
      t, beat = t + dt, beat - dt
      if beat <= 0 then
        beat = M.STROKE_S
        sfx.play('brush', 0.6, 0.9 + 0.2 * cx.rand())
        cx.send()
      end
      if robot.brushed(dt / M.BRUSH_S) <= 0 then
        down = false
        say('Shiny', 'goal', 0.4)
      end
    end
    local pos, right, _, k = pose(dt, camPos, camFwd, down)
    local along = (camFwd * (1 - 0.5 * k) - right * (0.8 * k)):normalized()
    items.setWork(pos + along * (down and 0.055 * math.sin(t * 2 * math.pi / M.STROKE_S) or 0), along)
  end,
  keys = keysOf('brush', 'keep brushing', 'hold: brush the rust off'),
  info = function()
    local s = robot.state()
    return { name = 'Wire brush', detail = s and string.format('Rust %d %%', math.floor(100 * s.rust + 0.5)) or nil }
  end,
  hud = function(st) if cx.hands.held(brush) then st.tool = st.tool or { on = true } end end,
  forget = function() down, work, brush.had = false, 0, nil end,
}

function M.start()
  cx.hands.register(oiler)
  cx.hands.register(brush)
end

function M.stop()
  if cx.hands.held(oiler) or cx.hands.held(brush) then items.setWork(nil) end
  down = false
  cx.hands.unregister(oiler)
  cx.hands.unregister(brush)
end

return M
