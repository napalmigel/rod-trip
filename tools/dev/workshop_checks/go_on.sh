P() { python g.py -c "$1"; }
Z='local a = beamngFishing_core.trip.current().areas.career local r = a.mine.mineX wsCar = r and r.vid local J = require("beamngFishing/trip/jack") local o = wsCar and be:getObjectByID(wsCar) local p = o and o:getPosition() local n = 0 for i = 0, be:getObjectCount() - 1 do local x = be:getObject(i) if (x:getPosition() - (p or vec3(0,0,0))):length() < 6 then n = n + 1 end end return string.format("up %.3f, ref over ground %.3f, rec.at.z %.3f, %d vehicles within 6 m, busy %s", wsCar and J.height(wsCar) or -1, p and p.z - be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 0.5)) or -99, r.at and r.at.z or -1, n, tostring(beamngFishing_core.trip.dev.workshop.cars.busy(wsCar)))'
echo "now: $(P "$Z")"
P "return tostring(beamngFishing_core.trip.area('career').ui('pause'))" >/dev/null; sleep 7
P "return tostring(beamngFishing_core.trip.area('career').ui('resume'))" >/dev/null
for i in 1 2 3 4 5 6 7; do sleep 1.5; echo "$i: $(P "$Z")"; done
