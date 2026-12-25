-- What people left lying about (tripgear.lua says what a line means): today's things, some worth a little money to somebody (worth: $, career.lua buys it). Found, never
-- sold in the shop. The models: tools/assets/trip_world.py.
return {
  { id = 'cell', name = 'Battery module', desc = 'From an electric bus. It drains your charge and stalls cars nearby. Safe inside a car trunk. Sells well.', worth = 90, shop = false, mass = 14, radius = 0.32,
    cells = { 3, 2 }, litres = 26, out = 0.25, keeps = { 'leak', 'charge' } },        -- (trip/field.lua)
  { id = 'triangle', name = 'Warning triangle', desc = 'Can be sold for a little.', worth = 6, shop = false, mass = 0.9, radius = 0.28, cells = { 2, 2 },
    litres = 4, stands = true, tall = true },
  { id = 'hubcap', name = 'Hubcap', desc = 'A plastic hubcap. Can be sold for a little.', worth = 4, shop = false, mass = 0.5, radius = 0.24, cells = { 2, 2 },
    litres = 4 },
  { id = 'radio', name = 'Car radio', desc = 'Taken out of a car. Can be sold.', worth = 25, shop = false, mass = 1.3, radius = 0.2, cells = { 2, 1 }, litres = 3 },
  { id = 'copper', name = 'Copper cable', desc = 'A coil of copper wire. Can be sold.', worth = 22, shop = false, mass = 5.5, radius = 0.24, cells = { 2, 2 }, litres = 9 },
  { id = 'powerbank', name = 'Power bank', desc = 'Gives you a little charge. Can be charged at the reactor.', worth = 12, shop = false, mass = 0.4, radius = 0.18, cells = { 1, 1 }, litres = 0.6,
    keeps = { 'charge' } },
  { id = 'mug', name = 'Travel mug', desc = 'Can be sold for a little.', worth = 3, shop = false, mass = 0.35, radius = 0.18, cells = { 1, 1 }, litres = 1, stands = true, tall = true },
  { id = 'vest', name = 'Hi-vis vest', desc = 'Can be sold for a little.', worth = 3, shop = false, mass = 0.3, radius = 0.24, cells = { 2, 1 }, litres = 3 },
  { id = 'carcover', name = 'Car cover', desc = 'A gray car cover. Can be sold.', worth = 11, shop = false, mass = 3.1, radius = 0.36, cells = { 2, 2 },
    litres = 16 },
  { id = 'childseat', name = 'Child seat', desc = 'Can be sold.', worth = 14, shop = false, mass = 5.2, radius = 0.35, cells = { 3, 3 }, litres = 45,
    out = 0.2, stands = true, tall = true },
  { id = 'roadsign', name = 'Stop sign', desc = 'Can be sold for a little.', worth = 9, shop = false, mass = 3.4, radius = 0.35, cells = { 3, 3 }, litres = 8, out = 0.1 },
  { id = 'catalyst', name = 'Catalytic converter', desc = 'Sawn off an exhaust. Sells well.', worth = 60, shop = false, mass = 4.6, radius = 0.26,
    cells = { 2, 1 }, litres = 7 },
  { id = 'evcable', name = 'Charging cable', desc = 'For electric cars. Sells well.', worth = 38, shop = false, mass = 3.8, radius = 0.26, cells = { 2, 2 },
    litres = 9 },
}
