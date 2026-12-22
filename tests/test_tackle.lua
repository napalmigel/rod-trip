-- tackle.lua: a lure worked in (the bite clock), a bottom rig by depth; and what they do to what bites.
local tackle = require('beamngFishing/tackle')
local gear = require('beamngFishing/gear')
local species = require('beamngFishing/species')
local h = require('helpers')
local T = {}

local spinner, worm, sinker = gear.bait('spinner'), gear.bait('worm'), gear.bait('sinker')

-- (a species' share of the bites in this water with this bait)
local function share(ctx, id)
  local list, total = species.candidates(ctx)
  for _, c in ipairs(list) do if c[1].id == id then return c[2] / total end end
  return 0
end

function T.whatIsOnTheLine()
  h.eq(tackle.terminal(spinner), 'lure', 'the spinner')
  h.eq(tackle.terminal(sinker), 'sinker', 'the bottom rig')
  h.eq(tackle.terminal(worm), 'float', 'worms under a float')
  h.eq(tackle.terminal(gear.bait('none')), 'float', 'the bare hook')
  h.eq(tackle.terminal(nil), 'float', 'nothing known')
end

function T.aLureCatchesWhileItMoves()
  h.near(tackle.biteClock(spinner, true, nil), tackle.LURE_RETRIEVE_MULT, 1e-9, 'wound in')
  h.near(tackle.biteClock(spinner, false, 0.3), tackle.LURE_RETRIEVE_MULT * tackle.LURE_PAUSE_BONUS, 1e-9,
    'just stopped: stop-and-go')
  h.near(tackle.biteClock(spinner, false, tackle.LURE_PAUSE_S + 0.1), tackle.LURE_IDLE_MULT, 1e-9, 'lying still')
  h.near(tackle.biteClock(spinner, false, nil), tackle.LURE_IDLE_MULT, 1e-9, 'never moved')
  assert(tackle.biteClock(spinner, false, 0.3) > tackle.biteClock(spinner, true) and
    tackle.biteClock(spinner, true) > 2 and tackle.biteClock(spinner, false, 5) < 1, 'stop-and-go > steady > still')
end

function T.onlyARealPullMakesItFlutter()
  h.eq(tackle.stopCounts(spinner, tackle.LURE_PULL_S + 0.05), true, 'a pull, then a stop')
  h.eq(tackle.stopCounts(spinner, 0.05), false, 'a click is no pull')
  h.eq(tackle.stopCounts(worm, 2), false, 'a float does not flutter')
end

function T.coarseBaitsDontCareAboutTheRetrieve()
  for _, b in ipairs({ worm, gear.bait('bread'), gear.bait('shrimp'), sinker, gear.bait('none') }) do
    h.eq(tackle.biteClock(b, true, nil), 1, b.id .. ' wound in')
    h.eq(tackle.biteClock(b, false, 0.2), 1, b.id .. ' stopped')
  end
end

function T.aLureStillTakesPredators()
  local ctx = { kind = 'lake', depth = 3, hour = 12, bait = spinner }
  assert(share(ctx, 'pike') > 2 * share({ kind = 'lake', depth = 3, hour = 12, bait = worm }, 'pike'),
    'pike come for the spinner')
end

function T.aBottomRigFishesBetterDeep()
  local shallow, deep = tackle.forDepth(sinker, 1), tackle.forDepth(sinker, 10)
  h.near(shallow.rate, sinker.rate * tackle.BOTTOM_RATE[1], 1e-9, 'shallow: slower bites')
  h.near(deep.rate, sinker.rate * tackle.BOTTOM_RATE[2], 1e-9, 'deep: quicker bites')
  h.near(deep.likes.cod, sinker.likes.cod, 1e-9, 'cod at their keenest deep down')
  assert(tackle.forDepth(sinker, 4).likes.cod < deep.likes.cod, 'less keen in 4 m')
  h.near(tackle.forDepth(sinker, 2).likes.flounder, sinker.likes.flounder, 1e-9, 'a flatfish in shallow water too')
  h.eq(sinker.likes.cod, 2.8, 'the shop bait left as it was')
  assert(tackle.forDepth(worm, 10) == worm, 'other baits as they are')
end

function T.deepSeaBottomFishComeToTheBottomRig()
  local function ctx(bait, depth)
    return { kind = 'sea', depth = depth, hour = 12, bait = tackle.forDepth(bait, depth) }
  end
  for _, id in ipairs({ 'cod', 'pollock' }) do
    local bottom = share(ctx(sinker, 10), id)
    assert(bottom > 1.5 * share(ctx(worm, 10), id), id .. ': bottom rig vs worm')
    assert(bottom > share(ctx(sinker, 5), id), id .. ': deeper, more')
  end
  assert(share(ctx(sinker, 10), 'mackerel') < 0.5 * share(ctx(worm, 10), 'mackerel'), 'a surface fish ignores it')
  assert(share({ kind = 'lake', depth = 6, hour = 23, bait = tackle.forDepth(sinker, 6) }, 'wels') >
    1.5 * share({ kind = 'lake', depth = 6, hour = 23, bait = worm }, 'wels'), 'wels at night on the bottom')
  -- (the bites come quicker on a deep bottom than a float's)
  local rand1, rand2 = h.rng(4), h.rng(4)
  local sumB, sumF = 0, 0
  for _ = 1, 2000 do
    sumB = sumB + species.biteWait(ctx(sinker, 10), 9, rand1)
    sumF = sumF + species.biteWait(ctx(gear.bait('shrimp'), 10), 9, rand2)
  end
  assert(sumB < sumF, 'deep bottom rig waits ' .. sumB / 2000 .. ' s, shrimp under a float ' .. sumF / 2000 .. ' s')
end

return T
