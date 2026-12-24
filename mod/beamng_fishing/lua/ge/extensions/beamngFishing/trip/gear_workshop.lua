-- The workshop's things (tripgear.lua says how to read it; trip/workshop.lua what they do).
return {
  { id = 'unbolter', name = 'Unbolter', price = 85, mass = 2.9, radius = 0.24, cells = { 2, 2 }, litres = 8,
    desc = 'An impact gun, the debender\'s sober cousin. Whatever is bolted to a car comes off with it, and goes on another.' },
  { id = 'jack', name = 'Jack and stands', price = 45, mass = 14, radius = 0.32, out = 0.25, cells = { 3, 2 }, litres = 26,
    desc = 'A trolley jack and four stands. Nothing that carries the car comes off without them: it would sit on its belly.' },
  { id = 'stitcher', name = 'Stitcher', price = 160, mass = 6.5, radius = 0.26, out = 0.1, cells = { 2, 2 }, litres = 12,
    desc = 'A welder that runs on the car\'s own battery. Torn mounts hold again, with a seam you will know them by.' },
  { id = 'part', name = 'Part off a car', price = 0, mass = 5, radius = 0.32, out = 0.35, cells = { 2, 2 }, litres = 20, reach = 3.0,
    keeps = { 'unit', 'model', 'name' }, desc = 'It came off a car, it goes on a car: one of its kind.' },
}
