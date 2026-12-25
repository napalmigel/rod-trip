"""The car shop (carshop.lua) played through in a test game of yours with real keys: a used one looked at and bought where it stands, one sold there at once, the phone's page, a new one ordered and
delivered, one's own listed and sold; then a dented one and a worn gearbox, and the road put away and gone on with: the same before and after.
    python tools/dev/shop_play.py NAME                     all of it, some 5 minutes: slot.py take NAME --level utah --road, first
    python tools/dev/shop_play.py NAME --only used,page,new,mine,row     these alone (each stands by itself)
    ... --shots DIR                                        with pictures, into DIR
A list of ok and FAIL with the numbers. It sets the road's money, moves you about and leaves some cars behind: for test games only. Not done by it: a drive with what was bought, a drawing of the page
compared, a dealer's own place (Utah has none: a station buys as well), the planet."""
import json
import pathlib
import shutil
import sys
import time

from play_lib import Play

LIB = r'''
local C = beamngFishing_core
local S = require('beamngFishing/trip/carshop')
local R, W = require('beamngFishing/trip/carsale'), require('beamngFishing/trip/wrecks')
_G.CS = { S = S }
local X = _G.CS
X.st = function() return C.trip.dev.career.state() end
X.P = function() return C._profile() end
X.eye = function() return vec3(getPlayerVehicle(0):getPosition()) end
X.offers = function() return S.dev.offers(X.eye()) end
X.go = function(x, y, z)
  if getPlayerVehicle(0):getJBeamFilename() ~= 'unicycle' then gameplay_walk.setWalkingMode(true) end
  X.to = vec3(x, y, be:getSurfaceHeightBelow(vec3(x, y, (z or 0) + 30)) + 0.6)
end
X.gone = function() _G.H.move(getPlayerVehicle(0), X.to, nil, nil, nil, false) end
-- you beside a car, a step off its flank, your eyes on its door (not its lids: those have a card of their own)
X.beside = function(vid)
  local o = be:getObjectByID(vid)
  local bb = o:getSpawnWorldOOBB()
  local c, h, f = vec3(bb:getCenter()), vec3(bb:getHalfExtents()), vec3(o:getDirectionVector())
  f = vec3(f.x, f.y, 0):normalized()
  local r = f:cross(vec3(0, 0, 1))
  local best, side = -1, 1
  for _, s in ipairs({ 1, -1 }) do local d = castRayStatic(c, r * s, 6) if d > best then best, side = d, s end end
  local p = c + r * side * (h.x + 1.1) - f * 0.5
  p.z = be:getSurfaceHeightBelow(vec3(p.x, p.y, c.z + 1)) + 0.6
  X.aim, X.to = c + r * side * h.x * 0.8 - f * 0.5 + vec3(0, 0, 0.1), p
end
X.card = function() local h = C._hud() local k = {} for _, e in ipairs(h.itemKeys or {}) do k[#k + 1] = e.key .. ' ' .. e.text end return tostring((h.target or {}).name) .. ' | ' .. table.concat(k, ', ') .. ' | ' .. tostring(h.banner) end
-- does every lid of a car sit in its latch, and how is it: written into X.told, a line a car
X.ask = function(list)
  X.told = {}
  for _, r in ipairs(list) do
    local o = r.vid and be:getObjectByID(r.vid)
    if o then o:queueLuaCommand([[local n, m, far, loose = 0, 0, 0, {}
      for _, b in pairs(v.data.beams) do local a, c = v.data.nodes[b.id1], v.data.nodes[b.id2]
        if obj:beamIsBroken(b.cid) then m = m + 1 elseif a and c and a.pos and c.pos then
          local off = math.abs(obj:getBeamRestLength(b.cid) - (vec3(a.pos) - vec3(c.pos)):length()) if off > 0.012 then n = n + 1 end far = math.max(far, off) end end
      for _, c in ipairs(controller.getControllersByType('advancedCouplerControl')) do if c.getGroupState() ~= 'attached' then loose[#loose + 1] = c.name end end
      local g = powertrain.getDevice('gearbox')
      obj:queueGameEngineLua(string.format('if CS then CS.told[%q] = { torn = %d, bent = %d, worst = %.4f, harm = %.3f, loose = %q } end', ']] .. r.id .. [[', m, n, far, g and g.damageFrictionCoef or -1, table.concat(loose, ' ')))]]) end
  end
end
-- some used ones as the rules make them, side by side on open ground, one of them dented and one with a worn gearbox: yours at once
X.row = {}
X.pick = function()
  local n, plain, dent, gear = 0, 0, false, false
  for i = 1, 600 do
    local r = R.used(5, 'row' .. i, W.MODELS, W.often('utah'))
    local d, g = r and r.dress and r.dress.hits ~= nil, r and r.gearbox.harm > 4.4
    if r and n < 4 and (d and not g and not dent or g and not d and not gear or not d and not g and plain < 2) then
      n, dent, gear, plain = n + 1, dent or d, gear or g, plain + (d and 0 or g and 0 or 1)
      X.row[n] = r
    end
  end
  return n
end
X.put = function(i, x, y, z)
  local r = X.row[i]
  if not r then return 'none' end
  r.at = { x = x, y = y, z = be:getSurfaceHeightBelow(vec3(x, y, z + 8)) + 0.15, qx = 0, qy = 0, qz = 0, qw = 1 }
  r.owner, r.price = 'you', nil
  X.st().mine[r.id] = r
  local ok, vid = pcall(require('beamngFishing/trip/cars').spawn, r)
  return ok and vid and r.full or 'not made: ' .. tostring(vid)
end
return 'there'
'''


class Shop(Play):
    def __init__(self, name, shots=None):
        super().__init__(name)
        self.shots = shots
        self.lua(LIB)
        self.do("simTimeAuthority.pause(false) C.trip.dev.robot.set({ charge = 1, rust = 0 }) C.trip.dev.robot.storm(1e6) core_environment.setTimeOfDay({ time = 0.08 })")

    def x(self, code):
        return self.lua('local X, S = _G.CS, _G.CS.S ' + code)

    def go(self, where, wait=2):
        for _ in range(10):                               # (out of the car first: else that is what's moved)
            if self.x(f"X.go({where}) return getPlayerVehicle(0):getJBeamFilename()") == 'unicycle':
                break
            time.sleep(1)
        else:
            sys.exit('not on foot')
        time.sleep(0.5)
        self.x('X.gone() return 1')
        time.sleep(wait)

    def look(self, vid):
        self.x(f'X.beside({vid}) X.gone() return 1')
        time.sleep(1.5)
        self.do('H.look(_G.CS.aim)', 1)

    def ui(self, js):
        for _ in range(8):
            t = self.tool('ui_eval', {'js': js})
            if 'dispatched' not in t:
                return t.strip().strip('"')
            time.sleep(0.6)
        return t

    def click(self, sel, text='', wait=1.0):
        """The first thing on the page that sel finds, with these words at its end or its beginning; what it said, or none."""
        js = "const w = %s; const e = [...document.querySelectorAll(%s)].find(e => { const t = e.textContent.trim(); return !w || t.endsWith(w) || t.startsWith(w) }); if (!e) return 'none'; const t = e.textContent.trim(); e.click(); return t"
        said = self.ui(js % (json.dumps(text), json.dumps(sel)))
        time.sleep(wait)
        return said

    def words(self):
        return self.ui("return (document.querySelector('.ph-page') || document.body).textContent.replace(/\\s+/g, ' ').trim()")

    def shot(self, name):
        if not self.shots:
            return
        self.tool('screenshot', {})
        time.sleep(0.4)
        p = pathlib.Path(self.tool('screenshot', {}).strip())
        for _ in range(40):
            if p.exists() and p.stat().st_size > 1000:
                time.sleep(0.3)
                shutil.copyfile(p, pathlib.Path(self.shots) / f'shop_{name}.png')
                return
            time.sleep(0.2)

    def page(self, tab=None):
        """The phone's Cars page by the real key."""
        self.key('K', wait=2.5)
        there = self.click('.ph-app', 'Cars', 1.2) != 'none'
        if tab:
            self.click('.cr-tabs button', tab)
        return there

    def told(self, which):
        self.x(f'X.ask({which}) return 1')
        time.sleep(1.5)
        return json.loads(self.x('return jsonEncode(X.told)').strip('"').replace('\\"', '"') or '{}') or {}


def used(p):
    print('a used one, where it stands')
    n = int(p.x("local l = X.offers() X.e = nil for _, e in ipairs(l) do if e.key:find('^pump') and not X.e then X.e = e end end return #l"))
    p.ok('some are for sale round here', n >= 1, n)
    if p.x('return tostring(X.e ~= nil)') != 'true':
        return p.ok('one at a station', False)
    p.go('X.e.site.x + 12, X.e.site.y + 12, X.e.site.z', 12)
    left = p.x("X.vid = nil for k, r in pairs(S.dev.out()) do if k == X.e.key then X.vid, X.rec = r.vid, r end end return tostring(X.vid)")
    if not p.ok('it stands there when you come', left not in ('nil', '')) and left in ('nil', ''):
        return
    p.look('X.vid')
    card = p.x('return X.card()')
    p.ok('its card at a door: the name, and what E does', 'Buy' in card, card)
    p.shot('used')
    p.x('X.P().money = 30 return 1')
    p.key('E', wait=0.8)
    p.ok('too poor: so much short', 'short' in p.x('return X.card()') and p.x('return X.rec.owner') == 'sale', p.x('return X.card()'))
    p.x('X.P().money = X.rec.price + 50 return 1')
    time.sleep(0.5)
    p.key('E', wait=0.8)
    p.ok('E asks once more', 'Confirm' in p.x('return X.card()') and p.x('return X.rec.owner') == 'sale')
    p.key('E', wait=2.5)
    p.ok('E again: yours, and paid', p.x("return X.rec.owner .. ' ' .. X.P().money") == 'you 50', p.x("return X.rec.owner .. ' $' .. X.P().money"))
    t = p.told('{ X.rec }')
    if p.x('return tostring(X.rec.dress ~= nil)') == 'true':
        print('        (a dented one: its lids may stand off)', t)
    else:
        p.ok('every lid is in its latch, with the booklet in it', all(not v['loose'] for v in t.values()) and t, t)
    print('... and sold at the same place, at once')
    cost = int(p.x('return R and 0 or X.e.price'))
    p.x('X.m = X.P().money X.was = #X.st().mine return 1')
    said = p.x("local ok, why = S.ui('cardeal', X.rec.id) return tostring(ok) .. ' ' .. tostring(why)")
    got = int(p.x('return X.P().money - X.m'))
    p.ok('a station takes it, for less than it cost', said.startswith('true') and 0 < got < cost, f'${got} for one of ${cost} {said}')
    p.ok('and it is gone', p.x('return tostring(X.st().mine[X.rec.id] == nil and be:getObjectByID(X.vid) == nil)') == 'true')


def page(p):
    print('the page')
    p.ok('the real K, then Cars', p.page())
    for tab in ('Used', 'New', 'Yours'):
        p.click('.cr-tabs button', tab)
        p.shot('page_' + tab.lower())
        words = p.words()
        p.ok(tab, '$' in words, words[:160])
        if p.click('.cr-li') != 'none':
            p.shot('one_' + tab.lower())
            print('       ', p.words()[:260])
            p.click('.cr-up')
    p.key('K', wait=1)


def new(p):
    print('a new one')
    p.x('X.P().money = 9000 X.st().sale = X.st().sale or {} X.st().sale.order = nil return 1')
    # (far from the stop first: near it, it's there at once)
    p.x("local s = X.st() local g = s.road.stops[s.leg] X.g = g local best for _, q in ipairs(X.offers()) do if not best and math.abs(q.site.x - g.x) + math.abs(q.site.y - g.y) > 500 then best = q.site end end X.far = best or { x = g.x + 400, y = g.y, z = g.z } return 1")
    p.go('X.far.x + 12, X.far.y + 12, X.far.z', 3)
    p.page('New')
    first = p.click('.cr-li')
    p.click('.cr-btn.main', '', 0.6)
    p.click('.cr-btn.main', '', 1)
    p.shot('ordered')
    p.ok('ordered with two taps, and paid', p.x('return tostring(X.st().sale.order ~= nil and X.P().money < 9000)') == 'true', first)
    p.key('K', wait=1)
    p.x('X.had = {} for id in pairs(X.st().mine) do X.had[id] = true end return 1')
    p.go('X.g.x + 25, X.g.y + 10, X.g.z', 12)
    got = p.x("X.new = nil for id, r in pairs(X.st().mine) do if not X.had[id] then X.new = r end end return X.new and string.format('%s, %.0f m from the stop', X.new.full, (vec3(X.new.at.x, X.new.at.y, 0) - vec3(X.g.x, X.g.y, 0)):length()) or 'none'")
    if p.ok('it stands at the stop', got != 'none', got) or got == 'none':
        return
    t = p.told('{ X.new }')
    p.ok('whole, its lids shut, its battery on', all(not v['loose'] and v['torn'] == 0 for v in t.values()) and bool(t) and p.x('return tostring(X.new.fluids.battery > 0.9 and X.new.fluids.fuel == 1)') == 'true', t)
    p.look('X.new.vid')
    p.shot('delivered')


def mine(p):
    print('your own')
    p.x("X.own = nil for id, r in pairs(X.st().mine) do if id ~= X.st().last or not X.own then X.own = r end end X.box = X.P().cars[X.own.id] X.P().cars[X.own.id] = nil return 1")
    p.ok('listed', p.x("return tostring((S.ui('carask', X.own.id)))") == 'true', p.x('return X.own.full or X.own.name'))
    p.x('X.st().sale.asks[X.own.id].at = 0 return 1')
    time.sleep(4)
    offer = p.x('local a = X.st().sale.asks[X.own.id] return tostring(a.told) .. " " .. a.price .. " of " .. a.ask')
    p.ok('an offer', offer.startswith('true'), offer)
    p.shot('offer')
    p.x('X.m = X.P().money X.P().cars[X.own.id] = { name = "it", things = { { kind = "gear", rec = { kind = "camp", id = "beer" } } } } return 1')
    p.ok('not while something of yours is in it', p.x("local ok, why = S.ui('carsell', X.own.id) return tostring(ok) .. ' ' .. tostring(why)").startswith('false Unload'))
    p.x('X.P().cars[X.own.id] = nil return 1')
    p.ok('sold, and the money right', p.x("local a = X.st().sale.asks[X.own.id].price local ok = S.ui('carsell', X.own.id) return tostring(ok and X.P().money - X.m == a and X.st().mine[X.own.id] == nil)") == 'true')


def row(p):
    print('dents, a worn gearbox, colours; and gone on with')
    p.x('local e = X.eye() X.c = X.c or e return 1')
    n = int(p.x('return X.pick()'))
    p.x("for _, r in ipairs(X.row) do local old = X.st().mine[r.id] if old then pcall(require('beamngFishing/trip/cars').remove, old) X.st().mine[r.id] = nil end end return 1")      # (an earlier run's)
    time.sleep(1)
    # (Utah's open yard behind the tourist centre)
    for i in range(1, n + 1):
        print('       ', p.x(f"return X.put({i}, -514.3 + 3.8 * {i} - 6, 292.6, 299)"))
        time.sleep(4)
    p.go('-511, 283, 299', 5)
    p.do('H.look(vec3(-511, 292.6, 299.4))', 1)
    p.shot('row')
    before = p.told('X.row')
    print('        before', json.dumps(before))
    dent, gear = p.x("for _, r in ipairs(X.row) do if r.dress and r.dress.hits then return r.id end end return '-'"), p.x("for _, r in ipairs(X.row) do if r.gearbox.harm > 4.4 then return r.id end end return '-'")
    sound = [v['bent'] for k, v in before.items() if k != dent]
    p.ok('the dented one is dented', dent in before and before[dent]['bent'] > 20, before.get(dent))
    p.ok('the worn gearbox is worn', gear in before and before[gear]['harm'] > 4.4, before.get(gear))
    p.ok('and the others are not', all(v['harm'] < 2 for k, v in before.items() if k != gear), sound)
    ids = p.x("local l = {} for id in pairs(X.st().mine) do l[#l + 1] = id end table.sort(l) return table.concat(l, ' ')")
    p.x('X.ids = {} for i, r in ipairs(X.row) do X.ids[i] = r.id end C.trip.stop(true) return 1')
    time.sleep(6)
    p.x('C.trip.resume() return 1')                       # (with its switch on it does that by itself)
    time.sleep(18)
    p.ok('the road is gone on with', p.ask('C.trip.active()') == 'true')
    p.ok('the same cars are yours', p.x("local l = {} for id in pairs(X.st().mine) do l[#l + 1] = id end table.sort(l) return table.concat(l, ' ')") == ids, ids)
    p.x('X.row = {} for i, id in ipairs(X.ids) do X.row[i] = X.st().mine[id] end return 1')
    p.go('-511, 283, 299', 6)
    p.do('H.look(vec3(-511, 292.6, 299.4))', 1)
    p.shot('row_after')
    after = p.told('X.row')
    print('        after ', json.dumps(after))
    same = len(after) == len(before)
    for k, v in before.items():
        w = after.get(k) or {}
        same = same and abs(w.get('harm', -9) - v['harm']) < 0.05 and abs(w.get('worst', -9) - v['worst']) < 0.25 * v['worst'] + 0.01 and w.get('torn', 99) <= v['torn'] + 2 and w.get('loose') == v['loose']
    p.ok('each as it was: dents, gearbox, lids', same)


PARTS = {'used': used, 'page': page, 'new': new, 'mine': mine, 'row': row}

if __name__ == '__main__':
    a = sys.argv[1:]
    shots = a[a.index('--shots') + 1] if '--shots' in a else None
    only = a[a.index('--only') + 1].split(',') if '--only' in a else list(PARTS)
    play = Shop(a[0], shots)
    for name in only:
        PARTS[name](play)
    play.lua('_G.CS = nil return 1')
    sys.exit(play.end())
