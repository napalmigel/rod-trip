-- Buying and selling, the same wherever it's done: with a thing in your hands at a stall or a pump (trip/till.lua), beside your backpack (bag.lua) and in the phone's Market (phone.lua).
-- One price for a thing, one word on who takes it, one line on where you are with that. How you can trade here (core.lua's shopHow): 'market' (at a stall), 'pump' (at a petrol pump, on the
-- road), 'remote' (anywhere: the player's setting), 'none' (anywhere: this map can't have a market), nil: not here.
-- Pure (tests/test_trade.lua).
local freshness = require('beamngFishing/freshness')
local containers = require('beamngFishing/containers')
local gear = require('beamngFishing/gear')
local till = require('beamngFishing/trip/till')
local M = {}

-- What a pump's shop has of the goods: what goes in a car, and ice.
M.PUMP_SELLS = { camp = true, ice = true }
-- The goods by shelf, in this order: { name, kinds (uiBuy's) }
M.SHELVES = { { 'Bait and ice', { bait = true, ice = true } }, { 'Rods and reels', { rod = true, reel = true } }, { 'Gear', { camp = true } }, { 'For the catch', { cooler = true, box = true } } }

-- What a thing (stow.lua's: { kind = 'fish', c }, { kind = 'gear', rec } or a container) brings: $ (0: nobody wants it), and in two words why it can't go now (nil: it can). q: the market's
-- quote for a fish (nil: what it's worth by itself); prices: the road's (nil: 1); c: { last = your last rod, full = something is in the container }.
function M.price(t, q, prices, c)
  if type(t) ~= 'table' then return 0 end
  if t.kind == 'fish' then return q and q.price or freshness.price(t.c) end
  if containers.isBox(t.kind) then
    local b = t.kind ~= 'cooler' and gear.box(t.kind)      -- (the cooler stays with you)
    return b and math.max(1, math.floor(b.price * till.USED / (prices or 1) + 0.5)) or 0, c and c.full and 'not empty' or nil
  end
  if t.kind ~= 'gear' then return 0 end
  return till.worth(t.rec, prices), c and c.last and t.rec.kind == 'rod' and 'your last' or nil
end

-- 'fish', 'more' (parts and finds) or 'gear' (your own: asked twice about).
function M.group(t) return t.kind == 'fish' and 'fish' or t.rec and till.group(t.rec) or 'gear' end

-- Is that kind of thing bought here?
function M.takes(kind, how) return how ~= nil and (kind ~= 'fish' or how ~= 'pump') end
-- Is that kind of goods (uiBuy's) sold here?
function M.stocks(kind, how) return how ~= nil and (how ~= 'pump' or M.PUMP_SELLS[kind] == true) end

-- What you have to sell, from the entries of what's within reach ({ group, price, sell (it can go now), count, gold ... }): { fish, more (parts, finds), gear (your own), all = { n, value } (the
-- fish that can go now), gold (how many of those are golden) }; the dearest first, what brings nothing left out.
function M.sort(entries)
  local out = { fish = {}, more = {}, gear = {}, all = { n = 0, value = 0 }, gold = 0 }
  for i, e in ipairs(entries) do
    if (tonumber(e.price) or 0) > 0 then
      local l = out[e.group]
      l[#l + 1] = e
      e.at = i
      if e.group == 'fish' and e.sell then
        out.all.n, out.all.value = out.all.n + 1, out.all.value + e.price
        if e.gold then out.gold = out.gold + 1 end
      end
    end
  end
  for _, l in ipairs({ out.fish, out.more, out.gear }) do
    table.sort(l, function(a, b)
      if a.price ~= b.price then return a.price > b.price end
      return a.at < b.at
    end)
  end
  return out
end

-- The goods ({ buyKind, price ... }) on their shelves: { { name, items } ... }, each with short = $ that are missing (nil: you can pay it) and shut = true (nobody sells here).
function M.shelves(goods, money, how)
  local out = {}
  for _, s in ipairs(M.SHELVES) do
    local l = {}
    for _, g in ipairs(goods) do
      if s[2][g.buyKind] and (how == nil or M.stocks(g.buyKind, how)) then      -- (away from it all: the whole list; at a pump what it has)
        g.short = g.price > money and g.price - money or nil
        g.shut = not M.stocks(g.buyKind, how) or nil
        l[#l + 1] = g
      end
    end
    if #l > 0 then out[#out + 1] = { name = s[1], items = l } end
  end
  return out
end

-- Where you are with it, in words: { text, more (a second line, or nil), open, way = true (a market to be shown the way to) }. c: { name, where (the market you're at or the nearest), pump = {
-- name, where } (on the road: the one you're at or the nearest), searching }.
function M.line(how, c)
  local pump = c.pump and c.pump.where and string.format('All but fish goes at a petrol pump too: %s, %s', c.pump.name, c.pump.where) or nil
  if how == 'market' then return { text = 'You are at ' .. (c.name or 'the market'), open = true } end
  if how == 'pump' then
    return { text = 'You are at ' .. (c.pump and c.pump.name or 'a petrol pump'), more = 'It buys anything but fish, and sells gear and ice.', open = true }
  end
  if how == 'remote' then return { text = 'Anywhere (your setting)', open = true } end
  if how == 'none' then return { text = 'Anywhere: this map has no market', open = true } end
  if c.name then return { text = c.name .. ' buys' .. (c.where and ', ' .. c.where or ''), more = pump, open = false, way = true } end
  return { text = c.searching and 'Looking for a market near you' or 'No market known yet: fish somewhere and one turns up', more = pump, open = false }
end

return M
