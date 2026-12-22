-- What is on the end of the line and how it is fished, before the bite: a float with bait under it, a lure worked in
-- (a predator strikes a moving lure, most of all just after it stops), or a bottom rig (a lead and a bait lying on the
-- bottom, no float: the deeper the water, the more the bottom feeders take it). core.lua runs the bite clock at
-- biteClock's rate and asks species.lua with forDepth's bait. Pure (tests/test_tackle.lua).
local M = {}

M.LURE_RETRIEVE_MULT = 2.6  -- x the bite clock while a lure is wound in: keep it moving and predators strike
M.LURE_PAUSE_BONUS = 1.4    -- x that again just after you stop winding (stop-and-go: the lure flutters down) ...
M.LURE_PAUSE_S = 0.8        -- ... s it lasts ...
M.LURE_PULL_S = 0.25        -- ... after a pull of at least this long (a click is no pull)
M.LURE_IDLE_MULT = 0.6      -- x the bite clock with a lure lying still: it barely catches
M.BOTTOM_SHALLOW_M = 1.5    -- m: a bottom rig in this little water fishes like a plain bait ...
M.BOTTOM_DEEP_M = 6         -- ... and at its best from this deep
M.BOTTOM_RATE = { 0.75, 1.35 }   -- x the bait's keenness, shallow .. deep: the bites come quicker on a deep bottom
M.BOTTOM_LIKES_SHALLOW = 0.3     -- share of its liking for the deep species (bait.deep) it has in shallow water

-- How the bait is fished: 'lure' (wound in, no float), 'sinker' (on the bottom, no float) or 'float'.
function M.terminal(bait)
  if bait and bait.lure then return 'lure' end
  if bait and bait.bottom then return 'sinker' end
  return 'float'
end

-- The bite clock's rate (x real time) for bait: retrieving (the button held: wound in), sincePause (s since the
-- winding stopped, nil when it never started). Coarse baits (a float, a bottom rig) are the same either way.
function M.biteClock(bait, retrieving, sincePause)
  if not (bait and bait.lure) then return 1 end
  if retrieving then return M.LURE_RETRIEVE_MULT end
  if sincePause and sincePause < M.LURE_PAUSE_S then return M.LURE_RETRIEVE_MULT * M.LURE_PAUSE_BONUS end
  return M.LURE_IDLE_MULT
end

-- Whether stopping after winding for pulledS s makes the lure flutter (starts the stop-and-go moment).
function M.stopCounts(bait, pulledS)
  return bait ~= nil and bait.lure == true and (tonumber(pulledS) or 0) >= M.LURE_PULL_S
end

-- 0 in shallow water .. 1 on a deep bottom.
function M.deepness(depth)
  local d = tonumber(depth) or 0
  return math.max(0, math.min(1, (d - M.BOTTOM_SHALLOW_M) / (M.BOTTOM_DEEP_M - M.BOTTOM_SHALLOW_M)))
end

-- The bait as the fish see it at this depth (what species.pick and biteWait take): a bottom rig quicker and liked more
-- by the deep species the deeper it lies; anything else as it is.
function M.forDepth(bait, depth)
  if not (bait and bait.bottom) then return bait end
  local k = M.deepness(depth)
  local share = M.BOTTOM_LIKES_SHALLOW + (1 - M.BOTTOM_LIKES_SHALLOW) * k
  local likes = {}
  for id, v in pairs(bait.likes or {}) do
    likes[id] = (bait.deep and bait.deep[id]) and (1 + (v - 1) * share) or v
  end
  local out = {}
  for key, v in pairs(bait) do out[key] = v end
  out.likes = likes
  out.rate = (bait.rate or 1) * (M.BOTTOM_RATE[1] + (M.BOTTOM_RATE[2] - M.BOTTOM_RATE[1]) * k)
  return out
end

return M
