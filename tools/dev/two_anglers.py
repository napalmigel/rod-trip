"""Fishing together, run through in two real games: each story is played with real keys and mouse buttons (unseen_keys.py), then both games are asked what they have. After every story
the goods of the two are counted together: nothing lost, nothing there twice. No BeamMP: the real plugin behind relay.py, so what's BeamMP's own (the others' bodies, their cars) isn't in it.
    .venv/Scripts/python.exe tools/dev/two_anglers.py a b [--only hand,cooler] [--shots FOLDER] [--late 60]
Both games are up on the same small map (two_games.py start ... --unseen, or slot.py), the mod in them, no BeamMP. The saves are put back at the end; the relay is started and ended here.
Prints a line for each check and what failed at the end; its exit code is the number of failures. Run it after every merge that touches the hands, the things or the save."""
import argparse
import json
import pathlib
import shutil
import subprocess
import sys
import threading
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import mcp  # noqa: E402
import two_games as tg  # noqa: E402
import unseen_keys as keys  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent
PORT = 30990
NAMES = ('Ann', 'Bo')

# what each game is asked, once: a table of helpers in it
HELPERS = r"""
local C, I = beamngFishing_core, beamngFishing_core._items
local T = {}
_G.bfTwo = T
local W, species, fresh, profile = require('beamngFishing/water'), require('beamngFishing/species'), require('beamngFishing/freshness'), require('beamngFishing/profile')
function T.me() return vec3(getPlayerVehicle(0):getPosition()) end
function T.ground(x, y, z) return be:getSurfaceHeightBelow(vec3(x, y, (z or 200) + 60)) end
-- a flat place on the bank with deep water before it: x, y, z and the way to the water
function T.shore()
  W.scan(os.clockhp(), true, T.me())
  local from, best = T.me(), nil
  for a = 0, 355, 5 do
    local dx, dy = math.cos(math.rad(a)), math.sin(math.rad(a))
    for d = 10, 900, 4 do
      local x, y = from.x + dx * d, from.y + dy * d
      local s, g = W.surfaceAt(vec3(x, y, from.z)), T.ground(x, y)
      if s and g and g < s.z then
        for back = 1, 14 do
          local bx, by = x - dx * back, y - dy * back
          local bg, side = T.ground(bx, by), T.ground(bx - dy * 3, by + dx * 3)
          local far = T.ground(x + dx * 14, y + dy * 14)
          if bg > s.z + 0.25 and bg < s.z + 1.6 and math.abs(side - bg) < 0.35 and far < s.z - 1.2 then
            if not best or d < best.d then best = { d = d, x = bx, y = by, z = bg, dx = dx, dy = dy } end
            break
          end
        end
        break
      end
    end
  end
  return best
end
function T.stand(x, y)
  if not gameplay_walk.isWalking() then gameplay_walk.setWalkingMode(true) end
  local g = T.ground(x, y)
  spawn.safeTeleport(getPlayerVehicle(0), vec3(x, y, g + 0.7), nil, nil, nil, nil, false)
end
function T.look(at)
  local n = (at - vec3(core_camera.getPosition())):normalized()
  gameplay_walk.setRot(vec3(n.x, n.y, 0):normalized(), vec3(0, 0, 1))
  core_camera.getCameraDataById(getPlayerVehicle(0):getId()).unicycle.rotVec.y = 180 + math.deg(math.asin(n.z))
end
function T.fish(id, kg)
  local s = species.byId[id]
  return fresh.start({ id = id, name = s.name, kg = kg, gold = false, junk = false, trophy = false, value = species.value(s, kg, false), tier = species.tier(s), len = species.lengthOf(s, kg) })
end
-- a new fish or a new piece of gear into your hands, or onto the ground at x, y
function T.make(kind, id, n, x, y)
  local p, at, data, k = T.me(), nil, nil, kind
  at = x and vec3(x, y, T.ground(x, y) + 0.35) or p + vec3(0, 0, 0.6)
  if kind == 'fish' then data = T.fish(id, n)
  elseif kind == 'cooler' then data = {}
  else data = profile.record(C._profile(), kind, id, n) k = I.kindOf(data) end
  local vid = I.spawn(k, data, at, vec3(0, 1, 0))
  if vid and not x then I.pickUp(vid, core_camera.getForward()) end
  return vid
end
function T.held() local id = I.carried() local it = id and I.get(id) return it and { id = id, kind = it.kind, what = it.data.id, kg = it.data.kg, count = it.data.count, by = it.data.by, reel = it.data.reel } or nil end
function T.where(id) local f = I.frame(id) return f and { f.centre.x, f.centre.y, f.centre.z } or nil end
-- the others, as this game has them
function T.others()
  local out = {}
  for id, o in pairs(C.company.others()) do
    local e, l, things = C.company.eyeOf(id), o.track.list[#o.track.list], {}
    for key, t in pairs(o.things) do
      local k = t.look.kind == 'gear' and t.look.rec.kind or t.look.kind
      local d = t.look.c or t.look.rec or {}
      things[#things + 1] = { key = key, kind = k, what = d.id, held = t.held or false, used = t.used or false, lit = t.lit or false, open = t.open or false, more = t.more, at = t.now and { t.now.pos.x, t.now.pos.y, t.now.pos.z } }
    end
    out[#out + 1] = { id = id, name = o.name, eye = e and { e.x, e.y, e.z }, phase = l and l.pose.phase, rod = l and l.pose.rod, things = things }
  end
  return out
end
-- everything that is yours, counted, wherever it is: { 'fish perch 0.620' = 1, 'bait worm' = 10 ... }
function T.goods()
  local p, n = C._profile(), {}
  local function add(k, by) n[k] = (n[k] or 0) + (by or 1) end
  local function rec(r)
    if r.kind == 'rod' then add('rod ' .. r.id) add('reel ' .. I.reelOf(r))
    elseif r.kind == 'bait' then add('bait ' .. r.id, r.count or 1)
    elseif r.kind == 'ice' then add('ice', r.count or 1)
    else add(r.kind .. ' ' .. r.id) end
  end
  local function fish(c) add(string.format('fish %s %.3f', c.id, c.kg or 0)) end
  for id, v in pairs(p.rods) do if v then add('rod ' .. id) add('reel ' .. profile.reelOn(p, id)) end end
  for id, v in pairs(p.reels) do if v ~= 0 and v ~= false then add('reel ' .. id, tonumber(v) or 1) end end
  for id, v in pairs(p.baits) do if v ~= 0 then add('bait ' .. id, tonumber(v) or 1) end end
  for id, v in pairs(p.camp) do if (tonumber(v) or 0) ~= 0 then add('camp ' .. id, v) end end
  if (p.ice or 0) ~= 0 then add('ice', p.ice) end
  for _, r in ipairs(p.dropped) do rec(r) end
  for _, e in ipairs(p.pack or {}) do if e.t.kind == 'fish' then fish(e.t.c) elseif e.t.kind == 'gear' then rec(e.t.rec) else add('box ' .. e.t.kind) end end
  for _, b in ipairs({ 'cooler', 'keepnet', 'livewell', 'freezer' }) do for _, c in ipairs(profile.contents(p, b) or {}) do fish(c) end end
  for _, it in pairs(I.all()) do if it.kind == 'fish' and not it.data.junk then fish(it.data) end end
  return n
end
function T.hud()
  local h, k = C._hud(), {}
  for _, e in ipairs(h.itemKeys or {}) do k[e.key] = e.text end
  return { phase = h.phase, look = h.look, detail = h.target and h.target.detail, keys = k, banner = C.state and C.state().banner }
end
function T.bare(hold)                                 -- hands empty, nothing about, the rod away, a new save
  for id in pairs(I.all()) do I.remove(id) end
  if C._hud().phase ~= 'off' then C.toggleRod() end
  if C.first and C.first.later then pcall(C.first.later) end      -- (the start window, put away)
  local p = C._profile()
  for k in pairs(p) do p[k] = nil end
  for k, v in pairs(profile.new()) do p[k] = v end
  profile.normalize(p)
  C.setOption('share', 'everything')
end
return 'ready'
"""


class Angler:
    def __init__(self, slot, name):
        self.slot, self.name = slot, name

    def lua(self, code):
        """code: an expression or statements that return; its value back, as Python has it."""
        body = code if 'return' in code else 'return ' + code
        text = tg.lua(self.slot, 'local T, C, I = _G.bfTwo, beamngFishing_core, beamngFishing_core._items local ok, r = pcall(function() ' + body
                      + ' end) if not ok then r = tostring(r) end return jsonEncode({ ok = ok, r = r })')
        i, j = text.find('{'), text.rfind('}')
        try:
            d = json.loads(text[i:j + 1])
        except ValueError:
            raise RuntimeError(f'{self.name}: {text[:300]}')
        if not d.get('ok'):
            raise RuntimeError(f"{self.name}: {d.get('r')}  in  {code[:120]}")
        return d.get('r')

    def key(self, k, hold=0.12):
        wrong = keys.press(self.slot, k if k in keys.BUTTONS else ord(k), hold)
        if wrong:
            raise RuntimeError(f'{self.name}: {wrong}')

    def look(self, at, wait=0.7):
        for _ in range(3):                             # (the eyes move a little with the turn)
            self.lua(f'T.look(vec3({at[0]}, {at[1]}, {at[2]})) return 1')
            time.sleep(0.15)
        time.sleep(wait)

    def eye(self):
        return self.lua('local e = core_camera.getPosition() return { e.x, e.y, e.z }')

    def hud(self):
        return self.lua('T.hud()')

    def held(self):
        return self.lua('T.held() or false')

    def goods(self):
        return self.lua('T.goods()') or {}

    def other(self):
        l = self.lua('T.others()') or []
        return l[0] if l else None

    def theirs(self, kind, held=None):
        o = self.other()
        for t in (o or {}).get('things') or []:
            if t['kind'] == kind and (held is None or t['held'] == held):
                return t


class Run:
    def __init__(self, a, b, shots):
        self.a, self.b, self.shots, self.bad, self.good, self.story = a, b, shots, [], 0, ''

    def check(self, what, got, want=True):
        ok = got == want if not callable(want) else bool(want(got))
        self.good += ok
        print(f"  {'ok  ' if ok else 'FAIL'}  {what}" + ('' if ok else f': {got!r}' + ('' if callable(want) else f', not {want!r}')), flush=True)
        if not ok:
            self.bad.append(f'{self.story}: {what}: {got!r}')
        return ok

    def until(self, what, fn, s=5.0, want=bool):
        """Asked again till it's so, or s are over; how long it took is said."""
        t, got = time.time(), None
        while time.time() - t < s:
            got = fn()
            if want(got):
                self.good += 1
                print(f'  ok    {what} ({time.time() - t:.1f} s)', flush=True)
                return got
            time.sleep(0.15)
        self.bad.append(f'{self.story}: {what}: {got!r}')
        print(f'  FAIL  {what}: {got!r} after {s} s', flush=True)
        try:
            print('        Ann', [round(x, 1) for x in self.a.eye()], 'Bo', [round(x, 1) for x in self.b.eye()], 'her things', [(t['kind'], t.get('at') and [round(x, 1) for x in t['at']]) for t in (self.b.other() or {}).get('things') or []])
        except (RuntimeError, OSError) as e:
            print('       ', e)
        return got

    def together(self):
        n = {}
        for p in (self.a, self.b):
            for k, v in p.goods().items():
                n[k] = n.get(k, 0) + v
        return n

    def same(self, before, gone=()):
        now = self.together()
        off = {k: now.get(k, 0) - before.get(k, 0) for k in {*now, *before} if now.get(k, 0) != before.get(k, 0)}
        for k in gone:
            off[k] = off.get(k, 0) + 1
            if off[k] == 0:
                del off[k]
        self.check('nothing lost, nothing twice', off, {})

    def shot(self, p, name):
        if self.shots:
            mcp.URL = f'http://127.0.0.1:{tg.PORTS[p.slot]}/mcp'
            mcp.tool('screenshot', {})                 # (the first one is of the frame before)
            time.sleep(1)
            f = pathlib.Path(mcp.tool('screenshot', {}).strip())
            for _ in range(40):                        # (it's written a moment later)
                if f.exists() and f.stat().st_size > 1000:
                    time.sleep(.3)
                    shutil.copyfile(f, self.shots / f'{name}{f.suffix}')
                    return
                time.sleep(.2)
            print('  no picture:', str(f)[:160])

    # ---- the stories -----------------------------------------------------------------------------------------------------------------------------------------

    def begin(self):
        for p, off in ((self.a, 0.0), (self.b, 1.2)):       # (a bank slopes: they slide apart, and one reaches 3.2 m)
            p.lua('T.bare() return 1')
            s = self.shore
            p.lua(f"T.stand({s['x'] - s['dy'] * off - s['dx'] * 1.5}, {s['y'] + s['dx'] * off - s['dy'] * 1.5}) return 1")
        time.sleep(2.0)

    def on(self, back, side):
        """A point on the bank: m back from the water, m to the side (Bo stands at 2)."""
        s = self.shore
        return s['x'] - s['dy'] * side - s['dx'] * back, s['y'] + s['dx'] * side - s['dy'] * back

    def walk_up(self, p, at):
        """p goes to a thing, as one does, and looks at it: 1.3 m from it, on the land's side."""
        s = self.shore
        p.lua(f"T.stand({at[0] - s['dx'] * 1.3}, {at[1] - s['dy'] * 1.3}) return 1")
        time.sleep(0.8)
        p.look(at)

    def face(self, p, q):
        e = q.eye()
        p.look((e[0], e[1], e[2] - 0.3))

    def water(self, p):
        e, s = p.eye(), self.shore
        p.look((e[0] + s['dx'] * 10, e[1] + s['dy'] * 10, e[2] + 0.2))

    def road(self):
        """Life on the road stays off, though it's switched on."""
        for p in (self.a, self.b):
            self.check(f'{p.name}: switched on in the settings', p.lua("C.setOption('each', false) C.setOption('road', true) return true"))
        time.sleep(6)
        for p in (self.a, self.b):
            self.check(f'{p.name}: no road runs', p.lua('return C.trip.active() == true'), False)
            self.check(f'{p.name}: no wreck, no car made', p.lua("""local n = 0 for i = 0, be:getObjectCount() - 1 do local f = be:getObject(i):getJBeamFilename()
                if f ~= 'unicycle' and not f:find('bfish') then n = n + 1 end end return n"""), lambda n: n <= 1)

    def seen(self):
        """The rod in the hands, a cast, a fight: Bo sees Ann do it."""
        a, b = self.a, self.b
        o = self.until('Bo has heard of Ann', lambda: b.other(), want=lambda o: o and o.get('eye'))
        e = a.eye()
        self.check('she is where she stands (cm)', round(100 * sum((x - y) ** 2 for x, y in zip(o['eye'], e)) ** .5), lambda d: d < 15)
        self.water(a)
        a.key('H')
        self.until('her rod is out', lambda: a.hud()['phase'], want=lambda p: p == 'ready')
        self.until('Bo sees the rod', lambda: b.other(), want=lambda o: o['phase'] == 'ready' and o['rod'])
        self.face(b, a)
        self.shot(b, 'together_rod')
        self.water(b)
        bot = (HERE / 'fish_bot.lua').read_text(encoding='utf-8')
        phases = []
        for go in range(3):
            tg.lua(a.slot, bot)
            t = time.time()
            while time.time() - t < 150:
                o = b.other()
                if o and (not phases or phases[-1] != o['phase']):
                    phases.append(o['phase'])
                    if o['phase'] == 'hooked':
                        self.face(b, a)
                        self.shot(b, 'together_fight')
                if a.hud()['phase'] == 'landing':
                    time.sleep(1)
                    phases.append(b.other()['phase'])
                    break
                time.sleep(0.1)
            if a.hud()['phase'] == 'landing':
                break
        a.lua('_G.beamngFishingProbe = nil return 1')
        self.check('she has a fish on the line', a.hud()['phase'], 'landing')
        for want in ('charging', 'waiting', 'hooked', 'landing'):
            self.check(f'Bo saw her {want}', want in phases)
        a.key('LMB')
        got = self.until('a click: the fish in her hands', lambda: a.held(), want=lambda h: h and h['kind'] == 'fish')
        self.until('Bo sees it in her hands', lambda: b.theirs('fish', True))
        self.face(b, a)
        self.shot(b, 'together_catch')
        return got

    def hand(self):
        """From hand to hand with E, and back."""
        a, b = self.a, self.b
        before = None
        for kind, what, n in (('fish', 'carp', 6.0), ('bait', 'worm', 7), ('rod', 'cat', None), ('camp', 'chair', None)):
            print(f'  -- {kind} {what}')
            if kind == 'rod':
                for p in (a, b):
                    p.lua("C._profile().rods.cat = nil return 1")
            a.lua(f"T.make('{kind}', '{what}', {n or 'nil'}) return 1")
            time.sleep(0.5)
            before = self.together()
            self.face(a, b)
            self.check('the key says so', a.hud()['keys'].get('E'), f'Give to {b.name}')
            a.key('E')
            h = self.until('Bo has it in his hands', lambda: b.held(), want=lambda h: h and h['what'] == what)
            self.until('hers no more', lambda: a.held(), 2, lambda h: not h)
            if h and n and kind == 'fish':
                self.check('as heavy as it was', abs(h['kg'] - n) < 1e-3)
            self.same(before)
            self.face(b, a)
            b.key('E')
            self.until('and back again', lambda: a.held(), want=lambda h: h and h['what'] == what)
            self.until('his no more', lambda: b.held(), 2, lambda h: not h)
            self.same(before)
            a.lua('for id in pairs(I.all()) do I.remove(id) end C._profile().dropped = {} return 1')
            time.sleep(0.4)

    def ground(self):
        """Put down by her, seen where it lies, taken by him, thrown by him."""
        a, b = self.a, self.b
        a.lua("local id = T.make('fish', 'carp', 6) I.get(id).data.alive = 0 return 1")      # (a live one flops off down the bank, as it should)
        time.sleep(0.4)
        before = self.together()
        x, y = self.on(2.6, 1.0)
        a.look((x, y, self.shore['z']))
        a.key('LMB')
        self.until('put down with a click', lambda: a.held(), want=lambda h: not h)
        time.sleep(2.5)
        mine = a.lua('for id in pairs(I.all()) do return T.where(id) end')
        t = self.until('Bo sees it lying there', lambda: b.theirs('fish', False))
        t = b.theirs('fish', False)
        self.check('where it lies, cm apart', t and round(100 * sum((p - q) ** 2 for p, q in zip(mine, t['at'])) ** .5), lambda d: d is not None and d < 12)
        self.walk_up(b, t['at'])
        h = b.hud()
        self.check('its name', h['look'], lambda s: s and s.startswith("Ann's"))
        self.check('and the key', h['keys'].get('LMB'), 'Take')
        self.shot(b, 'together_ground')
        b.key('LMB')
        self.until('a click: his', lambda: b.held(), want=lambda h: h and h['what'] == 'carp')
        time.sleep(1.0)
        self.check('it stays in his hands', bool(b.held()))
        self.check('not hers any more', a.lua('local n = 0 for _ in pairs(I.all()) do n = n + 1 end return n'), 0)
        self.same(before)
        x, y = self.on(7, 2)
        b.look((x, y, self.shore['z'] + 1))
        b.key('RMB')
        self.until('thrown with the right button', lambda: b.held(), want=lambda h: not h)
        time.sleep(6)                                    # (it slides on a bank)
        his = b.lua('for id in pairs(I.all()) do return T.where(id) end')
        t = a.theirs('fish')
        self.check('Ann sees it where it came to lie, cm apart', t and round(100 * sum((p - q) ** 2 for p, q in zip(his, t['at'])) ** .5), lambda d: d is not None and d < 15)
        self.same(before)

    def atOnce(self):
        """Both take the same fish off the ground in the same moment."""
        a, b = self.a, self.b
        for i in range(6):
            x, y = self.on(2.4, 1.0)
            for p in (a, b):
                p.lua('for id in pairs(I.all()) do I.remove(id) end return 1')
            a.lua(f"T.make('fish', 'perch', {0.5 + i / 100}, {x}, {y}) return 1")
            time.sleep(2.2)
            before = self.together()
            t = b.theirs('fish', False)
            mine = a.lua('for id in pairs(I.all()) do return T.where(id) end')
            if not t or not mine:
                self.check('it lies there for both', False)
                continue
            b.look(t['at'], 0.1)
            a.look(mine, 0.5)
            l = [threading.Thread(target=p.key, args=('LMB',)) for p in ((a, b) if i % 2 else (b, a))]
            for q in l:
                q.start()
            for q in l:
                q.join()
            time.sleep(1.5)
            ha, hb = a.held(), b.held()
            self.check(f'one of them has it ({"Ann" if ha else "Bo" if hb else "nobody"})', bool(ha) != bool(hb))
            self.same(before)

    def cooler(self):
        """His fish into her cool box; one too big for it."""
        a, b = self.a, self.b
        x, y = self.on(2.6, 1.0)
        a.lua(f"T.make('cooler', nil, nil, {x}, {y}) return 1")
        t = self.until('Bo sees the cool box', lambda: b.theirs('cooler'))
        time.sleep(1.5)
        b.lua("T.make('fish', 'perch', 0.5) return 1")
        time.sleep(0.4)
        before = self.together()
        t = b.theirs('cooler')
        self.walk_up(b, t['at'])
        self.check('the key says so', b.hud()['keys'].get('LMB'), lambda s: s and s.startswith("Put in Ann's"))
        self.shot(b, 'together_cooler')
        b.key('LMB')
        self.until('in her cool box', lambda: a.lua('return #C._profile().cooler'), want=lambda n: n == 1)
        self.until('out of his hands', lambda: b.held(), want=lambda h: not h)
        self.same(before)
        b.lua("T.make('fish', 'carp', 14) return 1")
        time.sleep(0.4)
        before = self.together()
        b.look(t['at'])
        b.key('LMB')
        time.sleep(2)
        self.check('too big: not in it', a.lua('return #C._profile().cooler'), 1)
        self.same(before)

    def fire(self):
        """Her fire bowl: his wood, his match, his fish on it, eaten by him."""
        a, b = self.a, self.b
        x, y = self.on(2.8, 1.0)
        a.lua(f"T.make('camp', 'fire', nil, {x}, {y}) return 1")
        b.lua('C._profile().camp.wood = 2 return 1')
        self.until('Bo sees the bowl', lambda: b.theirs('fire'))
        time.sleep(1.5)
        self.walk_up(b, b.theirs('fire')['at'])
        self.check('wood first', b.hud()['keys'].get('E'), 'Add wood (2)')
        b.key('E')
        self.until('his wood in it', lambda: b.hud()['keys'].get('E'), want=lambda s: s == 'Light')
        b.key('E')
        self.until('it burns, for both', lambda: a.lua('for _, it in pairs(I.all()) do if it.kind == "fire" then return it.data.lit == true end end') and (b.theirs('fire') or {}).get('lit'))
        b.lua("T.make('fish', 'perch', 0.4) return 1")
        self.until('hot enough to cook', lambda: (b.theirs('fire') or {}).get('more', {}).get('hot'), s=60)
        b.look(b.theirs('fire')['at'])
        self.check('the key says so', b.hud()['keys'].get('LMB'), lambda s: s and "Ann's fire bowl" in s)
        b.key('LMB')
        self.until('his fish on her grate', lambda: (b.theirs('fire') or {}).get('more', {}).get('fish'))
        self.shot(b, 'together_fire')
        self.until('time to turn it', lambda: b.hud(), s=150, want=lambda h: h['keys'].get('E') == 'Turn over' and 'turn' in (h['detail'] or '').lower())
        b.key('E')
        self.until('done', lambda: b.hud()['keys'].get('E'), s=150, want=lambda s: s == 'Eat')
        b.key('E')
        self.until('eaten', lambda: b.lua('return (C._profile().comfort.fed or 0) > 300'))
        self.until('the grate is empty', lambda: not (b.theirs('fire') or {}).get('more', {}).get('fish'))

    def chair(self):
        """He sits in her chair, and gets up."""
        a, b = self.a, self.b
        x, y = self.on(2.8, 1.0)
        a.lua(f"T.make('camp', 'chair', nil, {x}, {y}) return 1")
        self.until('Bo sees the chair', lambda: b.theirs('chair'))
        time.sleep(1.5)
        before = self.together()
        self.walk_up(b, b.theirs('chair')['at'])
        self.check('the key says so', b.hud()['keys'].get('E'), 'Sit down')
        b.key('E')
        self.until('he sits', lambda: b.lua('return C.campsite.seated() == true'))
        self.same(before)
        time.sleep(1.5)
        self.shot(a, 'together_chair')
        b.key(' ')
        self.until('he stands', lambda: b.lua('return C.campsite.seated() == true'), want=lambda s: not s)
        time.sleep(3)
        self.check('it stands there for her again', a.lua('local n = 0 for _, it in pairs(I.all()) do if it.kind == "chair" then n = n + 1 end end return n'), 1)
        self.same(before)

    def stick(self):
        """Things of hers lie about while his line is out: the button stays the reel's."""
        a, b = self.a, self.b
        self.water(b)
        b.key('H')
        self.until('his rod is out', lambda: b.hud()['phase'], want=lambda p: p == 'ready')
        s = self.shore
        a.lua(f"T.make('fish', 'perch', 0.6, {self.on(0.2, 2.0)[0]}, {self.on(0.2, 2.0)[1]}) return 1")
        self.until('her fish lies before him', lambda: b.theirs('fish', False))
        self.water(b)
        b.key('LMB', 0.6)
        self.until('his cast is out', lambda: b.hud()['phase'], want=lambda p: p in ('flying', 'waiting', 'nibble', 'bite'))
        self.until('it lies on the water', lambda: b.hud()['phase'], want=lambda p: p in ('waiting', 'nibble', 'bite'))
        before = self.together()
        b.look(b.theirs('fish', False)['at'])
        b.key('LMB', 0.4)
        time.sleep(1)
        self.check('a click with the line out takes nothing of hers', b.held(), False)
        self.same(before)
        b.key('Q')
        assert s

    def cut(self):
        """The line goes while something is on its way, and comes back."""
        a, b = self.a, self.b
        for i in range(4):
            a.lua(f"T.make('fish', 'perch', {0.7 + i / 100}) return 1")
            time.sleep(0.5)
            before = self.together()
            self.face(a, b)
            a.key('E', 0.05)
            time.sleep((0, 0.03, 0.07, 0.12)[i])
            b.lua('bfRelayLeave() return 1')
            time.sleep(5.5)
            self.same(before)
            self.join(b)
            self.until('together again', lambda: b.lua('return C.session.status'), want=lambda s: s == 'together', s=10)
            for p in (a, b):
                p.lua('for id in pairs(I.all()) do I.remove(id) end return 1')
            time.sleep(1)

    def leave(self):
        """She goes: her things go with her, and are hers still."""
        a, b = self.a, self.b
        x, y = self.on(2.6, 1.0)
        a.lua(f"T.make('camp', 'lantern', nil, {x}, {y}) return 1")
        self.until('Bo sees the lantern', lambda: b.theirs('lantern'))
        time.sleep(1.5)
        before = a.goods()
        self.walk_up(b, b.theirs('lantern')['at'])
        b.key('E')
        self.until('he lights it', lambda: (b.theirs('lantern') or {}).get('lit'))
        a.lua('bfRelayLeave() return 1')
        self.until('Bo sees nobody', lambda: b.lua('T.others()') or [], want=lambda l: not l)
        self.check('hers are hers', a.goods(), before)
        self.join(a)
        self.until('back again', lambda: b.theirs('lantern'), s=10)

    # ---------------------------------------------------------------------------------------------------------------------------------------------------------

    def join(self, p):
        p.lua(f"_G.bfRelay = {{ port = {PORT}, name = '{p.name}' }} return 1")
        text = tg.lua(p.slot, (HERE / 'together.lua').read_text(encoding='utf-8'))
        if 'joined' not in text:
            raise RuntimeError(f'{p.name}: {text}')


STORIES = ('road', 'seen', 'hand', 'ground', 'cooler', 'fire', 'chair', 'leave')      # (only by name: atOnce, stick, cut)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('slots', nargs=2)
    ap.add_argument('--only', default='')
    ap.add_argument('--shots')
    ap.add_argument('--late', type=float, default=60)
    o = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    shots = pathlib.Path(o.shots) if o.shots else None
    if shots:
        shots.mkdir(parents=True, exist_ok=True)
    a, b = (Angler(s, n) for s, n in zip(o.slots, NAMES))
    r = Run(a, b, shots)
    relay = subprocess.Popen([sys.executable, str(HERE / 'relay.py'), '--port', str(PORT), '--late', str(o.late)], stdout=subprocess.DEVNULL)
    try:
        for p in (a, b):
            tg.lua(p.slot, HELPERS)
            print(p.name, tg.lua(p.slot, (HERE / 'profile_backup.lua').read_text(encoding='utf-8')))
            p.cfg = p.lua('local _, c = C.state() return { road = c.road == true, each = c.each ~= false }')
            p.lua('simTimeAuthority.pause(false) core_environment.setTimeOfDay({ time = 0.08, play = false }) return 1')
        time.sleep(1.5)
        r.shore = a.lua('T.shore() or false')
        if not r.shore:
            sys.exit('no bank by the water found near where Ann stands')
        for p in (a, b):
            r.join(p)
        for p in (a, b):
            r.until(f'{p.name} is on the server', lambda p=p: p.lua('return C.session.status'), want=lambda s: s == 'together', s=10)
        for name in [n for n in o.only.split(',') if n] or STORIES:
            r.story = name
            print(f'\n{name}: {getattr(r, name).__doc__}', flush=True)
            try:
                r.begin()
                getattr(r, name)()
            except (RuntimeError, TypeError, KeyError, OSError) as e:
                r.bad.append(f'{name}: broke off: {e}')
                print(f'  FAIL  broke off: {type(e).__name__} {e}', flush=True)
            for p in (a, b):
                r.check(f'{p.name}: no error while drawing', p.lua('return C.state().drawErrors or 0'), 0)
    finally:
        for p in (a, b):
            try:
                p.lua('_G.beamngFishingProbe = nil if rawget(_G, "bfRelayLeave") then bfRelayLeave() end return 1')
                print(p.name, tg.lua(p.slot, (HERE / 'profile_restore.lua').read_text(encoding='utf-8')))
                p.lua("C.setOption('road', %s) C.setOption('each', %s) _G.bfTwo = nil return 1" % tuple(str(p.cfg[k]).lower() for k in ('road', 'each')))
            except (RuntimeError, OSError) as e:
                print(p.name, e)
        relay.kill()
    print(f'\n{r.good} held, {len(r.bad)} failed')
    for x in r.bad:
        print('  ' + x)
    sys.exit(min(len(r.bad), 100))


if __name__ == '__main__':
    main()
