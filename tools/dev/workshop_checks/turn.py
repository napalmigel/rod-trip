"""python turn.py MODEL CONFIG|- 'vehicle lua to do' : staged, done, looked at, made anew in place, looked at 0.4 s and 4 s after."""
import sys, time, subprocess, pathlib, json
S = pathlib.Path(__file__).parent
sys.stdout.reconfigure(encoding='utf-8')
def run(*a):
    r = subprocess.run([sys.executable, *map(str, a)], capture_output=True, text=True, encoding='utf-8', cwd=S)
    if r.returncode == 3: print('hands off'); sys.exit(3)
    return (r.stdout + r.stderr).strip()
def ge(c): return run('g.py', '-c', c)
def ve(c):
    f = S / '_turn.lua'; f.write_text(c, encoding='utf-8'); return run('vlua.py', f, 'car')
LOOK = '''local o = {}
for _, h in ipairs(hydros.hydros) do local c = h.beamCID if c and not obj:beamIsBroken(c) then
  local own = obj:getBeamRefLength(c)
  if #o < 14 and (math.abs(h.state - 1) > 0.002 or math.abs(obj:getBeamRestLength(c) / own - 1) > 0.002 or tostring(h.inputSource):find('steer')) then
  o[#o + 1] = string.format('%s %d: state %.3f cmd %.3f rest/ref %.3f len/ref %.3f', tostring(h.inputSource), c, h.state, h.cmd or 0, obj:getBeamRestLength(c) / own, obj:getBeamLength(c) / own) end end end
local n = 0 for _, b in pairs(v.data.beams) do if obj:beamIsBroken(b.cid) then n = n + 1 end end
o[#o + 1] = 'broken ' .. n .. ' damage ' .. math.floor(beamstate.damage or 0)
return table.concat(o, ' | ')'''
model, config, do = sys.argv[1:4]
print(ge(f"wsModel, wsConfig = '{model}', {'nil' if config == '-' else repr(config)} return 1"), run('g.py', 'stage.lua'))
time.sleep(6)
print('new    ', ve(LOOK))
print('do     ', ve(do + ' return "done"')); time.sleep(4)
print('before ', ve(LOOK))
print(run('g.py', 'anew.lua'))
for _ in range(60):
    time.sleep(0.3)
    r = ge('return jsonEncode(wsRes)')
    if 'pending' not in r: break
print(r[:200]); time.sleep(0.4)
print('anew   ', ve(LOOK)); time.sleep(5)
print('5 s    ', ve(LOOK))
