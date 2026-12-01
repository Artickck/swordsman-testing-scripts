-- Visual-only hit-stop: slows the action tracks of the given models on this client. Server timing is untouched.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)

local HitStop = {}
local frozen: { [AnimationTrack]: { Speed: number, Set: number, Until: number } } = {}

local function freeze(model: Model, untilTime: number)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then return end
	for _, track in animator:GetPlayingAnimationTracks() do
		local priority = track.Priority
		if priority ~= Enum.AnimationPriority.Core and priority.Value >= Config.HitStop.MinPriority.Value then
			local entry = frozen[track]
			if entry then
				-- Overlapping hit-stop: extend, keeping the speed saved before the first freeze.
				entry.Until = math.max(entry.Until, untilTime)
			else
				local speed = track.Speed
				local set = speed * Config.HitStop.Speed
				frozen[track] = { Speed = speed, Set = set, Until = untilTime }
				track:AdjustSpeed(set)
			end
		end
	end
end

function HitStop.Apply(models: { Model? }, duration: number)
	if not Config.Enabled.HitStop or duration <= 0 then return end
	local untilTime = os.clock() + math.min(duration, Config.HitStop.Max)
	for _, model in models do
		if model then freeze(model, untilTime) end
	end
end

RunService.Heartbeat:Connect(function()
	if not next(frozen) then return end
	local now = os.clock()
	for track, entry in frozen do
		if not track.IsPlaying then
			frozen[track] = nil -- stopped: its next Play sets its own speed
		elseif now >= entry.Until then
			frozen[track] = nil
			-- Only restore if nothing else re-timed the track while it was frozen.
			if math.abs(track.Speed - entry.Set) < 1e-4 then track:AdjustSpeed(entry.Speed) end
		end
	end
end)

return HitStop
