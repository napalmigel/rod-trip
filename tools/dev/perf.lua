-- What the mod costs a player's PC, a frame: wsPerf('start'), some minutes of play, wsPerf('stop') -> a table; run once to have it (python tools/dev/slot.py lua NAME tools/dev/perf.lua).
-- Each of the mod's files is timed by a clock round what's called often in it (what it calls itself counted with it), the whole by the two calls the game makes each frame; the frames themselves by the time between two of
-- them (a test window is held at 30 a second: what's over that is a freeze). 'stop' puts everything back as it was.
local C = beamngFishing_core
local P = { on = false }
-- (every file of ours that is loaded; of each what's called often, by these names, and whatever wsPerfAlso names: { 'trip/career.writeLying' })
local CALLS = { 'update', 'slow', 'draw', 'look', 'scan', 'lookAt', 'hud', 'view', 'near', 'partsNear', 'pumps', 'save', 'work', 'here', 'settle', 'read', 'list' }

local function clocked(name, f)
  local r = { n = 0, ms = 0, worst = 0 }
  P.by[name] = r
  return function(...)
    local t = os.clockhp()
    local a, b, c, d = f(...)
    local ms = (os.clockhp() - t) * 1000
    r.n, r.ms = r.n + 1, r.ms + ms
    if ms > r.worst then r.worst = ms end
    return a, b, c, d
  end
end

local function wrap(m, prefix)
  for _, k in ipairs(CALLS) do
    if type(m) == 'table' and type(rawget(m, k)) == 'function' then
      P.was[#P.was + 1] = { m, k, m[k] }
      m[k] = clocked(prefix .. '.' .. k, m[k])
    end
  end
end

local function start()
  if P.on then return 'it runs' end
  P.on, P.by, P.was, P.frames, P.freezes, P.t0, P.last = true, {}, {}, {}, {}, os.clockhp(), nil
  P.kb = collectgarbage('count')
  local seen = { [C] = true }
  for name, m in pairs(package.loaded) do
    local short = type(name) == 'string' and name:match('^beamngFishing/(.+)$')
    if short and type(m) == 'table' and not seen[m] then seen[m] = true wrap(m, short) end
  end
  for _, x in ipairs(rawget(_G, 'wsPerfAlso') or {}) do
    local name, k = x:match('^(.+)%.([%w_]+)$')
    local m = name and package.loaded['beamngFishing/' .. name]
    if m and type(rawget(m, k)) == 'function' then P.was[#P.was + 1] = { m, k, m[k] } m[k] = clocked(name .. '.' .. k, m[k]) end
  end
  for _, k in ipairs({ 'onUpdate', 'onPreRender' }) do
    P.was[#P.was + 1] = { C, k, C[k] }
    C[k] = clocked('ALL ' .. k, C[k])
  end
  local inner = C.onUpdate
  C.onUpdate = function(...)
    local now = os.clockhp()
    if P.last then
      local ms = (now - P.last) * 1000
      P.frames[#P.frames + 1] = ms
      if ms > 100 then P.freezes[#P.freezes + 1] = string.format('%.0f ms at %.0f s', ms, now - P.t0) end
    end
    P.last = now
    return inner(...)
  end
  extensions.refresh('beamngFishing_core')               -- (the game keeps the functions it calls each frame)
  return 'started'
end

local function stop()
  if not P.on then return 'it does not run' end
  for i = #P.was, 1, -1 do local w = P.was[i] w[1][w[2]] = w[3] end
  extensions.refresh('beamngFishing_core')
  P.on = false
  local s = os.clockhp() - P.t0
  table.sort(P.frames)
  local n = #P.frames
  local out = { string.format('%.0f s, %d frames: half within %.1f ms, 99 of 100 within %.1f, longest %.0f; %d over 100 ms: %s', s, n, P.frames[math.max(1, math.floor(n / 2))] or 0,
    P.frames[math.max(1, math.floor(n * 0.99))] or 0, P.frames[n] or 0, #P.freezes, table.concat(P.freezes, ', ')) }
  out[#out + 1] = string.format('the game\'s Lua: %.0f MB, %+.1f MB since the start', collectgarbage('count') / 1024, (collectgarbage('count') - P.kb) / 1024)
  local rows = {}
  for name, r in pairs(P.by) do if r.n > 0 then rows[#rows + 1] = { name, r.ms / math.max(1, n), r.ms / r.n, r.worst, r.n } end end
  table.sort(rows, function(a, b) return a[2] > b[2] end)
  for i, r in ipairs(rows) do if i <= (rawget(_G, 'wsPerfRows') or 24) then out[#out + 1] = string.format('%-26s %6.3f ms a frame, %6.3f a call, worst %6.1f, %d calls', r[1], r[2], r[3], r[4], r[5]) end end
  return table.concat(out, '\n')
end

wsPerf = function(what) if what == 'start' then return start() end return stop() end
return 'wsPerf is there'
