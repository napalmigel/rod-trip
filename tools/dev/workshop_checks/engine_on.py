"""python engine_on.py MODEL CONFIG|- N : engine on, made anew in place N times; what tears each time (the log's word), engine on and off."""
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
    f = S / '_lg.lua'; f.write_text(c, encoding='utf-8'); return run('vlua.py', f, 'car')
def log(): return [l for l in run('tools/dev/slot.py', 'log', os.environ.get('RT_NAME', 'Workshop'), '400', cwd=R).splitlines() if 'came out of a rebuild' in l]
model, config, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
print(ge(f"wsModel, wsConfig = '{model}', {'nil' if config == '-' else repr(config)} return 1"), run('g.py', 'stage.lua')); time.sleep(6)
LOOK = '''local n = 0 for _, b in pairs(v.data.beams) do if obj:beamIsBroken(b.cid) then n = n + 1 end end return string.format('rpm %.0f, torn %d', electrics.values.rpm or 0, n)'''
for on in ('electrics.setIgnitionLevel(2) return "off"', 'electrics.setIgnitionLevel(3) return "starting"'):
    print(ve(on)); time.sleep(4)
    for i in range(n):
        had = len(log())
        print(' before', ve(LOOK), end=' | ')
        run('g.py', 'anew.lua')
        for _ in range(50):
            time.sleep(0.3)
            if 'pending' not in ge('return jsonEncode(wsRes)'): break
        time.sleep(1)
        new = log()[had:]
        print('after', ve(LOOK), '|', '; '.join(l.split('a car came out of a rebuild with ')[1] for l in new) or 'clean')
        if 'starting' in on: ve('electrics.setIgnitionLevel(3) return 1'); time.sleep(4)
