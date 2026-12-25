-- What a thing of the road says about itself in the inventory (bag.lua): a bar on its picture, always there (how full, how charged, how worn),
-- and a few plain facts beside it when it's pointed at. of(rec, names) -> { level = 0..1 or nil, tone, facts = { { k, v } ... } }, or nil: nothing to
-- say. tone: 'charge', 'state' (both green to red), or what's in it: 'fuel', 'oil', 'coolant', 'water'. names(model): a car's name.
-- One line of this file for each kind that has something to tell. Pure (tests/test_trip_labels.lua).
local rules = require('beamngFishing/trip/fluidrules')
local units = require('beamngFishing/trip/units')
local M = {}

M.STARTS = 0.25             -- a battery's charge from which it turns an engine over without a thought

local function pct(x) return string.format('%d %%', math.floor(math.max(0, tonumber(x) or 0) * 100 + 0.5)) end
local function litres(x) return string.format(x < 1 and '%.2f l' or '%.1f l', x) end
local function k01(x) return math.max(0, math.min(1, tonumber(x) or 0)) end
local function grouped(n)                               -- 182000 -> '182 000'
  local s, out = tostring(math.floor(n + 0.5)), ''
  while #s > 3 do s, out = s:sub(1, -4), ' ' .. s:sub(-3) .. out end
  return s .. out
end

M.OF = {
  carbattery = function(r)
    local c, cells = k01(r.charge or 0.9), k01(r.cond or 1)
    return c, 'charge', { { k = 'Charge', v = pct(c) }, { k = 'Starts a car', v = c < rules.FLAT and 'no' or c < M.STARTS and 'a few times' or 'yes' },
      { k = 'Condition', v = cells > 0.8 and 'like new' or cells > 0.5 and 'worn, holds less' or 'old, holds little' } }
  end,
  jerrycan = function(r)
    local of, l = rules.inside(r)
    if not of then return 0, 'water', { { k = 'Contents', v = 'empty' }, { k = 'Holds', v = rules.CAN_L .. ' l' } } end
    return k01(l / rules.CAN_L), of, { { k = 'Contents', v = rules.WORDS[of]:lower() }, { k = 'Amount', v = string.format('%.1f of %d l', l, rules.CAN_L) } }
  end,
  powerbank = function(r)
    local c = k01(r.charge)
    return c, 'charge', { { k = 'Charge', v = pct(c) }, { k = 'Gives you', v = '+' .. pct(c * require('beamngFishing/trip/robot').BANK) } }
  end,
  oiler = function(r)
    local full = require('beamngFishing/trip/joints').CAN_L
    local l = math.max(0, math.min(full, tonumber(r.l) or 0))
    return l / full, 'oil', { { k = 'Oil', v = l < 0.005 and 'none' or string.format('%.2f of %.2f l', l, full) } }
  end,
  reactor = function(r)
    local x = require('beamngFishing/trip/reactor')
    local cell, jar, n = math.max(0, tonumber(r.cell) or 0), tonumber(r.jar) or 0, type(r.stomach) == 'table' and #r.stomach or 0
    local f = { { k = 'Charge stored', v = pct(cell) }, { k = 'Fish oil', v = jar < 0.005 and 'none' or litres(jar) }, { k = 'Fish inside', v = n == 0 and 'none' or n .. ' of ' .. x.STOMACH } }
    if r.choke then f[#f + 1] = { k = 'Hatch', v = 'blocked' }
    elseif (tonumber(r.bones) or 0) > 0.6 then f[#f + 1] = { k = 'Bones', v = 'full: empty them' } end
    return k01(cell / x.CELL), 'charge', f
  end,
  cell = function(r)
    local c = tonumber(r.charge)
    return c and k01(c) or nil, 'charge', { { k = 'Storage', v = 'only in metal, such as a car trunk' } }
  end,
  catalogue = function(r, names)
    local n = 0
    for _ in pairs(type(r.plan) == 'table' and r.plan or {}) do n = n + 1 end
    return nil, nil, { { k = 'For', v = names and names(r.model) or r.model or '?' }, n > 0 and { k = 'Marked', v = n == 1 and 'one part' or n .. ' parts' } or nil }
  end,
  part = function(r, names)
    local f = {}
    local c = tonumber(r.cond)
    if r.what then f[#f + 1] = { k = 'Type', v = r.what } end
    if tonumber(r.hp) then f[#f + 1] = { k = 'Power', v = r.hp .. ' hp' } end
    if c then f[#f + 1] = { k = 'Condition', v = units.word(k01(c)) .. ', ' .. pct(k01(c)) } end
    if r.model then f[#f + 1] = { k = 'Fits', v = r.from or names and names(r.model) or r.model } end
    if tonumber(r.km) and r.km > 0 then f[#f + 1] = { k = 'Mileage', v = grouped(r.km) .. ' km' } end
    return c and k01(c) or nil, 'state', f
  end,
}

function M.of(rec, names)
  local fn = type(rec) == 'table' and rec.kind == 'camp' and M.OF[rec.id]
  if not fn then return nil end
  local level, tone, facts = fn(rec, names)
  return { level = level, tone = tone, facts = facts or {} }
end

return M
