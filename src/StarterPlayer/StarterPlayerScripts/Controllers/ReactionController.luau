local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.ReactionConfig)

-- Greybox placeholder: leans/drops the whole body on the Root joint from the server's
-- "Reaction"/"ReactionStart" attributes (local only). Real hit-reaction animations replace this in 08.
local DEATH_FADE = 0.25

local ReactionController = {}
local AnimationController
local tracked: { [Model]: { Joint: AnimationConstraint, Source: CFrame, Written: CFrame?, Direction: Vector3, Pose: CFrame, DeathFrom: CFrame? } } = {}

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

local function amountAt(reaction, t: number): (number, number)
	if reaction.Fall then
		local downEnd = reaction.Duration - reaction.GetUp
		local a = if t < reaction.Fall then (t / reaction.Fall) ^ 2 elseif t < downEnd then 1 else 1 - smooth((t - downEnd) / reaction.GetUp)
		return 90 * a, reaction.Drop * a
	end
	local a = if t < reaction.Peak then 1 - (1 - t / reaction.Peak) ^ 2 else 1 - smooth((t - reaction.Peak) / (reaction.Duration - reaction.Peak))
	return reaction.Tilt * a, 0
end

local function poseFor(model: Model, entry, root: BasePart): CFrame?
	local name = model:GetAttribute("Reaction")
	local t = workspace:GetServerTimeNow() - (model:GetAttribute("ReactionStart") or 0)
	if name == "Death" then
		entry.DeathFrom = entry.DeathFrom or entry.Pose
		return t < DEATH_FADE and entry.DeathFrom:Lerp(CFrame.identity, smooth(t / DEATH_FADE)) or nil
	end
	local reaction = Config.Reactions[name]
	if not reaction or t >= reaction.Duration then return nil end
	local angle, drop = amountAt(reaction, t)
	local dir = root.CFrame:VectorToObjectSpace(entry.Direction) * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.01 then dir = Vector3.new(0, 0, 1) end
	return CFrame.new(0, -drop, 0) * CFrame.fromAxisAngle(Vector3.yAxis:Cross(dir.Unit), math.rad(angle))
end

local function step()
	for model, entry in tracked do
		local root = model:FindFirstChild("HumanoidRootPart")
		local own = model == Players.LocalPlayer.Character
		if not root or not entry.Joint.Parent then
			tracked[model] = nil
			if own then AnimationController.SetRootOffset("Reaction", nil) end
			continue
		end
		if own then
			-- AnimationController owns the local character's Root joint: hand it the pose instead of writing it.
			local pose = poseFor(model, entry, root)
			entry.Pose = pose or entry.Pose
			AnimationController.SetRootOffset("Reaction", pose)
			if not pose then tracked[model] = nil end
			continue
		end
		local transform = entry.Joint.Transform
		if not (entry.Written and transform:FuzzyEq(entry.Written, 1e-3)) then
			entry.Source = transform
		end
		local pose = poseFor(model, entry, root)
		if not pose then
			entry.Joint.Transform = entry.Source
			tracked[model] = nil
			continue
		end
		entry.Pose = pose
		entry.Written = pose * entry.Source
		entry.Joint.Transform = entry.Written
	end
end

local function onHit(_, target: Model, info)
	if typeof(target) ~= "Instance" or not info.Direction then return end
	local entry = tracked[target]
	if entry then
		entry.Direction = info.Direction
		entry.DeathFrom = nil
		return
	end
	local torso = target:FindFirstChild("LowerTorso")
	local joint = torso and torso:FindFirstChild("Root")
	if joint then
		tracked[target] = { Joint = joint, Source = joint.Transform, Direction = info.Direction, Pose = CFrame.identity }
	end
end

function ReactionController.Init(controllers)
	AnimationController = controllers.AnimationController
end

function ReactionController.Start()
	Net.Event.OnClientEvent:Connect(function(event, ...)
		if event == "Hit" then onHit(...) end
	end)
	RunService.PreSimulation:Connect(step)
end

return ReactionController
