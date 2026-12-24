-- What people left lying about (tripgear.lua says what a line means): today's things, some worth a little money to somebody (worth: $, career.lua buys it). Found, never
-- sold in the shop. The models: tools/assets/trip_world.py.
return {
  { id = 'cell', name = 'Battery module', desc = 'Out of an electric bus. It leaks, but nothing wet. Metal round it keeps it quiet: a boot will do.', worth = 90, shop = false, mass = 14, radius = 0.32,
    cells = { 3, 2 }, litres = 26, out = 0.25, keeps = { 'leak', 'charge' } },        -- (trip/field.lua)
  { id = 'triangle', name = 'Warning triangle', desc = 'Somebody stood it behind their car and came back for neither.', worth = 6, shop = false, mass = 0.9, radius = 0.28, cells = { 2, 2 },
    litres = 4, stands = true, tall = true },
  { id = 'hubcap', name = 'Wheel cover', desc = 'Plastic, seven spokes, two cable ties that did not hold. Every kerb has one.', worth = 4, shop = false, mass = 0.5, radius = 0.24, cells = { 2, 2 },
    litres = 4 },
  { id = 'radio', name = 'Car radio', desc = 'Pulled out with its wires. It remembers six stations. None of them is on.', worth = 25, shop = false, mass = 1.3, radius = 0.2, cells = { 2, 1 }, litres = 3 },
  { id = 'copper', name = 'Copper cable', desc = 'Out of its jacket and coiled. Nobody asks where it is from.', worth = 22, shop = false, mass = 5.5, radius = 0.24, cells = { 2, 2 }, litres = 9 },
  { id = 'powerbank', name = 'Power bank', desc = '20 000 mAh, says the label. One light of four, says the power bank.', worth = 12, shop = false, mass = 0.4, radius = 0.18, cells = { 1, 1 }, litres = 0.6,
    keeps = { 'charge' } },
  { id = 'mug', name = 'Travel mug', desc = 'Keeps it hot for six hours. It has been longer.', worth = 3, shop = false, mass = 0.35, radius = 0.18, cells = { 1, 1 }, litres = 1, stands = true, tall = true },
  { id = 'vest', name = 'Hi-vis vest', desc = 'One size. Wear it and nobody asks what you are doing there.', worth = 3, shop = false, mass = 0.3, radius = 0.24, cells = { 2, 1 }, litres = 3 },
  { id = 'carcover', name = 'Car cover', desc = 'Grey, elastic all round, made to measure. Nobody covers a car they do not mean to come back to.', worth = 11, shop = false, mass = 3.1, radius = 0.36, cells = { 2, 2 },
    litres = 16 },
  { id = 'childseat', name = 'Child seat', desc = 'Buckled to nothing. There are crumbs in it older than the road works.', worth = 14, shop = false, mass = 5.2, radius = 0.35, cells = { 3, 3 }, litres = 45,
    out = 0.2, stands = true, tall = true },
  { id = 'roadsign', name = 'Stop sign', desc = 'It did.', worth = 9, shop = false, mass = 3.4, radius = 0.35, cells = { 3, 3 }, litres = 8, out = 0.1 },
  { id = 'catalyst', name = 'Catalytic converter', desc = 'Sawed off in a hurry, left in a bigger one. Worth more than some of the cars.', worth = 60, shop = false, mass = 4.6, radius = 0.26,
    cells = { 2, 1 }, litres = 7 },
  { id = 'evcable', name = 'Charging cable', desc = 'For an electric car, both plugs still on it. Somebody unplugged and went.', worth = 38, shop = false, mass = 3.8, radius = 0.26, cells = { 2, 2 },
    litres = 9 },
}
