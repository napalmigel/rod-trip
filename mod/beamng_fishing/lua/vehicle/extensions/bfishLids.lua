-- The doors, bonnets, boot lids and tailgates of a car (any car: beamngFishing/trip/lids.lua loads this extension into it), opened and shut by hand
-- on foot and staying as you leave them. The game's own latches only let go and push a little; many lids fall shut again or stand half open, and one
-- that was bent never catches. So each lid is swung about its own hinge to where it belongs and held there, and shut it is drawn in till it catches,
-- from as far as it stands off; where the latch is gone it's held shut all the same.
-- A lid is what a latch (controller advancedCouplerControl) holds: the metal its own node hangs together with, and the glass and the mirrors on it. Its hinge is the edge farthest from the latch, its angle
-- (0: shut) is taken against the node it latches on to, so nothing has to be known of the car, and a bent one works too.
-- By force, whatever it meets, only one that is bent already, and it always shuts. A sound one that something holds up (you, an engine beside the car, a wall) stops there, goes back a little and
-- says so: our hand must not bend it (a Moonhawk's sound door was crushed by it, 24 December 2026).
--   use(id, open)        open (true) or shut it; nil: the other way
--   handled(latch)       the game's own handle has just worked that latch: the lid it is on goes on the way it was meant to
--   prop(id, rad)        something stands up out of the boot: shut, the lid comes down on that and is held there, so far open (0: nothing in its way any more)
--   state(id)            'shut' (ajar over something, too), 'open', 'gone'; engine(): the state of the lid over the engine, and its id (nil: there is none)
--   watch(on)            somebody is near: every change is told
--   hold(s)              hands off for so many seconds: somebody is working on the car's metal (the workshop, putting its shape back)
--   out(mine)            the workshop took one off, out of sight only (bfishShop.hide): gone to everybody, what's left of it in the physics is kept shut. mine(node): is it that one's?
-- It answers beamngFishing_core.tripSays('fluids', id, { lids = { { id, kind, name, state, engine, tris = { a, b, c ... } } ... } }): the triangles (node ids)
-- it is seen and hit by.
local M = {}

M.KINDS = {                  -- the latch's name -> what it holds; open: rad it's opened to (its own stops may end that sooner)
  { 'door', 'door', 'Door', 1.05 }, { 'hood', 'bonnet', 'Bonnet', 0.95 }, { 'bonnet', 'bonnet', 'Bonnet', 0.95 }, { 'decklid', 'boot', 'Lid', 1.05 }, { 'trunk', 'boot', 'Boot', 1.15 },
  { 'tailgate', 'tailgate', 'Tailgate', 1.35 }, { 'hatch', 'tailgate', 'Hatch', 1.15 }, { 'canopy', 'tailgate', 'Canopy', 1.0 },
}
M.SWING_S = 0.9              -- s it takes to swing open or shut
M.KP, M.KD, M.KI = 150, 22, 60   -- how it's held to its angle: 1/s2, 1/s, 1/s3
M.PULL = 70                  -- rad/s2: never harder than this ...
M.LEAN = 8                   -- rad/s2: ... on a lid that has reached its stop
M.HAND, M.HAND_LEAN = 45, 12 -- Nm: ... but never less than a hand gives: a light lid on stiff dampers wouldn't move
M.ON_IT = 0.15               -- rad: standing open as far as what's under it asks for, or so little less, a lid lies on that
M.HUNG = 1e5                 -- N/m: beams this stiff hold a lid by its hinge ...
M.HINGE_M = 0.3              -- m: ... which is there, if the edge farthest from the latch is so far from it (a truck's bonnet, tipping on its foot)
M.DRAW = 40                  -- m/s2: a lid is drawn shut no harder than this ...
M.HEAVE = 5                  -- ... but so many times harder, by and by, against struts that won't let it down
M.CLOSE_M = 0.08             -- m: this near to shut, it latches ...
M.CATCH_S = 0.45             -- s: ... and if the game's own latch hasn't by then, from any distance up to
M.CATCH_M = 0.35             -- m
M.TOUCH_M = 0.05             -- m: nearer than this a latch's two halves are together
M.GIVE_UP_S = 2.6            -- s: no latch any more: held shut without it
M.HELD_M = 0.14              -- m: a sound one that is this far from shut by then isn't shut: something holds it up
M.AJAR = 0.12                -- rad: farther open than this it's open ...
M.AJAR_M = 0.2               -- m: ... or so far from its latch
M.TIED = 0.45                -- rad: ... one that's held shut without a latch, bent as it is: than this
M.LATE_S = 1.9               -- s: a bent lid that's told to shut and still isn't (its own metal in its way): it's taken there, ...
M.HOME_S, M.HOME_RADS = 0.35, 1.2   -- ... in so long at least, and no faster than so many rad/s
M.AGAIN_S = 8                -- s: a bent one told to a second time within this is taken there at once
M.JAM_S, M.JAM = 1.5, 0.30   -- s: a bent one that's told to open and is still in its frame by then is wrenched out of it, rad: so far
M.BENT, M.BENT_BY = 3, 0.012 -- so many joints of its metal, its hinge and what its latch sits on, each longer or shorter by such a share than it was made (or broken): it is bent
M.STILL_S, M.STILL_MS = 0.25, 0.08  -- s it stands still on its way (slower than this, m/s): something holds it up
M.UNDER_WAY_S = 0.35         -- s it may take to get going
M.BACK = 0.15                -- m a sound one goes back from what holds it up
M.FREE_MS = 4                -- m/s: faster than this doors flap as they like (a bonnet and a boot stay as they are)
M.GONE = 0.15                -- of the beams that hold it to the car: fewer than this whole, and it is torn off
M.SLIDE_MS, M.RAILS_M = 1.2, 1.3   -- m/s a sliding door is pushed to, no faster; m from its latch: it has left its rails
M.SLIDE, M.SLIDE_OUT = 6, 2.5       -- m/s2: along its rails, backwards; and out of its hole at first (pushed round like a door it leaves them)
M.LOST_M = 4                 -- m from its latch: farther than any lid opens; it's off, whatever still hangs on it
M.LOOK_S = 0.25              -- s between looks at the latches

local lids = nil             -- { { id, kind, name, part, latches = { controllers }, pairs = { { its node, the car's, strength, lock, speed } }, nodes, tris, h1, h2 (its hinge's ends),
                             --     holds = { beams between it and the car }, off (torn off), sign, full, mode, want, t, i (the held error's sum), w (rad/s), a (angle), state, engine } }
local lookIn, watched, told = 0, false, nil
local hands = 0              -- s our hands are off it (hold)
local clock = 0              -- s
local touching = {}          -- node -> when it last touched something that isn't a car (a wall, the ground): kept only while a lid is on its way
local hears = nil            -- the game's own function that is told of it, while ours is in its place

local function name(cid) return v.data.nodes[cid] and v.data.nodes[cid].partOrigin or '' end
local function first(p) return obj:getOriginalNodePositionRelative(p) end

local function mean(list)
  local s = vec3(0, 0, 0)
  for _, n in ipairs(list) do s = s + first(n) end
  return s / math.max(1, #list)
end

-- The two ends of the edge of a lid farthest from its latch.
local function hinge(nodes, catch, centre)
  local u, far = (centre - catch):normalized(), -math.huge
  for _, n in ipairs(nodes) do far = math.max(far, (first(n) - catch):dot(u)) end
  for _, band in ipairs({ 0.10, 0.18, 0.30, 0.45 }) do
    local edge, best, a, b = {}, 0, nil, nil
    for _, n in ipairs(nodes) do if (first(n) - catch):dot(u) > far - band then edge[#edge + 1] = n end end
    for i = 1, #edge do
      for j = i + 1, #edge do
        local d = (first(edge[i]) - first(edge[j])):length()
        -- (across the way from the latch, not along it: a middle rib is no hinge)
        if d > best and math.abs((first(edge[i]) - first(edge[j])):dot(u)) < 0.5 * d then best, a, b = d, edge[i], edge[j] end
      end
    end
    if best > 0.35 then return a, b end
  end
end

-- The two of its nodes farthest apart that stiff beams hold to the car, away from the latch: where it really hangs, or nil.
local function hung(nodes, catch, centre)
  local own, n = {}, {}
  for _, x in ipairs(nodes) do own[x] = true end
  for _, b in pairs(v.data.beams) do
    if b.id1 and b.id2 and own[b.id1] ~= own[b.id2] and (b.beamType or 0) == 0 and (tonumber(b.beamSpring) or 0) >= M.HUNG and not b.wheelID then
      local x = own[b.id1] and b.id1 or b.id2
      n[x] = (n[x] or 0) + 1
    end
  end
  local list, u, best, a, b = {}, (centre - catch):normalized(), 0.35, nil, nil
  for x, k in pairs(n) do if k >= 3 and (first(x) - catch):dot(u) > 0.35 then list[#list + 1] = x end end
  table.sort(list)
  for i = 1, #list do
    for j = i + 1, #list do
      local d = first(list[i]) - first(list[j])
      if d:length() > best and math.abs(d:dot(u)) < 0.5 * d:length() then best, a, b = d:length(), list[i], list[j] end
    end
  end
  return a, b
end

local function offLine(p, a, b)                        -- (m from a point to the line through two others)
  local axis = (b - a):normalized()
  local d = p - a
  return (d - axis * d:dot(axis)):length()
end

local function kindOf(latch)
  local s = latch:lower()
  for _, k in ipairs(M.KINDS) do if s:find(k[1]) then return k end end
end

local NAMES = { F = 'Front', R = 'Back', L = 'left', X = 'right' }

local function learn()
  lids = {}
  -- how the car's nodes hang together: by whole beams (not by those that only push, nor by the ones that only stop a lid)
  local links, inPart = {}, {}
  for _, b in pairs(v.data.beams) do
    if b.id1 and b.id2 and b.id1 ~= b.id2 and (b.beamType or 0) ~= 7 and (b.beamType or 0) ~= 2 and not b.wheelID then
      links[b.id1], links[b.id2] = links[b.id1] or {}, links[b.id2] or {}
      table.insert(links[b.id1], b.id2)
      table.insert(links[b.id2], b.id1)
    end
  end
  for _, n in pairs(v.data.nodes) do
    inPart[name(n.cid)] = inPart[name(n.cid)] or {}
    table.insert(inPart[name(n.cid)], n.cid)
  end
  local function word(cid)
    local s = name(cid):lower():gsub('%f[%d]%d_?doors?', '')      -- ('quarterglass_2door' is no door)
    for _, k in ipairs({ 'door', 'hood', 'bonnet', 'lid', 'trunk', 'gate', 'hatch', 'canopy' }) do if s:find(k) then return k end end
  end
  local function lidlike(cid)                          -- ('body_hatch' is the body, 'quarterglass' stays where it is)
    local s = name(cid):lower()
    return not s:find('glass') and not s:find('body') and word(cid) or nil
  end
  -- (the nodes it hangs together with, of its own part; where that is next to nothing, some doors are their inner panel's, of those that go by the same
  -- word too. Not at once: two halves of a bonnet, a van's two back doors would be one)
  local function metal(from)
    local part, mine, glass = name(from), lidlike(from), false
    local function flood(far)
      local seen, list, i = { [from] = true }, { from }, 1
      while list[i] do
        for _, o in ipairs(links[list[i]] or {}) do
          if not seen[o] and (name(o) == part or (far and mine and (glass and word(o) or lidlike(o)) == mine)) then seen[o] = true list[#list + 1] = o end
        end
        i = i + 1
      end
      return list
    end
    local list = flood(false)
    if #list >= 4 then return list end
    list = flood(true)
    if #list < 4 then glass = true list = flood(true) end            -- (most of it said to be its window's)
    return list
  end
  -- (a door's post that goes by the door's name: it hangs on what is no door)
  local function outside(cid)
    local n = 0
    for _, o in ipairs(links[cid] or {}) do if word(o) ~= word(cid) then n = n + 1 end end
    return n
  end
  -- (glass, a door's inner panel: named after what they're on)
  local ON = { door = { 'door' }, tailgate = { 'gate', 'hatch' }, boot = { 'trunk', 'lid' }, bonnet = { 'hood' } }
  local isLid = {}
  local function namedFor(part, kind)
    local s = part:lower()
    if isLid[part] or s:find('quarter') or s:find('body') then return false end
    for _, w in ipairs(ON[kind] or {}) do if s:find(w) then return true end end
    return false
  end
  local byKey, left = {}, {}                           -- (left: latches of no lid found, a hook on a node or two)
  for _, c in ipairs(controller.getControllersByType and controller.getControllersByType('advancedCouplerControl') or {}) do
    local kind, d = kindOf(c.name or ''), v.data[c.name or '']
    if kind and type(d) == 'table' and type(d.couplerNodes) == 'table' then
      for _, p in ipairs(tableFromHeaderTable(d.couplerNodes)) do
        local a = beamstate.nodeNameMap[p.cid1]
        local b = beamstate.nodeNameMap[type(p.cid2) == 'table' and p.cid2[1] or p.cid2]
        if a and b then
          -- (which of the two is the lid's: by its part's name; both in one part, the post it catches on is a node or two; else the smaller)
          local ma, mb = metal(a), metal(b)
          local other
          local side = (c.name or ''):upper():match('_([LR])_')
          local function ofSide(n) return side ~= nil and name(n):upper():match('_([LR])$') == side end
          if name(a) == name(b) then other = #mb > #ma
          elseif word(a) and word(a) == word(b) and ofSide(a) ~= ofSide(b) then other = ofSide(b)      -- (one back door catches on the other)
          elseif word(a) and word(a) == word(b) and (name(a):find('glass') == nil) ~= (name(b):find('glass') == nil) and outside(a) ~= outside(b) then other = outside(b) < outside(a)
          elseif (lidlike(a) ~= nil) ~= (lidlike(b) ~= nil) then other = lidlike(b) ~= nil
          else other = #mb < #ma and #mb >= 4 end
          if other then a, b, ma = b, a, mb end
          table.sort(ma)
          local key = ma[1]
          local l = byKey[key]
          if not l and #ma >= 4 then
            l = { kind = kind[2], name = kind[3], part = name(a), own = ma, latches = {}, pairs = {}, full = kind[4], want = 0, i = 0, w = 0, a = 0, by = c.name }
            byKey[key] = l
            lids[#lids + 1] = l
          end
          if l then
            if l.latches[#l.latches] ~= c then l.latches[#l.latches + 1] = c end
            l.pairs[#l.pairs + 1] = { a, b, tonumber(p.autoCouplingStrength) or 30000, tonumber(p.autoCouplingLockRadius) or 0.005, tonumber(p.autoCouplingSpeed) or 0.2 }
          else left[#left + 1] = { a, b, c, p } end
        end
      end
    end
  end
  local all = {}
  for _, n in pairs(v.data.nodes) do all[#all + 1] = n.cid end
  local middle = mean(all)
  local engine = powertrain.getDevice('mainEngine')
  local block = engine and #(engine.engineBlockNodes or {}) > 0 and mean(engine.engineBlockNodes) or nil
  local nearest, over = 1.1, nil
  for _, l in ipairs(lids) do isLid[l.part] = true end
  for i = #lids, 1, -1 do
    local l = lids[i]
    local latch = {}
    for _, p in ipairs(l.pairs) do latch[#latch + 1] = p[1] end
    local centre, catch = mean(l.own), mean(latch)
    -- what hangs on it (glass, a mirror, a spoiler) goes with it; glass that reaches well past it, a hatch's, has the hinge
    local mine, plate = {}, {}
    l.nodes = {}
    for _, n in ipairs(l.own) do mine[n] = true l.nodes[#l.nodes + 1] = n plate[#plate + 1] = n end
    local u = (centre - catch):normalized()
    local function far(nodes) local x = -math.huge for _, n in ipairs(nodes) do x = math.max(x, (first(n) - catch):dot(u)) end return x end
    do
      for part, nodes in pairs(inPart) do
        if part ~= l.part and #nodes < 80 then
          local own, touches, off = {}, 0, 0
          for _, n in ipairs(nodes) do own[n] = true end
          for _, n in ipairs(nodes) do
            for _, o in ipairs(links[n] or {}) do if not own[o] then if mine[o] then touches = touches + 1 else off = off + 1 end end end
          end
          -- (glass that carries the hinge itself, a hatch's, hangs on the car as well: known by its part's name)
          if touches > 2 * off or (touches > 0 and namedFor(part, l.kind)) then
            local past = far(nodes) > far(l.own) + 0.25
            for _, n in ipairs(nodes) do
              l.nodes[#l.nodes + 1] = n
              if past then plate[#plate + 1] = n end
            end
          end
        end
      end
    end
    for _, list in ipairs({ plate, l.own, l.nodes }) do if not l.h1 then l.h1, l.h2 = hinge(list, catch, mean(list)) end end
    local a, b = hung(l.nodes, catch, centre)
    if a and (not l.h1 or math.min(offLine(first(a), first(l.h1), first(l.h2)), offLine(first(b), first(l.h1), first(l.h2))) > M.HINGE_M) then
      l.h1, l.h2, l.hung = a, b, true
    end
    if not l.h1 then table.remove(lids, i)
    else
      for _, n in ipairs(l.nodes) do mine[n] = true end
      for _, e in ipairs(left) do                      -- (one that catches on this lid's metal all the same)
        if mine[e[1]] ~= mine[e[2]] then
          local a, b = e[1], e[2]
          if mine[b] then a, b = b, a end
          l.latches[#l.latches + 1] = e[3]
          l.pairs[#l.pairs + 1] = { a, b, tonumber(e[4].autoCouplingStrength) or 30000, tonumber(e[4].autoCouplingLockRadius) or 0.005, tonumber(e[4].autoCouplingSpeed) or 0.2 }
        end
      end
      local a = first(l.h1)
      local axis = (first(l.h2) - a):normalized()
      local r = catch - a
      r = r - axis * r:dot(axis)
      l.slides = l.part:lower():find('slid') ~= nil
      l.left = centre.x > middle.x and 1 or -1
      l.sign = axis:cross(r):dot(centre - middle) >= 0 and 1 or -1
      l.turns = 0                                      -- (kg m2 round its hinge)
      for _, n in ipairs(l.nodes) do l.turns = l.turns + obj:getNodeMass(n) * offLine(first(n), a, first(l.h2)) ^ 2 end
      l.holds = {}
      for _, b in pairs(v.data.beams) do
        if b.id1 and b.id2 and mine[b.id1] ~= mine[b.id2] and (b.beamType or 0) ~= 7 and not b.wheelID then l.holds[#l.holds + 1] = b.cid end
      end
      -- (its metal, its hinge, what its latch sits on: is it bent?)
      local seat = {}
      for _, p in ipairs(l.pairs) do seat[p[2]] = true end
      l.metal = {}
      for _, b in pairs(v.data.beams) do
        if b.id1 and b.id2 and (b.beamType or 0) == 0 and not b.wheelID and (tonumber(b.beamPrecompression) or 1) == 1 and (tonumber(b.beamSpring) or 0) > 0
          and (mine[b.id1] or mine[b.id2] or seat[b.id1] or seat[b.id2]) then l.metal[#l.metal + 1] = b.cid end
      end
      l.tris = {}
      for _, k in pairs(v.data.triangles or {}) do
        if k.id1 and mine[k.id1] and mine[k.id2] and mine[k.id3] then
          l.tris[#l.tris + 1], l.tris[#l.tris + 2], l.tris[#l.tris + 3] = k.id1, k.id2, k.id3
        end
      end
      if l.kind == 'door' then
        local e, side = l.by:upper():match('_([FR])([LR])_')
        e, side = e or (((l.by .. l.part):lower():find('rear') or centre.y > middle.y + 0.7) and 'R' or 'F'), side or (centre.x > middle.x and 'L' or 'R')
        l.id, l.name = 'door_' .. e .. side, NAMES[e] .. ' ' .. (side == 'L' and NAMES.L or NAMES.X) .. ' door'
      elseif block then
        local d = centre - block
        d = math.sqrt(d.x * d.x + d.y * d.y)
        if l.by:lower():find('canopy') then d = d + 0.8 end      -- (what you sit under, not what the engine is under)
        if d < nearest then nearest, over = d, l end
      end
    end
  end
  -- (one latch that holds two pieces of one part, front and back: a van's side door, on rails)
  for i, l in ipairs(lids) do
    for j = 1, i - 1 do
      local o = lids[j]
      if o.part == l.part and o.latches[1] == l.latches[1] and l.kind == 'door' then o.slides, l.slides = true, true end
    end
  end
  -- (what hangs on another lid, a microcar's doors on its canopy: that one is held shut by their latches too)
  for _, l in ipairs(lids) do
    local mine = {}
    for _, n in ipairs(l.nodes) do mine[n] = true end
    for _, o in ipairs(lids) do
      if o ~= l then
        local k = 0
        for _, n in ipairs(o.nodes) do if not mine[n] then for _, x in ipairs(links[n] or {}) do if mine[x] then k = k + 1 end end end end
        if k >= 6 and #o.nodes < #l.nodes + 12 and l.kind ~= 'door' then l.rides = l.rides or {} table.insert(l.rides, o) end
      end
    end
  end
  if over then
    over.engine = true
    if over.kind ~= 'tailgate' then over.kind, over.name = 'bonnet', 'Bonnet' end
    for _, l in ipairs(lids) do if l ~= over and l.kind == 'bonnet' and over.kind == 'bonnet' then l.kind, l.name = 'boot', 'Front lid' end end
  end
  -- (an id of its own for each)
  local had = {}
  if over then over.id = over.kind had[over.id] = true end
  for _, l in ipairs(lids) do
    if l ~= over then
      l.id = l.id or l.kind
      while had[l.id] do l.id = l.id .. '2' end
      had[l.id] = true
    end
  end
end

------------------------------------------------------------------------------------------
-- one lid now

local function pos(n) return obj:getNodePosition(n) end

-- Its angle (rad, 0: shut), its hinge: a point and the axis (it opens round +axis).
local function angle(l)
  local a = pos(l.h1)
  local axis = (pos(l.h2) - a):normalized() * l.sign
  local r, s = vec3(0, 0, 0), vec3(0, 0, 0)
  for _, p in ipairs(l.pairs) do r, s = r + pos(p[1]) - a, s + pos(p[2]) - a end
  r, s = r - axis * r:dot(axis), s - axis * s:dot(axis)
  return math.atan2(axis:dot(s:cross(r)), s:dot(r)), a, axis
end

-- Caught: a latch says so and its two halves are together. (The workshop's obj:commitLoad opens them all and tells no latch: they go on saying 'attached'.)
local function latched(l)
  if l.tied then return true end
  local says = false
  for _, c in ipairs(l.latches) do says = says or c.getGroupState() == 'attached' end
  if not says then return false end
  for _, p in ipairs(l.pairs) do if obj:nodeLength(p[1], p[2]) < M.TOUCH_M then return true end end
  return false
end

-- A latch that says it holds with its halves apart (the workshop made the car anew round an open door) is told that it doesn't: it would never catch again.
local function honest(l)
  if l.tied then return end
  for _, p in ipairs(l.pairs) do if obj:nodeLength(p[1], p[2]) < M.TOUCH_M then return end end
  for _, c in ipairs(l.latches) do
    if c.getGroupState() == 'attached' then
      for _, p in ipairs(l.pairs) do
        for i = 1, 2 do
          obj:detachCoupler(p[i], 0)
          if c.onCouplerDetached then c.onCouplerDetached(p[i], obj:getId(), p[3 - i], 0) end
        end
      end
    end
  end
end

local function look(l)                                 -- (torn off?)
  local whole = 0
  for _, b in ipairs(l.holds) do if not obj:beamIsBroken(b) then whole = whole + 1 end end
  l.off = l.lost or #l.holds > 0 and whole < M.GONE * #l.holds or obj:nodeLength(l.pairs[1][1], l.pairs[1][2]) > M.LOST_M
end
local function gone(l) return l.off == true or l.out == true end

-- Is its metal bent?
local function bent(l)
  local n = 0
  for _, b in ipairs(l.metal or {}) do
    if obj:beamIsBroken(b) then n = n + 1
    else
      local made = obj:getBeamRefLength(b)
      if made > 0.01 and math.abs(obj:getBeamRestLength(b) / made - 1) > M.BENT_BY then n = n + 1 end
    end
    if n >= M.BENT then return true end
  end
  return false
end
M._bent = bent

-- What the car touches now: { [vehicle id] = true } (other cars, things, you).
local function touched()
  local ids, out = {}, {}
  if obj.getObjectCollisionIds then obj:getObjectCollisionIds(ids) end
  for k, x in pairs(ids) do out[(x == 1 or x == true) and k ~= 1 and k or x] = true end
  return out
end

-- Something that isn't the car itself is at the lid: a thing, a car or you it didn't touch when it set off, or a wall at its metal. Returns their ids, or true, or nil.
local function met(l)
  local who
  for id in pairs(touched()) do if not (l.had or {})[id] then who = who or {} who[#who + 1] = id end end
  if who then return who end
  for _, n in ipairs(l.nodes) do if touching[n] and clock - touching[n] < 0.12 then return true end end
end

-- The game tells of each touch of a node (main.lua's onNodeCollision): ours listens as long as a lid is on its way.
local function listen(on)
  local p = rawget(_G, 'particlefilter')
  if on and not hears and p and p.nodeCollision then
    hears = p.nodeCollision
    p.nodeCollision = function(c) touching[c.id1] = clock return hears(c) end
  elseif not on and hears then
    p.nodeCollision, hears, touching = hears, nil, {}
  end
end

-- (the metal says it, not the latch: one that stands off is open, whatever its latch believes)
local function stateOf(l)
  if gone(l) then return 'gone' end
  if l.mode == 'ajar' then return 'shut' end
  local a, off = math.abs((angle(l))), 0
  for _, p in ipairs(l.pairs) do off = math.max(off, obj:nodeLength(p[1], p[2])) end
  if off > M.AJAR_M and (l.slides or not l.tied) then return 'open' end      -- (a sliding door has no angle)
  if a < M.AJAR then return l.mode == 'open' and l.t < 1 and 'open' or 'shut' end
  return l.tied and a < M.TIED and 'shut' or 'open'
end

local function letGo(l)
  l.tied = nil
  for _, c in ipairs(l.latches) do if c.getGroupState() == 'attached' then c.detachGroup() end end
  -- (one still being drawn together, or held by us from farther off than its latch would: that goes too)
  for _, p in ipairs(l.pairs) do obj:detachCoupler(p[1], 0) obj:detachCoupler(p[2], 0) end
end

local function catch(l, hard)
  for _, c in ipairs(l.latches) do if c.getGroupState() ~= 'attached' and c.tryAttachGroupImpulse then c.tryAttachGroupImpulse() end end
  if not hard then return end
  for _, p in ipairs(l.pairs) do
    if obj:nodeLength(p[1], p[2]) < M.CATCH_M then obj:attachLocalCoupler(p[1], p[2], p[3], M.CATCH_M, p[4], p[5], true) end
  end
end

-- It's moved round its hinge by so much, and along (a sliding door), at once, whatever is in its way: for one that nothing else will shut.
local function swing(l, by, along)
  local _, base, axis = angle(l)
  local c, s = math.cos(by), math.sin(by)
  for _, n in ipairs(l.nodes) do
    local r = pos(n) - base
    obj:setNodePosition(n, base + r * c + axis:cross(r) * s + axis * (axis:dot(r) * (1 - c)) + (along or vec3(0, 0, 0)))
  end
end

local function gap(l)                                  -- (from its latch to the car's half of it, m)
  local d = vec3(0, 0, 0)
  for _, p in ipairs(l.pairs) do d = d + pos(p[2]) - pos(p[1]) end
  return d / #l.pairs
end

-- What holds it open: a push on each of its nodes, round the hinge, and its weight taken.
local function turn(l, dt, a, w, most)
  local err = l.want - a
  l.i = math.max(-0.5, math.min(0.5, l.i + err * dt))
  local by = math.max(0.05, l.turns or 1)
  local pull = math.max(M.PULL, M.HAND / by)
  local k = math.max(-pull, math.min(most and math.max(most, M.HAND_LEAN / by) or pull, M.KP * err - M.KD * w + M.KI * l.i))
  local up = vec3(0, 0, 9.81)
  local _, base, axis = angle(l)
  for _, n in ipairs(l.nodes) do obj:applyForceVectorTime(n, (axis:cross(pos(n) - base) * k + up) * obj:getNodeMass(n), dt) end
end

-- What shuts it: its latch drawn to where it catches, all its metal alike, on whatever way its hinge leaves it (many are no plain hinges). Returns m to go.
local function draw(l, dt, share)
  local d = vec3(0, 0, 0)
  for _, p in ipairs(l.pairs) do d = d + pos(p[2]) - pos(p[1]) end
  d = d / #l.pairs
  local far = d:length()
  local v0 = l.d and (d - l.d) / dt or vec3(0, 0, 0)     -- (how fast it comes nearer, turned round)
  l.d = d
  if far < 1e-4 then return 0 end
  l.d0 = l.d0 or far
  local way = d / far
  local want = l.d0 * (1 - math.min(1, share))
  local pull = M.DRAW * (1 + (M.HEAVE - 1) * math.max(0, math.min(1, l.t - M.SWING_S)))
  local k = math.min(pull, math.max(0, M.KP * (far - want) + (share < 1 and M.KD * l.d0 / M.SWING_S or 0)))
  local acc = way * k + v0 * M.KD
  if acc:length() > pull then acc = acc:normalized() * pull end
  for _, n in ipairs(l.nodes) do obj:applyForceVectorTime(n, acc * obj:getNodeMass(n), dt) end
  return far
end

-- What opens a door on rails: backwards, a little outwards till it's out of its hole.
local function slide(l, dt, far)
  local back, up = -obj:getDirectionVector(), obj:getDirectionVectorUp()
  local push = back * M.SLIDE
  if far < 0.15 then push = push + back:cross(up) * (M.SLIDE_OUT * (l.left or 1)) end
  for _, n in ipairs(l.nodes) do obj:applyForceVectorTime(n, push * obj:getNodeMass(n), dt) end
end

-- One that's off the car and only out of sight: it swings shut as any does, and is held there, by no latch, so without a sound. (Its own latch may still hold it, and the lever inside let go of it.
-- Put home in one step an open door tore 70 joints round it, a tail light's among them.)
local function keepShut(l, dt)
  if l.off or latched(l) then return end
  l.t = (l.t or 0) + dt
  if l.d and l.t > M.SWING_S and gap(l):length() > M.CATCH_M then l.t, l.d, l.d0 = 0, nil, nil end      -- (let go of again, by the lever inside: from where it is now)
  draw(l, dt, l.t / M.SWING_S)
end

-- A sound one that something holds up: it goes back a little and stays there, and the game's side says what it is. (shut0: it wasn't out of its frame yet: it falls shut again.)
local tell
local function heldUp(l, a, who)
  l.most = l.most or l.full
  local far = gap(l):length()
  l.mode, l.t, l.i, l.from, l.told, l.d, l.d0, l.home = 'open', 0, 0, a, nil, nil, nil, nil
  l.full = math.min(l.most, math.max(M.AJAR + 0.02, a * (far + M.BACK) / math.max(0.05, far)))      -- (so many m at its latch)
  l.shut0, l.still, l.back = false, 0, true
  tell(false, l, type(who) == 'table' and who or nil)
end

local function step(l, dt)
  if gone(l) then l.mode = nil return end
  local a = angle(l)
  local w = (a - l.a) / dt
  l.w, l.a = l.w + (w - l.w) * math.min(1, dt * 30), a
  l.t = l.t + dt
  if l.mode == 'open' then
    if l.t < 1.5 and l.t > 0.12 and latched(l) and a < M.AJAR then letGo(l) end      -- (it fell back and caught again)
    if l.kind == 'door' and obj:getGroundSpeed() > M.FREE_MS then l.mode = nil return end
    local to = l.full * math.min(1, l.t / M.SWING_S)
    l.want = math.max(l.from or 0, to)
    -- (its own stop came first, or you stand in its way: leaned on gently, so that it goes on when you step aside)
    if l.t > M.SWING_S + 0.4 then l.want, l.i = l.full, 0 end
    -- (a sound one that meets something is leaned on it gently at once; one that hasn't left its frame falls shut again)
    l.still = l.t > M.UNDER_WAY_S and math.abs(l.w) < 0.1 and a < l.full - 0.1 and (l.still or 0) + dt or 0
    local meets = not l.bent and not l.slides and l.still > M.STILL_S and met(l) or nil
    if l.shut0 and l.t > M.JAM_S and l.t < M.JAM_S + 0.5 and a < M.JAM and l.full > M.JAM + 0.1 and not l.slides then
      if l.bent then swing(l, math.min(M.JAM - a, M.JAM * dt / 0.25))
      elseif a < M.AJAR then
        l.shut0 = false
        M.use(l.id, false, true)
        tell(false, l, type(meets) == 'table' and meets or nil)
        return
      end
    end
    -- (a van's side door goes along, not round: no angle to stop it by, so its way is watched; off its rails it's let go)
    local far = gap(l):length()
    local v = l.far and (far - l.far) / dt or 0
    l.far = far
    if l.slides and far > M.RAILS_M then l.mode, l.lost, l.off = nil, true, true return end
    if l.slides then
      if v < M.SLIDE_MS then slide(l, dt, far) end
    else
      turn(l, dt, a, l.w, (meets or l.t > M.SWING_S + 0.4) and a < l.full - 0.04 and M.LEAN or nil)
    end
  elseif l.mode == 'ajar' then                         -- (tied down over what stands up out of the boot)
    if latched(l) then letGo(l) end
    l.want = l.from + (l.prop - l.from) * math.min(1, l.t / M.SWING_S)
    turn(l, dt, a, l.w)
  elseif l.mode == 'shut' then
    local far = draw(l, dt, l.t / M.SWING_S)
    l.still = l.t > M.UNDER_WAY_S and far > M.CLOSE_M and l.far and (l.far - far) / dt < M.STILL_MS and (l.still or 0) + dt or 0
    l.far = far
    -- (held up, and not by its own metal. A door goes by itself: one that stands still far from shut has met something; a lid may hang on struts that want a hard pull)
    if l.still > M.STILL_S and not l.home and not l.slides then
      local who = met(l)
      if who or not l.bent and l.kind == 'door' and far > M.CATCH_M then return heldUp(l, a, who) end
    end
    if (far < M.CLOSE_M and l.t > 0.2) or (far < M.CATCH_M and l.t > M.SWING_S + 0.6) then
      l.near0 = (l.near0 or 0) + dt
      if not l.tried then l.tried = true catch(l) end
      if l.near0 > M.CATCH_S and not l.hard and not latched(l) then l.hard = true catch(l, true) end
    end
    if latched(l) then
      l.mode, l.shutAt, l.told = nil, clock, nil       -- (it shut: the next time is a first time again, not 'told to a second time'; else it was slammed home, sound as it was)
      for _, o in ipairs(l.rides or {}) do M.use(o.id, false, true) end
    elseif l.t > M.GIVE_UP_S and far > M.HELD_M and not l.bent and not l.slides then       -- (near its latch and no nearer: it lies on something, pressed so slowly that it never stood still)
      letGo(l)
      return heldUp(l, a, met(l))
    elseif l.t > M.GIVE_UP_S and far < M.CATCH_M then l.mode, l.tied = 'tied', true
    elseif l.t > M.GIVE_UP_S and not l.bent and not l.slides then return heldUp(l, a, met(l))
    elseif l.t > M.LATE_S and l.bent and not l.home and not l.slides then      -- (one on rails, pressed into its bent hole, would fly off them the next time)
      log('I', 'bfishLids', string.format('%s does not shut by itself: %.2f m to go, %.2f rad; taken home', l.id, far, a))
      l.home, l.wasHome = math.max(M.HOME_S, math.abs(a) / M.HOME_RADS), true
    end
    if l.home and l.mode == 'shut' then
      local k = math.min(1, dt / math.max(dt, l.home))
      local d = gap(l)
      swing(l, -a * k, l.kind == 'door' and math.abs(a) < M.AJAR and d:length() > M.AJAR_M and d * k or nil)
      l.home = l.home - dt
      if l.home <= 0 then
        for _, p in ipairs(l.pairs) do obj:attachLocalCoupler(p[1], p[2], p[3], M.CATCH_M, p[4], p[5], true) end
        l.home, l.mode, l.tied = nil, 'tied', true     -- (and held there, however its latch stands to it now)
      end
    end
  elseif l.mode == 'tied' then
    draw(l, dt, 1)
    if l.bent and l.t > M.LATE_S + 1 and math.abs(a) > M.AJAR and math.abs(a) < 0.6 and obj:getGroundSpeed() < 1 then swing(l, -a * math.min(1, dt * 4)) end      -- (it springs back)
  end
end

------------------------------------------------------------------------------------------
-- what the game side asks

local function find(id)
  for _, l in ipairs(lids or {}) do if l.id == id or l.part == id then return l end end
end

function M.state(id)
  local l = find(id)
  return l and stateOf(l) or nil
end

function M.engine()
  for _, l in ipairs(lids or {}) do if l.engine then return stateOf(l), l.id end end
end

-- all: with their triangles; held: a lid something holds up, who: { vehicle ids } (nil: a wall, or nobody knows).
function tell(all, held, who)
  local out = {}
  for _, l in ipairs(lids) do
    l.state = stateOf(l)
    out[#out + 1] = string.format('{id=%q,kind=%q,name=%q,state=%q,engine=%s,tied=%s,ajar=%s%s}', l.id, l.kind, l.name, l.state, tostring(l.engine == true), tostring(l.tied == true),
      tostring(l.mode == 'ajar'), all and string.format(',hinge={%d,%d},tris={%s}', l.h1, l.h2, table.concat(l.tris, ',')) or '')
  end
  obj:queueGameEngineLua(string.format("if beamngFishing_core and beamngFishing_core.tripSays then beamngFishing_core.tripSays('fluids',%d,{lids={%s}%s}) end", obj:getId(), table.concat(out, ','),
    held and string.format(',held={id=%q,who={%s}}', held.id, table.concat(who or {}, ',')) or ''))
end

function M.use(id, open, quiet)
  local l = find(id)
  if not l or gone(l) then return end
  local a = angle(l)
  if open == nil then open = stateOf(l) == 'shut' end
  l.t, l.i, l.a, l.w, l.from = 0, 0, a, 0, math.max(0, a)
  l.far, l.kept = nil, nil
  l.tried, l.hard, l.near0, l.d, l.d0, l.home, l.wasHome = nil, nil, nil, nil, nil, nil, nil
  l.shutAt, l.redone, l.still, l.back = nil, nil, 0, nil
  l.bent, l.had = bent(l), touched()
  if open then
    l.told = nil
    l.full = l.most or l.full
    l.shut0 = a < M.JAM                                 -- (it was in its frame: bent, it may stick there)
    letGo(l)
    for _, o in ipairs(l.rides or {}) do letGo(o) o.mode = nil end
    l.mode = 'open'
    if l.kind ~= 'door' and not quiet then sounds.playSoundOnceFollowNode('event:>Vehicle>Latches>Hood>90s_03_open_lever', l.h1, 0.4) end
  else
    honest(l)
    if l.prop then l.mode = 'ajar' tell() return end
    l.mode = 'shut'
    if l.bent and l.told and clock - l.told < M.AGAIN_S and stateOf(l) == 'open' and not l.slides then l.home, l.wasHome = math.max(M.HOME_S, math.abs(a) / M.HOME_RADS), true end
    l.told = clock
  end
  tell()
end

-- (one that stands open comes down on it when it's shut; one that's shut, or ajar, goes there now)
function M.prop(id, rad)
  local l = find(id)
  if not l or gone(l) then return end
  rad = tonumber(rad) or 0
  local had = l.prop
  l.prop = rad > 0.03 and math.min(rad, l.most or l.full) or nil
  -- (stood open when we came to this car anew, over what holds it up: that's ajar, not open. A hatch's own struts have pushed it on by then)
  local on = l.prop and l.kept and math.abs((angle(l))) > l.prop - M.ON_IT
  if on or (l.prop or had) and l.mode ~= 'open' and stateOf(l) == 'shut' then M.use(id, false) end
end

-- (standing off, or on its way open: it's to shut; shut: to open. All its latches, the lever inside for a bonnet as well)
function M.handled(latch)
  for _, l in ipairs(lids or {}) do
    for _, c in ipairs(l.latches) do
      if c.name == latch then M.use(l.id, l.mode ~= 'open' and stateOf(l) == 'shut', true) return end
    end
  end
end

function M.hold(s) hands = math.max(hands, tonumber(s) or 1) end

function M.out(mine)
  for _, l in ipairs(lids or {}) do
    if not l.out and mine(l.own[1]) then
      l.out, l.mode, l.tied, l.t, l.d, l.d0 = true, nil, nil, 0, nil, nil
      honest(l)
    end
  end
  if watched then tell() end
end

function M.watch(on)
  watched = on
  if on then tell(true) end
end

-- One that stands open and nobody holds (a wreck's bonnet, a door left open as the workshop made the car anew, one that swung as you drove): held as it is.
local function keepOpen(l)
  if l.mode or gone(l) or (l.kind == 'door' and obj:getGroundSpeed() > 0.5) then return end
  local a = angle(l)
  if a > 0.25 and not latched(l) then
    l.most = l.most or l.full
    if l.prop and a > l.prop - M.ON_IT then return M.use(l.id, false) end      -- (it lies on what stands up out of the boot)
    l.mode, l.t, l.from, l.full, l.a, l.w, l.i, l.kept = 'open', 10, 0, math.min(a, 1.5), a, 0, 0, true
  end
end

function M.updateGFX(dt)
  if dt <= 0 or not lids then return end
  clock = clock + dt
  if hands > 0 then hands = hands - dt return end
  local busy = false
  for i = 1, #lids do local l = lids[i] busy = busy or not l.out and (l.mode == 'shut' or l.mode == 'open' and l.t < M.SWING_S + 1) end
  listen(busy)
  for i = 1, #lids do if lids[i].out then keepShut(lids[i], dt) elseif lids[i].mode then step(lids[i], dt) end end
  lookIn = lookIn - dt
  if lookIn <= 0 then
    lookIn = M.LOOK_S
    local s = {}
    for _, l in ipairs(lids) do
      look(l)
      if not gone(l) and not l.mode then
        honest(l)
        -- (shut a moment ago and it comes open: its latch hadn't caught)
        if l.shutAt and clock - l.shutAt < 3 and not latched(l) then
          local n = (l.redone or 0) + 1
          M.use(l.id, false, true)
          l.redone = n
          if n > 2 then l.mode, l.tied = 'tied', true end      -- (its latch won't have it: held)
        end
      end
      keepOpen(l)
    end
    for i, l in ipairs(lids) do s[i] = stateOf(l) .. tostring(l.tied) .. tostring(l.mode == 'ajar') end
    s = table.concat(s, ' ')
    if s ~= told then told = s if watched then tell() end end
  end
end

local function begin()
  local ok, err = pcall(learn)
  if not ok then
    log('E', 'bfishLids', tostring(err))
    lids = {}
    return
  end
  told, lookIn = nil, 0.6
  if bfishShop and bfishShop.lidOff then M.out(bfishShop.lidOff) end
end

function M.onExtensionUnloaded() listen(false) end
function M.onReset() listen(false) begin() if watched then tell(true) end end
M.onExtensionLoaded = begin
M._lids = function() return lids end                  -- (tests)
M._angle = angle

return M
