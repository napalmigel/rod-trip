-- Dev helper (python tools/dev/mcp.py lua tools/dev/market_state.lua): a read-only look at the markets. Shows this
-- level's markets (where, sited on a road or not yet, its stall in the world), the nearest and whether you're at it,
-- the day and today's orders there, and what the tackle box would sell. It changes nothing.
local core = rawget(_G, 'beamngFishing_core')
if not (core and core._market) then return 'beamngFishing_core (with markets) is not loaded' end
local mk, stalls, market = core._market()
local out = {}
local me = getPlayerVehicle(0)
local p = me and me:getPosition()
local pr = core._profile()
local ms = market.state(pr)
out[#out + 1] = string.format('level %s; day %d (clock still %.0f s); player %s at %s',
  tostring(getCurrentLevelIdentifier()), ms.day, ms.still or 0, me and me:getJBeamFilename() or 'none',
  p and string.format('%.1f, %.1f, %.1f', p.x, p.y, p.z) or '-')
for _, s in ipairs(stalls.sites()) do
  local pos, _, onRoad = stalls.gamePos(s)
  local st = stalls.stallOf(s)
  out[#out + 1] = string.format('  %s %q (%s%s) at %s, %s, stall %s', s.id, s.name, s.label or s.kind or '?',
    s.town and (', ' .. s.town) or '', pos and string.format('%.1f, %.1f, %.1f', pos.x, pos.y, pos.z) or '?',
    onRoad and 'on its road' or 'not on a road yet', st and 'in the world' or 'not shown')
end
out[#out + 1] = string.format('nearest: %s, %s; at it: %s; searching: %s',
  mk.site and mk.site.name or 'none', mk.dist and market.where(mk.dist, mk.dx, mk.dy) or '-',
  tostring(mk.at ~= nil), tostring(stalls.searching()))
if mk.at then
  local orders = market.orders(mk.at, ms.day)
  local got = market.progress(ms, mk.at, ms.day, orders)
  for i, o in ipairs(orders) do
    out[#out + 1] = string.format('  order %d: %d x %s, %s or fresher, x%.1f (%d delivered)', i, o.count, o.name,
      o.grade, o.mult, got[i] or 0)
  end
end
core.requestProfile()
local hud = core._hud()
out[#out + 1] = string.format('hud.market: %s', hud.market and string.format('at=%s name=%s where=%s',
  tostring(hud.market.at), tostring(hud.market.name), tostring(hud.market.where)) or 'nil')
out[#out + 1] = string.format('cooler: %d fish', #pr.cooler)
return table.concat(out, '\n')
