-- The notes on a wreck, under its wiper or, its bonnet up, taped to the driver's window: whoever left it, to whoever comes. What a note says is true: the part this car wants is in that other one, so far that way. Its words
-- are put together by the director from parts that fit (never the same twice on a trip), out of what is known: the car, what happened to it, its kilometres, the
-- other place and the way there. Read, the other car is in your phone as one you've heard of. Pure but for the glue at the end (tests/test_trip_scraps.lua).
local M = {}

M.CHANCE = { dead = 0.55, crashed = 0.25, stripped = 0.35, abandoned = 0.5, laidup = 0.5, drowned = 0 }
M.FAR_M = 3500             -- m: a note doesn't send you farther
M.NEAR_M = 180             -- m: nearer you'd see it yourself
M.REACH_M = 2.7            -- m: read from this near
M.DRAW_M = 45
M.SHOW_S = 16              -- s it stays on screen

M.UNIT = { engine = 'engine', gearbox = 'gearbox', radiator = 'radiator', exhaust = 'exhaust', fueltank = 'tank', susp_F = 'front axle', susp_R = 'rear axle', wheel_FL = 'front wheel', wheel_FR = 'front wheel',
  wheel_RL = 'rear wheel', wheel_RR = 'rear wheel', battery = 'battery', bonnet = 'bonnet', boot = 'boot lid', bumper_F = 'front bumper', bumper_R = 'rear bumper', seat_FL = 'seat', seat_FR = 'seat',
  wing_L = 'wing', wing_R = 'wing' }
M.AT = { roadside = { 'by the road', 'on the verge', 'half in the ditch' }, ['end'] = { 'where the track gives up', 'at the end of a track' }, lot = { 'on the car park', 'in a parking bay, very properly' },
  station = { 'at the petrol station', 'round the back of the filling station' }, yard = { 'at the workshop', 'behind the garage' }, barn = { 'by the sheds', 'at the big shed' }, camp = { 'by the camp site' },
  water = { 'in the water, sorry', 'in the river up to its doors' } }

-- (#car# this one, #km# its thousands, #other# the other one, #unit# what it has, #far# "1.2 km NE", #where# M.AT's; #wants# what this one lacks)
M.GRAMMAR = {
  dead = { '#open# #broke# #hint# #close#', '#broke# #did# #hint# #close#', '#open# #broke# #did# #hint#' },
  crashed = { '#open# #hit# #hint# #close#', '#hit# #did# #hint#' },
  stripped = { '#open# #took# #hint# #close#', '#took# #hint#' },
  abandoned = { '#open# #left# #hint# #close#', '#left# #did# #hint#', '#open# #left# #hint#' },
  laidup = { '#open# #kept# #hint# #close#', '#kept# #hint#' },
  open = { 'To whoever has a spanner:', 'Not stolen. Not for sale either.', 'Please do not tow.', 'If you can read this, you are parked too close.', 'Hello.', 'The key is in it. Good luck.', 'This is not parking, this is giving up.',
    'Dear next owner,', 'No need to call the number on the sticker.' },
  broke = { 'It ran for #km# thousand km and stopped on this one.', 'First the light, then the smell, then the silence.', 'The #wants# is gone. It said so for a week.', 'It is the #wants#. It is always the #wants#.',
    'It knocked. I turned the radio up. That was not the fix.', 'It overheated here, and I with it.' },
  hit = { 'There was a deer. The deer is fine.', 'It pulls to the left now. It did not before the rock.', 'The brakes were on the list.', 'I looked at the phone. There was no signal anyway.', 'It still starts. It just does not go straight.' },
  took = { 'Somebody was here before me and had better tools.', 'I took what I needed. Leave some for the next one.', 'It was whole on Monday.', 'What is left is honest metal.', 'The #wants# went first. They always know.' },
  left = { 'Out of fuel, out of ideas.', 'It runs. I could not carry it and the bags as well.', 'I meant to come back on Friday. I did not write down which.', 'We all went in the bus.', 'The queue was longer than the tank.',
    'It has #km# thousand on it and I have sixty of them in my back.' },
  kept = { 'It was going to be a project.', 'It only wants a #wants#. It has only wanted that for eleven years.', 'Covered it. The cover left.', 'It was my father\'s. He said the same.', 'Everything works that I have tried. I have not tried much.' },
  did = { 'I walked.', 'Got a lift.', 'Slept in it one night. The back seat is better than it looks.', 'Waited an hour. Nobody.', 'Left the water, took the crisps.', 'Tried the phone. Zero bars, very stable.' },
  hint = { '#Aother# #where#, #far# from here, still has a good #unit#.', 'If you need a #unit#: #other#, #where#, #far#.', 'There is #aother# #where#, #far#. Its #unit# is fine, I looked.', 'The #unit# in #aother# #where# is good. #far.cap#.',
    'Go #far#. #Aother#, #where#. The #unit# comes off easily.' },
  -- (a part with a name of its own: off a rare one, or one you look for)
  hint_named = { '#Aother# #where#, #far# from here, still has the #named# in it.', 'If you are after a #named#: #other#, #where#, #far#.', '#Aother# #where#, #far#. It has a #named# nobody has found yet.',
    'The #named# in #other# #where# is good, I looked. #far.cap#.', 'Go #far#. #Aother#, #where#. Take the #named#, leave the rest.' },
  hint_loose = { 'A #named# lies #where#, #far#. Nobody wants it.', 'There is a #named# #where#, #far#. I could not carry it.', 'Somebody left a #named# #where#. #far.cap#.' },
  close = { 'Mind the wasps.', 'Take care of it.', 'The boot sticks, lift and pull.', 'Second gear is a suggestion.', 'Take the beer too.', 'Be nice to it.', 'The horn works. Nothing else, but the horn works.', '' },
}

-- Has this wreck a note? roll: 0..1.
function M.has(rec, roll) return rec.state ~= nil and roll < (M.CHANCE[rec.state] or 0) end

-- What a wreck wants: a unit it hasn't got, or its worst.
function M.wants(rec)
  local out, worst
  for _, u in ipairs({ 'engine', 'radiator', 'gearbox', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'fueltank', 'exhaust', 'susp_F', 'susp_R' }) do
    local c = rec.units and rec.units[u]
    if c and M.UNIT[u] then
      if c.gone then return u end
      if not worst or c.cond < worst then out, worst = u, c.cond end
    end
  end
  return out
end

-- The other wreck a note tells of: one with a good unit this one wants, else any with something good; not seen or heard of yet, the nearest first. all: { [id] = record }, known(id): seen already,
-- m(a, b): how far apart two records are. Returns the record, the unit, m; or nil.
function M.about(rec, all, known, m)
  local want, best, bestUnit, bestM = M.wants(rec), nil, nil, nil
  local function same(a, b) return a == b or (a and b and a:match('^wheel') and b:match('^wheel')) end
  for id, o in pairs(all) do
    -- (a rare one whose parts nobody has looked at yet: nothing is said of it)
    if id ~= rec.id and not known(id) and o.good and M.UNIT[o.good] and o.state ~= 'drowned' and not (o.rare and not o.prize) then
      local d = m(rec, o)
      if d > M.NEAR_M and d < M.FAR_M then
        local score = d * (same(o.good, want) and 0.3 or 1) * (o.rare and 0.4 or 1)
        if not bestM or score < bestM or (score == bestM and id < best.id) then best, bestUnit, bestM = o, o.good, score end
      end
    end
  end
  if best then return best, bestUnit, m(rec, best) end
end

-- What one calls another car: 'the Pessima', 'a Pessima'; one somebody was fond of: 'the white one with the stickers'.
function M.called(o)
  local name = o.name:gsub("^(%S+) ", '', 1)
  if o.rare and o.look then
    local s = o.look .. ' one' .. (o.stickers and ' with the stickers' or '')
    return 'the ' .. s, 'the ' .. s
  end
  return 'the ' .. name, (name:match('^[AEIOUaeiou]') and 'an ' or 'a ') .. name
end

-- Its words. o: { director, seed, other (a wreck, or nil: it lies about), unit, far (text), named (the part's own name), kind (of the place, if it lies about) }.
function M.text(rec, o)
  local named = o.named or o.other and o.other.prize and o.other.prize[o.unit]
  local the, a = 'it', 'one'
  if o.other then the, a = M.called(o.other) end
  local at = M.AT[o.kind or o.other and (o.other.place or {}).kind] or M.AT.roadside
  local vars = { car = rec.name, km = tostring(math.max(1, math.floor((rec.km or 200000) / 1000))), other = the, aother = a,
    Aother = a:sub(1, 1):upper() .. a:sub(2), named = named, unit = M.UNIT[o.unit] or 'engine', far = o.far, where = at[1 + math.floor(o.director.roll(o.seed, 'where', rec.id) * #at)], wants = M.UNIT[M.wants(rec) or 'engine'] }
  local grammar = M.GRAMMAR
  if named then grammar = setmetatable({ hint = M.GRAMMAR[o.other and 'hint_named' or 'hint_loose'] }, { __index = M.GRAMMAR }) end
  local s = o.director.words(grammar, M.GRAMMAR[rec.state] and rec.state or 'abandoned', { seed = o.seed, key = 'note' .. rec.id, vars = vars })
  return (s:gsub('%s+', ' '):gsub('^%s', ''):gsub('%s$', ''))
end

------------------------------------------------------------------------------------------
-- the game's side

local cx, books = nil, nil           -- books: world.lua's { state(), made(), at(rec), known(id), hear(id) }
local places = {}                    -- wreck id -> M.glass's, or false
local shown = nil                    -- the note on screen: { text, t }

function M.setup(c, b) cx, books = c, b end
function M.forget() places, shown = {}, nil end

-- Which nodes of a car's glass a note is by: { cids of them, window = true (the driver's, else the windscreen's foot) }, or false. nodes: { { cid, pos, partOrigin } ... }, raised: its bonnet is up
-- (it would hide the windscreen's foot). Pure.
function M.glass(nodes, raised)
  local screen, window = {}, {}
  for _, n in pairs(nodes or {}) do
    local part = type(n) == 'table' and n.pos and tostring(n.partOrigin or ''):lower() or ''
    if part:find('_doorglass_f?l') then window[#window + 1] = n
    elseif part:find('windshield', 1, true) or part:find('windscreen', 1, true) or part:find('_glass_f$') or part:find('_glass_f_') then screen[#screen + 1] = n end
  end
  if raised and #window >= 2 then
    table.sort(window, function(p, q) return p.cid < q.cid end)
    local out = { window = true }
    for i, n in ipairs(window) do out[i] = n.cid end
    return out
  end
  if raised or #screen < 4 then return false end
  -- (its foot: of the lowest ones the one most to the driver's side and the one most to the other)
  table.sort(screen, function(p, q) if p.pos.z ~= q.pos.z then return p.pos.z < q.pos.z end return p.cid < q.cid end)
  local a, b = screen[1], screen[2]
  for _, n in ipairs(screen) do if n.pos.z < screen[1].pos.z + 0.12 then if n.pos.x < a.pos.x then a = n end if n.pos.x > b.pos.x then b = n end end end
  return a ~= b and { a.cid, b.cid } or false
end

-- Where the paper is on a car now: its middle, the glass's normal, the way its top points, whether it's on the window; or nil.
local function placeOf(rec, vid)
  local id = rec.id
  if places[id] == nil then
    local v, raised = core_vehicle_manager.getVehicleData(vid), false
    for _, what in ipairs(rec.dress and rec.dress.open or {}) do raised = raised or what == 'bonnet' end
    places[id] = M.glass(v and v.vdata and v.vdata.nodes, raised)
  end
  local p, o = places[id], be:getObjectByID(vid)
  if not (p and o) then return nil end
  local base, fwd, up = o:getPosition(), o:getDirectionVector(), o:getDirectionVectorUp()
  if p.window then
    local c = vec3(0, 0, 0)
    for _, cid in ipairs(p) do c = c + o:getNodePosition(cid) end
    c = base + c * (1 / #p)
    local left = up:cross(fwd):normalized()
    if #p <= 2 then c = c - up * 0.15 end                -- (two nodes: the window's upper edge)
    local n = (left + up * 0.25):normalized()
    return c + n * 0.022, n, (up - n * up:dot(n)):normalized(), true
  end
  local a, b = base + o:getNodePosition(p[1]), base + o:getNodePosition(p[2])
  local glass = (up * 0.75 + fwd * 0.6):normalized()
  return a * 0.38 + b * 0.62 + up * 0.10 - fwd * 0.05 + glass * 0.035, glass, (fwd - glass * fwd:dot(glass)):normalized(), false
end

-- The notes there are to be seen now: fn(record, at, the glass's normal, the way its top points, on the window).
local function each(fn)
  local s = books and books.state()
  if not s then return end
  for id, m in pairs(books.made()) do
    if m.step == 'out' and m.rec.note and not m.rec.note.read then
      local at, n, top, window = placeOf(m.rec, m.vid)
      if at and fn(m.rec, at, n, top, window) then return end
    end
  end
end

local function read(rec, window)
  rec.note.read = true
  local text = rec.note.text
  shown = { text = text, t = M.SHOW_S, title = window and 'Taped to the window' or 'Under the wiper' }
  if rec.note.about then books.hear(rec.note.about, rec.note.unit) end
  local career = cx.state('career')
  career.notes = type(career.notes) == 'table' and career.notes or {}
  table.insert(career.notes, 1, { text = text, from = window and 'Taped to a window' or 'Under a wiper', where = rec.full or rec.name })
  cx.sfx.play('zip', 0.4, 1.3)
  cx.send()
  if cx.touch then cx.touch() end
end

-- (hands.lua's looker)
function M.look(camPos, camFwd)
  local got
  each(function(rec, at, _, _, window)
    local d = at - camPos
    local a = d:dot(camFwd)
    if a > 0.15 and a < M.REACH_M and (d - camFwd * a):length() < 0.13 + 0.04 * a then
      got = { name = window and 'A note on the window' or 'A note under the wiper', detail = rec.full or rec.name, keys = { { key = 'E', text = 'Read it' } }, use = function() read(rec, window) end }
      return true
    end
  end)
  return got
end

function M.draw(keep)
  local eye = core_camera.getPosition()
  each(function(rec, at, n, top)
    if (at - eye):length() < M.DRAW_M then
      local key = 'tripScrap' .. rec.id
      keep[key] = true
      cx.visuals.place(key, 'scrap', { pos = at, fwd = top, up = n }, 1)
    end
  end)
end

function M.update(dt)
  if not shown then return end
  shown.t = shown.t - dt
  if shown.t <= 0 then shown = nil cx.send() end
end

function M.hud(s) if shown and not s.panel then s.panel = { title = shown.title, rows = { { name = shown.text } } } end end

return M
