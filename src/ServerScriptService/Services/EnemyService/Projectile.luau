local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Server-simulated enemy arrows: the visible arrow is moved each step (with light gravity) and spherecast from its
-- last position. Damage goes through HitService.ApplyDamage, so dodge i-frames let an arrow pass through and the
-- block/parry guard applies. Arrows ignore enemies and the shooter.
local Projectile = {}
local HitService
local arrows = {}
local folder: Folder?
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

local STICK_TIME = 4
local MAX_AIM_ANGLE = math.cos(math.rad(60)) -- never fire more than this far off the shooter's facing

function Projectile.Init(services)
	HitService = services.HitService
end

local function characterOf(part: Instance): Model?
	local model = part:FindFirstAncestorWhichIsA("Model")
	while model and not model:FindFirstChildOfClass("Humanoid") do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return model
end

local function filter(extra)
	local list = { folder }
	for _, name in { "Enemies", "Dummies", "HitboxDebug" } do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(list, f) end
	end
	for _, inst in extra do table.insert(list, inst) end
	return list
end

-- Fires one arrow from origin toward target (hit = EnemyConfig hit with a Projectile table).
function Projectile.Fire(attacker: Model, origin: Vector3, facing: Vector3, target: Model?, hit, attackName: string?)
	local spec = hit.Projectile
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Projectiles"
		folder.Parent = workspace
	end
	local aimAt = origin + facing * 50
	local targetRoot = target and target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if targetRoot then
		aimAt = targetRoot.Position + Vector3.new(0, 0.5, 0)
		local t = (aimAt - origin).Magnitude / spec.Speed
		aimAt += targetRoot.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * (spec.Lead or 0) * t
		aimAt += Vector3.new(0, 0.5 * (spec.Gravity or 0) * t * t, 0) -- arc compensation
	end
	local dir = (aimAt - origin).Unit
	local flatDir = dir * Vector3.new(1, 0, 1)
	if flatDir.Magnitude > 0.01 and flatDir.Unit:Dot(facing) < MAX_AIM_ANGLE then
		dir = facing
	end
	if (spec.Spread or 0) > 0 then
		local spread = math.rad(spec.Spread)
		dir = (CFrame.lookAt(Vector3.zero, dir)
			* CFrame.Angles((math.random() * 2 - 1) * spread, (math.random() * 2 - 1) * spread, 0)).LookVector
	end

	local model = ReplicatedStorage.Assets.Gear.Arrow:Clone()
	model:PivotTo(CFrame.lookAt(origin, origin + dir))
	model.Parent = folder
	table.insert(arrows, {
		Model = model,
		Attacker = attacker,
		Position = origin,
		Velocity = dir * spec.Speed,
		Gravity = spec.Gravity or 0,
		Radius = spec.Radius or 0.3,
		Travelled = 0,
		MaxRange = spec.MaxRange or 100,
		Ignore = { attacker },
		Damage = hit.Damage,
		Reaction = hit.Reaction,
		Attack = attackName,
	})
end

local function finish(arrow, stickTo: BasePart?)
	if stickTo and stickTo.Anchored then
		task.delay(STICK_TIME, arrow.Model.Destroy, arrow.Model)
	else
		arrow.Model:Destroy()
	end
end

-- Returns true when the arrow is done.
local function step(arrow, dt): boolean
	if not arrow.Attacker.Parent then
		arrow.Model:Destroy()
		return true
	end
	arrow.Velocity -= Vector3.new(0, arrow.Gravity * dt, 0)
	local delta = arrow.Velocity * dt
	for _ = 1, 4 do -- a dodging (i-framed) target is added to Ignore and the cast repeats past it
		params.FilterDescendantsInstances = filter(arrow.Ignore)
		local result = workspace:Spherecast(arrow.Position, arrow.Radius, delta, params)
		if not result then break end
		local character = characterOf(result.Instance)
		if not character then
			arrow.Model:PivotTo(CFrame.lookAt(result.Position, result.Position + delta.Unit) * CFrame.new(0, 0, -0.6))
			finish(arrow, result.Instance :: BasePart)
			return true
		end
		local landed = HitService.CanDamage(arrow.Attacker, character) and HitService.ApplyDamage(arrow.Attacker, character, {
			Damage = arrow.Damage,
			Reaction = arrow.Reaction,
			Attack = arrow.Attack,
			Weapon = "Bow",
			Position = result.Position,
			Direction = delta.Unit,
		})
		if landed then
			arrow.Model:Destroy()
			return true
		end
		table.insert(arrow.Ignore, character)
	end
	arrow.Position += delta
	arrow.Travelled += delta.Magnitude
	if arrow.Travelled >= arrow.MaxRange then
		arrow.Model:Destroy()
		return true
	end
	arrow.Model:PivotTo(CFrame.lookAt(arrow.Position, arrow.Position + arrow.Velocity))
	return false
end

RunService.Heartbeat:Connect(function(dt)
	for i = #arrows, 1, -1 do
		if step(arrows[i], dt) then
			table.remove(arrows, i)
		end
	end
end)

return Projectile
