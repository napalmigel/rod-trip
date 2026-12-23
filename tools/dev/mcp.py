"""Calls a tool on the running game's own MCP server (BeamNG's lua/ge/extensions/mcp, setting enableMcp) and prints
its text:
    python tools/dev/mcp.py <tool> ['{json args}' | @args.json]
    python tools/dev/mcp.py lua <file.lua>        run a Lua file's text in the game (run_lua; load_file only reads
                                                  the game's own file system)
    python tools/dev/mcp.py ui <file.js>          run JS in the game's UI (ui_eval answers 'dispatched' first: asked
                                                  again until the result comes)
Tools worth knowing: get_status, run_lua, get_logs {"lines": 200}, screenshot, reload_lua, reload_ui (ask the user
first: it can leave BeamNG.Earth's UI stuck), trigger_action, ui_eval. tools/list lists the rest."""
import io
import json
import os
import sys
import time
import urllib.request

URL = 'http://127.0.0.1:%s/mcp' % os.environ.get('BF_MCP', '29292')   # (BF_MCP: another copy of the game, two_games.py)


def call(method, params, rid=1, timeout=60):
    body = json.dumps({'jsonrpc': '2.0', 'id': rid, 'method': method, 'params': params}).encode()
    req = urllib.request.Request(URL, body, {'Content-Type': 'application/json',
                                            'Accept': 'application/json, text/event-stream'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode('utf-8', 'replace'))


def tool(name, args):
    res = call('tools/call', {'name': name, 'arguments': args})
    if 'error' in res:
        return 'ERROR ' + json.dumps(res['error'])
    out = []
    for c in res.get('result', {}).get('content', []):
        if c.get('type') == 'text':
            out.append(c['text'])
        else:
            out.append('[%s content, %d chars]' % (c.get('type'), len(c.get('data', ''))))
    return '\n'.join(out)


def main():
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
    name = sys.argv[1]
    if name == 'tools/list':
        for t in call('tools/list', {}).get('result', {}).get('tools', []):
            print(t['name'], '-', t.get('description', '')[:100])
        return
    if name == 'lua':
        print(tool('run_lua', {'code': open(sys.argv[2], encoding='utf-8').read()}))
        return
    if name == 'ui':
        js = open(sys.argv[2], encoding='utf-8').read()
        for _ in range(8):
            text = tool('ui_eval', {'js': js})
            if 'dispatched' not in text:
                print(text)
                return
            time.sleep(0.7)
        print(text)
        return
    a = sys.argv[2] if len(sys.argv) > 2 else '{}'
    args = json.load(open(a[1:], encoding='utf-8')) if a.startswith('@') else json.loads(a)
    print(tool(name, args))


if __name__ == '__main__':
    main()
