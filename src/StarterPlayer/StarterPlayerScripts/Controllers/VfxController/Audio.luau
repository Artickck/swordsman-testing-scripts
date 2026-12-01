local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)
local Pool = require(script.Parent.Pool)

local Audio = {}
local lastVariant = {}

-- def.Id: one id or a list of variants; a list never repeats the previous pick.
local function pickId(def): string
	local ids = def.Id
	if type(ids) == "string" then return ids end
	local i = math.random(#ids)
	if #ids > 1 and i == lastVariant[def] then i = i % #ids + 1 end
	lastVariant[def] = i
	return ids[i]
end

-- Pooled 3D voices: an Attachment in Terrain moved to the sound's position.
local function newVoice(): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "VfxVoice"
	local sound = Instance.new("Sound")
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance, sound.RollOffMaxDistance = Config.Sounds.RollOff[1], Config.Sounds.RollOff[2]
	sound.Parent = attachment
	attachment.Parent = workspace.Terrain
	return attachment
end

-- A separate set of voices, so frequent sounds (footsteps) never steal combat sounds' voices.
function Audio.Channel(size: number)
	local voice = Pool.Ring(size, newVoice)
	return function(def, position: Vector3, pitch: number?)
		if not Config.Enabled.Sounds or not def or def.Id == "" then return end
		local attachment = voice()
		attachment.WorldPosition = position
		local sound = attachment.Sound
		sound.SoundId = pickId(def)
		sound.Volume = def.Volume
		sound.PlaybackSpeed = (def.Pitch[1] + math.random() * (def.Pitch[2] - def.Pitch[1])) * (pitch or 1)
		sound.TimePosition = 0
		sound:Play()
	end
end

Audio.Play = Audio.Channel(Config.Caps.MaxSounds)

-- Preloads through Sound instances; bare id strings would be fetched as images.
function Audio.Preload()
	local sounds = {}
	local function collect(t)
		for _, v in t do
			if type(v) == "table" then
				if v.Id then
					for _, id in (if type(v.Id) == "table" then v.Id else { v.Id }) do
						if id ~= "" then
							local sound = Instance.new("Sound")
							sound.SoundId = id
							table.insert(sounds, sound)
						end
					end
				else
					collect(v)
				end
			end
		end
	end
	collect(Config.Sounds)
	collect(Config.Parry)
	for _, ids in Config.Footsteps.Materials do
		for _, id in ids do
			local sound = Instance.new("Sound")
			sound.SoundId = id
			table.insert(sounds, sound)
		end
	end
	ContentProvider:PreloadAsync(sounds)
	for _, sound in sounds do sound:Destroy() end
end

return Audio
