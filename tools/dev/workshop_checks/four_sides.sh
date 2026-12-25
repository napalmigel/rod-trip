# four_sides.sh model 'units' jack(1|) : a car on flat ground by day, its parts off and in from four sides
python() { command python "$@"; local r=$?; if [ $r = 3 ]; then echo "somebody plays in it: stopped" >&2; kill -TERM $$; exit 3; fi; return $r; }
python g.py -c "for id, it in pairs(beamngFishing_core._items.all()) do beamngFishing_core._items.remove(id) end wsAt = vec3(781.1, -147.26, 144.8) wsModel, wsConfig = '$1', nil wsUnits = { $2 } wsJack = ${3:-nil} wsLidFor = { engine = true, radiator = true } getPlayerVehicle(0):setPositionRotation(781.1, -147.26, 145.5, 0, 0, 0, 1) core_environment.setTimeOfDay({ time = 0.1 }) return 1" >/dev/null; sleep 1.5
python g.py stage.lua; sleep 6; bash play.sh four_sides.lua ${4:-150}
