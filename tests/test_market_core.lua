-- core.lua's markets end to end against the stubs: a level with a road (map.getMap), a catch in the cooler, the tackle
-- box shut in the field and pointing the way, a roadside buyer put beside the road, selling at its stall (the far
-- catch's bonus, an order) and buying there, a car ending it, the remote setting; then BeamNG.Earth: a real fish
-- market among its places put on its road as you come near, and a teleport.
local stubs = require('stubs')
local h = require('helpers')
local market = require('beamngFishing/market')

-- flat ground; a straight road along x (y = 0) from -4 km to 4 km, a node every 50 m
stubs.groundAt = function() return 0 end
local nodes = {}
for i = -80, 80 do nodes['n' .. i] = { pos = vec3(i * 50, 0, 0), radius = 4, normal = vec3(0, 0, 1), links = {} } end
for i = -80, 79 do                                      -- (each link on both its nodes, as the game's graph has them)
  local e = { drivability = 1 }
  nodes['n' .. i].links['n' .. (i + 1)], nodes['n' .. (i + 1)].links['n' .. i] = e, e
end
map = {
  getMap = function() return { nodes = nodes } end,
  findClosestRoad = function(p, lim)
    local i = math.max(-80, math.min(79, math.floor(p.x / 50)))
    if math.abs(p.y) > (lim or 200) then return nil end
    return 'n' .. i, 'n' .. (i + 1), math.abs(p.y)
  end,
}

local core = require('beamngFishing/core')
core.onExtensionLoaded()
h.goalsMet(select(3, core.state()))                    -- (their pay: test_outing_core.lua)
local T = {}

local function run(seconds)
  local dt = 1 / 30
  for _ = 1, math.floor(seconds / dt) do
    core.onUpdate(dt, dt)
    core.onPreRender(dt)
  end
end

local function view() core.requestProfile() return stubs.ui.BeamNGFishingProfile end
local function P() return select(3, core.state()) end
local function mk() return (core._market()) end

local function catch(id, value, extra)
  local c = { id = id, name = id, kg = 1, value = value, tier = 'common', alive = 0, fresh = 1, time = 0,
    level = 'test_level' }
  for k, v in pairs(extra or {}) do c[k] = v end
  return c
end

local site                                              -- (the roadside buyer found below)

function T.a_inTheFieldTheShopIsShutAndShowsTheWay()
  local p = P()
  p.cooler = { catch('perch', 100, { at = { x = 0, y = 7000 } }), catch('roach', 40) }
  core.toggleMenu()                                     -- (opening it finds a market near you)
  core.menuOpened(true)
  local sites = (select(2, core._market())).sites()
  h.eq(#sites, 1, 'a roadside buyer found')
  site = sites[1]
  local d = math.sqrt(site.x ^ 2 + site.y ^ 2)
  assert(d >= 1000 and d <= 3000, 'a short drive away: ' .. d)
  h.near(math.abs(site.y), 4 + 2.5 + 1.3, 1e-6, 'beside the road, off it')
  h.eq(site.kind, 'roadside', 'a roadside buyer')
  run(1.2)
  h.eq(stubs.visible('umbrella'), 1, 'its stand in the world')
  local v = view()
  h.eq(v.market.shop, false, 'no selling in the field')
  h.eq(v.market.name, site.name, 'the nearest market named')
  assert(v.market.where and v.market.where:find('km'), 'and the way there: ' .. tostring(v.market.where))
  h.eq(v.cooler[1].sellable, false, 'the cooler only shows')
  local money = p.money
  core.uiSellAll(false)
  h.eq(p.money, money, 'nothing sold')
  assert(stubs.ui.BeamNGFishingProfile.error:find('Sell at a market: ' .. site.name, 1, true), 'told where to go')
  core.uiBuy('bait', 'bread')
  assert(stubs.ui.BeamNGFishingProfile.error:find('Buy at a market', 1, true), 'no shop in the field')
  h.eq(stubs.ui.BeamNGFishingHud.market.at, false, 'the HUD knows the way too')
end

-- (a level's solid things are baked: a stand that went was still there to drive into, unseen, till they're baked anew)
function T.a_zz_aStandThatGoesLeavesNoWall()
  local n, was = 0, be.reloadCollision
  be.reloadCollision = function() n = n + 1 end
  run(4)
  h.eq(n, 0, 'nothing comes or goes: nothing baked')
  local sites = (select(2, core._market())).sites()
  local mine = {}
  for k, v in ipairs(sites) do mine[k] = v end
  for k = #sites, 1, -1 do sites[k] = nil end            -- (another road, other markets)
  run(3)
  h.eq(stubs.visible('umbrella'), 0, 'its stand is gone')
  h.eq(n, 1, 'and its walls with it, once')
  sites = (select(2, core._market())).sites()
  for k, v in ipairs(mine) do sites[k] = v end
  run(3)
  h.eq(stubs.visible('umbrella'), 1) h.eq(n, 2, 'solid again')
  run(5)
  h.eq(n, 2)
  be.reloadCollision = was
end

function T.b_atTheStallSellAndBuy()
  local p = P()
  local stall = (select(2, core._market())).stallOf(site)
  stubs.player.pos = stall.pos + stall.fwd * 3          -- (on the road side of the counter)
  run(0.5)
  h.eq(mk().at, site, 'at the market')
  h.eq(stubs.ui.BeamNGFishingHud.market.at, true, 'the HUD heard')
  h.eq((core.state()).banner, nil, 'no word on arriving: the stall says it when looked at')
  core.toggleMenu()                                     -- (the tackle box shut: looking round again)
  core.menuOpened(false)
  stubs.player.pos = stall.pos + vec3(0, -2.5, 0)       -- (the view along +Y: on the stall)
  run(0.3)
  local hud = stubs.ui.BeamNGFishingHud
  h.eq(hud.look, site.name, 'looked at: its card at the crosshair, as an item\'s')
  h.eq(hud.target.name, site.name, 'its name on the card')
  h.eq(hud.itemKeys[1].key .. ' ' .. hud.itemKeys[1].text, 'E Sell & buy', 'and what E does there')
  local routes = #stubs.routes
  core.take()
  h.eq(#stubs.routes, routes + 1, 'E opens the tackle box')
  core.menuOpened(true)
  stubs.player.pos = stall.pos + stall.fwd * 3
  run(0.3)
  local v = view()
  h.eq(v.market.shop, 'market', 'the shop open')
  assert(#v.market.orders >= 2, 'the day\'s orders shown')
  h.eq(v.cooler[1].sellable, true, 'the cooler sells here')
  -- the perch came from 7 km away: +15 % (and an order's multiple, if today's orders want perch)
  h.eq(v.cooler[1].away, true, 'the far catch')
  h.eq(v.cooler[2].away, false, 'one from nowhere known: no bonus')
  local ms = market.state(p)
  local orders = market.orders(site, ms.day)
  local oi = market.orderFor(orders, market.progress(ms, site, ms.day, orders), p.cooler[1])
  local money = p.money
  core.uiSell(1)
  h.eq(p.money, money + math.floor(100 * 1.15 * (oi and orders[oi].mult or 1) + 0.5), 'sold at the market\'s price')
  h.eq(#p.cooler, 1, 'one left')
  -- a fish one of today's orders wants: its multiple, and the order counts it
  local o = orders[1]
  local got = view().market.orders[1].got
  p.cooler[#p.cooler + 1] = catch(o.species, 50)
  money = p.money
  core.uiSell(#p.cooler)
  h.eq(p.money, money + math.floor(50 * o.mult + 0.5), 'the order paid')
  h.eq(view().market.orders[1].got, got + 1, 'and counted')
  core.uiSellAll(false)
  h.eq(#p.cooler, 0, 'the rest sold')
  core.uiBuy('bait', 'bread')
  h.eq(p.baits.bread, 12, 'bought at the stall')
end

function T.c_aCarEndsItAndTheRemoteSettingOpensIt()
  local p = P()
  stubs.player.jbeam = 'pickup'
  run(0.4)
  h.eq(mk().at, nil, 'in a car: not at the market')
  stubs.player.jbeam = 'unicycle'
  stubs.player.pos = vec3(0, 0, 0)
  run(0.4)
  p.cooler = { catch('perch', 30) }
  core.uiSell(1)
  h.eq(#p.cooler, 1, 'not here')
  core.setOption('remoteShop', true)
  core.uiSell(1)
  h.eq(#p.cooler, 0, 'the remote setting: sold anywhere')
  core.setOption('remoteShop', false)
  core.uiClose()
  core.menuOpened(false)
end

function T.d_aNewDayNewOrders()
  local p = P()
  local ms = market.state(p)
  local day = ms.day
  ms.hour = 23.9
  stubs.paused = false
  getObjectByClass = function() return { time = 0.51 } end   -- (00:14)
  run(0.5)
  h.eq(ms.day, day + 1, 'past midnight: a new day')
  local orders = market.orders(site, ms.day)
  h.eq(market.progress(ms, site, ms.day, orders)[1], 0, 'its orders start again')
end

function T.e_earthPlacesMakeAMarketByItsRoad()
  local K = 111000                                      -- (m a degree here: near enough for the test)
  local asked
  getCurrentLevelIdentifier = function() return 'beamng_earth' end
  beamngEarth_api = {
    version = function() return 1 end,
    has = function() return true end,
    rebasing = function() return false end,
    ready = function() return true end,
    toGeo = function(x, y, z) return 50 + y / K, 10 + x / K, z end,
    toGame = function(lat, lon, hh) return (lon - 10) * K, (lat - 50) * K, hh or 0 end,
    place = function() return { place = 'Testville' } end,
    weather = function() return { rain = 0 } end,
    places = function(lat, lon, opts, cb)
      asked = opts
      cb({ places = { { id = 'p1', name = 'Fischhaus Meier', category = 'seafood_market', lat = 50 + 20 / K,
        lon = 10 + 1500 / K } } })
      return 1
    end,
    gpsSet = function(lat, lon, name) beamngEarth_api.gps = { lat, lon, name } return true end,
  }
  for _, o in pairs(stubs.objects) do                   -- (a new level: the old one's objects went with it)
    local sh = o.fields.shapeName or ''
    if sh:find('umbrella', 1, true) or sh:find('crate', 1, true) or sh:find('comsign', 1, true) then o:delete() end
  end
  core.onClientStartMission()
  stubs.player.pos = vec3(0, 0, 0)
  core.toggleMenu()
  core.menuOpened(true)
  assert(asked and asked.categories, 'its places asked for')
  local sites = (select(2, core._market())).sites()
  h.eq(#sites, 1, 'the fish market among them')
  local s = sites[1]
  h.eq(s.name, 'Fischhaus Meier', 'by its name')
  h.eq(s.label, 'Fish market', 'and kind')
  run(1.2)
  h.eq(stubs.visible('umbrella'), 0, 'not in the world yet: its road is far off')
  h.eq(view().market.gps, true, 'the GPS can take you')
  core.uiGps()
  h.eq(beamngEarth_api.gps[3], 'Fischhaus Meier', 'the GPS set')
  stubs.player.pos = vec3(1400, 10, 0)                  -- (driven there)
  run(1.2)
  assert(s.slat, 'put on its road')
  local x, y = beamngEarth_api.toGame(s.slat, s.slon, s.sh)
  h.near(y, 4 + 2.5 + 1.3, 1e-3, 'beside the road, on the side the shop is')
  h.near(x, 1500, 1e-3, 'by the shop')
  h.eq(stubs.visible('umbrella'), 1, 'its stand in the world')
  stubs.player.pos = vec3(x, y + 3, 0)
  run(0.5)
  h.eq(mk().at, s, 'at the fish market')
  core.onBeamNGEarthTeleported()
  h.eq(mk().at, nil, 'a teleport ends it')
  h.eq(stubs.visible('umbrella'), 0, 'the stand left behind')
  core.uiClose()
  core.menuOpened(false)
  beamngEarth_api = nil
end

function T.f_aRealShopIsAtItsBuilding()
  local K = 111000
  local footprint = {}                                  -- (what BeamNG.Earth says is there)
  local function geo(x, y) return { lat = 50 + y / K, lon = 10 + x / K } end
  getCurrentLevelIdentifier = function() return 'beamng_earth' end
  beamngEarth_api = {
    version = function() return 1 end,
    has = function() return true end,
    rebasing = function() return false end,
    ready = function() return true end,
    toGeo = function(x, y, z) return 50 + y / K, 10 + x / K, z end,
    toGame = function(lat, lon, hh) return (lon - 10) * K, (lat - 50) * K, hh or 0 end,
    place = function() return { place = 'Testville' } end,
    weather = function() return { rain = 0 } end,
    places = function() return 1 end,
    buildings = function(lat, lon, opts, cb) cb({ buildings = footprint }) return 2 end,
  }
  local function fresh()                                -- (the level again: its objects gone, its buildings asked again)
    for _, o in pairs(stubs.objects) do
      local sh = o.fields.shapeName or ''
      if sh:find('umbrella', 1, true) or sh:find('crate', 1, true) or sh:find('comsign', 1, true) then o:delete() end
    end
    core.onClientStartMission()
  end
  -- the fish market of the test before, its shop 20 x 15 m round its point (1500, 20), 15 m off the road
  footprint = { { outline = { geo(1490, 15), geo(1510, 15), geo(1510, 30), geo(1490, 30) }, height = 5 } }
  fresh()
  stubs.player.pos = vec3(1400, 10, 0)
  run(1.2)
  local stalls = select(2, core._market())
  local s = stalls.sites()[1]
  h.eq(stubs.visible('umbrella'), 0, 'no stand: the shop itself')
  h.eq(stubs.visible('comsign_fish'), 1, 'its sign ...')
  local st = stalls.stallOf(s)
  h.near(st.pos.y, 15, 1e-3, '... on the wall facing the road')
  h.near(stalls.distTo(s, vec3(1500, 10, 0)), 5, 1e-3, 'how far: from its walls')
  h.eq(stalls.distTo(s, vec3(1500, 20, 0)), 0, 'inside it: at it')
  stubs.player.pos = vec3(1500, 12, 0)                  -- (3 m from its wall, looking at it: the view along +Y)
  run(0.5)
  h.eq(mk().at, s, 'at the shop')
  h.eq(stubs.ui.BeamNGFishingHud.look, s.name, 'its card, looking at its wall')
  assert(stalls.dropPoint(s, 1).y < 14, 'what you buy set down outside its wall')
  -- a shop BeamNG.Earth has no footprint for (or a version without them): the stand by the road
  footprint = {}
  fresh()
  stubs.player.pos = vec3(1400, 10, 0)
  run(1.2)
  h.eq(stubs.visible('umbrella'), 1, 'the stand instead')
  h.eq(stubs.visible('comsign_fish.dae'), 0, 'and no sign on a wall')
  beamngEarth_api = nil
end

return T
