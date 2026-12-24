-- Your own things in a trip (tripgear.lua says what each field is): the bioreactor (boiler.lua), the oil can and the wire brush (joints.lua).
-- Models: tools/assets/trip_robot.py.
return {
  { id = 'reactor', name = 'Bioreactor', price = 160, mass = 14, radius = 0.27, cells = { 2, 2 }, litres = 55, stands = true, tall = true, out = 0.45, reach = 3.2,
    desc = 'A beer keg, a pressure cooker and a washing machine, once. Fish in, volts out; the older the fish the better. No boots.',
    keeps = { 'stomach', 't', 'cell', 'jar', 'bones', 'choke', 'shut', 'bar', 'hot' } },
  { id = 'oiler', name = 'Oil bottle', price = 4, mass = 0.4, radius = 0.15, cells = { 1, 1 }, litres = 0.6, stands = true,
    desc = 'A ketchup bottle from a diner. A quarter of a litre for your joints: fish oil or engine oil, you are not fussy.', keeps = { 'l' } },
  { id = 'brush', name = 'Wire brush', price = 5, mass = 0.25, radius = 0.14, cells = { 1, 1 }, litres = 0.4,
    desc = 'Rust off, a little dignity on.' },
}
