-- Dev helper (python tools/dev/mcp.py lua tools/dev/camp_state.lua): a read-only look at the camp gear. The rod in its
-- bank stick (phase, how far, the strike window), each stick, lantern and trap in the world (standing, lit, its light,
-- wet, minnows), the bank looked at for digging, the camp gear and baits in the bag. It changes nothing.
local core = rawget(_G, 'beamngFishing_core')
if not (core and core._items) then return 'beamngFishing_core is not loaded' end
local camp = package.loaded['beamngFishing/camp']
local lanterns = package.loaded['beamngFishing/lanterns']
local out = {}
local st, _, pr = core.state()
local me = getPlayerVehicle(0)
local p = me and me:getPosition()
out[#out + 1] = string.format('phase %s, rod in a rest: %s', tostring(st.phase),
  st.rest and string.format('item %d (%s)', st.rest.id, tostring(st.rest.rod)) or 'no')
local I = core._items
for id, it in pairs(I.all()) do
  if camp and camp.gear(it.kind) then
    local f = I.frame(id)
    local up = f and f.z and f.z:normalized()
    out[#out + 1] = string.format('%s %d at %.2f, %.2f, %.2f (%.1f m away; up %.2f): standing %s, plant %s%s%s',
      it.kind, id, f.centre.x, f.centre.y, f.centre.z, p and (f.centre - p):length() or -1, up and up.z or -1,
      tostring(it.standing), tostring(it.plant),
      it.kind == 'lantern' and (', lit ' .. tostring(it.data.lit)) or '',
      it.kind == 'trap' and string.format(', wet %s, minnows %s, fill %.2f', tostring(it.wet),
        tostring(it.data.minnows), tonumber(it.data.fill) or 0) or '')
  end
end
if lanterns and p then
  out[#out + 1] = string.format('lantern lights %d; light here %.2f', lanterns.count(), lanterns.at(p))
end
local dig, ground = core._dig()
out[#out + 1] = string.format('digging %s (%.1f s); bank looked at: %s; spots dug %d', tostring(dig.active), dig.t,
  ground and string.format('%.2f, %.2f, %.2f ok %s', ground.pos.x, ground.pos.y, ground.pos.z, tostring(ground.ok))
    or 'none', #dig.spots)
local hud = core._hud()
if hud.rest then
  out[#out + 1] = string.format('HUD rest: %s m, %s, bell %s', tostring(hud.rest.dist), tostring(hud.rest.rod),
    tostring(hud.rest.bell))
end
if hud.target then out[#out + 1] = 'HUD card: ' .. tostring(hud.target.name) .. ' / ' .. tostring(hud.target.detail) end
local bag = {}
for k, v in pairs(pr.camp or {}) do bag[#bag + 1] = k .. ' ' .. tostring(v) end
out[#out + 1] = string.format('bag: camp {%s}; worms %d, minnows %d; bait on the hook %s', table.concat(bag, ', '),
  pr.baits.worm or 0, pr.baits.minnow or 0, tostring(pr.bait))
return table.concat(out, '\n')
