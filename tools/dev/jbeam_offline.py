"""The game's own part loader (lua/common/jbeam) outside the game: a stock car's tree of slots, what fits each of them, and all its numbers (nodes, beams, engine ...), exactly
as the game puts them together, from the installed game's files (read only; nothing of them is copied here). For rules about car parts, tested on every car without a window.
    python tools/dev/jbeam_offline.py pessima LX_M              the tree of that version
    python tools/dev/jbeam_offline.py --lua FILE.lua [ARGS ...]  runs FILE.lua with these at hand:
        car(model, config [, parts])    -> { vdata, config = { partsTree = ... } }; parts: { [slot path] = a part's name, '' or a tree }: changed before
        tree(model, config [, parts])   -> its config alone (its partsTree), a tenth of the time
        configs(model) -> the names of its versions;  population(model, config);  part(model, name) -> that part as written
    and the mod's modules by require('beamngFishing/...')."""
import json
import os
import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'dev'))
import two_games  # noqa: E402

GAME = pathlib.Path(two_games.game())
MODELS = ('covet pessima miramar legran moonhawk autobello barstow bastion bluebuck bolide burnside bx etk800 etkc etki fullsize lansdale midsize nine pickup roamer sbr '
          'scintilla sunburst2 van vivace wendover wigeon pigeon racetruck md_series us_semi').split()

BOOT = r'''
local GAME, ROOT, py = ...
vmType = 'vehicle'
-- (the game's own first; ours after them. What the two both have, none here)
package.path = GAME .. '/lua/common/?.lua;' .. GAME .. '/lua/common/libs/?/init.lua;' .. GAME .. '/lua/?.lua;' .. ROOT .. '/mod/beamng_fishing/lua/ge/extensions/?.lua'
said, GAME_LUA, ROOT_DIR = {}, GAME .. '/lua', ROOT
log = function(l, o, s) if l == 'E' or l == 'W' then said[#said + 1] = l .. ' ' .. tostring(o) .. ': ' .. tostring(s) end end
profilerPushEvent, profilerPopEvent = function() end, function() end
Engine, settings = {}, { getValue = function() end }
require('luaCore')
-- (the game reads json in C now; its earlier reader, in Lua, still lies beside it)
local ljson = require('ljson')
package.preload['json'] = function() return { decode = function(x) return ljson.decode(tostring(x)) end, encode = ljson.encode } end
local buffer = require('string.buffer')
io.readFileToBuffer = function(name, buf)
  local s = py.read(name)
  buf:reset()
  if not s then return false end
  buf:put(s)
  return true
end
FS = { findFiles = function(_, dir, pattern)
  local out = {}
  for name in py.find(dir, pattern):gmatch('[^\n]+') do out[#out + 1] = name end
  return out
end, fileExists = function(_, name) return py.read(name) ~= nil end, directoryExists = function() return false end }
_tr = function(s) return s end
require('mathlib')
Point3F = vec3
require('utils')
extensions = { hook = function() end, core_locales = { contextTranslate = function(s) return s end } }
convertVehicleColorsToPaints = convertVehicleColorsToPaints or function() return nil end
readFile = function(name) return py.read(name) end
local ju = require('jbeam/utils')                      -- (its buffers have a method of the game's own)
ju.stringBufferEncode, ju.stringBufferDecode = buffer.encode, buffer.decode
local loader, jio = require('jbeam/loader'), require('jbeam/io')

local function config(model, name)
  local c = jsonReadFile('/vehicles/' .. model .. '/' .. name .. '.pc')
  assert(c, 'no ' .. model .. ' ' .. tostring(name))
  if not c.parts and not c.partsTree then c = { parts = c } end
  c.format = nil
  return c
end
local function dirs(model) return { '/vehicles/' .. model .. '/', '/vehicles/common/' } end
local function set(node, path, what)
  for _, child in pairs(node.children or {}) do
    if child.path == path then
      if type(what) == 'table' then
        local new = deepcopy(what)
        for k in pairs(child) do child[k] = nil end
        for k, x in pairs(new) do child[k] = x end
        child.path = path
      else child.chosenPartName, child.children = what, nil end
      return true
    elseif path:sub(1, #child.path) == child.path and set(child, path, what) then return true end
  end
end
function tree(model, name, parts)
  local c = loader.loadJbeamOnlyConfig(dirs(model), config(model, name))
  if parts and c then
    for path, what in pairs(parts) do assert(set(c.partsTree, path, what), 'no slot ' .. path) end
    c = loader.loadJbeamOnlyConfig(dirs(model), c)
  end
  return c
end
function car(model, name, parts)
  local c = parts and tree(model, name, parts) or config(model, name)
  return loader.loadJbeam(0, nil, dirs(model), c)
end
function part(model, name) return jio.getPart(jio.startLoading(dirs(model)), name) end
function configs(model) local out = {} for n in py.configs(model):gmatch('[^\n]+') do out[#out + 1] = n end return out end
function population(model, name) return tonumber(py.population(model, name)) end
'''


class Files:
    """The vehicles' files out of the game's archives, by the paths the game knows them by."""
    def __init__(self):
        self.zips, self.lists = {}, {}

    def zip(self, model):
        if model not in self.zips:
            p = GAME / 'content' / 'vehicles' / f'{model}.zip'
            self.zips[model] = zipfile.ZipFile(p) if p.exists() else None
            self.lists[model] = {n.lower(): n for n in self.zips[model].namelist()} if self.zips[model] else {}
        return self.zips[model]

    def read(self, name):
        name = str(name).replace('//', '/').lstrip('/')
        m = re.match(r'vehicles/([^/]+)/', name)
        if m and self.zip(m.group(1)):
            n = self.lists[m.group(1)].get(name.lower())
            return self.zips[m.group(1)].read(n) if n else None
        for p in (GAME / name, GAME / 'lua' / 'common' / name):
            if p.is_file():
                return p.read_bytes()
        return None

    def find(self, folder, pattern):
        folder = str(folder).strip('/')
        m = re.match(r'vehicles/([^/]+)$', folder)
        if not (m and self.zip(m.group(1))):
            return ''
        end = pattern.lstrip('*').lower()
        return '\n'.join('/' + n for n in self.zips[m.group(1)].namelist() if n.lower().endswith(end) and n.lower().startswith(folder.lower() + '/'))

    def configs(self, model):
        self.zip(model)
        return '\n'.join(sorted(re.sub(r'.*/|\.pc$', '', n) for n in self.zips[model].namelist() if re.match(rf'vehicles/{model}/[^/]+\.pc$', n)))

    def population(self, model, config):
        t = self.read(f'/vehicles/{model}/info_{config}.json')
        m = re.search(rb'"Population"\s*:\s*"?(\d+)', t or b'')
        return m.group(1).decode() if m else '0'


def runtime():
    import lupa.luajit21 as lupa
    lua = lupa.LuaRuntime(unpack_returned_tuples=True, encoding='latin-1')
    files = Files()
    # (a function a name, or Lua's : would hand the object over twice)
    api = lua.table_from({
        'read': lambda n: (lambda b: None if b is None else b.decode('latin-1'))(files.read(n)),
        'find': files.find, 'configs': files.configs, 'population': files.population})
    old = os.getcwd()
    os.chdir(GAME)
    try:
        lua.eval('function(s, ...) local f, e = loadstring(s, "=boot") if not f then error(e) end return f(...) end')(BOOT, str(GAME).replace('\\', '/'), str(ROOT).replace('\\', '/'), api)
    finally:
        os.chdir(old)
    return lua


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    lua = runtime()
    if sys.argv[1] == '--lua':
        code = pathlib.Path(sys.argv[2]).read_text(encoding='utf-8')
        out = lua.eval('function(s, name, ...) local f, e = loadstring(s, "=" .. name) if not f then error(e, 0) end return f(...) end')(code, os.path.basename(sys.argv[2]), *sys.argv[3:])
        return print(out if out is not None else '')
    print(lua.eval(r'''function(model, name)
      local out = {}
      local function walk(node, depth)
        local ids = {}
        for id in pairs(node.children or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
          local c = node.children[id]
          out[#out + 1] = ('  '):rep(depth) .. id .. ' | ' .. (c.chosenPartName == '' and '-' or c.chosenPartName) .. ' | ' .. #(c.suitablePartNames or {})
          walk(c, depth + 1)
        end
      end
      walk(tree(model, name).partsTree, 0)
      return table.concat(out, '\n') .. (#said > 0 and '\n' .. table.concat(said, '\n') or '')
    end''')(sys.argv[1], sys.argv[2]))


if __name__ == '__main__':
    main()
