"""python gear.py MODEL 'vehicle lua' : staged, that done, made anew in place; broken before, after, what the log says."""
import os, sys, time, subprocess, pathlib
S = pathlib.Path(__file__).parent
R = pathlib.Path(__file__).resolve().parents[3]
sys.stdout.reconfigure(encoding='utf-8')
def run(*a, cwd=S):
    r = subprocess.run([sys.executable, *map(str, a)], capture_output=True, text=True, encoding='utf-8', cwd=cwd)
    if r.returncode == 3: print('hands off'); sys.exit(3)
    return (r.stdout + r.stderr).strip()
def ge(c): return run('g.py', '-c', c)
def ve(c):
    f = S / '_gear.lua'; f.write_text(c, encoding='utf-8'); return run('vlua.py', f, 'car')
def log():
    sys.path.insert(0, str(R / 'tools/dev'))
    import slot
    f = slot.GAMES / slot.mine(os.environ.get('RT_NAME', 'Workshop')) / 'current' / 'beamng.log'
    return [l for l in f.read_text(encoding='utf-8', errors='replace').splitlines() if 'came out of a rebuild' in l]
model, do = sys.argv[1], sys.argv[2]
ge(f"wsAt = vec3(781.1, -147.26, 144.8) wsModel, wsConfig = '{model}', nil return 1"); run('g.py', 'stage.lua'); time.sleep(6)
LOOK = '''local n = 0 for _, b in pairs(v.data.beams) do if obj:beamIsBroken(b.cid) then n = n + 1 end end local t = {} for _, h in ipairs(hydros.hydros) do if not h.beamCID and math.abs(h.state) > 0.001 then t[#t + 1] = tostring(h.inputSource) .. ' ' .. string.format('%.2f', h.state) end end return 'broken ' .. n .. ', levers ' .. table.concat(t, ' ') .. ', gear ' .. tostring(electrics.values.gear)'''
print(model, '|', ve(do + ' return "done"')); time.sleep(2.5)
had = len(log())
print('  before:', ve(LOOK))
run('g.py', 'anew.lua')
for _ in range(60):
    time.sleep(0.3)
    if 'pending' not in ge('return jsonEncode(wsRes)'): break
time.sleep(1.5)
print('  after:', ve(LOOK), '|', '; '.join(l.split('a car came out of a rebuild with ')[1].strip() for l in log()[had:]) or 'clean at the first go')
