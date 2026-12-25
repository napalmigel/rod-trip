-- The tools you work with and the things you only look at, so that a new one needs no change in core.lua. A tool stays in the hands
-- (bodywork.lua's debender is the model): the left mouse works it, the right puts it down, R reloads it, the wheel is its own.
-- (Any other thing: a click puts it down, the right mouse throws it: grip.lua.)
--   register(tool)   tool: { kinds = { <item kind> = true }, and any of
--     press(), release()        the left mouse with it in hand. Every press gets its release, also when the button's own never comes: a menu, another
--                               window, the tool put away or used up (cut). press returning false: nothing for it here, it's put down with that click
--     carry                     true (or a function's true): now it's held as any thing is: the click puts it down (its press may have something better to
--                               do and return true: the jack under a car), the right mouse throws it
--     reload(), resize(dir)     R; the wheel (1, -1)
--     turns()                   true: now it's turned (R and the mouse) and held nearer (the wheel) as a thing that is no tool (a part off a car)
--     feed(id)                  E with it in hand, looking at the item id: true if it took it
--     update(dt, camPos, camFwd) every frame of play on foot, in hand or not (ask hands.held(tool))
--     draw(keep, all, dt)       every drawn frame: models of its own (visuals.place, keep[key] = true)
--     keys(id, carrying, over)  the keys for the item id (any item: nil if it isn't the tool's), info(): its card in hand { name, detail }
--     hud(s)                    into the HUD's state (s.tool = {}: its card goes down to the hotbar), forget(): the level went
--     and for a thing that stands there with a life of its own (kinds may be {}), as campsite.lua's do; true: done here:
--     useHeld(id)               E with it in your hands, whatever you look at: true if that was something (a book opened)
--     use(id, held)             E with the item id under the eyes (held: the one in the hands, or nil), grab(id): the left mouse on it
--     letGo(id, under)          the item id let go of over the item under; card(id): what's said of it { name, detail } }
--   looker(l)        something to look at that is no item: l.look(camPos, camFwd, carrying) -> nil, or { name, detail, keys = { { key, text } },
--                    use = fn (E), grab = fn(down) (the left mouse), place = true: what's in the hands belongs there, and the click that lets go of it
--                    does what E does }; carrying: the item in the hands or nil. l.order: lower is asked first
-- The rules are pure (tests/test_hands.lua); items.lua says what's carried.
local items = require('beamngFishing/items')

local M = {}

local tools, lookers = {}, {}
local seen, seenBy = nil, nil       -- what a looker sees now, and which one
local grabbed = nil                 -- ... whose grab the button is held on: { fn, of = its looker }
local pressed = nil                 -- the tool the left mouse is down on: { tool, id = its item }

function M.register(tool, first)                       -- (first: asked before the others)
  for _, t in ipairs(tools) do if t == tool then return end end
  table.insert(tools, first and 1 or #tools + 1, tool)
  for kind in pairs(tool.kinds or {}) do items.AIR[kind] = true end      -- (in your hands it pushes nothing: items.lua)
end

function M.looker(l)
  for _, o in ipairs(lookers) do if o == l then return end end
  lookers[#lookers + 1] = l
  table.sort(lookers, function(a, b) return (a.order or 50) < (b.order or 50) end)
end

function M.unregister(x)
  if pressed and pressed.tool == x or grabbed and grabbed.of == x then M.cut() end
  for _, list in ipairs({ tools, lookers }) do
    for i = #list, 1, -1 do if list[i] == x then table.remove(list, i) end end
  end
  seen, seenBy = nil, nil
end

-- The tool in your hands: its item id, the item, the tool; nil: none. tool: only if it is that one.
function M.held(tool)
  local id = items.carried()
  local it = id and items.get(id)
  if not it then return nil end
  for _, t in ipairs(tools) do
    if t.kinds[it.kind] and (tool == nil or t == tool) then return id, it, t end
  end
  return nil
end

local function ask(name, ...)
  local _, _, t = M.held()
  if t and t[name] then return t[name](...) end
end

function M.press()
  local id, _, t = M.held()
  if not t then return false end
  pressed = { tool = t, id = id }
  if t.press and t.press() ~= false then return true end
  if t.press == nil and M.works() then return true end
  pressed = nil
  return false
end

-- Is the left button the tool's own now? (Then the right one puts it down; else it's held as any thing, and thrown.)
function M.works()
  local _, _, t = M.held()
  if not t then return false end
  local carry = t.carry
  if type(carry) == 'function' then carry = carry() end
  return carry ~= true
end

-- What's in the hands let go of at its place, that you look at (a battery at its shelf): true if that's where it went.
function M.place()
  if not (seen and seen.place and seen.use and items.carried()) then return false end
  seen.use()
  return true
end

-- The tool the button went down on hears it come up, wherever the tool is by now (put away, used up, given to somebody).
local function up()
  local p = pressed
  pressed = nil
  if p and p.tool.release then p.tool.release() end
  return p ~= nil
end
function M.release()
  if up() then return true end
  if not M.held() then return false end
  ask('release')
  return true
end

-- Both ends of a press at once: the button is up, or nobody will tell us when it is (a menu came, the window lost its focus).
function M.cut()
  M.grab(false)
  up()
end
function M.reload()
  local _, _, t = M.held()
  if not (t and t.reload) then return false end
  t.reload()
  return true
end
function M.resize(dir)
  if not M.held() then return false end
  ask('resize', dir)
  return true
end
function M.turns() return ask('turns') == true end
function M.feed(id) return id ~= nil and ask('feed', id) == true end
function M.info() return ask('info') end

-- The first one with an answer to a question about an item: use, grab, letGo, card (above).
local function first(name, ...)
  for _, t in ipairs(tools) do
    local r = t[name] and t[name](...)
    if r then return r end
  end
end
function M.useHeld(held) return held ~= nil and first('useHeld', held) == true end
function M.useThing(id, held) return id ~= nil and first('use', id, held) == true end
function M.grabThing(id) return id ~= nil and first('grab', id) == true end
function M.letGoOver(id, under) return id ~= nil and under ~= nil and first('letGo', id, under) == true end
function M.card(id) return first('card', id) end

function M.update(dt, camPos, camFwd)
  if pressed and items.carried() ~= pressed.id then up() end
  for _, t in ipairs(tools) do if t.update then t.update(dt, camPos, camFwd) end end
end
function M.draw(keep, all, dt) for _, t in ipairs(tools) do if t.draw then t.draw(keep, all, dt) end end end
function M.forget()
  M.cut()
  seen, seenBy = nil, nil
  for _, t in ipairs(tools) do if t.forget then t.forget() end end
end

function M.keys(id, carrying, over)
  for _, t in ipairs(tools) do
    local k = t.keys and t.keys(id, carrying, over)
    if k then return k end
  end
end

-- What there is to look at (free: nothing nearer to hand is looked at). True when it changed.
function M.look(camPos, camFwd, free)
  local was = seen
  seen, seenBy = nil, nil
  if free then
    local carrying = items.carried()
    for _, l in ipairs(lookers) do
      seen = l.look(camPos, camFwd, carrying) or nil
      if seen then seenBy = l break end
    end
  end
  local function key(t) return t and (tostring(t.name) .. tostring(t.detail) .. tostring(t.dots and t.dots.n) .. #(t.keys or {}) .. tostring((t.keys or {})[1] and t.keys[1].text)) end
  return key(was) ~= key(seen)
end
function M.looking() return seen end
function M.unlook() seen, seenBy = nil, nil end

function M.use()
  if not (seen and seen.use) then return false end
  seen.use()
  return true
end

-- The left mouse on it, down or up. True: it was for that.
function M.grab(down)
  if down then
    if not (seen and seen.grab) then return false end
    grabbed = { fn = seen.grab, of = seenBy }
    grabbed.fn(true)
    return true
  end
  if not grabbed then return false end
  local g = grabbed
  grabbed = nil
  g.fn(false)
  return true
end

-- Into the HUD's state: the tool's, and what is looked at (its keys before those of what you carry).
function M.hud(s)
  for _, t in ipairs(tools) do if t.hud then t.hud(s) end end
  if not seen then return end
  if items.carried() then
    local keys = {}
    for _, k in ipairs(seen.keys or {}) do keys[#keys + 1] = k end
    for _, k in ipairs(s.itemKeys or {}) do
      local taken = false
      for _, o in ipairs(seen.keys or {}) do taken = taken or o.key == k.key end
      if not taken then keys[#keys + 1] = k end
    end
    s.itemKeys = keys
    if seen.name then s.target = { name = seen.name, detail = seen.detail, dots = seen.dots, level = seen.level } end
  else
    s.look, s.target, s.itemKeys = seen.name, { name = seen.name, detail = seen.detail, dots = seen.dots, level = seen.level }, seen.keys or {}
    if #s.itemKeys == 0 then s.itemKeys = nil end      -- (an empty table would reach the HUD as an object)
  end
end

return M
