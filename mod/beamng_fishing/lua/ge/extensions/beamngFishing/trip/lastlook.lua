-- The last look at the road you're on: a small picture of what you see, without the interface, kept beside the road's file. The start window's 'Continue' has it (first.lua).
-- Nobody says goodbye to a game, so it's taken whenever a moment is good for it: a screen opens (the pause menu is what one leaves by), the car stands as the road is saved, the road rests.
-- What it costs (24 December 2026, Utah, 960 x 540): a second, smaller view for VIEW_N frames, and 8 to 9 ms to write it. A PC that takes longer than MOST_MS makes no more of them.
--   ask(path)     a picture there, if it's time for one; update(blind) every frame; url(path) for the interface, or nil: none; drop(path)
local M = {}

M.W, M.H = 960, 540         -- px
M.VIEW_N = 3                -- frames the view is there before it's written: its light has to settle
M.EVERY_S = 60              -- s between two
M.MOST_MS = 30              -- ms: writing one took longer: no more of them
M.FAR_M = 4000              -- m it sees

local job, last, costly = nil, nil, false
local NAME = 'beamngFishingLook'

local function now() return os.clockhp and os.clockhp() or os.clock() end

-- Is it time for one? last: s, when the one before was. Pure.
function M.due(t, last_, slow) return not slow and (last_ == nil or t - last_ >= M.EVERY_S) end

function M.ask(path)
  if job or not M.due(now(), last, costly) or not (rawget(_G, 'RenderViewManagerInstance') and rawget(_G, 'core_camera')) then return false end
  job = { path = path, n = 0 }
  return true
end

local function open()
  local rv = RenderViewManagerInstance:getOrCreateView(NAME)
  local p, q, f = core_camera.getPosition(), core_camera.getQuat(), core_camera.getFovDeg()
  local m = QuatF(q.x, q.y, q.z, q.w):getMatrix()
  m:setPosition(p)
  rv.luaOwned = true
  rv.renderCubemap, rv.renderEditorIcons, rv.usePostEffects = false, false, true
  rv.cameraMatrix, rv.resolution, rv.viewPort, rv.namedTexTargetColor = m, Point2I(M.W, M.H), RectI(0, 0, M.W, M.H), NAME
  rv.frustum, rv.fov = Frustum.construct(false, math.rad(f), M.W / M.H, 0.1, M.FAR_M), f
  local main = RenderViewManagerInstance:getView('main')
  if main and main.currentExposure then rv.currentExposure = main.currentExposure end
  return rv
end

local function close()
  local rv = job and job.rv
  job = nil
  if rv then pcall(function() RenderViewManagerInstance:destroyView(rv) end) end
end

-- blind: it's dark, or you're shut down: nothing to see.
function M.update(blind)
  if not job then return end
  if blind then return close() end
  local ok, err = pcall(function()
    if not job.rv then job.rv = open() return end
    job.n = job.n + 1
    if job.n < M.VIEW_N then return end
    local t = now()
    job.rv:saveToDisk(job.path)
    last = now()
    costly = (last - t) * 1000 > M.MOST_MS
    close()
  end)
  if not ok then
    costly = true
    close()
    if log then log('W', 'beamngFishing', 'the last look: ' .. tostring(err)) end
  end
end

function M.url(path)
  local fs = rawget(_G, 'FS')
  if not (fs and fs.fileExists and fs:fileExists(path)) then return nil end
  local ok, st = pcall(function() return fs:stat(path) end)
  return path .. '?' .. tostring(ok and type(st) == 'table' and st.modtime or os.time())     -- (or the interface shows the one it had)
end

function M.drop(path)
  local fs = rawget(_G, 'FS')
  if fs and fs.fileExists and fs:fileExists(path) then pcall(function() fs:removeFile(path) end) end
end
function M.forget() close() last, costly = nil, false end

return M
