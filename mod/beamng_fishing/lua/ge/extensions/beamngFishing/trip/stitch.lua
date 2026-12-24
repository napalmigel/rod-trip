-- The stitcher: a small welder on a battery. The debender pulls metal straight, but a mount that's torn off stays off, and a car whose axle hangs
-- by one bolt goes where it likes. Held where joints are torn, it joins them again, all of a place in one go (the car is made anew with them whole:
-- cars.lua): a weld, not a new car, so a little of the bend stays. It drinks the car's own battery while there's something in it (fluids.lua), else
-- your charge. What has been torn away altogether needs a part.
local cars = require('beamngFishing/trip/cars')
local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local sfx = require('beamngFishing/sfx')
local visuals = require('beamngFishing/visuals')

local M = {}

M.ARM = 2.2                 -- m from the eyes it reaches
M.SIZES = { 0.30, 0.45, 0.65 }  -- m: the ball it welds in; the wheel
M.SIZE = 2
M.JOINT_S = 0.16            -- s a joint takes ...
M.MIN_S, M.MAX_S = 1.8, 9   -- s ... a place at least, at most
M.DRAW = 1 / 240            -- of the car's battery a second
M.TIP = { 0, 0.18, 0.04 }   -- m from the middle of its box to its nozzle
M.ASK_S = 0.25

local ctx, shop
local size = M.SIZE
local seam = nil            -- what's torn under the tip: { id, n, c, at }
local askIn = 0
local down, told = false, nil
local work = nil            -- { t, of, id, n }
local flick = 0

------------------------------------------------------------------------------------------
-- the rules

function M.takes(n) return math.max(M.MIN_S, math.min(M.MAX_S, n * M.JOINT_S)) end

------------------------------------------------------------------------------------------

function M.sees(id, s)
  local a = shop.aimed()
  local was = seam and seam.n or -1
  if not (a and a.id == id) then seam = nil return end
  s.id = id
  seam = s
  if was ~= s.n then ctx.send() end
end

M.tool = { kinds = { stitcher = true } }
local tool = M.tool

function tool.press() down, told = true, nil end
function tool.release() down, told, work = false, nil, nil end
function tool.resize(dir)
  size = math.max(1, math.min(#M.SIZES, size + dir))
  askIn = 0
  sfx.play('tick', 0.5, 1 + 0.1 * size)
  ctx.send()
end

local function power(vid, dt)
  local f = ctx.area('fluids')
  if f and f.draw and f.draw(vid, M.DRAW) then return true end
  return shop.spend('welder', dt)
end

local function done(id, s, r)
  local n = s.n
  cars.rebuild(id, { mend = { s.c[1], s.c[2], s.c[3], r }, lift = shop.dev.jack.height(id) }, function(ok, a)
    shop.changed(id)
    if not ok then shop.say(tostring(a), 'fail') return end
    local got = a.mended or n
    ctx.emit('stitched', id, got)
    shop.written(id)
    shop.say(string.format('%d joint%s hold again', got, got == 1 and '' or 's'), 'tick')
  end)
end

function tool.update(dt, camPos, camFwd)
  if not hands.held(tool) then
    if tool.on then tool.on = false tool.forget() end
    return
  end
  tool.on = true
  local a = shop.look(dt, camPos, camFwd)
  if a and a.far > M.ARM then a = nil end
  askIn = askIn - dt
  if a and askIn <= 0 and not cars.busy(a.id) then
    askIn = M.ASK_S
    cars.tell(a.id, string.format('bfishShop.seam(%.4f,%.4f,%.4f,%.2f)', a.x, a.y, a.z, M.SIZES[size]))
  elseif not a then seam = nil end
  local on = false
  if down and a and seam and seam.id == a.id and not a.theirs and not cars.busy(a.id) then
    if seam.n == 0 then
      if not told and not work then told = true shop.say('Nothing torn here', 'fail') end
    elseif not power(a.id, dt) then
      if told ~= 'flat' then told = 'flat' shop.say('No current: its battery is flat, and you have none to spare', 'fail') end
    else
      on = true
      if not work or work.id ~= a.id then work = { id = a.id, t = 0, of = M.takes(seam.n) } end
      work.t = work.t + dt
      sfx.loop('stitcher', 'weld', { near = true, volume = 0.55, pitch = 0.97 + 0.06 * math.random() })
      flick = flick - dt
      if flick <= 0 then
        flick = 0.07 + 0.1 * math.random()
        visuals.motes.burst('embers', vec3(a.x, a.y, a.z), 0.06, vec3(a.nx, a.ny, a.nz))
      end
      if work.t >= work.of then
        local s = seam
        work, down, seam = nil, false, nil
        done(a.id, s, M.SIZES[size])
      end
    end
  elseif not down then work = nil end
  M.arc(on and vec3(a.x, a.y, a.z) + vec3(a.nx, a.ny, a.nz) * 0.05 or nil)
  shop.pose(camPos, camFwd, M.TIP, down and a, false, dt)
end

-- The arc's own light, cold and never still (nil: none).
local lamp = nil
function M.arc(at)
  local o = lamp and scenetree.findObjectById(lamp)
  if not at then
    if o then o:delete() end
    lamp = nil
    return
  end
  if not o then
    o = createObject and createObject('PointLight')
    if not o then return end
    pcall(function()
      o.canSave = false
      o:setField('castShadows', 0, '0')
      o:setField('color', 0, '0.62 0.78 1 1')
      o.radius = 3.5
      o.isEnabled = true
    end)
    o:registerObject('')
    if scenetree.MissionGroup then pcall(function() scenetree.MissionGroup:addObject(o) end) end
    lamp = o:getId()
  end
  pcall(function()
    o:setPosition(at)
    o.intensity = 500 + 1400 * math.random()
    o:postApply()
  end)
end

function tool.info()
  local a = shop.aimed()
  if not a then return { name = 'Stitcher', detail = 'Aim it at a torn mount' } end
  if a.theirs then return { name = a.name, detail = 'Not your car' } end
  local name = a.unit and a.unit.name or a.name
  if a.far > M.ARM then return { name = name, detail = 'Step closer' } end
  local n = seam and seam.n or 0
  return { name = name, detail = n == 0 and 'Nothing torn here' or string.format('%d joint%s torn', n, n == 1 and '' or 's') }
end

function tool.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'stitcher') then return nil end
  if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
  local keys = {}
  if seam and seam.n > 0 then keys[1] = { key = 'LMB', text = work and 'keep holding' or 'hold: weld' } end
  local more = keys[1] ~= nil
  keys[#keys + 1] = { key = 'MW', text = string.format('area: %.1f m across', 2 * M.SIZES[size]), extra = true }
  keys[#keys + 1] = { key = 'RMB', text = 'Put it down', extra = more }
  keys[#keys + 1] = { key = 'Z', text = 'Put it away', extra = more }
  return keys
end

function tool.hud(s) if hands.held(tool) then s.tool = { out = work and math.min(1, work.t / work.of) or nil } end end

-- The torn joints in reach, as sparks, seen through the panel.
function tool.draw()
  if not (hands.held(tool) and seam and seam.n > 0 and debugDrawer) then return end
  for _, q in ipairs(seam.at or {}) do debugDrawer:drawSphere(vec3(q[1], q[2], q[3]), 0.012, ColorF(1, 0.35, 0.18, 0.7), false) end
end

function tool.forget()
  items.setWork(nil)
  M.arc(nil)
  seam, down, work, askIn = nil, false, nil, 0
end

function M.setup(c, w) ctx, shop = c, w end

return M
