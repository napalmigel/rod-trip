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

-- The one-shot emitters deleted now (the level going, the mod unloading).
function M.clear()
  for _, e in ipairs(emitters) do
    local obj = scenetree.findObjectById(e.id)
    if obj then obj:delete() end
  end
  emitters = {}
end

-- Every frame: the one-shot emitters deleted when done.
function M.update(dt)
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
