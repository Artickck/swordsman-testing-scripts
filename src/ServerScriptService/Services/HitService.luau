local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.HitConfig)

local HitService = {}
local StateService, DamageService

local Hitbox = {}
Hitbox.__index = Hitbox
local active: { [any]: true } = {}
local hitListeners: { (Model, Model, any) -> () } = {}
local guards: { (Model, Model, any) -> () } = {}
local debugFolder: Folder?

function HitService.Init(services)
	StateService = services.StateService
	DamageService = services.DamageService
end

-- Only body parts count (direct children of a Humanoid model): a held weapon, capes and other accessories
-- must not make a character hittable from further away than its body.
local function characterOf(part: BasePart): Model?
	local model = part.Parent
	return if model and model:IsA("Model") and model:FindFirstChildOfClass("Humanoid") then model else nil
end

local function closestPoint(part: BasePart, point: Vector3): Vector3
	local rel = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return part.CFrame:PointToWorldSpace(Vector3.new(
		math.clamp(rel.X, -half.X, half.X),
		math.clamp(rel.Y, -half.Y, half.Y),
		math.clamp(rel.Z, -half.Z, half.Z)
	))
end

local function drawDebug(cf: CFrame, size: Vector3)
	if not debugFolder then
		debugFolder = Instance.new("Folder")
		debugFolder.Name = "HitboxDebug"
		debugFolder.Parent = workspace
	end
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.ForceField
	p.Color = Color3.new(1, 0.15, 0.15)
	p.CFrame, p.Size = cf, size
	p.Parent = debugFolder
	task.delay(Config.DebugLifetime, p.Destroy, p)
end

-- No PvP and no enemy friendly fire: only players <-> enemies.
function HitService.CanDamage(attacker: Model, target: Model): boolean
	return attacker ~= target and CollectionService:HasTag(attacker, "Enemy") ~= CollectionService:HasTag(target, "Enemy")
end

-- info: { Damage: number, DamageType: string? (default "Physical"), Reaction: string?, Weapon: string?, Attack: string?, Position: Vector3?, Direction: Vector3? }
function HitService.ApplyDamage(attacker: Model, target: Model, info): boolean
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not HitService.CanDamage(attacker, target)
		or StateService.Get(target) == CombatStates.Dead or StateService.IsInvulnerable(target)
		or target:GetAttribute("AdminGod") then
		return false
	end

	local attackerRoot, targetRoot = attacker.PrimaryPart, target.PrimaryPart
	if not info.Direction and attackerRoot and targetRoot then
		local flat = (targetRoot.Position - attackerRoot.Position) * Vector3.new(1, 0, 1)
		info.Direction = flat.Magnitude > 0.01 and flat.Unit or attackerRoot.CFrame.LookVector
	end
	info.Position = info.Position or (targetRoot and targetRoot.Position)

	DamageService.Resolve(attacker, target, info)
	for _, guard in guards do
		guard(attacker, target, info)
	end
	if info.Parried then
		Net.Event:FireAllClients("Parry", attacker, target, info)
		return true
	end

	humanoid:TakeDamage(info.Damage)
	info.Killed = humanoid.Health <= 0
	for _, listener in hitListeners do
		listener(attacker, target, info)
	end
	Net.Event:FireAllClients("Hit", attacker, target, info)
	return true
end

-- Pre-damage guards (block/parry): may lower info.Damage, change info.Reaction, or set info.Parried to cancel the hit.
function HitService.OnBeforeHit(guard: (Model, Model, any) -> ())
	table.insert(guards, guard)
end

-- Server-side hit subscribers (reactions, hit-stop). Called before the Hit event reaches clients.
function HitService.OnHit(listener: (Model, Model, any) -> ())
	table.insert(hitListeners, listener)
end

function Hitbox:GetCFrame(): CFrame
	return (self.Part or self.Root).CFrame * self.Offset
end

function Hitbox:Close()
	active[self] = nil
end

function Hitbox:Step()
	if not self.Root.Parent or os.clock() >= self.EndsAt or StateService.Get(self.Attacker) ~= CombatStates.Attacking then
		self:Close()
		return
	end

	local cf, prev = self:GetCFrame(), self.LastCFrame
	self.LastCFrame = cf
	local steps = math.clamp(math.ceil((cf.Position - prev.Position).Magnitude / Config.SubStepDistance), 1, Config.MaxSubSteps)
	if Config.Debug or workspace:GetAttribute("DebugView") then drawDebug(cf, self.Size) end

	for i = 1, steps do
		local stepCf = prev:Lerp(cf, i / steps)
		for _, part in workspace:GetPartBoundsInBox(stepCf, self.Size, self.Overlap) do
			local target = characterOf(part)
			if target and not self.Hit[target] and HitService.CanDamage(self.Attacker, target) then
				local hit = HitService.ApplyDamage(self.Attacker, target, {
					Damage = self.Damage,
					DamageType = self.DamageType,
					Reaction = self.Reaction,
					Attack = self.Attack,
					Weapon = self.Weapon,
					Unblockable = self.Unblockable,
					Position = closestPoint(part, stepCf.Position),
				})
				if hit then
					self.Hit[target] = true
					self.Count += 1
					if self.Count >= self.MaxTargets then
						self:Close()
						return
					end
				end
			end
		end
	end
end

--[[ Server-only. Open during a move's active window; each target is hit at most once per hitbox.
	spec: { Damage: number (pre-scaling base), DamageType: string?, Duration: number, Size: Vector3?, Offset: CFrame?, Part: BasePart?,
		Reaction: string?, Attack: string?, Weapon: string?, MaxTargets: number?, Unblockable: boolean? }
	Unblockable: a guard can't block it (parry and i-frames still work).
	Offset is relative to Part (if given) or the attacker's HumanoidRootPart; defaults to a box in front.
	Auto-closes when Duration ends or the attacker leaves the Attacking state. ]]
function HitService.OpenHitbox(attacker: Model, spec)
	local root = attacker:FindFirstChild("HumanoidRootPart")
	if not root then return nil end
	local size = spec.Size or Config.DefaultSize
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { attacker }

	local self = setmetatable({
		Attacker = attacker,
		Root = root,
		Part = spec.Part,
		Size = size,
		Offset = spec.Offset or CFrame.new(0, 0, -size.Z / 2),
		Damage = spec.Damage,
		DamageType = spec.DamageType,
		Reaction = spec.Reaction,
		Attack = spec.Attack,
		Weapon = spec.Weapon,
		Unblockable = spec.Unblockable,
		MaxTargets = spec.MaxTargets or math.huge,
		EndsAt = os.clock() + spec.Duration,
		Overlap = overlap,
		Hit = {},
		Count = 0,
	}, Hitbox)
	self.LastCFrame = self:GetCFrame()
	active[self] = true
	self:Step()
	return self
end

function HitService.Start()
	RunService.PostSimulation:Connect(function()
		for hitbox in active do
			hitbox:Step()
		end
	end)
end

return HitService
