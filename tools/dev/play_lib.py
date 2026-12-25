"""What hands_play.py and wayout_play.py share: a test game (slot.py) spoken to over its own port, real keys and buttons in its unseen window (unseen_keys.py), and a small library in the game,
_G.H: things made before you, the view turned to them, where a thing goes when it leaves your hands, your car on the road and how you stand at it. It ends with itself: Play.end()."""
import os
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402
import unseen_keys  # noqa: E402

LIB = r'''
local C = beamngFishing_core
local I = C._items
_G.H = { mine = {} }
local H = _G.H
H.P = function() return select(3, C.state()) end
H.look = function(at)
  local cam = core_camera.getCameraDataById(getPlayerVehicle(0):getId())
  local n = (vec3(at) - core_camera.getPosition()):normalized()
  gameplay_walk.setRot(vec3(n.x, n.y, 0):normalized(), vec3(0, 0, 1))
  cam.unicycle.rotVec.y = 180 + math.deg(math.asin(n.z))
end
H.clean = function() for id in pairs(H.mine) do if I.get(id) then I.remove(id) end end H.mine = {} end
-- a thing a step before you: a camp or a road one by its id, 'fish', 'cooler', or a part off a car: 'part', { unit, model }
H.make = function(kind, how)
  H.clean()
  local f = core_camera.getForward() f = vec3(f.x, f.y, 0):normalized()
  local at = vec3(getPlayerVehicle(0):getPosition()) + f * 1.5
  at.z = be:getSurfaceHeightBelow(vec3(at.x, at.y, at.z + 1.5)) + 0.45
  if kind == 'part' then
    local shop = C.trip.area('workshop')
    local rec = shop.loose(how[1], how[2], 0.8)
    H.id = rec and shop.lay(rec, at + vec3(0, 0, 0.3), f) or nil
  else
    local rec = kind == 'fish' and { id = 'perch', name = 'European perch', kg = 0.8, len = 0.35, value = 5, tier = 'common', alive = 0, fresh = 1, time = 0 } or kind == 'cooler' and {}
      or require('beamngFishing/profile').record(H.P(), 'camp', kind)
    H.id = I.spawn(kind, rec, at, f)
  end
  if H.id then H.mine[H.id] = true end
  return H.id ~= nil
end
H.hold = function(kind, how) if H.make(kind, how) then I.pickUp(H.id, core_camera.getForward()) end return I.carried() ~= nil end
H.at = function() local f = I.frame(H.id) return f and f.centre end
H.has = function() return I.carried() == H.id and H.id ~= nil end
H.key = function(k) for _, e in ipairs(C._hud().itemKeys or {}) do if e.key == k then return e.text end end return '-' end
H.ahead = function(down) local p, f = core_camera.getPosition(), core_camera.getForward() f = vec3(f.x, f.y, 0):normalized() H.look(p + f * 3 - vec3(0, 0, down)) end
-- where it goes from your hands: every frame while on
H.record = function(on)
  _G.beamngFishingProbe = _G.beamngFishingProbe or {}
  if not on then _G.beamngFishingProbe.tick = nil return end
  local t, log = 0, {}
  H.log = log
  _G.beamngFishingProbe.tick = function(dt)
    t = t + (tonumber(dt) or 0)
    local c = H.id and I.get(H.id) and H.at()
    if c then log[#log + 1] = { t, c.x, c.y, c.z, I.carried() == H.id } end
  end
end
-- s till it's down, m from where it left your hands when it's down
H.went = function()
  local l, i0 = H.log or {}, nil
  for i = 2, #l do if l[i - 1][5] and not l[i][5] then i0 = i end end
  if not i0 then return '-1 -1' end
  local top, hit = 0, #l
  for i = i0 + 1, #l do
    local v = (l[i - 1][4] - l[i][4]) / math.max(1e-3, l[i][1] - l[i - 1][1])
    top = math.max(top, v)
    if top > 0.5 and v < 0.25 * top then hit = i break end
  end
  return string.format('%.2f %.2f', l[hit][1] - l[i0][1], math.sqrt((l[hit][2] - l[i0][2]) ^ 2 + (l[hit][3] - l[i0][3]) ^ 2))
end
H.car = function() for _, r in pairs(C.trip.area('career').mine()) do local o = r.vid and be:getObjectByID(r.vid) if o then return o, r end end end
H.move = function(...) return C.trip.dev.career.doors.move(spawn.safeTeleport, ...) end
-- you on the nearest road, looking along it
H.toRoad = function()
  local u = getPlayerVehicle(0)
  local p, nodes = vec3(u:getPosition()), map.getMap().nodes
  local a, b = map.findClosestRoad(p, 300)
  if not a then return false end
  local A, B = vec3(nodes[a].pos), vec3(nodes[b].pos)
  local ab = B - A
  local q = A + ab * math.max(0.1, math.min(0.9, (p - A):dot(ab) / ab:dot(ab)))
  H.move(u, vec3(q.x, q.y, be:getSurfaceHeightBelow(vec3(q.x, q.y, q.z + 2)) + 0.6), nil, nil, nil, false)
  gameplay_walk.setRot(vec3(ab.x, ab.y, 0):normalized(), vec3(0, 0, 1))
  return true
end
-- you at a car: so many m ahead and to the right of its middle, your eyes on another point of it (ahead, right, up)
H.stand = function(ahead, right, a2, r2, up)
  local o = H.car()
  local c, f = vec3(o:getSpawnWorldOOBB():getCenter()), vec3(o:getDirectionVector())
  f = vec3(f.x, f.y, 0):normalized()
  local r = f:cross(vec3(0, 0, 1))
  local p = c + f * ahead + r * right
  p.z = be:getSurfaceHeightBelow(vec3(p.x, p.y, c.z + 1.5)) + 0.6
  H.move(getPlayerVehicle(0), p, nil, nil, nil, false)
  H.aim = c + f * a2 + r * r2 + vec3(0, 0, up)
end
H.lid = function(id, open) return C.trip.area('fluids').lids.use(H.car():getId(), id, open) end
H.lidIs = function(id) for _, l in ipairs(C.trip.area('fluids').lids.list(H.car():getId())) do if l.id == id then return l.state end end end
H.boot = function() local _, r = H.car() return #((H.P().cars[r.id] or {}).things or {}) end
return 'there'
'''


class Play:
    def __init__(self, name):
        self.slot = sl.mine(name)
        os.environ['BF_MCP'] = str(tg.PORTS[self.slot])
        import mcp
        mcp.URL = f'http://127.0.0.1:{tg.PORTS[self.slot]}/mcp'
        self.tool, self.good, self.bad = mcp.tool, 0, 0
        if self.lua(LIB) != 'there':
            sys.exit('the game has no road on, or no answer: slot.py take NAME --road')

    def raw(self, code):
        return self.tool('run_lua', {'code': code}).strip()

    def lua(self, code):
        """Lua with H, C (our core), I (its items) at hand; the answer as text."""
        return self.raw('local H, C = _G.H, beamngFishing_core local I = C._items ' + code)

    def ask(self, what):
        return self.lua(f'return tostring({what})')

    def do(self, what, wait=0.5):
        self.lua(what + ' return 1')
        time.sleep(wait)

    def key(self, k, hold=0.12, wait=0.4):
        vk = k if k in unseen_keys.BUTTONS else ord(k)
        wrong = unseen_keys.press(self.slot, vk, hold)
        if wrong:
            sys.exit(wrong)
        time.sleep(wait)

    def ok(self, what, is_so, more=''):
        self.good, self.bad = self.good + bool(is_so), self.bad + (not is_so)
        print(f"  {'ok  ' if is_so else 'FAIL'}  {what}{'  ' + str(more) if more != '' else ''}", flush=True)

    def end(self):
        self.lua('H.record(false) H.clean() _G.H = nil _G.beamngFishingProbe = nil return 1')
        print(f'{self.good} / {self.good + self.bad} ok')
        return 1 if self.bad else 0
