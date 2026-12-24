-- Your own lamp (torch.lua): when it shines, and that nothing of it is left behind.
local stubs = require('stubs')
local h = require('helpers')
local torch = require('beamngFishing/torch')
local T = {}

local function lights()
  local n = 0
  for _, o in pairs(stubs.objects) do if o.class == 'SpotLight' or o.class == 'PointLight' then n = n + 1 end end
  return n
end

local function run(s, o) for _ = 1, math.floor(s * 60) do torch.update(1 / 60, o) end end

function T.onlyOnFootAndOnlyWhenOn()
  h.eq(torch.want(false, true, 1), 0) h.eq(torch.want(true, false, 1), 0)
  h.eq(torch.want(true, true, 1), 1) h.eq(torch.want(true, true, 0), 0, 'a blackout') h.eq(torch.want(true, true), 1)
end

function T.comesAndGoes()
  local o = { eye = vec3(0, 0, 1.7), fwd = vec3(0, 1, 0), walking = true, strength = 1 }
  run(1, o)
  h.eq(lights(), 0, 'off at first')
  h.eq(torch.toggle(), true)
  run(1, o)
  h.eq(lights(), 2, 'a cone and a glow') h.eq(torch.lit(), true)
  o.walking = false                                    -- (into a car)
  run(2, o)
  h.eq(lights(), 0, 'put away') h.eq(torch.lit(), false)
  o.walking = true                                     -- (and out again: it was on)
  run(1, o)
  h.eq(lights(), 2)
  torch.clear()
  h.eq(lights(), 0)
  torch.toggle(false)
end

-- (never lit, the mod unloaded: once it asked the game for the object -1, got one and deleted it)
function T.neverTouchesWhatIsNotItsOwn()
  local asked, was = {}, scenetree.findObjectById
  scenetree.findObjectById = function(id) asked[#asked + 1] = id return was(id) end
  torch.clear()
  scenetree.findObjectById = was
  h.eq(#asked, 0, 'nothing lit, nothing asked for')
end

return T
