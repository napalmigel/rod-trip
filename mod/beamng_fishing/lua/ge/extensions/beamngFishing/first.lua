-- The first start: "How do you want to play?" Just the fishing, or life on the road, easy, fair or hard (docs/trip/design.md §7). A window of its own (Start.vue), shown once
-- a map is there and you stand or sit in it, until something is chosen; nothing of the road begins before that. Put away without a choice it comes again with the next map. The
-- phone's Settings open it again whenever you like. core.lua keeps the settings: chosen, road, roadHard.
local planet = require('beamngFishing/trip/planet')
local M = {}

M.ROUTE = 'beamngFishingStart'  -- ui/ui-vue/mods/beamngFishing/index.js registers it
M.WAIT_S = 2.5                  -- s in the map before it's shown
M.AGAIN_S, M.TRIES = 4, 5       -- s after which it's tried again if something else took the screen (the game's own first words), and how often
M.LEVELS = { 'easy', 'fair', 'hard' }

local c                         -- cfg, set(key, value), save(), player(), menuOpen(), navigate(route), close(), connected(), trip (mode.lua), at() -> the screen that's up (its name) or nil
local level, t, tries, up, later = nil, 0, 0, false, false

function M.setup(core) c = core end
function M.forget() level, t, tries, later = nil, 0, 0, false end

-- What is chosen: 'fishing', 'easy', 'fair', 'hard', or nil: nothing yet.
function M.now(cfg)
  if not cfg.chosen then return nil end
  return cfg.road and cfg.roadHard or 'fishing'
end

local function roaming()
  local gs = rawget(_G, 'core_gamestate')
  local s = type(gs) == 'table' and type(gs.state) == 'table' and gs.state.state
  return s == nil or s == 'freeroam'
end

-- Every frame, whether anything is chosen or not. dt: s.
function M.update(dt, pl)
  if not c or c.cfg.chosen then return end
  local here = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil
  if here ~= level then level, t, tries, later = here, 0, 0, false end
  if not here or later or up or not pl or c.menuOpen() or not roaming() or c.connected() or tries >= M.TRIES then t = 0 return end
  -- (somebody who is on the road already, from a version that didn't ask)
  if c.trip.active() or c.cfg.road and c.trip.saved() then c.cfg.chosen = true c.save() return end
  local at = c.at()
  if at and at ~= 'play' then t = 0 return end         -- (the game's own menu, a mission's words: after it)
  t = t + dt
  if t < (tries == 0 and M.WAIT_S or M.AGAIN_S) then return end
  if not planet.there(true) then t = t - 1 return end  -- (BeamNG.Earth: nobody is asked while the ground and the roads are still being made)
  t, tries = 0, tries + 1
  c.navigate(M.ROUTE)
end

-- Again, from the phone.
function M.ask() c.navigate(M.ROUTE) end

-- Its screen says it's up, or gone.
function M.opened(on) up = on == true end

-- What it shows.
function M.view()
  local career = c.trip.area('career') or {}
  local out = { now = M.now(c.cfg), levels = {} }
  for i, id in ipairs(M.LEVELS) do
    local h = (career.HOW or {})[id] or {}
    out.levels[i] = { id = id, name = h.name or id, text = h.text or '', money = h.money }
  end
  local on = c.trip.active()
  out.waits = not on and c.trip.saved() ~= nil or nil        -- (a road of this map to go on with)
  if not on and career.can then
    local ok, why = career.can()
    if not ok and type(why) == 'string' and why:find('no road') then out.noRoad = true end
  end
  return out
end

-- Chosen. False: that's nothing one can choose.
function M.choose(what)
  if what == 'fishing' then c.set('road', false)
  elseif what == 'easy' or what == 'fair' or what == 'hard' then
    c.set('roadHard', what)
    c.set('road', true)
  else return false end
  c.close()
  return true
end

-- Put away without a choice.
function M.later()
  later = true
  c.close()
end

return M
