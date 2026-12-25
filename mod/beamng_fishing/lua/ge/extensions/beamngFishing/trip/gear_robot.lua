-- Your own things in a trip (tripgear.lua says what each field is): the bioreactor (boiler.lua), the oil can and the wire brush (joints.lua).
-- Models: tools/assets/trip_robot.py.
return {
  { id = 'reactor', name = 'Bioreactor', price = 160, mass = 14, radius = 0.27, cells = { 2, 2 }, litres = 55, stands = true, tall = true, out = 0.45, reach = 3.2,
    desc = 'Turns fish into charge for you. Old fish gives more. Junk blocks it.',
    keeps = { 'stomach', 't', 'cell', 'jar', 'bones', 'choke', 'shut', 'bar', 'hot' } },
  { id = 'oiler', name = 'Oil bottle', price = 4, mass = 0.4, radius = 0.15, cells = { 1, 1 }, litres = 0.6, stands = true,
    desc = 'Oils your joints. Holds 0.25 l of fish oil or engine oil.', keeps = { 'l' } },
  { id = 'brush', name = 'Wire brush', price = 5, mass = 0.25, radius = 0.14, cells = { 1, 1 }, litres = 0.4,
    desc = 'Brushes the rust off you.' },
}
