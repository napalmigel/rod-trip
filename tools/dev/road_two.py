"""One road, two games (docs/trip/together.md): begun in one's start window, joined in the other's, then each thing that is everybody's is taken, reached, slept through once, and both games are asked.
    .venv/Scripts/python.exe tools/dev/road_two.py a b [--only things,parts] [--keep]
Two games on the same map with roads (slot.py take NAME --level utah), no BeamMP in them: the real plugin behind relay.py, its book in a folder that is thrown away. Leaving and coming back:
road_comes_back.py; the cars of the other: cars_together.py. A line a check; the exit code is how many failed. Some four minutes."""
import argparse
import math
import pathlib
import shutil
import sys
import tempfile
import threading
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import road_comes_back as back  # noqa: E402
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402

HELPERS = r"""
local C, I = beamngFishing_core, beamngFishing_core._items
local T = { cars = require('beamngFishing/trip/cars'), sale = require('beamngFishing/trip/carshop'), shop = require('beamngFishing/trip/workshop'), smalls = require('beamngFishing/trip/smalls'),
  stow = require('beamngFishing/stow'), outing = require('beamngFishing/outing'), all = C.trip.shared.commons }
_G.bfR = T
function T.w() return C.trip.current().areas.world end
function T.c() return C.trip.current().areas.career end
function T.made(id) return C.trip.dev.world.made()[id] end
-- (a place as both games know it: on the planet each has an origin of its own)
local E = getCurrentLevelIdentifier() == 'beamng_earth' and beamngEarth_api or nil
function T.say(x, y, z)
  if E then x, y, z = E.toGeo(x, y, z) end
  return string.format('%.9f|%.9f|%.3f', x, y, z)
end
function T.far(x, y, z)
  if E then x, y, z = E.toGame(x, y, z) end
  local p = getPlayerVehicle(0):getPosition()
  return math.floor(math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2))
end
-- (the way to look: at a point, from where you stand)
function T.look(x, y, z)
  if E then x, y, z = E.toGame(x, y, z) end
  local n = (vec3(x, y, z) - vec3(core_camera.getPosition())):normalized()
  gameplay_walk.setRot(vec3(n.x, n.y, 0):normalized(), vec3(0, 0, 1))
  core_camera.getCameraDataById(getPlayerVehicle(0):getId()).unicycle.rotVec.y = 180 + math.deg(math.asin(n.z))
  return 1
end
function T.career(q) local v = C.trip.area('career').view() return q(v) end
function T.go(x, y, z, off)
  if not gameplay_walk.isWalking() then gameplay_walk.setWalkingMode(true) end
  if E then x, y, z = E.toGame(x, y, z) end
  x = x + (off or 0)
  -- (no ground below: the engine says -1e20, and one stands in the void)
  local g = be:getSurfaceHeightBelow(vec3(x, y, (z or 200) + 3)) or z
  if g < -1e5 then g = z end
  C.trip.dev.career.doors.move(spawn.safeTeleport, getPlayerVehicle(0), vec3(x, y, g + 0.7), nil, nil, nil, nil, false)
  return 1
end
function T.thing(id) for vid, it in pairs(I.all()) do if type(it.data) == 'table' and it.data.find == id then return vid end end end
function T.mine() local l = {} for _, r in ipairs(C._profile().dropped) do l[#l + 1] = tostring(r.id or r.kind) .. (r.unit and ':' .. r.unit or r.piece and ':' .. r.piece or '') end table.sort(l) return table.concat(l, ' ') end
function T.count(what) local n = 0 for w in T.mine():gmatch('%S+') do if w == what or w:sub(1, #what + 1) == what .. ':' then n = n + 1 end end return n end      -- (a car part is 'part:exhaust')
function T.part(wreck, unit) local m = T.made(wreck) if not m then return 'no car' end local u = T.shop.listOf(m.vid)[unit] or T.smalls.get(m.vid, unit) return u and u.part ~= '' and 'on' or 'off' end
function T.boot(wreck) local n = 0 for _, t in ipairs((C._profile().cars[wreck] or { things = {} }).things) do if t.rec.tid then n = n + 1 end end return n end
-- the first of the wrecks that is ok: 'id|x|y|z'
function T.wreck(ok)
  local best
  for id, w in pairs(T.w().wrecks) do if ok(w) and w.place.kind == 'roadside' and not w.touched and not w.at and not (w.place.edge or w.rare) and (not best or id < best.id) then best = w end end
  return best and best.id .. '|' .. T.say(best.place.x, best.place.y, best.place.z) or 'none'
end
return 'ok'
"""
bad = []


def lua(s, code):
    return tg.lua(s, code).strip('"')


def till(s, code, want, most=15):
    t = time.time()
    said = lua(s, code)
    while said != want and time.time() - t < most:
        time.sleep(0.15)
        said = lua(s, code)
    return said, time.time() - t


def check(what, s, code, want, most=15):
    said, t = till(s, code, want, most)
    ok = said == want
    print(f"{'ok  ' if ok else 'FAIL'}  {what}" + (f' ({t:.1f} s)' if ok else f': {said}, not {want}'), flush=True)
    if not ok:
        bad.append(what)
    return ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('slots', nargs=2)
    ap.add_argument('--only', default='one,things,parts,stop,box,cars,friends,night,end')
    ap.add_argument('--keep', action='store_true')
    o = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    a, b = o.slots
    folder = pathlib.Path(tempfile.mkdtemp(prefix='rodtrip_two_'))
    server = back.Server(folder)
    server.start()
    only = o.only.split(',')

    def both(code):
        th = [threading.Thread(target=lua, args=(s, code)) for s in (a, b)]
        [t.start() for t in th]
        [t.join() for t in th]

    earth = [False]

    def travel(s, x, y, z):
        """On the planet farther than what's solid round one: with the map's own Go, and there once its ground and roads are."""
        if earth[0] and int(lua(s, f'return bfR.far({x},{y},{z})')) > 180:
            lua(s, f"return tostring(beamngEarth_api.teleport({x},{y},'test'))")
            t = time.time()
            time.sleep(3)
            while time.time() - t < 80 and lua(s, f"return tostring(beamngEarth_api.ready() and bfR.far({x},{y},{z}) < 400 and not beamngFishing_core.trip.blind() and "
                                                  "require('beamngFishing/trip/planet').there(true))") != 'true':
                time.sleep(0.5)
            print(f'  {s} went there in {time.time() - t:.0f} s', flush=True)

    def by(x, y, z, off=4):
        for s, k in ((a, off), (b, -off)):
            travel(s, x, y, z)
            lua(s, f'return bfR.go({x},{y},{z},{k})')

    try:
        for s, name in ((a, 'Ann'), (b, 'Bo')):
            sl.hands_off(s)
            back.join(s, name)
        for s in (a, b):
            print(f'{s}: on the road after {back.on(s)} s')
            lua(s, HELPERS)
        earth[0] = 'earth' in lua(a, 'return getCurrentLevelIdentifier()')
        if 'one' in only:
            for what in ('wrecks', 'finds', 'fields'):
                q = f"local l = {{}} for id in pairs(bfR.w().{what}) do l[#l + 1] = id end table.sort(l) return #l .. ' ' .. table.concat(l, ' ')"
                check(f'the same {what}', b, q, lua(a, q))
            q = "local l = {} for _, s in ipairs(bfR.c().road.stops) do l[#l + 1] = s.name end return table.concat(l, ', ')"
            check('the same stops', b, q, lua(a, q))
            at = [lua(s, 'local _, c = next(bfR.c().mine) return c.id .. "|" .. bfR.say(c.at.x, c.at.y, c.at.z)').split('|') for s in (a, b)]
            scale = (111320, 111320 * math.cos(math.radians(float(at[0][1])))) if 'earth' in lua(a, 'return getCurrentLevelIdentifier()') else (1, 1)
            far = sum(((float(p) - float(q)) * k) ** 2 for p, q, k in zip(at[0][1:3], at[1][1:3], scale)) ** 0.5
            print(f"{'ok  ' if far > 8 and at[0][0] != at[1][0] else 'FAIL'}  two first cars, {far:.0f} m apart")
            if far <= 8:
                bad.append('two first cars on one spot')
        if 'things' in only:
            for n in (1, 2):                             # (one takes it; both at once)
                f = lua(a, "local best for id, f in pairs(bfR.w().finds) do if not (f.by or f.inside or f.field or f.bad) and f.thing.kind == 'camp' and (not best or id < best.id) then best = f end end "
                           "return best and best.id .. '|' .. bfR.say(best.x, best.y, best.z) .. '|' .. best.thing.id or 'none'").split('|')
                if len(f) < 5:
                    print('  (no thing to take here)')
                    break
                was = [int(lua(s, f"return bfR.count('{f[4]}')")) for s in (a, b)]
                by(*f[1:4])
                for s in (a, b):
                    if not check(f'{f[4]} lies there for {s}', s, f"return tostring(bfR.thing('{f[0]}') ~= nil)", 'true', 25):
                        print('        why:', lua(s, f"local f = bfR.w().finds['{f[0]}'] if not f then return 'not in its books' end local p = getPlayerVehicle(0):getPosition() local n = 0 for _, it in pairs(beamngFishing_core._items.all()) do "
                                                     "if type(it.data) == 'table' and it.data.find then n = n + 1 end end local o = beamngFishing_core.trip.shared.friends.list()[1] return string.format('bad %s, not felt %s, by %s, %.1f m from you, "
                                                     "%.1f up, the friend %.1f m from it, %d finds out, can spawn %s, resting %s', tostring(f.bad), tostring(f.feel), tostring(f.by), (vec3(f.x, f.y, f.z) - p):length(), f.z - p.z, "
                                                     "o and o.pos and (o.pos - vec3(f.x, f.y, f.z)):length() or -1, n, tostring(beamngFishing_core._items.canSpawn()), tostring(beamngFishing_core.trip.resting()))"))
                take = f"local I = beamngFishing_core._items if I.carried() then I.drop() end I.pickUp(bfR.thing('{f[0]}'), core_camera.getForward()) return 1"
                lua(a, take) if n == 1 else both(take)
                time.sleep(2)
                got = [int(lua(s, f"return bfR.count('{f[4]}')")) - w for s, w in zip((a, b), was)]
                print(f"{'ok  ' if sum(got) == 1 else 'FAIL'}  {'both at once: one has it' if n == 2 else 'one takes it'} {got}")
                if sum(got) != 1:
                    bad.append(f'a thing taken {got}')
                for s in (a, b):
                    check(f'  gone from the road for {s}', s, f"return tostring(bfR.thing('{f[0]}') == nil and bfR.w().finds['{f[0]}'] == nil)", 'true')
        if 'parts' in only:
            w, x, y, z = lua(a, "local function ok(w) return #(w.off or {}) == 0 and #(w.boot or {}) > 0 end local w = bfR.wreck(function(w) return w.state == 'abandoned' and ok(w) end) "
                               "return w ~= 'none' and w or bfR.wreck(ok)").split('|')
            by(x, y, z)
            for s in (a, b):
                check(f'the wreck stands there for {s}', s, f"local m = bfR.made('{w}') return tostring(m and m.step)", 'out', 40)
            # (what's in it is there once you stand near: a look or two later)
            for s in (a, b):
                check(f'its trunk is not empty for {s}', s, f"return tostring(bfR.boot('{w}') > 0)", 'true')
            n = lua(a, f"return bfR.boot('{w}')")
            check('as much in its trunk', b, f"return bfR.boot('{w}')", n)
            lua(a, f"bfR.outing.intoHands(bfR.stow.take(beamngFishing_core._profile(), '{w}', 1)) return 1")
            check('one thing out of it is gone for the other', b, f"return bfR.boot('{w}')", str(int(n) - 1))
            for unit in ('bumper_F', 'door_FL', 'radiator'):
                lua(a, f"bfR.shop.takeOff(bfR.made('{w}').vid, '{unit}') return 1")
                check(f'{unit} is off for a', a, f"return bfR.part('{w}', '{unit}')", 'off')
                check(f'{unit} is off for b', b, f"return bfR.part('{w}', '{unit}')", 'off')
            time.sleep(1.5)
            print('  a has:', lua(a, 'return bfR.mine()'), '| b has:', lua(b, 'return bfR.mine()'))
            # (its tank emptied by one)
            q = f"local l = beamngFishing_core.trip.area('fluids').read(bfR.made('{w}').vid) return l and l.fuel and string.format('%.2f', l.fuel) or 'none'"
            print('  fuel in the wreck:', lua(a, q), lua(b, q))
            lua(a, f"beamngFishing_core.trip.area('fluids').apply(bfR.made('{w}').vid, {{ fuel = 0.55 }}) return 1")
            check("a wreck's fuel changed by one is so for the other", b, q, '0.55', 12)
            # (a door from hand to hand: the same door, as worn, in one game only)
            lua(a, "local I = beamngFishing_core._items if I.carried() then I.drop() end for id, it in pairs(I.all()) do if it.kind == 'part' and it.data.unit == 'door_FL' then I.pickUp(id, core_camera.getForward()) end end return 1")
            time.sleep(1)
            look = "for _, r in ipairs(beamngFishing_core._profile().dropped) do if r.unit == 'door_FL' then return table.concat({ r.model, tostring(r.part), string.format('%.2f', r.cond or -1), tostring(r.kg), tostring(r.name) }, ' ') end end return 'none'"
            door = lua(a, look)
            print('  the door:', door, '|', lua(a, "local id = next(beamngFishing_core.company.others()) return tostring(beamngFishing_core.sharing.give(beamngFishing_core._items.carried(), id))"))
            check('a car part handed over is there, as it was', b, look, door)
            check('... and gone from the giver', a, look, 'none')
        if 'stop' in only:
            leg = int(lua(a, 'return bfR.c().leg'))
            here = "local s = bfR.c().road.stops[bfR.c().leg] return bfR.say(s.x, s.y, s.z or 0)"
            x, y, z = lua(a, here).split('|')
            travel(a, x, y, z)
            lua(a, f'return bfR.go({x},{y},{z},3)')
            check('a stop reached by one', a, 'return bfR.c().leg', str(leg + 1), 40)
            check('... is reached for both', b, 'return bfR.c().leg', str(leg + 1), 5)
        if 'box' in only:                                # (the lunchbox of a stop that's reached: whose hand is on it first; run 'stop' before it)
            tin = "local t = bfR.c().road.stops[math.max(1, bfR.c().leg - 1)].tin return t and bfR.say(t.x, t.y, t.z) or 'none'"
            for _ in range(60):
                if lua(a, tin) != 'none':
                    break
                time.sleep(0.5)
            x, y, z = lua(a, tin).split('|')
            by(x, y, z, 1.3)
            check('the lunchbox stands there for the other too', b, "local t = bfR.c().road.stops[math.max(1, bfR.c().leg - 1)].tin return tostring(t ~= nil and not t.open)", 'true', 30)
            far = float(lua(b, f"local t = bfR.c().road.stops[math.max(1, bfR.c().leg - 1)].tin local x, y = {x}, {y} if beamngEarth_api and getCurrentLevelIdentifier() == 'beamng_earth' then x, y = "
                               f"beamngEarth_api.toGame({x}, {y}, {z}) end return string.format('%.2f', math.sqrt((t.x - x) ^ 2 + (t.y - y) ^ 2))"))
            print(f"{'ok  ' if far < 0.6 else 'FAIL'}  ... at the same spot, {far:.2f} m off")
            if far >= 0.6:
                bad.append(f'the lunchbox is {far:.1f} m off')
            for s in (a, b):
                lua(s, f'return bfR.look({x},{y},{z})')
            time.sleep(1)
            money = [int(float(lua(s, 'return beamngFishing_core._profile().money'))) for s in (a, b)]
            both("local s = beamngFishing_core.hands.looking() if s and s.use then s.use() end return tostring(s and s.name)")
            time.sleep(2)
            got = [int(float(lua(s, 'return beamngFishing_core._profile().money'))) > m for s, m in zip((a, b), money)]
            print(f"{'ok  ' if sum(got) == 1 else 'FAIL'}  both open it at once: one has what's in it {got}")
            if sum(got) != 1:
                bad.append(f'a lunchbox opened {got}')
        if 'cars' in only:
            lua(a, 'beamngFishing_core._profile().money = 5000 return 1')
            q = "local e = bfR.sale.dev.offers(getPlayerVehicle(0):getPosition())[1] return e and e.key .. '|' .. bfR.say(e.site.x, e.site.y, e.site.z or 0) or 'none'"
            for _ in range(40):                          # (on the planet its stations come with the country)
                if lua(a, q) != 'none':
                    break
                time.sleep(0.5)
            if lua(a, q) == 'none':
                sys.exit('no used car anywhere near: go where there is a gas station (Dingle: 52.1384, -10.2701)')
            k, x, y, z = lua(a, q).split('|')
            print('  the nearest used car:', k, lua(a, f'return bfR.far({x},{y},{z})'), 'm')
            by(x, y, z)
            k = k.replace("'", "\\'")
            for s in (a, b):
                check(f'a used car stands there for {s}', s, f"return tostring(bfR.sale.dev.out()['{k}'] ~= nil)", 'true', 30)
            time.sleep(3)
            spot = [lua(s, f"local r = bfR.sale.dev.out()['{k}'] return r and bfR.say(r.at.x, r.at.y, r.at.z) .. '|' .. r.model .. '|' .. tostring(r.price) or 'none'").split('|') for s in (a, b)]
            same = len(spot[0]) == len(spot[1]) == 5 and spot[0][3:] == spot[1][3:] and all(abs(float(p) - float(q)) < (2e-5 if earth[0] else 1) for p, q in zip(spot[0][:2], spot[1][:2]))
            print(f"{'ok  ' if same else 'FAIL'}  the same car at the same spot for the same money {spot[0][3:]}")
            if not same:
                bad.append(f'a used car: {spot}')
            lua(a, f"bfR.sale.dev.buy('{k}') return 1")
            check('bought by one', a, "local n = 0 for _ in pairs(bfR.c().mine) do n = n + 1 end return n", '2')
            check('... it is gone for the other', b, f"return tostring(bfR.sale.dev.out()['{k}'] == nil)", 'true')
            w, x, y, z = lua(a, "local function ok(w) return #(w.off or {}) == 0 end local w = bfR.wreck(function(w) return w.state == 'abandoned' and ok(w) end) return w ~= 'none' and w or bfR.wreck(ok)").split('|')
            by(x, y, z)
            for s in (a, b):
                check(f'the next wreck stands there for {s}', s, f"local m = bfR.made('{w}') return tostring(m and m.step)", 'out', 40)
            time.sleep(2)
            lua(a, f"gameplay_walk.getInVehicle(be:getObjectByID(bfR.made('{w}').vid)) return 1")
            time.sleep(1.5)
            for _ in range(5):
                lua(a, 'local o = getPlayerVehicle(0) local d = o:getDirectionVector() o:applyClusterVelocityScaleAdd(o:getRefNodeId(), 1, d.x * 6, d.y * 6, 2) return 1')
                time.sleep(1.2)
            check('driven off, it is one player\'s', a, f"return tostring(bfR.c().mine['{w}'] ~= nil)", 'true')
            check('... and not on the road for the other', b, f"return tostring(bfR.w().wrecks['{w}'] == nil and bfR.made('{w}') == nil)", 'true')
        if 'night' in only:
            h = float(lua(a, 'return bfR.all.hour()'))
            lua(a, 'beamngFishing_core.campsite.sleep() return 1')
            time.sleep(4)
            check('one lies down: nothing happens', a, f'return tostring(bfR.all.hour() < {h + 0.5} and bfR.all.lying())', 'true')
            lua(b, 'beamngFishing_core.campsite.sleep() return 1')
            for s in (a, b):
                check(f'both do: the hours go by for {s}', s, f'local d = (bfR.all.hour() - {h}) % 24 return tostring(d > 1 and d < 23)', 'true')
        if 'friends' in only:
            q = "return bfR.career(function(v) local f = v.friends[1] return f and f.name .. ' ' .. tostring(f.d) or 'nobody' end)"
            for s in (a, b):
                print(f"  the phone of {s} says:", lua(s, q))
            check('a friend is in the phone, with their name', a, "return bfR.career(function(v) local f = v.friends[1] return tostring(f and f.name) end)", 'Bo')
            print('  the way to them:', lua(a, "local id = next(beamngFishing_core.company.others()) return tostring(beamngFishing_core.trip.area('career').toFriend(id))"))
        if 'end' in only:                                # (all stops, one after the other; the last; and on from there)
            stops = int(lua(a, 'return #bfR.c().road.stops'))
            for n in range(int(lua(a, 'return bfR.c().leg')), stops + 1):
                x, y, z = lua(a, f"local s = bfR.c().road.stops[{n}] return bfR.say(s.x, s.y, s.z or 0)").split('|')
                travel(a, x, y, z)
                lua(a, f'return bfR.go({x},{y},{z},3)')
                check(f'stop {n} of {stops}, reached by one, for both', b, 'return bfR.c().leg', str(n + 1), 45)
            for s in (a, b):
                check(f'the end of the road for {s}', s, "return bfR.career(function(v) return tostring(v.goal == nil and v.looking == nil) end)", 'true')
            lua(b, "return tostring(beamngFishing_core.uiTrip('on'))")
            for s in (a, b):
                check(f'the other begins the next road: it goes on for {s}', s, "return tostring(bfR.c().roads) .. ' ' .. tostring(bfR.c().leg) .. ' ' .. tostring(bfR.career(function(v) return v.goal ~= nil end))", '2 1 true', 60)
            q = "local l = {} for _, s in ipairs(bfR.c().road.stops) do l[#l + 1] = s.name end return table.concat(l, ', ')"
            check('... the same stops', b, q, lua(a, q))
            print('  the next road:', lua(a, q))
            for s in (a, b):
                check(f'its lunchboxes are shut for {s}', s, "local n = 0 for _, s in ipairs(bfR.c().road.stops) do if s.tin and s.tin.open then n = n + 1 end end return n", '0')
        for s in (a, b):
            check(f'{s} is still on the road', s, 'return tostring(beamngFishing_core.trip.shared.state)', 'on')
    finally:
        for s in (a, b):
            try:
                back.leave(s)
                back.off(s)
            except OSError:
                pass
        server.kill()
        if not o.keep:
            shutil.rmtree(folder, ignore_errors=True)
    print(f"\n{len(bad)} wrong{': ' if bad else ''}{'; '.join(bad)}")
    sys.exit(min(len(bad), 100))


if __name__ == '__main__':
    main()
