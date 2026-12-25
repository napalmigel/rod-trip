"""python ui.py 'js' : runs JS in my slot's UI and prints what it returns."""
import os, pathlib, sys, time
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import slot as S, two_games as tg, mcp
sys.stdout.reconfigure(encoding='utf-8')
sl = S.mine(os.environ.get('RT_NAME', 'Workshop')); S.hands_off(sl)
mcp.URL = f'http://127.0.0.1:{tg.PORTS[sl]}/mcp'
for _ in range(8):
    t = mcp.tool('ui_eval', {'js': sys.argv[1]})
    if 'dispatched' not in t: break
    time.sleep(0.7)
print(t)
