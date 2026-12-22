-- habitat.lua through species.lua: the climate bands, the water read and light on the water at night.
local species = require('beamngFishing/species')
local habitat = require('beamngFishing/habitat')
local h = require('helpers')
local T = {}

local function share(ctx, id)
  local list, total = species.candidates(ctx)
  for _, c in ipairs(list) do if c[1].id == id then return c[2] / total end end
  return 0
end

local function river(extra)
  local ctx = { kind = 'river', depth = 3, hour = 12 }
  for k, v in pairs(extra or {}) do ctx[k] = v end
  return ctx
end

function T.unknownIsNeutral()
  h.eq(habitat.climate({}), 0, 'nothing known')
  h.eq(habitat.climate({ tempC = 17, lat = 45 }), 0, 'a mild day at mid latitude')
  for _, id in ipairs({ 'btrout', 'carp', 'salmon', 'chub' }) do
    h.near(share(river({ tempC = 17, lat = 45 }), id), share(river(), id), 1e-12, id .. ' unchanged')
  end
  h.near(species.activity({ hour = 9, depth = 3, tempC = 17 }), 0.85 + 0.05 * 3, 1e-12, 'activity as before')
end

function T.bandsAndBlend()
  h.near(habitat.tempScore(4), -1, 1e-12, '4 °C: all cold')
  h.near(habitat.tempScore(8), -0.5, 1e-12, '8 °C: half')
  h.near(habitat.tempScore(30), 1, 1e-12, '30 °C: all warm')
  h.near(habitat.latScore(-64), -1, 1e-12, 'the far south is cold too')
  h.near(habitat.latScore(31), 0.5, 1e-12, '31°: half warm')
  -- both known: the air today 60 %, the latitude 40 %
  h.near(habitat.climate({ tempC = 4, lat = 45 }), -0.6, 1e-12, 'a cold day in a mild place')
  h.near(habitat.climate({ lat = 64 }), -1, 1e-12, 'latitude alone')
end

function T.coldWaterFavoursTroutAndSalmon()
  local cold = river({ tempC = 5, lat = 60 })
  assert(share(cold, 'btrout') > 1.8 * share(river(), 'btrout'), 'brown trout in cold water')
  assert(share(cold, 'salmon') > 1.8 * share(river(), 'salmon'), 'salmon in cold water')
  assert(share(cold, 'carp') < 0.6 * share(river(), 'carp'), 'carp shun it')
  local sea = { kind = 'sea', depth = 6, hour = 12 }
  local coldSea = { kind = 'sea', depth = 6, hour = 12, tempC = 3, lat = 63 }
  assert(share(coldSea, 'cod') > 1.8 * share(sea, 'cod'), 'cod in a cold sea')
  assert(share(coldSea, 'mullet') < 0.6 * share(sea, 'mullet'), 'mullet shun it')
end

function T.warmWaterFavoursCarpAndMullet()
  local warm = river({ tempC = 29, lat = 30 })
  assert(share(warm, 'carp') > 1.8 * share(river(), 'carp'), 'carp in warm water')
  assert(share(warm, 'wels') > 1.8 * share(river(), 'wels'), 'wels in warm water')
  assert(share(warm, 'grayling') < 0.6 * share(river(), 'grayling'), 'grayling shun it')
  local sea = { kind = 'sea', depth = 6, hour = 12 }
  local warmSea = { kind = 'sea', depth = 6, hour = 12, tempC = 30, lat = 30 }
  assert(share(warmSea, 'bream_s') > 1.8 * share(sea, 'bream_s'), 'gilthead bream in a warm sea')
  assert(share(warmSea, 'cod') < 0.6 * share(sea, 'cod'), 'cod shun it')
end

function T.lightAtNightBringsNightFish()
  local dark = { kind = 'lake', depth = 5, hour = 1 }
  local lit = { kind = 'lake', depth = 5, hour = 1, light = 1 }
  assert(share(lit, 'zander') > 1.8 * share(dark, 'zander'), 'zander come to the light')
  assert(share(lit, 'wels') > 1.8 * share(dark, 'wels'), 'and the wels')
  h.near(species.activity(lit) / species.activity(dark), 1 + habitat.LIGHT_ACTIVITY, 1e-9, 'bites sooner')
  -- by day a light makes no difference
  local day, dayLit = { kind = 'lake', depth = 5, hour = 13 }, { kind = 'lake', depth = 5, hour = 13, light = 1 }
  h.near(share(dayLit, 'zander'), share(day, 'zander'), 1e-12, 'zander by day')
  h.near(species.activity(dayLit), species.activity(day), 1e-12, 'activity by day')
end

function T.goodWaterBitesSooner()
  local base = { hour = 13, depth = 3 }
  local poor, good = { hour = 13, depth = 3, quality = 0 }, { hour = 13, depth = 3, quality = 1 }
  h.near(species.activity(poor) / species.activity(base), habitat.SPOT_MIN, 1e-9, 'the poorest water')
  h.near(species.activity(good) / species.activity(base), habitat.SPOT_MAX, 1e-9, 'the best water')
  local function meanWait(ctx)
    local rand, sum = h.rng(5), 0
    for _ = 1, 3000 do sum = sum + species.biteWait(ctx, 9, rand) end
    return sum / 3000
  end
  assert(meanWait(good) < 0.75 * meanWait(poor), 'waits ' .. meanWait(good) .. ' vs ' .. meanWait(poor))
end

return T
