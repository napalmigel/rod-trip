-- The sounds: the game's own UI events for the money and the chimes, ours (art/sound/beamngFishing, made by
-- tools/make_sounds.py) for the water and the reel. Every call is guarded: a sound that can't play is skipped.
local M = {}

M.DIR = '/art/sound/beamngFishing/'
M.enabled = true

-- name -> { file (ours) or event (the game's), volume }
M.SOUNDS = {
  cast    = { file = 'whoosh', volume = 0.7 },
  plop    = { file = 'plop', volume = 0.9 },
  nibble  = { file = 'blip', volume = 0.6 },
  bite    = { file = 'splash', volume = 0.8 },
  biteCue = { event = 'event:UI_Checkpoint', volume = 0.8 },
  splash  = { file = 'splash', volume = 1.0 },
  click   = { file = 'click', volume = 0.5 },
  snap    = { file = 'snap', volume = 1.0 },
  flap    = { file = 'flap', volume = 0.7 },
  bell    = { file = 'bell', volume = 0.9 },          -- the bite bell on a rod in its rest
  dig     = { file = 'dig', volume = 0.7 },           -- hands scraping soil (digging for worms)
  thud    = { file = 'thud', volume = 0.7 },          -- a thing set down in a car or a boat
  goal    = { file = 'goal', volume = 0.7 },          -- a goal reached
  match   = { file = 'match', volume = 0.8 },         -- the camp (campsite.lua)
  zip     = { file = 'zipper', volume = 0.7 },
  creak   = { file = 'creak', volume = 0.7 },
  munch   = { file = 'munch', volume = 0.8 },
  catch   = { event = 'event:>UI>Career>Drift_Combo_5x', volume = 0.8 },
  gold    = { event = 'event:>UI>Career>Buy_02', volume = 1.0 },
  sell    = { event = 'event:>UI>Career>Buy_01', volume = 0.9 },
  open    = { event = 'event:>UI>Missions>Info_Open', volume = 0.7 },
  tick    = { event = 'event:>UI>Main>Click_Tonal_01', volume = 0.6 },
  fail    = { event = 'event:>UI>Main>Click_Tonal_02', volume = 0.7 },
}

local fileWorks = nil           -- Engine.Audio.playOnce with a file: nil until tried, then true / false

-- Our sounds' SFXProfiles (bfish_<file>: tools/make_sounds.py writes them), loaded with the art at startup; again
-- here if the mod was mounted after that.
M.DATABLOCKS = M.DIR .. 'beamngFishing.datablocks.json'
local profilesChecked = false
local function ensureProfiles()
  if profilesChecked then return end
  profilesChecked = true
  if scenetree.findObject and not scenetree.findObject('bfish_plop') and loadJsonMaterialsFile then
    pcall(loadJsonMaterialsFile, M.DATABLOCKS)
  end
end

-- An SFXEmitter that plays one of our profiles once (as BeamNG.Earth plays its rain: the track names the profile),
-- deleted a few seconds later.
local emitters = {}
local function emitterPlay(file, volume, pitch)
  ensureProfiles()
  local e = createObject and createObject('SFXEmitter')
  if not e then return false end
  e:setField('track', 0, 'bfish_' .. file)
  e:setField('is3D', 0, '0')
  e:setField('isLooping', 0, '0')
  e.canSave = false
  e:registerObject('')
  if e.setVolumePitchCT then e:setVolumePitchCT(volume or 1, pitch or 1, 0, 0) end
  if e.play then e:play() end
  emitters[#emitters + 1] = { id = e:getId(), t = 4 }
  return true
end

function M.play(name, volume, pitch)
  if not M.enabled then return end
  local s = M.SOUNDS[name]
  if not s then return end
  volume = (volume or 1) * (s.volume or 1)
  local audio = Engine and Engine.Audio
  if s.event then
    if audio and audio.playOnce then pcall(audio.playOnce, 'AudioGui', s.event, { volume = volume, pitch = pitch or 1 }) end
    return
  end
  local path = M.DIR .. s.file .. '.wav'
  if fileWorks ~= false and audio and audio.playOnce then
    local ok, res = pcall(audio.playOnce, 'AudioGui', path, { volume = volume, pitch = pitch or 1 })
    if fileWorks == nil then fileWorks = ok and res ~= nil end
    if fileWorks then return end
  end
  pcall(emitterPlay, s.file, volume, pitch)
end

-- Loops, and calls from a place in the world: sfx.loop(key, file, o) every frame it should be heard (o: pos (nil: all
-- round you), volume, pitch, ref: m to where it's at its full, max: m it's heard); left out a frame, it fades and stops.
-- On the game's Environment volume (o.near: on the Effects one, a thing in your hands).
local loops = {}                -- key -> { id, file, volume, want, pitch }
M.LOOP_FADE = 3                 -- 1/s
function M.loop(key, file, o)
  if not M.enabled then return end
  local l = loops[key]
  if l and l.file ~= file then l.want = 0 key = key .. '~' .. file l = loops[key] end
  if not l then
    if not createObject then return end
    local ok, id = pcall(function()
      local e = createObject('SFXEmitter')
      if rawget(_G, 'Sim') and Sim.upcast then e = Sim.upcast(e) or e end
      e:setTransform(MatrixF(true))
      e:setField('fileName', 0, M.DIR .. file .. '.wav')
      e:setField('is3D', 0, o.pos and '1' or '0')
      e:setField('isLooping', 0, o.once and '0' or '1')
      e:setField('volume', 0, '0')
      if o.pos then
        e:setField('referenceDistance', 0, tostring(o.ref or 2))
        e:setField('maxDistance', 0, tostring(o.max or 60))
      end
      e:setField('description', 0, o.near and 'AudioEffects' or 'AudioEnvironment')
      e:setField('sourceGroup', 0, o.near and 'AudioChannelEffects' or 'AudioChannelEnvironment')
      e.canSave = false
      e:registerObject('')
      if o.pos then e:setPosition(o.pos) end
      e:play()
      return e:getId()
    end)
    if not ok or not id then return end
    l = { id = id, file = file, volume = o.once and (o.volume or 1) or 0 }
    loops[key] = l
  end
  l.want, l.pitch, l.pos, l.asked = o.volume or 1, o.pitch or 1, o.pos, true
  l.quick = o.near
end

-- A call once from a place: an owl, a loon, a frog (secs: how long it is).
local calls = 0
function M.call(file, pos, volume, pitch, ref, max, secs)
  calls = (calls + 1) % 1000
  local key = 'call' .. calls
  M.loop(key, file, { pos = pos, volume = volume, pitch = pitch, ref = ref, max = max, once = true })
  if loops[key] then loops[key].left = secs or 4 end
end

local function updateLoops(dt)
  for key, l in pairs(loops) do
    local e = scenetree.findObjectById and scenetree.findObjectById(l.id)
    if l.left then l.left = l.left - dt
    elseif not l.asked then l.want = 0 end
    l.asked = false
    local k = l.left and 1 or math.min(1, dt * M.LOOP_FADE * (l.quick and 4 or 1))
    l.volume = l.volume + ((l.want or 0) - l.volume) * k
    if not e or not M.enabled or (l.left and l.left <= 0) or (not l.left and l.want == 0 and l.volume < 0.004) then
      if e then e:delete() end
      loops[key] = nil
    else
      pcall(function()
        if l.pos then e:setPosition(l.pos) end
        e:setVolumePitchCT(l.volume, l.pitch or 1, 0, 0)
      end)
    end
  end
end

-- The one-shot emitters deleted now (the level going, the mod unloading).
function M.clear()
  for _, l in pairs(loops) do
    local obj = scenetree.findObjectById(l.id)
    if obj then obj:delete() end
  end
  loops = {}
  for _, e in ipairs(emitters) do
    local obj = scenetree.findObjectById(e.id)
    if obj then obj:delete() end
  end
  emitters = {}
end

-- Every frame: the one-shot emitters deleted when done.
function M.update(dt)
  updateLoops(dt)
  for i = #emitters, 1, -1 do
    local e = emitters[i]
    e.t = e.t - dt
    if e.t <= 0 then
      local obj = scenetree.findObjectById(e.id)
      if obj then obj:delete() end
      table.remove(emitters, i)
    end
  end
end

return M
