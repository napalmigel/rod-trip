-- Selling what isn't fish: what you found or took off a wreck, and your own gear; at a market's stall or a petrol pump, with the thing in your hands (E). Parts by what they are and how worn;
-- finds by their gear's line (worth: $); what a shop sells brings a share of its price. It pays little: a wreck stripped to the bone is a tank of petrol and a tow, not a living.
-- The price is worth()'s and the sale sold()'s wherever it's done: here by hand, beside the backpack (bag.lua), on the phone (trade.lua says how).
-- The rules are pure (tests/test_career.lua); career.lua sets it up.
local tripgear = require('beamngFishing/tripgear')
local gear = require('beamngFishing/gear')
local camp = require('beamngFishing/camp')
local M = {}

M.REACH_M = 4.5             -- m from your eyes to the pump ...
M.WIDE_M = 1.1              -- ... and how far beside it you may look
-- $ for a unit off a car, as new; a worn one brings as little as SCRAP of it
M.PARTS = { engine = 90, gearbox = 55, radiator = 26, exhaust = 14, fueltank = 14, battery = 16, susp = 24, bonnet = 18, boot = 18, door = 16, bumper = 12, wing = 10, seat = 9,
  headlight = 9, taillight = 6, windscreen = 12, wheel = 14 }
M.SCRAP = 0.3
M.USED = 0.35               -- gear that's sold in a shop brings this share of its price
M.SURE_S = 4                -- s in which E asked twice sells a thing of your own gear
M.OTHER = 8                 -- $ for a part nobody has a price for

-- What a shop asks for a thing like it, by its record: $, for so much of it as there is.
local function asked(rec)
  if rec.kind == 'rod' then
    local r = gear.rod(rec.id)
    if not r then return 0 end
    -- (with the reel that's on it, in place of the one it's sold with)
    local own, on = gear.reel(r.comes), gear.reel(rec.reel or r.comes)
    return math.max(0, r.price - (own and own.price or 0) + (on and on.price or 0))
  elseif rec.kind == 'reel' then return (gear.reel(rec.id) or {}).price or 0
  elseif rec.kind == 'bait' then
    local b = gear.bait(rec.id)
    local n = tonumber(rec.count or rec.n) or b and b.pack or 0
    return b and (b.pack or 0) > 0 and b.price * n / b.pack or 0
  elseif rec.kind == 'ice' then return gear.ICE.price
  elseif rec.kind == 'camp' then return (camp.gear(rec.id) or {}).price or 0 end
  return 0
end

-- Parts and finds ('more'), or gear of your own ('gear'), which is asked twice about before it's sold.
function M.group(rec)
  if rec.unit or rec.kind == 'part' or rec.kind == 'camp' and rec.id == 'part' then return 'more' end
  local g = rec.kind == 'camp' and tripgear.byId[rec.id]
  return g and tonumber(g.worth) and 'more' or 'gear'
end

-- What a thing is worth here: $ (0: nobody wants it). rec: its record; prices: the road's (things are dear where you're poor: you get less for yours; nil: 1).
function M.worth(rec, prices)
  if type(rec) ~= 'table' then return 0 end
  local v
  if rec.unit or rec.kind == 'part' then
    v = tonumber(rec.worth)                            -- (what the workshop says it is worth, as worn as it is)
    if not v then
      v = M.PARTS[(tostring(rec.unit or ''):gsub('_.*$', ''))] or M.OTHER
      v = v * (M.SCRAP + (1 - M.SCRAP) * math.max(0, math.min(1, tonumber(rec.cond) or 0.5)))
    end
  else
    local g = rec.kind == 'camp' and tripgear.byId[rec.id]
    v = g and tonumber(g.worth) or asked(rec) * M.USED
    if v > 0 and rec.cond then v = v * (M.SCRAP + (1 - M.SCRAP) * rec.cond) end
    if v < 0.5 then return 0 end                         -- (the last three worms)
  end
  if v <= 0 then return 0 end
  return math.max(1, math.floor(v / (prices or 1) + 0.5))
end

------------------------------------------------------------------------------------------
-- the game

local cx, pumps, prices
local sure = nil            -- { id, t }: asked about it once
local M_stalls = nil

-- Who buys, where you look: a name, or nil.
local function buyer(camPos, camFwd)
  M_stalls = M_stalls or require('beamngFishing/stalls')
  local site = M_stalls.lookAt and M_stalls.lookAt(camPos, camFwd)
  if type(site) == 'table' then return site.name or 'The market' end
  for _, p in ipairs(pumps()) do
    local d = vec3(p.x, p.y, p.z + 0.9) - camPos
    local a = d:dot(camFwd)
    if a > 0 and a < M.REACH_M and (d - camFwd * a):length() < M.WIDE_M then return p.name end
  end
end

-- A thing (its record) is sold for v at a place: gone from your books, the money yours. Where it was, it's been taken from.
function M.sold(rec, v, where)
  local p, profile = cx.P(), require('beamngFishing/profile')
  if rec.key then profile.forget(p, rec.key) end
  profile.earn(p, v)
  cx.emit('sold', rec, v, where)
  cx.touch()
end

local function sell(id, name)
  local it = cx.items.get(id)
  if not it then return end
  local v = M.worth(it.data, prices())
  local label = type(it.data) == 'table' and it.data.name or (tripgear.byId[it.kind] or {}).name or 'It'
  cx.items.remove(id)
  M.sold(it.data, v, name)
  cx.sfx.play('sell')
  cx.banner(string.format('%s sold · +$%d', label, v))
end

local looker = { order = 45, look = function(camPos, camFwd, carrying)
  local it = carrying and cx.items.get(carrying)
  if it and it.kind == 'jerrycan' then return nil end  -- (you fill it here: its own card, and no E beside it that sells it full; the phone's market takes it)
  local v = it and M.worth(it.data, prices()) or 0
  local who = v > 0 and buyer(camPos, camFwd)
  if not who then return nil end
  local own = M.group(it.data) == 'gear'
  local now = os.clock()
  if sure and (sure.id ~= carrying or now - sure.t > M.SURE_S) then sure = nil end
  return { name = who, detail = 'gives you $' .. v .. ' for it', keys = { { key = 'E', text = sure and 'Sure? Sell it' or 'Sell it' } }, use = function()
    if own and not sure then sure = { id = carrying, t = now } return end
    sure = nil
    sell(carrying, who)
  end }
end }

function M.setup(c, pumpsFn, pricesFn) cx, pumps, prices = c, pumpsFn, pricesFn end
function M.on(is) if is then cx.hands.looker(looker) else cx.hands.unregister(looker) end end

return M
