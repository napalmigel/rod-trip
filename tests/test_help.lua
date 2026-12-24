-- trip/help.lua: when help is needed, what a lift costs, the car left behind in words.
require('stubs')
local h = require('helpers')
local help = require('beamngFishing/trip/help')
local T = {}

function T.why()
  local ok = { charge = 0.6, car = 5, up = 1, fuel = 0.4, battery = 0.8, stands = true }
  local function with(t) local c = {} for k, v in pairs(ok) do c[k] = v end for k, v in pairs(t) do c[k] = v end return c end
  h.eq(help.why(ok), nil)
  h.eq(help.why(with({ charge = 0.09 })), 'You have 9 % left') h.eq(help.why(with({ charge = 0 })), 'You have 0 % left')
  h.eq(help.why(with({ car = 900 })), 'No car of yours is here')
  h.eq(help.why({ charge = 0.5 }), 'No car of yours is here', 'nor anywhere')
  h.eq(select(2, help.why(with({ up = -0.9 }))), 'up') h.eq(help.why(with({ up = 0.1 })), 'It lies on its side')
  h.eq(help.why(with({ fuel = 0 })), 'It has no petrol left') h.eq(help.why(with({ battery = false })), 'It has no battery') h.eq(help.why(with({ battery = 0.02 })), 'Its battery is flat')
  h.eq(help.why(with({ battery = 0.02, stands = false })), nil, 'it runs') h.eq(help.why(with({ dead = true })), 'Its engine is done for') h.eq(help.why(with({ dead = true, fuel = 0 })), 'No petrol, and its engine is done for')
  h.eq(help.far('fuel'), true) h.eq(help.far('up'), false)
end

function T.whatALiftCosts()
  local l = help.lift(80, 1)
  h.eq(l.pay, 10) h.eq(l.owe, 0) h.eq(l.text, 'He takes $10')
  l = help.lift(80, 1.25) h.eq(l.pay, 13, 'dearer on a hard road')
  local things = { { id = 'copper', name = 'Copper cable', worth = 22 }, { id = 'beer', name = 'Bottle of beer', worth = 1 }, { id = 'mug', name = 'Mug', worth = 7 } }
  l = help.lift(4, 1, 0, things) h.eq(l.pay, 4) h.eq(l.thing.id, 'mug', 'the cheapest that makes up for it') h.eq(l.text, 'He takes $4 and your mug')
  l = help.lift(0, 1, 0, { things[2] }) h.eq(l.thing.id, 'beer', 'what there is') h.eq(l.owe, 0)
  -- nothing at all: he remembers, and the next one is dearer
  l = help.lift(0, 1) h.eq(l.pay, 0) h.eq(l.owe, 10) h.eq(l.text, 'You have nothing: he remembers it')
  l = help.lift(3, 1) h.eq(l.owe, 7) h.eq(l.text, 'He takes $3, and remembers the rest')
  l = help.lift(80, 1, 7) h.eq(l.pay, 17) h.eq(l.owe, 0)
end

function T.theCarLeft()
  h.eq(help.left({ day = 3, hour = 18.67 }, 3), 'left 18:40') h.eq(help.left({ day = 2, hour = 18.67 }, 3), 'left 18:40 yesterday') h.eq(help.left({ day = 1, hour = 9 }, 5), 'left 9:00, 4 days ago')
  h.eq(help.left(nil, 3), nil) h.eq(help.things(0), 'nothing in it') h.eq(help.things(1), '1 thing in it') h.eq(help.things(7), '7 things in it')
end

return T
