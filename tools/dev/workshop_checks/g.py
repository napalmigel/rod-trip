"""python g.py -c 'lua' | file.lua : GE Lua in my slot."""
import os, sys, pathlib, json
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import slot as S, two_games as tg
sl = S.mine(os.environ.get('RT_NAME', 'Workshop')); S.hands_off(sl)
code = sys.argv[2] if sys.argv[1] == '-c' else pathlib.Path(sys.argv[1]).read_text(encoding='utf-8')
r = tg.lua(sl, code)
try: r = json.loads(r)
except Exception: pass
print(r if isinstance(r, str) else json.dumps(r, indent=1))
