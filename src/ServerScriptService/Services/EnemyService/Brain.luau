local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.EnemyConfig)
local Projectile = require(script.Parent.Projectile)
local Nav = Config.Navigation
local Group = Config.Group
local Dodge = Config.Dodge

-- Per target: brains engaging it, and turn holders (brain -> turn expiry).
local engaged: { [Model]: { [any]: true } } = {}
local turns: { [Model]: { Holders: { [any]: number }, NextAt: number } } = {}

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude

-- Server-side AI for one enemy. Only acts while CombatState is Idle (or its own Attacking/Recovering);
-- reaction states set by ReactionService abort the current attack and freeze movement/turning.
local Brain = {}
Brain.__index = Brain

local StateService, HitService

local INTERRUPTS = {
	[CombatStates.Staggered] = true,
	[CombatStates.KnockedDown] = true,
	[CombatStates.Dead] = true,
}

local function rand(range): number
	return range[1] + math.random() * (range[2] - range[1])
end

local function flat(v: Vector3): Vector3
	return v * Vector3.new(1, 0, 1)
end

-- Horizontal reach of the body parts from the root (ignores the weapon model).
local function bodyRadius(model: Model, root: BasePart): number
	local radius = 0
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			local rel = root.CFrame:PointToObjectSpace(part.Position)
			radius = math.max(radius, Vector2.new(rel.X, rel.Z).Magnitude + math.max(part.Size.X, part.Size.Z) / 2)
		end
	end
	return radius
end

-- Shield guard (types with Guard): while the "Guarding" attribute is set, frontal light attacks are blocked;
-- any other attack breaks the guard (reduced damage, BreakReaction, guard down for BreakTime).
local guardBrokenUntil: { [Model]: number } = setmetatable({}, { __mode = "k" })

local function shieldGuard(attacker: Model, target: Model, info)
	if info.Parried or not target:GetAttribute("Guarding") then return end
	local def = Config.Types[target:GetAttribute("AI")]
	local guard = def and def.Guard
	local root, attackerRoot = target:FindFirstChild("HumanoidRootPart"), attacker:FindFirstChild("HumanoidRootPart")
	if not guard or not root or not attackerRoot then return end
	local toAttacker = flat(attackerRoot.Position - root.Position)
	if toAttacker.Magnitude < 0.01 or root.CFrame.LookVector:Dot(toAttacker.Unit) < math.cos(math.rad(guard.Angle)) then return end

	if guard.LightAttacks[info.Attack] then
		info.Blocked = true
		info.Damage *= guard.BlockedDamage
		info.Reaction = nil
		target:SetAttribute("ShieldHit", os.clock())
		return
	end
	info.GuardBroken = true
	info.Damage *= guard.BreakDamage
	info.Reaction = guard.BreakReaction
	local untilTime = os.clock() + guard.BreakTime
	guardBrokenUntil[target] = untilTime
	target:SetAttribute("Guarding", false)
	target:SetAttribute("GuardBroken", true)
	task.delay(guard.BreakTime, function()
		if guardBrokenUntil[target] == untilTime then target:SetAttribute("GuardBroken", nil) end
	end)
end

function Brain.Init(services)
	StateService = services.StateService
	HitService = services.HitService
	Projectile.Init(services)
	HitService.OnBeforeHit(shieldGuard)
end

function Brain.new(model: Model, def)
	local humanoid = model:WaitForChild("Humanoid") :: Humanoid
	local root = model:WaitForChild("HumanoidRootPart") :: BasePart
	root:SetNetworkOwner(nil)
	humanoid.AutoRotate = false

	local attachment = Instance.new("Attachment")
	attachment.Name = "AIFacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "AIFacing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Responsiveness = 60
	align.MaxAngularVelocity = def.TurnSpeed
	align.CFrame = root.CFrame.Rotation
	align.Parent = root

	local radius = bodyRadius(model, root) + Nav.RadiusPadding
	local self = setmetatable({
		Level = Config.Levels[model:GetAttribute("Intelligence") or Config.Intelligence] or Config.Levels.Normal,
		LastTurnAt = os.clock() - math.random() * 5,
		RadiusOffset = (math.random() * 2 - 1) * Group.RadiusJitter,
		LastTargetState = CombatStates.Idle,
		NextDodgeAt = 0,
		DodgeUntil = 0,
		DodgeDir = Vector3.zero,
		Radius = radius,
		Path = PathfindingService:CreatePath({
			AgentRadius = radius,
			AgentHeight = model:GetExtentsSize().Y,
			AgentCanJump = true,
			WaypointSpacing = Nav.WaypointSpacing,
		}),
		Waypoints = nil :: { PathWaypoint }?,
		WaypointIndex = 0,
		PathGoal = Vector3.zero,
		RepathAt = 0,
		Computing = false,
		ForcePathUntil = 0,
		SidestepUntil = 0,
		SidestepDir = Vector3.zero,
		StuckPos = nil :: Vector3?,
		StuckCheckAt = 0,
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Align = align,
		Def = def,
		Target = nil :: Model?,
		Busy = false,
		Interrupted = false,
		NextAttackAt = os.clock() + rand(def.AttackDelay),
		Cooldowns = {},
		StrafeDir = 1,
		StrafeSwitchAt = 0,
		CloseSince = nil :: number?,
		RetreatSince = nil :: number?,
		RetreatRestUntil = 0,
	}, Brain)
	model:GetAttributeChangedSignal("CombatState"):Connect(function()
		if INTERRUPTS[StateService.Get(model)] then self:Interrupt() end
	end)
	task.spawn(self.Run, self)
	return self
end

local function isValidTarget(character: Model?): boolean
	if not character or not character.Parent then return false end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") ~= nil
		and StateService.Get(character) ~= CombatStates.Dead
end

function Brain:FindTarget(): Model?
	local origin = self.Root.Position
	local current = self.Target
	if isValidTarget(current) and (current.HumanoidRootPart.Position - origin).Magnitude <= self.Def.LeashRange then
		return current
	end
	local best, bestDist = nil, self.Def.AggroRange
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if isValidTarget(character) then
			local dist = (character.HumanoidRootPart.Position - origin).Magnitude
			if dist <= bestDist then
				best, bestDist = character, dist
			end
		end
	end
	self:SetTarget(best)
	return best
end

function Brain:SetTarget(target: Model?)
	local old = self.Target
	if old == target then return end
	self:ReleaseTurn()
	if old and engaged[old] then
		engaged[old][self] = nil
		if next(engaged[old]) == nil then
			engaged[old], turns[old] = nil, nil
		end
	end
	self.Target = target
	if target then
		engaged[target] = engaged[target] or {}
		engaged[target][self] = true
	end
end

function Brain:AttackDelay(): number
	return rand(self.Def.AttackDelay) * self.Level.AttackDelayScale
end

function Brain:IsReady(now: number): boolean
	return self.Model.Parent ~= nil and not self.Busy and now >= self.NextAttackAt
		and StateService.Get(self.Model) == CombatStates.Idle
end

function Brain:ReleaseTurn()
	local t = self.Target and turns[self.Target]
	if t and t.Holders[self] then
		t.Holders[self] = nil
		t.NextAt = os.clock() + rand(Group.TurnGap)
	end
end

-- Turn-taking: at most MaxAttackers enemies per target; the one that waited longest goes next.
function Brain:UpdateTurn(ready: boolean, now: number): boolean
	if not self.Level.TakeTurns then return true end
	local target = self.Target
	local t = turns[target]
	if not t then
		t = { Holders = {}, NextAt = 0 }
		turns[target] = t
	end
	local expires = t.Holders[self]
	if expires then
		if now <= expires then return true end
		self:ReleaseTurn()
		self.NextAttackAt = now + self:AttackDelay()
		return false
	end
	if not ready or now < t.NextAt then return false end
	local holders = 0
	for _ in t.Holders do holders += 1 end
	if holders >= Group.MaxAttackers then return false end
	for other in engaged[target] do
		if other ~= self and other.Level.TakeTurns and other.LastTurnAt < self.LastTurnAt and other:IsReady(now) then
			return false
		end
	end
	t.Holders[self] = now + Group.TurnTimeout
	self.LastTurnAt = now
	return true
end

-- Waiting for a turn: orbit the target at WaitRadius, pushed apart from other enemies.
function Brain:Circle(targetPos: Vector3, direction: Vector3, dist: number, now: number)
	local def = self.Def
	if self:CheckStuck(now) then return end
	local radius = Group.WaitRadius + self.RadiusOffset
	if dist > radius + 10 then
		self:Navigate(targetPos, def.ChaseSpeed, now)
		return
	end
	if now >= self.StrafeSwitchAt then
		self.StrafeDir = math.random() < 0.5 and -1 or 1
		self.StrafeSwitchAt = now + rand(def.StrafeSwitch)
	end
	local tangent = direction:Cross(Vector3.yAxis) * self.StrafeDir
	local separation = Vector3.zero
	for other in engaged[self.Target] do
		if other ~= self and other.Root.Parent then
			local away = flat(self.Root.Position - other.Root.Position)
			local d = away.Magnitude
			if d > 0.01 and d < Group.SeparationRadius then
				separation += away.Unit * (1 - d / Group.SeparationRadius) * 2
			end
		end
	end
	if separation:Dot(tangent) < -0.5 then
		self.StrafeDir = -self.StrafeDir
		tangent = -tangent
	end
	local error = dist - radius
	local move = direction * math.clamp(error / 3, -1, 1) + tangent * 0.6 + separation
	if move.Magnitude < 0.05 then
		self:StopMoving()
		return
	end
	local speed = error > 3 and def.ChaseSpeed or error < -3 and def.BackoffSpeed or def.StrafeSpeed
	self:Move(move.Unit, speed)
end

-- Rarely dodges (back or diagonally back) with i-frames as the player starts a swing nearby.
function Brain:TryDodge(targetState: string, direction: Vector3, dist: number, now: number): boolean
	local swingStarted = targetState == CombatStates.Attacking and self.LastTargetState ~= CombatStates.Attacking
	self.LastTargetState = targetState
	if self.Def.NoDodge or not swingStarted or dist > Dodge.Range or now < self.NextDodgeAt or math.random() >= self.Level.DodgeChance then
		return false
	end
	self.NextDodgeAt = now + Dodge.Cooldown
	local sign = math.random() < 0.5 and 1 or -1
	local back = math.random() < 0.4
	self.DodgeDir = back and -direction or (direction:Cross(Vector3.yAxis) * sign - direction * 0.4).Unit
	self.Model:SetAttribute("DodgeDir", back and "Back" or sign > 0 and "Right" or "Left")
	self.DodgeUntil = now + Dodge.Time
	self.StuckPos = nil
	StateService.Set(self.Model, CombatStates.Dodging, Dodge.Time)
	StateService.GrantIFrames(self.Model, Dodge.IFrames)
	self:Move(self.DodgeDir, Dodge.Distance / Dodge.Time)
	return true
end

function Brain:Face(direction: Vector3, turnSpeed: number)
	direction = flat(direction)
	if direction.Magnitude < 0.01 then return end
	self.Align.MaxAngularVelocity = turnSpeed
	self.Align.CFrame = CFrame.lookAt(Vector3.zero, direction)
end

function Brain:FaceTarget(turnSpeed: number)
	local target = self.Target
	if target and target.Parent then
		self:Face(target.HumanoidRootPart.Position - self.Root.Position, turnSpeed)
	end
end

function Brain:Move(direction: Vector3, speed: number)
	self.Humanoid.WalkSpeed = speed
	self.Humanoid:Move(direction)
end

function Brain:ChooseAttack(dist: number, now: number, punish: boolean): string?
	local total, options = 0, {}
	for name, attack in self.Def.Attacks do
		local weight = punish and attack.PunishWeight or attack.Weight
		if weight > 0 and dist >= attack.MinRange and dist <= attack.MaxRange and now >= (self.Cooldowns[name] or 0) then
			total += weight
			table.insert(options, { name, weight })
		end
	end
	local roll = math.random() * total
	for _, option in options do
		roll -= option[2]
		if roll <= 0 then return option[1] end
	end
	return nil
end

-- Waits duration while still in Attacking; returns false if interrupted.
function Brain:Hold(duration: number, onStep: (() -> ())?): boolean
	local endsAt = os.clock() + duration
	while os.clock() < endsAt do
		if not self.Model.Parent or StateService.Get(self.Model) ~= CombatStates.Attacking then
			return false
		end
		if onStep then onStep() end
		task.wait()
	end
	return StateService.Get(self.Model) == CombatStates.Attacking
end

function Brain:Attack(name: string)
	local model, root, def = self.Model, self.Root, self.Def
	local attack = def.Attacks[name]
	self.Busy = true
	self.Cooldowns[name] = os.clock() + attack.Cooldown
	local t = self.Target and turns[self.Target]
	if t and t.Holders[self] then t.Holders[self] = math.huge end
	self:Move(Vector3.zero, 0)
	self.CloseSince = nil
	if def.Guard then model:SetAttribute("Guarding", false) end
	StateService.Set(model, CombatStates.Attacking)
	if attack.HyperArmor then model:SetAttribute("HyperArmor", true) end

	local completed = true
	for _, hit in attack.Hits do
		if hit.WeaponGlow then
			model:SetAttribute("WeaponGlowTime", hit.Windup)
			model:SetAttribute("WeaponGlow", hit.WeaponGlow)
		end
		model:SetAttribute("Telegraph", name)
		-- Dash: close the gap during the end of the windup so the enemy arrives at Reach exactly as the swing lands.
		local dash = hit.Dash
		local dashAt = dash and os.clock() + hit.Windup - dash.Time
		local dashSpeed
		completed = self:Hold(hit.Windup, function()
			self:FaceTarget(hit.TrackTurnSpeed * self.Level.TrackScale)
			if dashAt and os.clock() >= dashAt then
				if not dashSpeed then
					local target = self.Target
					local gap = target and target.Parent and flat(target.HumanoidRootPart.Position - root.Position).Magnitude - dash.Reach or 0
					dashSpeed = math.clamp(gap, 0, dash.MaxDistance) / dash.Time
				end
				self:Move(flat(root.CFrame.LookVector).Unit, dashSpeed)
			end
		end)
		self:Move(Vector3.zero, 0)
		model:SetAttribute("Telegraph", nil)
		model:SetAttribute("WeaponGlow", nil)
		if not completed then break end

		local forward = flat(root.CFrame.LookVector).Unit
		local scale = def.HitboxScale or 1
		self:Face(forward, 0)
		if hit.Projectile then
			local bow = model:FindFirstChild("Bow")
			local rest = bow and bow.PrimaryPart and bow.PrimaryPart:FindFirstChild("ArrowRest") :: Attachment?
			local origin = if rest then rest.WorldPosition else root.Position + Vector3.new(0, 1.5, 0) + forward
			Projectile.Fire(model, origin, forward, self.Target, hit, name)
		end
		local hitbox = hit.HitboxSize and HitService.OpenHitbox(model, {
			Damage = hit.Damage,
			Duration = hit.HitboxTime or hit.Active,
			Size = hit.HitboxSize * Vector3.new(scale, 1, scale),
			Offset = hit.HitboxOffset.Rotation + hit.HitboxOffset.Position * Vector3.new(1, 1, scale),
			Reaction = hit.Reaction,
			Attack = name,
			Weapon = def.Weapon,
			Unblockable = hit.Unblockable,
		})
		if hit.Lunge then self:Move(forward, hit.Lunge / hit.Active) end
		completed = self:Hold(hit.Active)
		self:Move(Vector3.zero, 0)
		if hitbox then hitbox:Close() end
		if not completed then break end
	end

	model:SetAttribute("HyperArmor", nil)
	local now = os.clock()
	if completed then
		StateService.Set(model, CombatStates.Recovering, attack.Recovery)
		self.NextAttackAt = now + attack.Recovery + self:AttackDelay()
	else
		self.NextAttackAt = now + self:AttackDelay()
	end
	self:ReleaseTurn()
	self.Busy = false
end

-- True when a body-width sweep above step height reaches the target with nothing in the way.
function Brain:CanGoDirect(targetPos: Vector3, now: number): boolean
	local root = self.Root
	if now < self.ForcePathUntil or math.abs(targetPos.Y - root.Position.Y) > Nav.MaxDirectHeight then
		return false
	end
	local ignore = CollectionService:GetTagged("Enemy")
	for _, player in Players:GetPlayers() do
		if player.Character then table.insert(ignore, player.Character) end
	end
	local debugFolder = workspace:FindFirstChild("HitboxDebug")
	if debugFolder then table.insert(ignore, debugFolder) end
	castParams.FilterDescendantsInstances = ignore

	local feet = root.Position.Y - root.Size.Y / 2 - self.Humanoid.HipHeight
	local origin = Vector3.new(root.Position.X, feet + self.Radius + Nav.StepClearance, root.Position.Z)
	local delta = Vector3.new(targetPos.X, origin.Y, targetPos.Z) - origin
	return delta.Magnitude < 0.5 or workspace:Spherecast(origin, self.Radius, delta, castParams) == nil
end

function Brain:RequestPath(targetPos: Vector3, now: number)
	local due = now >= self.RepathAt or (targetPos - self.PathGoal).Magnitude > Nav.RepathDistance
	if self.Computing or not due then return end
	self.Computing = true
	self.PathGoal = targetPos
	self.RepathAt = now + Nav.RepathInterval
	task.spawn(function()
		local ok = pcall(self.Path.ComputeAsync, self.Path, self.Root.Position, targetPos)
		if ok and self.Path.Status == Enum.PathStatus.Success then
			self.Waypoints = self.Path:GetWaypoints()
			self.WaypointIndex = 2
		else
			self.Waypoints = nil
		end
		self.Computing = false
	end)
end

-- Moves toward targetPos: straight when clear, else along the current path. Faces the travel direction while pathing.
function Brain:Navigate(targetPos: Vector3, speed: number, now: number)
	local root = self.Root
	if self:CanGoDirect(targetPos, now) then
		self.Waypoints = nil
		self:Move(flat(targetPos - root.Position).Unit, speed)
		return
	end
	self:RequestPath(targetPos, now)
	local waypoints = self.Waypoints
	if waypoints then
		while waypoints[self.WaypointIndex] and flat(waypoints[self.WaypointIndex].Position - root.Position).Magnitude < Nav.WaypointReach do
			self.WaypointIndex += 1
		end
		local waypoint = waypoints[self.WaypointIndex]
		if waypoint then
			local dir = flat(waypoint.Position - root.Position).Unit
			if waypoint.Action == Enum.PathWaypointAction.Jump then self.Humanoid.Jump = true end
			self:Face(dir, self.Def.TurnSpeed)
			self:Move(dir, speed)
			return
		end
	end
	self:Move(flat(targetPos - root.Position).Unit, speed)
end

-- Barely moved for StuckTime while trying to move -> sidestep briefly and force a path for a while.
function Brain:CheckStuck(now: number): boolean
	if now < self.SidestepUntil then
		self:Move(self.SidestepDir, self.Def.StrafeSpeed * 1.5)
		return true
	end
	local pos = self.Root.Position
	if not self.StuckPos or now < self.StuckCheckAt then
		if not self.StuckPos then
			self.StuckPos, self.StuckCheckAt = pos, now + Nav.StuckTime
		end
		return false
	end
	local stuck = flat(pos - self.StuckPos).Magnitude < Nav.StuckDistance
	self.StuckPos, self.StuckCheckAt = pos, now + Nav.StuckTime
	if stuck then
		local side = flat(self.Root.CFrame.LookVector):Cross(Vector3.yAxis).Unit
		self.SidestepDir = math.random() < 0.5 and side or -side
		self.SidestepUntil = now + Nav.SidestepTime
		self.ForcePathUntil = now + Nav.ForcePathTime
		self.RepathAt = 0
		self.Humanoid.Jump = true
		self.StrafeDir = -self.StrafeDir
		self:Move(self.SidestepDir, self.Def.StrafeSpeed * 1.5)
	end
	return stuck
end

-- Backing off from a close target. Types with Retreat give up after MaxTime and hold their ground for Rest,
-- so a ranged enemy can't be kited forever.
function Brain:Retreating(now: number): boolean
	local retreat = self.Def.Retreat
	if not retreat then return true end
	if now < self.RetreatRestUntil then return false end
	self.RetreatSince = self.RetreatSince or now
	if now - self.RetreatSince > retreat.MaxTime then
		self.RetreatSince, self.RetreatRestUntil = nil, now + retreat.Rest
		return false
	end
	return true
end

-- Types with CloseAttack force that attack once the target has stayed within Range for Time.
function Brain:CloseAttack(dist: number, now: number): string?
	local close = self.Def.CloseAttack
	if not close then return nil end
	if dist > close.Range then
		self.CloseSince = nil
		return nil
	end
	self.CloseSince = self.CloseSince or now
	if now - self.CloseSince >= close.Time and now >= (self.Cooldowns[close.Attack] or 0) then
		return close.Attack
	end
	return nil
end

-- Clear shot from chest height to the target, ignoring characters.
function Brain:HasLineOfSight(targetPos: Vector3): boolean
	local ignore = CollectionService:GetTagged("Enemy")
	for _, player in Players:GetPlayers() do
		if player.Character then table.insert(ignore, player.Character) end
	end
	for _, name in { "HitboxDebug", "Projectiles" } do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	castParams.FilterDescendantsInstances = ignore
	local origin = self.Root.Position + Vector3.new(0, 1.5, 0)
	return workspace:Raycast(origin, targetPos + Vector3.new(0, 0.5, 0) - origin, castParams) == nil
end

function Brain:Guard(state: string)
	if not self.Def.Guard then return end
	local up = state == CombatStates.Idle and not self.Busy and not self.Model:GetAttribute("GuardBroken")
	if self.Model:GetAttribute("Guarding") ~= up then self.Model:SetAttribute("Guarding", up) end
end

function Brain:Reposition(targetPos: Vector3, direction: Vector3, dist: number, now: number, wantsAttack: boolean)
	local def = self.Def
	if self:CheckStuck(now) then return end
	if dist >= def.Spacing.Min then self.RetreatSince = nil end
	if dist > def.Spacing.Max or (wantsAttack and not def.Ranged and dist > def.Spacing.Min) then
		self:Navigate(targetPos, def.ChaseSpeed, now)
	elseif dist < def.Spacing.Min and self:Retreating(now) then
		self:Move(-direction, def.BackoffSpeed)
	else
		if now >= self.StrafeSwitchAt then
			self.StrafeDir = math.random() < 0.5 and -1 or 1
			self.StrafeSwitchAt = now + rand(def.StrafeSwitch)
		end
		self:Move(direction:Cross(Vector3.yAxis) * self.StrafeDir, def.StrafeSpeed)
	end
end

function Brain:StopMoving()
	self.StuckPos = nil
	self.Humanoid:Move(Vector3.zero)
end

function Brain:Interrupt()
	self.Align.Enabled = false
	self.Interrupted = true
	self.StuckPos = nil
	self.CloseSince = nil
	self:ReleaseTurn()
	self.Humanoid:Move(Vector3.zero)
	self.Model:SetAttribute("Telegraph", nil)
end

function Brain:Think()
	local model, def = self.Model, self.Def
	local state = StateService.Get(model)
	self:Guard(state)
	if INTERRUPTS[state] then
		self:Interrupt()
		return
	end
	if self.Busy then return end

	local now = os.clock()
	if self.Interrupted then
		self.Interrupted = false
		self.Align.CFrame = self.Root.CFrame.Rotation
		self.Align.Enabled = true
		self.NextAttackAt = math.max(self.NextAttackAt, now + def.ReactionGrace)
	end
	if state == CombatStates.Dodging and now < self.DodgeUntil then
		self:Move(self.DodgeDir, Dodge.Distance / Dodge.Time)
		return
	end
	if state ~= CombatStates.Idle then
		self:StopMoving()
		return
	end

	local target = self:FindTarget()
	if not target then
		self:StopMoving()
		return
	end
	local targetPos = target.HumanoidRootPart.Position
	local offset = flat(targetPos - self.Root.Position)
	local dist = offset.Magnitude
	local direction = dist > 0.01 and offset.Unit or flat(self.Root.CFrame.LookVector).Unit
	self:Face(direction, def.TurnSpeed)

	local targetState = StateService.Get(target)
	if self:TryDodge(targetState, direction, dist, now) then return end
	local level = self.Level
	local punish = level.Punish and (targetState == CombatStates.Recovering or targetState == CombatStates.Charging)
	local downed = level.WaitForDowned and targetState == CombatStates.KnockedDown
	local forced = if downed then nil else self:CloseAttack(dist, now)
	local ready = not downed and (now >= self.NextAttackAt or punish or forced ~= nil)
	if def.Ranged and ready and not self:HasLineOfSight(targetPos) then
		-- No clear shot: walk (path) toward the target until one opens up.
		if not self:CheckStuck(now) then self:Navigate(targetPos, def.ChaseSpeed, now) end
		return
	end
	local hasTurn = self:UpdateTurn(ready, now)
	if hasTurn and ready then
		local name = forced or self:ChooseAttack(dist, now, punish)
		if name then
			self.StuckPos = nil
			task.spawn(self.Attack, self, name)
			return
		end
	end
	if hasTurn or def.Ranged then
		self:Reposition(targetPos, direction, dist, now, ready and hasTurn)
	else
		self:Circle(targetPos, direction, dist, now)
	end
end

function Brain:Run()
	while self.Model.Parent and self.Humanoid.Health > 0 do
		self:Think()
		task.wait(Config.ThinkRate)
	end
	self:SetTarget(nil)
	self.Align.Enabled = false
	self.Humanoid:Move(Vector3.zero)
	self.Model:SetAttribute("Telegraph", nil)
end

return Brain
