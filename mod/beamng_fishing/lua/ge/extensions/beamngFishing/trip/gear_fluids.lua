-- What keeps a car going (tripgear.lua says what a line means): a can (it holds one thing: rec.of 'fuel', 'oil', 'coolant', 'water', or nil: empty;
-- rec.l litres), a 12 V battery (rec.charge, rec.cond: 0..1), and two ways to mend an engine without another one. What they do: fluids.lua.
return {
  { id = 'jerrycan', name = 'Jerry can', price = 14, mass = 1.6, radius = 0.26, cells = { 2, 2 }, litres = 13, stands = true, tall = true, keeps = { 'of', 'l', 'kg' },
    pose = 'side', also = function(rec) return rec.of and (tonumber(rec.l) or 0) > 0.02 and 'can_band_' .. rec.of or nil end,
    desc = 'Ten litres of one thing: fuel, oil, coolant, or water from any pond.' },
  { id = 'carbattery', name = 'Car battery', price = 45, mass = 13, radius = 0.24, cells = { 2, 1 }, litres = 9, stands = true, keeps = { 'charge', 'cond' },
    desc = 'Twelve volts, thirteen kilos. Goes in under the bonnet. Swap a flat one for this and nobody has to push.' },
  { id = 'gasket', name = 'Engine kit', price = 60, mass = 1.8, radius = 0.22, cells = { 2, 1 }, litres = 4,
    desc = 'A head gasket, rings, bearing shells and a seal for the oil pan in a tin. One tin, one repair, the worst thing first. The engine has to be cold. It gets water out of one, too.' },
  { id = 'mustard', name = 'Jar of mustard', price = 5, mass = 0.4, radius = 0.15, cells = { 1, 1 }, litres = 0.6,
    desc = 'Goes in the radiator and stops the leak. Nobody knows why. Do not ask the car how it feels about it.' },
  { id = 'towrope', name = 'Tow rope', price = 12, mass = 1.2, radius = 0.18, cells = { 1, 1 }, litres = 2.5, keeps = { 'torn', 'knots', 'long' },
    desc = 'Five and a half metres of webbing, a hook at either end. One car on each. Pull away gently: it forgives one mistake.' },
}
