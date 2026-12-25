-- What keeps a car going (tripgear.lua says what a line means): a can (it holds one thing: rec.of 'fuel', 'oil', 'coolant', 'water', or nil: empty;
-- rec.l litres), a 12 V battery (rec.charge, rec.cond: 0..1), and two ways to mend an engine without another one. What they do: fluids.lua.
return {
  { id = 'jerrycan', name = 'Jerry can', price = 14, mass = 1.6, radius = 0.26, cells = { 2, 2 }, litres = 13, stands = true, tall = true, keeps = { 'of', 'l', 'kg' },
    pose = 'side', also = function(rec) return rec.of and (tonumber(rec.l) or 0) > 0.02 and 'can_band_' .. rec.of or nil end,
    desc = 'Holds 10 liters of one liquid: fuel, oil, coolant or water.' },
  { id = 'carbattery', name = 'Car battery', price = 45, mass = 13, radius = 0.24, cells = { 2, 1 }, litres = 9, stands = true, keeps = { 'charge', 'cond' },
    desc = 'Replaces a flat or missing battery. Goes under the hood.' },
  { id = 'gasket', name = 'Engine kit', price = 60, mass = 1.8, radius = 0.22, cells = { 2, 1 }, litres = 4,
    desc = 'Repairs one engine fault, the worst first: water, head gasket, bearings, oil pan, piston rings, wear. The engine must be cold.' },
  { id = 'mustard', name = 'Jar of mustard', price = 5, mass = 0.4, radius = 0.15, cells = { 1, 1 }, litres = 0.6,
    desc = 'Stops a small radiator leak.' },
  { id = 'tyrepump', name = 'Tire pump', price = 12, mass = 2.0, radius = 0.22, cells = { 2, 1 }, litres = 4,
    desc = 'Foot pump with a gauge. Inflates and deflates tires. A puncture needs sealant.' },
  { id = 'towrope', name = 'Tow rope', price = 12, mass = 1.2, radius = 0.18, cells = { 1, 1 }, litres = 2.5, keeps = { 'torn', 'knots', 'long' },
    desc = 'Tows one car with another. 5.5 m long. Pull away gently: it snaps. Can be knotted once.' },
}
