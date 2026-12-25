-- From hand to hand on a server, and a camp shared (the game's side; gift.lua has the rules, company.lua carries the words and
-- draws the others' things). What you see of another's is a picture: whatever is done with it is asked of its owner's game.
--   give   something in your hands to the angler you look at (E); into their hands if those are free, else at their feet
--   ask    for a thing of theirs that lies about (the left mouse, as for your own): it comes into your hands
--   put    a fish or ice in their cooler, a fish or wood on their fire (let go over it, as over your own)
--   use    their fire (light it, turn the fish, eat it), their lantern, their chair
-- A thing has one owner at any time. Theirs says 'took' when it's in their game, then it goes from yours; no word for WAIT_S, a
-- 'no', or either of you gone: it stays where it was. A 'took' for what you have put away or sold meanwhile: 'void', it goes there.
local gift = require('beamngFishing/gift')
local wire = require('beamngFishing/wire')
local gear = require('beamngFishing/gear')
local species = require('beamngFishing/species')
local hearth = require('beamngFishing/hearth')
local containers = require('beamngFishing/containers')
local profile = require('beamngFishing/profile')
local camp = require('beamngFishing/camp')
local items = require('beamngFishing/items')
local company = require('beamngFishing/company')
local campsite = require('beamngFishing/campsite')
local outing = require('beamngFishing/outing')
local visuals = require('beamngFishing/visuals')
local sfx = require('beamngFishing/sfx')
local grip = require('beamngFishing/grip')
local M = {}

M.GIVE_M = 3.2               -- m: as far as you reach a thing out to somebody
M.NEAR_M = 12                -- m between you: farther, nothing changes hands (or is used)
M.WAIT_S = 4                 -- s the other's game has to answer
M.LOOSE = 12                 -- things others put at your feet, still lying there: no more after that
M.CHAIR_FREE_M = 0.65        -- m a guest is from your chair before it's a thing again (they'd stand in it) ...
M.CHAIR_FREE_S = 2           -- s ... or so long after they got up

local cx                     -- core.lua's: { P, save, st, send, player, stow (the rod away), weigh, level (gift.LEVELS), setDown }
local clock, count = 0, (os.time() % 1000000) * 100    -- (a number of its own for each word, after a reload too)
local heard, heardN = {}, 0  -- the questions and gifts dealt with, 'who:n': a word that comes twice is one word
local out = {}               -- n -> { to, id (its item) or wood (out of your bag), into, asked, at, name }: until they have it
local late = {}              -- n -> the same, given up after WAIT_S: a 'took' may come yet
local wants = {}             -- n -> { to, key, at }: asked for
local lent = {}              -- key -> { rec, pos, fwd, to, free }: your chair with a guest in it (drawn, no item meanwhile)

local function banner(text, sound, volume)
  cx.st().banner = text
  if sound then sfx.play(sound, volume) end
  cx.send()
end
local function sorry(code, id) banner(gift.why(code, company.nameOf(id)), 'fail') end
-- A title within a sentence: 'common carp', but 'European perch'; a rod, a reel or a bait has a name of its own.
local PROPER = { European = true, Atlantic = true, Northern = false }
for _, l in ipairs({ gear.RODS, gear.REELS }) do for _, g in ipairs(l) do PROPER[g.name:match('^%S+')] = true end end
local function lower(s) return PROPER[s:match('^%S+')] and s or s:sub(1, 1):lower() .. s:sub(2) end

M.level = gift.level           -- (the setting's word, or its default)

function M.setup(c)
  cx = c
  company.onHand, company.onGone, company.onAlone = M.hear, M.gone, M.alone
  company.openTo, company.onFrame = M.openTo, M.update
  company.extra = M.extra
end

-- May others pick this thing of yours up? (Not the stick your rod rests in.)
function M.openTo(id, it)
  local rest = cx.st().rest
  return not it.promised and not (rest and rest.id == id) and gift.open(cx.level(), it.kind, it.data, it.tether ~= nil)
end

-- What a thing is called, in a word ('European perch', 'Storm lantern').
function M.title(kind, d)
  if kind == 'fish' then return (d.gold and 'Golden ' or '') .. ((species.byId[d.id] or {}).name or 'Fish') end
  if kind == 'rod' then return (gear.rod(d.id) or {}).name or 'Rod' end
  if kind == 'reel' then return (gear.reel(d.id) or {}).name or 'Reel' end
  if kind == 'pack' or kind == 'bait' then return (gear.bait(d.id) or {}).name or 'Bait' end
  if kind == 'ice' then return gear.ICE.name end
  if containers.isBox(kind) then return containers.spec(kind, d.level).name end
  if kind == 'part' then return d.name and d.name ~= '' and d.name or 'Car part' end
  return (camp.gear(kind) or {}).name or 'Item'
end
local function kindOf(look) return look.kind == 'gear' and (look.rec.id == 'part' and 'part' or look.rec.kind) or look.kind end
local function titleOf(t) return M.title(kindOf(t.look), t.look.c or t.look.rec or t.more) end
local function owners(id, what) return company.nameOf(id) .. "'s " .. lower(what) end

------------------------------------------------------------------------------------------
-- giving

local function send(to, t)
  count = count + 1
  t.n = count
  return company.tell(to, t) and count or nil
end

-- A thing of yours (its item) to another angler: into their hands, or (into: a thing of theirs) into that; asked: their question's
-- number.
function M.give(id, to, into, asked)
  local it = items.get(id)
  if not it or it.promised then return false end
  local g = gift.write(it.kind, it.data, company.myName)
  if not g then return false end
  local n = send(to, { a = 'give', k = id, g = g, into = into, r = asked })
  if not n then return false end
  it.promised = n
  out[n] = { to = to, id = id, into = into, asked = asked, at = clock, name = M.title(it.kind, it.data) }
  return true
end

-- A bundle of wood out of your backpack onto their fire.
local function giveWood(to, into)
  local p = cx.P()
  if camp.count(p, 'wood') <= 0 then return false end
  local n = send(to, { a = 'give', g = { k = 'camp', i = 'wood' }, into = into })
  if not n then return false end
  p.camp.wood = p.camp.wood - 1
  out[n] = { to = to, wood = true, into = into, at = clock, name = 'Firewood' }
  return true
end

-- It stays yours after all.
local function back(n)
  local o = out[n]
  out[n] = nil
  if not o then return end
  if o.wood then cx.P().camp.wood = camp.count(cx.P(), 'wood') + 1 return end
  local it = items.get(o.id)
  if it then it.promised = nil end
end

local acts = {}

function acts.took(from, t)
  local o = out[t.n] or late[t.n]
  if not o or o.to ~= from then return end
  local p, it = cx.P(), o.id and items.get(o.id)
  if o.wood and late[t.n] then p.camp.wood = math.max(0, camp.count(p, 'wood') - 1) end
  out[t.n], late[t.n] = nil, nil
  if o.id and not it then                                -- (in a car, sold, swum off: that was first)
    company.tell(from, { a = 'void', n = t.n, k = t.k })
    return
  end
  if it then
    local f = items.frame(o.id)
    if it.kind ~= 'fish' then
      profile.forget(p, it.data.key)
      if it.kind == 'rod' then p.mounted[it.data.id] = nil end       -- (its reel went with it)
    end
    local look = wire.looks(wire.what(it.kind, it.data), require('beamngFishing/props'))
    if not o.into and look and f and f.y and f.z then
      company.passed(from, t.k, look, { pos = f.centre, fwd = f.y:normalized(), up = f.z:normalized() })
    end
    items.remove(o.id)
    if cx.st().lookItem == o.id then cx.st().lookItem = nil end
  end
  cx.save()
  local thing = o.into and company.thing(from, o.into)
  banner(thing and string.format('%s: %s %s', o.name, thing.look.kind == 'fire' and 'on' or 'in', owners(from, titleOf(thing)))
    or string.format(o.asked and '%s took your %s' or '%s has your %s', company.nameOf(from), lower(o.name)), 'flap', 0.4)
end

function acts.void(from, t)
  local it = items.get(t.k)
  if not (it and it.gotFrom == from and it.gotN == t.n) then return end
  if it.kind ~= 'fish' then profile.forget(cx.P(), it.data.key) end
  items.remove(t.k)
  cx.save()
  sorry('gone', from)
end

acts['no'] = function(from, t)
  if out[t.n] and out[t.n].to == from then
    late[t.n] = out[t.n]                                 -- (and if they have it after all, it goes)
    back(t.n)
    sorry(t.why, from)
  end
end

------------------------------------------------------------------------------------------
-- taking what they give

-- (a fish or ice into a container of yours, a fish or wood onto your fire: nil, or why not)
local function putIn(key, kind, d, from)
  local box = items.get(key)
  local p = cx.P()
  if not box then return 'gone' end
  if not gift.shared(cx.level()) then return 'private' end
  if box.kind == 'fire' then
    local r = box.data
    if kind == 'fish' then
      if r.grill then return 'taken' elseif not hearth.hot(r) then return 'cold' elseif d.junk then return 'junk'
      elseif d.kg > hearth.GRILL_KG then return 'big' end
      if not hearth.grill(r, d) then return 'cold' end
    elseif d.kind == 'camp' and d.id == 'wood' then
      if not hearth.addWood(r) then return 'wood' end
    else return 'junk' end
  elseif containers.isBox(box.kind) then
    if kind == 'fish' then
      if d.junk then return 'junk' end
      local ok, why = profile.storeCatch(p, d, box.kind)
      if not ok then return why == 'big' and 'big' or 'full' end
    elseif d.kind == 'ice' then
      p.ice = (p.ice or 0) + 1
      local ok, why = profile.addIce(p, box.kind)
      if not ok then p.ice = p.ice - 1 return why == 'noice' and 'noice' or 'full' end
    else return 'junk' end
    cx.weigh(box.kind)
  else return 'gone' end
  cx.save()
  banner(string.format('%s: %s %s your %s', company.nameOf(from), lower(kind == 'fish' and M.title('fish', d) or d.kind == 'ice' and 'Ice' or 'Firewood'),
    box.kind == 'fire' and 'on' or 'in', lower(M.title(box.kind, { level = p.coolerLevel }))), 'thud', 0.6)
end

-- (a record of yours of the gear that came)
local function recordOf(d)
  local p = cx.P()
  local rec = profile.record(p, d.kind, d.id, d.count)
  for k, v in pairs(d.more or {}) do if k ~= 'key' and k ~= 'kind' and k ~= 'id' then rec[k] = v end end
  rec.reel, rec.minnows, rec.fuel, rec.lit = d.reel or rec.reel, d.minnows or rec.minnows, d.fuel or rec.fuel, d.lit or rec.lit
  if d.kind == 'rod' then p.mounted[d.id] = d.reel ~= gear.rod(d.id).comes and d.reel or nil end
  return rec
end

local function hasRod(id)
  local p = cx.P()
  if p.rods[id] then return true end
  for _, rec in ipairs(p.dropped) do if rec.kind == 'rod' and rec.id == id then return true end end
  for _, car in pairs(p.cars or {}) do
    for _, t in ipairs(car.things or {}) do if t.rec and t.rec.kind == 'rod' and t.rec.id == id then return true end end
  end
  return false
end

function acts.give(from, t)
  local want = t.r ~= nil and wants[t.r]
  local function no(why)
    company.tell(from, { a = 'no', n = t.n, why = why })
    if want then banner(why == 'has' and 'Already owned' or why == 'far' and 'Too far away' or 'No room here', 'fail') end
  end
  if t.r ~= nil then
    wants[t.r] = nil
    if not (want and want.to == from) then return no('late') end      -- (asked for, and given up since)
  end
  local kind, d = gift.read(t.g)
  if not kind then return no('strange') end
  if d.by == company.myName then d.by = nil end
  local pl, eye = cx.player(), company.eyeOf(from)
  if not (pl and eye) or (eye - pl.eye):length() > M.NEAR_M then return no('far') end
  if t.into ~= nil then
    local why = putIn(t.into, kind, d, from)
    if why then return no(why) end
    company.took(from, t.k)
    return company.tell(from, { a = 'took', n = t.n })
  end
  if not pl.walking or pl.boat or not items.canSpawn() then return no('busy') end
  if d.kind == 'rod' and hasRod(d.id) then return no('has') end
  local loose = 0
  for _, it in pairs(items.all()) do if it.from then loose = loose + 1 end end
  if loose >= M.LOOSE then return no('enough') end
  -- into the hands if they're free (asked for: the rod is put away for it), else at the feet
  local st = cx.st()
  if want and st.phase == 'ready' then cx.stow() end
  local free = not items.carried() and (st.phase == 'off' or st.rest ~= nil) and not campsite.seated()
  local was = company.thing(from, t.k)
  was = was and was.now
  -- (from where it was; at the feet: between the two of you, not ahead, where the water is)
  local f = vec3(eye.x - pl.eye.x, eye.y - pl.eye.y, 0)
  local apart = f:length()
  f = apart > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local at = free and was and (was.pos - pl.eye):length() < 5 and was.pos or pl.eye + f * math.min(0.8, apart * 0.5) - vec3(0, 0, free and 0.4 or 0.9)
  local rec = kind == 'gear' and recordOf(d) or nil
  local id = outing.thingAt(rec and { kind = 'gear', rec = rec } or { kind = 'fish', c = d }, vec3(at.x, at.y, at.z), f, free)
  if not id then
    if rec then profile.forget(cx.P(), rec.key) end
    return no('busy')
  end
  company.took(from, t.k)
  local it = items.get(id)
  it.gotFrom, it.gotN = from, t.n
  if not free then it.from = from end                                -- (put there: counted till you pick it up)
  company.tell(from, { a = 'took', n = t.n, k = id })
  cx.save()
  local name = lower(M.title(rec and (d.kind == 'camp' and d.id or d.kind) or 'fish', d))
  if want then banner(nil, 'flap', 0.5)
  else banner(string.format(free and '%s gave you: %s' or '%s put down for you: %s', company.nameOf(from), name), 'catch', 0.5) end
end

------------------------------------------------------------------------------------------
-- asking for what lies about

function M.ask(who, key)
  for _, w in pairs(wants) do if w.key == key then return end end       -- (asked already)
  local n = send(who, { a = 'ask', k = key })
  if n then wants[n] = { to = who, key = key, at = clock } end
end

-- (one of yours, somebody else's hand on it: it and nil, or nil and why not)
local function near(from, pos)
  local eye = company.eyeOf(from)
  return eye ~= nil and (eye - pos):length() < M.NEAR_M
end
local function theirHandOn(from, key)
  local it = items.get(key)
  if not it or it.promised then return nil, 'gone' end
  if items.carried() == key or it.hanging then return nil, 'held' end
  local f = items.frame(key)
  if not (f and near(from, f.centre)) then return nil, 'far' end
  return it
end

function acts.ask(from, t)
  local function cant(why) company.tell(from, { a = 'cant', n = t.n, why = why }) end
  local it, why = theirHandOn(from, t.k)
  if not it then return cant(lent[t.k] and 'used' or why) end
  if not M.openTo(t.k, it) then return cant('private') end
  if not M.give(t.k, from, nil, t.n) then cant('gone') end
end

function acts.cant(from, t)
  local w = wants[t.n]
  if not w or w.to ~= from then return end
  wants[t.n] = nil
  sorry(t.why, from)
end

------------------------------------------------------------------------------------------
-- using what's theirs

function M.use(who, key, what)
  local n = send(who, { a = 'use', k = key, w = what })
  if n and what ~= 'stand' then wants[n] = { to = who, key = key, at = clock, use = what } end   -- (getting up needs no leave)
end

function acts.use(from, t)
  local function cant(why) company.tell(from, { a = 'cant', n = t.n, why = why }) end
  if t.w == 'stand' then
    local l = lent[t.k]
    if l and l.to == from then l.free = clock end
    return
  end
  if lent[t.k] then return cant('used') end
  local it, why = theirHandOn(from, t.k)
  if not it then return cant(why) end
  if not gift.shared(cx.level()) then return cant('private') end
  local d, name, done = it.data, company.nameOf(from), { a = 'done', n = t.n }
  if it.kind == 'fire' and t.w == 'light' then
    if not d.lit then
      if not hearth.light(d) then return cant('cold') end
      banner(name .. ' lit your fire', 'match')
    end
  elseif it.kind == 'fire' and t.w == 'turn' then
    if not hearth.turn(d) then return cant('gone') end
    sfx.play('flap', 0.4, 0.8)
  elseif it.kind == 'fire' and t.w == 'eat' then
    local g = d.grill
    if not g then return cant('gone') end
    local u, how = hearth.food(g)
    if how == 'raw' then return cant('raw') end
    d.grill = nil
    done.i, done.g = g.c.id, math.floor((g.c.kg or 0.2) * 1000)
    done.u, done.t = math.floor(u * 1000), g.turned and math.floor(g.turned * 1000) or nil
    banner(string.format('%s ate the %s', name, lower(M.title('fish', g.c))), 'munch', 0.5)
  elseif it.kind == 'lantern' and t.w == 'lamp' then
    d.lit = not d.lit or nil
    sfx.play('tick', 0.6, d.lit and 1.2 or 0.8)
  elseif it.kind == 'chair' and t.w == 'sit' and not it.tether then
    local f = items.frame(t.k)
    if not f.y or f.z:normalized().z < 0.8 then return cant('gone') end
    local fwd = vec3(f.y.x, f.y.y, 0):normalized()
    local g = be:getSurfaceHeightBelow(vec3(f.centre.x, f.centre.y, f.centre.z + 0.3))
    lent[t.k] = { rec = d, pos = vec3(f.centre.x, f.centre.y, g and g > -1e5 and g or f.centre.z - 0.45), fwd = fwd, to = from }
    items.remove(t.k)
    banner(name .. ' sat down in your chair', 'creak', 0.6)
  else return cant('gone') end
  cx.save()
  company.tell(from, done)
end

function acts.done(from, t)
  local w = wants[t.n]
  if not w or w.to ~= from then return end
  wants[t.n] = nil
  if w.use == 'sit' then
    local c = company.thing(from, w.key)
    if not (c and c.now and campsite.sitAt(c.now.pos, c.now.fwd, nil, { who = from, key = w.key })) then M.use(from, w.key, 'stand') end
  elseif w.use == 'eat' then
    local s = type(t.i) == 'string' and species.byId[t.i]
    local kg, u = tonumber(t.g), tonumber(t.u)
    if s and kg and u then
      kg = math.max(0.01, math.min(hearth.GRILL_KG, kg / 1000))
      campsite.eaten({ c = { id = s.id, name = s.name, kg = kg }, t = u / 1000 * hearth.cookTime(kg), turned = tonumber(t.t) and t.t / 1000 or nil })
    end
  elseif w.use == 'light' then banner(nil, 'match')
  elseif w.use == 'turn' then banner(nil, 'flap', 0.4)
  elseif w.use == 'lamp' then banner(nil, 'tick', 0.6) end
end

-- You got up from somebody's chair (campsite.lua).
function M.leftSeat(s) M.use(s.who, s.key, 'stand') end

-- Your chairs others sit in, and the one you do: things for the others to see (company.lua's extra).
function M.extra()
  local all, s = {}, campsite.seatThing()
  if s then all[s.key] = { kind = 'chair', pos = s.pos, fwd = s.fwd } end
  for key, l in pairs(lent) do all[key] = { kind = 'chair', pos = l.pos, fwd = l.fwd } end
  return all
end

local function chairBack(key)
  local l = lent[key]
  lent[key] = nil
  cx.setDown(l.rec, l.pos + vec3(0, 0, 0.02), l.fwd * -1)
end

------------------------------------------------------------------------------------------
-- a word came; somebody left; the server did

function M.hear(from, t)
  if type(t) ~= 'table' or type(t.n) ~= 'number' or not acts[t.a] then return end
  if t.a == 'give' or t.a == 'ask' or t.a == 'use' then
    local key = from .. ':' .. t.n
    if heard[key] then return end
    if heardN > 500 then heard, heardN = {}, 0 end
    heard[key], heardN = true, heardN + 1
  end
  acts[t.a](from, t)
end

function M.gone(who)
  for n, o in pairs(out) do if o.to == who then back(n) sorry('left', who) end end
  for n, o in pairs(late) do if o.to == who then late[n] = nil end end
  for n, w in pairs(wants) do if w.to == who then wants[n] = nil end end
  for _, l in pairs(lent) do if l.to == who then l.free = l.free or -1e9 end end
  local g = campsite.guestOf()
  if g and g.who == who then campsite.stand() end
end

function M.alone()
  for n in pairs(out) do back(n) end
  wants, late = {}, {}
  if campsite.guestOf() then campsite.stand() end
  for key in pairs(lent) do chairBack(key) end
  local st = cx.st()
  st.lookTheirs, st.lookMate = nil, nil
end

-- (the level went, and all the things with it: your gear is back in the bag)
function M.forget()
  for n, o in pairs(out) do if o.wood then back(n) end end
  out, late, wants, lent = {}, {}, {}, {}
end

-- Every frame (dt: s, the real clock).
function M.update(dt)
  clock = clock + dt
  for n, o in pairs(out) do
    if clock - o.at > M.WAIT_S then
      back(n)
      late[n] = o
      sorry('quiet', o.to)
    end
  end
  for n, w in pairs(wants) do
    if clock - w.at > M.WAIT_S then
      wants[n] = nil
      sorry('quiet', w.to)
    end
  end
  for key, l in pairs(lent) do
    if l.free then
      local eye = company.eyeOf(l.to)
      local off = eye and vec3(eye.x - l.pos.x, eye.y - l.pos.y, 0):length() or 99
      if off > M.CHAIR_FREE_M or clock - l.free > M.CHAIR_FREE_S then chairBack(key) end
    end
  end
  local g = campsite.guestOf()
  if g and not company.thing(g.who, g.key) then campsite.stand() end     -- (their chair is gone: so are you from it)
end

-- keep: the drawn ones' keys go in.
function M.draw(keep)
  for key, l in pairs(lent) do
    visuals.place('lent' .. key, 'stow_chair', { pos = l.pos, fwd = l.fwd, up = vec3(0, 0, 1) }, 1)
    keep['lent' .. key] = true
  end
end

------------------------------------------------------------------------------------------
-- what you look at, what the keys do

local EATS = { cooler = true, keepnet = true, livewell = true, freezer = true }

-- Would what you carry (it) go in or on theirs (t)?
local function goesIn(it, t)
  local k = t.look.kind
  if it.kind == 'fish' and it.data.junk then return false end
  if k == 'fire' then
    return it.kind == 'wood' or (it.kind == 'fish' and t.more.hot and not t.more.fish and (it.data.kg or 0) <= hearth.GRILL_KG) or false
  end
  return EATS[k] == true and (it.kind == 'fish' or (it.kind == 'ice' and k == 'cooler'))
end

-- What the eyes rest on (busy: on something of yours): st.lookTheirs = { who, key }, st.lookMate = who. True if it changed.
function M.look(pl, camPos, camFwd, busy)
  local st = cx.st()
  local who, key, mate
  if company.connected() and pl and pl.walking and not busy and (st.phase == 'off' or st.phase == 'ready' or st.rest) then
    local id = items.carried()
    local it = id and items.get(id)
    if not it then who, key = company.lookAt(camPos, camFwd)
    elseif not it.promised then
      who, key = company.lookAt(camPos, camFwd, function(t) return goesIn(it, t) end)
      if not who and gift.handable(it.kind, it.data) then mate = company.lookAtAngler(camPos, camFwd, M.GIVE_M) end
    end
  end
  local was = st.lookTheirs
  local changed = mate ~= st.lookMate or (was and was.who) ~= who or (was and was.key) ~= key
  st.lookMate, st.lookTheirs = mate, who and { who = who, key = key } or nil
  return changed
end

local function theirs()
  local l = cx.st().lookTheirs
  local t = l and company.thing(l.who, l.key)
  return t, l and l.who, l and l.key
end

-- What E does with their thing: the prompt, and the doing.
local function useOf(t, who, key)
  local k, m = t.look.kind, t.more
  if t.held or t.used then return nil end
  if k == 'fire' then
    local wood = camp.count(cx.P(), 'wood')
    local f = m.fish
    if f then
      if f.u >= 0.95 then return 'Eat', function() M.use(who, key, 'eat') end end
      if m.hot then
        if f.turned then return nil end
        return 'Turn over', function() M.use(who, key, 'turn') end
      end
    end
    if not m.fuel and wood > 0 then return string.format('Add wood (%d)', wood), function() giveWood(who, key) end end
    if m.fuel and not t.lit then return 'Light', function() M.use(who, key, 'light') end end
    if m.fuel and wood > 0 then return string.format('Add wood (%d)', wood), function() giveWood(who, key) end end
  elseif k == 'chair' then
    if t.now.up.z > 0.8 then return 'Sit down', function() M.use(who, key, 'sit') end end
  elseif k == 'lantern' then return t.lit and 'Put out' or 'Light', function() M.use(who, key, 'lamp') end
  elseif k == 'tentup' then return 'Rest', campsite.sleep end
end

-- E: true if it was for them.
function M.pressUse()
  local st, id = cx.st(), items.carried()
  if id and st.lookMate then
    if not M.give(id, st.lookMate) then sorry('strange', st.lookMate) end
    return true
  end
  local t, who, key = theirs()
  if not t then return false end
  if id then M.give(id, who, key) return true end
  local _, act = useOf(t, who, key)
  if act then act() return true end
  return M.grab()
end

-- The left mouse pressed on a thing of theirs: true if it was one.
function M.grab()
  local t, who, key = theirs()
  if not t or items.carried() then return false end
  local pl = cx.player()
  if t.held or t.used or not t.open then sorry(t.held and 'held' or t.used and 'used' or 'private', who)
  elseif pl and pl.boat then banner('On foot only', 'fail')
  else M.ask(who, key) end
  return true
end

-- What you carry let go over their cooler or their fire: true if it went on its way (it falls there meanwhile).
function M.letGo(id)
  local it = items.get(id)
  local t, who, key = theirs()
  return it ~= nil and t ~= nil and goesIn(it, t) and M.give(id, who, key)
end

-- The line under its name.
local function detail(t, who)
  local m, k = t.more, t.look.kind
  if t.held then return 'in ' .. company.nameOf(who) .. "'s hands" end
  if t.used then return 'Seat taken' end
  if k == 'fire' then
    if m.fish then
      return (species.byId[m.fish.id].name) .. (m.fish.u >= 0.95 and ' · done' or string.format(' · %d %%', math.floor(100 * m.fish.u + 0.5))
        .. (not m.fish.turned and m.fish.u >= hearth.TURN_AT[1] and ' · turn it!' or ''))
    end
    return t.lit and (m.hot and 'Burning' or 'Embers') or m.fuel and 'Not lit' or 'Empty'
  end
  if k == 'fish' and m.g and not t.look.c.junk then return cx.weightText(m.g / 1000) end
  if k == 'lantern' then return t.lit and 'Lit' or 'Out' end
end

-- The card and the keys at the crosshair, over what core.lua's hudState found.
function M.hud(s)
  local st, id = cx.st(), items.carried()
  if id then
    local t, who = theirs()
    if t then                                            -- (the left mouse's own word)
      local text = grip.put((t.look.kind == 'fire' and 'on ' or 'in ') .. owners(who, titleOf(t)))
      for _, k in ipairs(s.itemKeys or {}) do if k.key == 'LMB' then k.text = text end end
    elseif st.lookMate then
      local keys = {}
      for _, k in ipairs(s.itemKeys or {}) do if k.key ~= 'E' then keys[#keys + 1] = k end end
      table.insert(keys, 1, { key = 'E', text = 'Give to ' .. company.nameOf(st.lookMate) })
      s.itemKeys = keys
    end
    return
  end
  local t, who, key = theirs()
  if not t or st.lookItem then return end
  s.look = owners(who, titleOf(t))
  s.target = { name = s.look, detail = detail(t, who), grade = t.more.grade }
  local keys = {}
  local text = useOf(t, who, key)
  if text then keys[1] = { key = 'E', text = text } end
  if t.open and not (t.held or t.used) then keys[#keys + 1] = { key = 'LMB', text = grip.TAKE }
  elseif not text and not t.held and gift.handable(kindOf(t.look), {}) then
    keys[1] = { key = '', text = company.nameOf(who) .. ' can hand it to you' }
  end
  s.itemKeys = keys
end

M._state = function() return out, wants, lent end        -- (for tests)

return M
