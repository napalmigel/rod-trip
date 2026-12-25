-- The road's own things (tripgear.lua says what a line means): what's needed on it and nobody else's. Models: tools/assets/trip_career.py.
return {
  { id = 'catalogue', name = 'Parts catalog', price = 1, shop = false, mass = 0.3, radius = 0.17, cells = { 1, 1 }, litres = 0.6, keeps = { 'model', 'plan' },
    desc = 'All parts for one car model. Order them, or mark the ones you want to find.' },
  { id = 'sealant', name = 'Tire sealant', price = 9, mass = 0.6, radius = 0.15, cells = { 1, 1 }, litres = 0.8, stands = true, tall = true,
    desc = 'Seals one punctured tire and leaves it half full. A pump does the rest.' },
}
