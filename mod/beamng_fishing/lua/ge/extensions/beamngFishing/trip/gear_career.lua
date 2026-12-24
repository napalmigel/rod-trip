-- The road's own things (tripgear.lua says what a line means): what's needed on it and nobody else's. Models: tools/assets/trip_career.py.
return {
  { id = 'catalogue', name = 'Parts catalogue', price = 1, shop = false, mass = 0.3, radius = 0.17, cells = { 1, 1 }, litres = 0.6, keeps = { 'model', 'plan' },
    desc = 'Every part they ever made for it, and what it cost once. Somebody has eaten over page 14.' },
  { id = 'sealant', name = 'Tyre sealant', price = 9, mass = 0.6, radius = 0.15, cells = { 1, 1 }, litres = 0.8, stands = true, tall = true,
    desc = 'Foam in a can. Onto the valve with it, and a flat tyre holds again. One can, one tyre, a slight smell of glue.' },
}
