"""Does the same seed give two players the same world? Plans Utah (tests/data/places_utah.json) twice, for two who differ in one thing, and says how much is alike
(docs/trip/together.md). Outside the game:  .venv/Scripts/python.exe tools/dev/same_seed.py"""
import json
import pathlib
import statistics as st
import sys

from lupa import luajit21

sys.stdout.reconfigure(encoding='utf-8')
R=pathlib.Path(__file__).resolve().parents[2]; EXT=R/'mod/beamng_fishing/lua/ge/extensions'
d=json.loads((R/'tests/data/places_utah.json').read_text(encoding='utf-8'))
SRC=r'''
require('stubs')
deepcopy = function(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = deepcopy(v) end return o end
local world, wrecks = require('beamngFishing/trip/world'), require('beamngFishing/trip/wrecks')
return function(d, seed, o)
  local places = {}
  for i, p in ipairs(d.places) do places[i] = { id = p[1], kind = p[2], x = p[3], y = p[4], z = p[5], car = p[6] == 1 or nil, main = p[7] == 1 or nil, edge = p[8] == 1 or nil, inside = p[9] == 1 or nil, site = p[10], dx = p[11], dy = p[12], ux = 0, uy = 0, uz = 1 } end
  wrecks.more = o.mod and { { model = 'their_mod_car', name = 'A mod', years = { 1990, 2005 }, other = true } } or {}
  local W, F = world.plan(seed, places, { level = 'utah', share = o.share or 1, from = { x = d.from[1], y = d.from[2] }, own = o.own })
  local a, b = {}, {}
  for _, w in ipairs(W) do a[#a + 1] = w.id .. '=' .. w.model .. '/' .. w.state .. '/' .. (w.paint and string.format('%.2f', w.paint.baseColor[1]) or '') end
  for _, f in ipairs(F) do b[#b + 1] = f.id .. '=' .. tostring(f.thing.kind) .. '/' .. tostring(f.thing.id or f.thing.unit) .. '/' .. tostring(f.thing.model) end
  return table.concat(a, '\n'), table.concat(b, '\n')
end
'''
def rt():
    l=luajit21.LuaRuntime(unpack_returned_tuples=True)
    l.execute(f"package.path='{(R/'tests').as_posix()}/?.lua;{EXT.as_posix()}/?.lua;'..package.path ROOT='{R.as_posix()}'")
    return l,l.execute(SRC)
def tab(l,x): return l.table_from({k:tab(l,v) for k,v in x.items()}) if isinstance(x,dict) else l.table_from([tab(l,v) for v in x]) if isinstance(x,list) else x
def plan(seed,**o):
    l,f=rt(); a,b=f(tab(l,d),seed,tab(l,o)); return set(a.split('\n')),set(b.split('\n'))
base=dict(own='legran')
CASES={'the very same':{'own':'legran'},'another car of one\'s own':{'own':'moonhawk'},'one of them has a car mod':{'own':'legran','mod':True},'Hard for one, Fair for the other':{'own':'legran','share':0.7}}
for name,c in CASES.items():
    w,f=[],[]
    for seed in range(1,13):
        A,B=plan(seed,**base),plan(seed,**c)
        w.append(len(A[0]&B[0])/len(A[0]|B[0])); f.append(len(A[1]&B[1])/len(A[1]|B[1]))
    print(f'{name:36s} wrecks alike {st.mean(w)*100:3.0f} %   things alike {st.mean(f)*100:3.0f} %')
