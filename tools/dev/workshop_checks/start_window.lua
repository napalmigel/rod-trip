local F, st, cfg = beamngFishing_core.first, beamngFishing_core.state()
local r = ui_router and ui_router.getCurrent() or {}
return jsonEncode({ on = beamngFishing_core.trip.active(), saved = beamngFishing_core.trip.saved() ~= nil, chosen = cfg.chosen, each = cfg.each, road = cfg.road, riding = cfg.riding, hard = cfg.roadHard, asks = F.asks(), at = tostring(r.name or r.resolved and r.resolved.name), page = F.view().page, cards = F.view().cards, dark = beamngFishing_core.trip.blind() })
