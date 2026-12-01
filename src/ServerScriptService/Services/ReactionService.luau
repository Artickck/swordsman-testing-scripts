local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.ReactionConfig)

-- Server-authoritative hit reactions: sets the target's CombatState, pushes its root, and publishes
-- "Reaction"/"ReactionStart" attributes that clients use for visual reaction poses.
local ReactionService = {}
local StateService

local pushes: { [BasePart]: { Velocity: Vector3, StartedAt: number, Time: number, Constraint: LinearVelocity } } = {}
local REACTING = { [CombatStates.Staggered] = true, [CombatStates.KnockedDown] = true }

local function currentPriority(target: Model): number
	if not REACTING[StateService.Get(target)] then return 0 end
	local reaction = Config.Reactions[target:GetAttribute("Reaction")]
	return reaction and reaction.Priority or 0
end

local function push(root: BasePart, direction: Vector3, reaction)
	local constraint = root:FindFirstChild("KnockbackVelocity") :: LinearVelocity?
	if not constraint then
		local attachment = root:FindFirstChild("RootAttachment") or root:FindFirstChildOfClass("Attachment")
		constraint = Instance.new("LinearVelocity")
		constraint.Name = "KnockbackVelocity"
		constraint.Attachment0 = attachment
		constraint.RelativeTo = Enum.ActuatorRelativeTo.World
		constraint.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		constraint.PrimaryTangentAxis = Vector3.xAxis
		constraint.SecondaryTangentAxis = Vector3.zAxis
		constraint.MaxForce = 1e6
		constraint.Parent = root
	end
	constraint.Enabled = true
	pushes[root] = { Velocity = direction * reaction.Knockback, StartedAt = os.clock(), Time = reaction.KnockbackTime, Constraint = constraint }
end

local function step()
	local now = os.clock()
	for root, entry in pushes do
		local a = (now - entry.StartedAt) / entry.Time
		if a >= 1 or not root.Parent then
			entry.Constraint.Enabled = false
			pushes[root] = nil
		else
			local v = entry.Velocity * (1 - a) ^ 2
			entry.Constraint.PlaneVelocity = Vector2.new(v.X, v.Z)
		end
	end
end

function ReactionService.Apply(target: Model, info)
	local name = info.Killed and "Death" or info.Reaction
	local reaction = Config.Reactions[name]
	if not reaction then return end
	if not info.Killed then
		if reaction.Priority < currentPriority(target) then return end
		if target:GetAttribute("HyperArmor") and Config.HyperArmorIgnores[name] then return end
		StateService.Set(target, reaction.State, reaction.Duration)
	end

	local start = workspace:GetServerTimeNow()
	target:SetAttribute("Reaction", name)
	target:SetAttribute("ReactionStart", start)
	if reaction.GetUp then
		-- Invulnerable while standing up (and briefly after) so a knockdown can't be chain-locked.
		task.delay(reaction.Duration - reaction.GetUp, function()
			if target:GetAttribute("ReactionStart") == start and StateService.Get(target) == CombatStates.KnockedDown then
				StateService.GrantIFrames(target, reaction.GetUp + Config.GetUpIFrames)
			end
		end)
	end
	local root = target:FindFirstChild("HumanoidRootPart")
	if root and info.Direction and reaction.Knockback > 0 then
		push(root, info.Direction, reaction)
	end
end

local function prepareEnemy(enemy: Model)
	local humanoid = enemy:WaitForChild("Humanoid") :: Humanoid
	humanoid.BreakJointsOnDeath = false
	local root = enemy:WaitForChild("HumanoidRootPart") :: BasePart
	if root:CanSetNetworkOwnership() then root:SetNetworkOwner(nil) end
end

function ReactionService.Init(services)
	StateService = services.StateService
	services.HitService.OnHit(function(_, target, info)
		ReactionService.Apply(target, info)
	end)
end

function ReactionService.Start()
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(prepareEnemy)
	for _, enemy in CollectionService:GetTagged("Enemy") do
		task.spawn(prepareEnemy, enemy)
	end
	RunService.Heartbeat:Connect(step)
end

return ReactionService
