-- The workshop's things (tripgear.lua says how to read it; trip/workshop.lua what they do).
return {
  { id = 'unbolter', name = 'Unbolter', price = 85, mass = 2.9, radius = 0.24, cells = { 2, 2 }, litres = 8,
    desc = 'An impact gun. Takes parts off cars and bolts them on.' },
  { id = 'jack', name = 'Jack and stands', price = 45, mass = 14, radius = 0.32, out = 0.25, cells = { 3, 2 }, litres = 26,
    desc = 'Lifts the car. Needed for wheels, axles and everything under the car.' },
  { id = 'stitcher', name = 'Stitcher', price = 160, mass = 6.5, radius = 0.26, out = 0.1, cells = { 2, 2 }, litres = 12,
    desc = 'A welder for torn mounts. Runs on the car\'s battery.' },
  { id = 'part', name = 'Part off a car', price = 0, mass = 5, radius = 0.32, out = 0.35, cells = { 2, 2 }, litres = 20, reach = 3.0,
    keeps = { 'unit', 'model', 'name' }, desc = 'A used car part. Fits the same kind of car.' },
}
