local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local BlockConfig = require(ReplicatedStorage.Shared.Config.BlockConfig)

local player = Players.LocalPlayer

local CombatController = {}
local MovementController, LockOnController, DodgeController, AnimationController, HudController
local character, humanoid, root, lunge
local current -- { Name, Move, StartedAt, EndsAt, Dir }
local lastName, lastEndsAt = nil, -math.huge
local chargeStart: number?
local heavyHeld = false
local blockHeld = false
local blockDir: Vector3? -- non-nil while blocking
local queued -- { Kind, At }

local INTERRUPT = {
	[CombatStates.Staggered] = true,
	[CombatStates.KnockedDown] = true,
	[CombatStates.Dead] = true,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local lungeParams = RaycastParams.new()
lungeParams.FilterType = Enum.RaycastFilterType.Exclude

local function weapon()
	return character and Config.Weapons[character:GetAttribute("Weapon")]
end

local function aimDirection(): Vector3
	local target = LockOnController.GetTarget()
	local targetRoot = target and (target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart)
	if targetRoot then
		local toTarget = flat(targetRoot.Position - root.Position)
		if toTarget.Magnitude > 0.1 then return toTarget.Unit end
	end
	local move = MovementController.GetMoveDirection()
	if move.Magnitude > 0.2 then return move.Unit end
	return flat(root.CFrame.LookVector).Unit
end

local function onCharacter(newCharacter: Model)
	character = newCharacter
	humanoid = newCharacter:WaitForChild("Humanoid")
	root = newCharacter:WaitForChild("HumanoidRootPart")
	current, chargeStart, queued, lastName, blockDir = nil, nil, nil, nil, nil
	newCharacter:GetAttributeChangedSignal("Weapon"):Connect(function()
		lastName = nil
	end)
	local attachment = Instance.new("Attachment")
	attachment.Name = "LungeAttachment"
	attachment.Parent = root
	lunge = Instance.new("LinearVelocity")
	lunge.Name = "AttackLunge"
	lunge.Attachment0 = attachment
	lunge.RelativeTo = Enum.ActuatorRelativeTo.World
	lunge.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lunge.PrimaryTangentAxis = Vector3.xAxis
	lunge.SecondaryTangentAxis = Vector3.zAxis
	lunge.MaxForce = root.AssemblyMass * Config.LungeMaxAcceleration
	lunge.Enabled = false
	lunge.Parent = root
	lungeParams.FilterDescendantsInstances = { newCharacter }
end

-- Removes the part of the lunge velocity that drives into a wall so the swing slides along it (as DodgeController does).
local LUNGE_LOOKAHEAD = 1 / 30
local function slideAlongWalls(v: Vector3): Vector3
	local speed = v.Magnitude
	if speed < 0.01 then return v end
	local hit = workspace:Spherecast(root.Position, Config.LungeWallCheckRadius,
		v.Unit * (speed * LUNGE_LOOKAHEAD + Config.LungeWallCheckPadding), lungeParams)
	if not hit or math.abs(hit.Normal.Y) > 0.7 then return v end
	local normal = flat(hit.Normal).Unit
	local into = v:Dot(normal)
	return if into < 0 then v - normal * into else v
end

local function canAfford(name: string): boolean
	local stamina = character:GetAttribute("Stamina") or math.huge
	return stamina > 0 and stamina >= weapon().Moves[name].Stamina
end

local function ready(): boolean
	return weapon() ~= nil
		and humanoid.Health > 0
		and chargeStart == nil
		and not DodgeController.IsDodging()
		and CombatStates.CanAct(DodgeController.PredictedState(), "Attack")
		and (not current or os.clock() - current.StartedAt >= current.Move.ComboAt)
end

local function clearMove()
	current = nil
	lunge.Enabled = false
	MovementController.SetSpeedModifier("Attack", nil)
	MovementController.SetFacingOverride(nil)
end

local function cancel()
	chargeStart = nil
	clearMove()
	AnimationController.StopPlaceholder()
end

local function startMove(name: string)
	local move = weapon().Moves[name]
	local now = os.clock()
	current = {
		Name = name,
		Move = move,
		StartedAt = now,
		EndsAt = now + move.Windup + move.Active + move.Recovery,
		Dir = aimDirection(),
	}
	lastName, lastEndsAt = name, current.EndsAt
	chargeStart = nil
	AnimationController.PlayPlaceholder(name, move)
end

local AIRBORNE = { [Enum.HumanoidStateType.Freefall] = true, [Enum.HumanoidStateType.Jumping] = true }

local function airborne(): boolean
	return AIRBORNE[humanoid:GetState()] == true
end

-- Same checks the server runs (AttackService), so a special is only predicted when it will be accepted.
local groundParams = RaycastParams.new()

local function running(): boolean
	return (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude >= Config.RunAttackMinSpeed
end

local function highEnoughToSlam(): boolean
	groundParams.FilterDescendantsInstances = { character }
	local standing = humanoid.HipHeight + root.Size.Y / 2
	return workspace:Raycast(root.Position, Vector3.new(0, -(standing + Config.GroundSlamMinHeight), 0), groundParams) == nil
end

local function tryLight(): boolean
	if not ready() then return false end
	if not current and MovementController.IsSprinting() and weapon().Moves.RunAttack and running() and canAfford("RunAttack") then
		Net.Action:FireServer("Attack", "RunAttack")
		startMove("RunAttack")
		return true
	end
	local chain = weapon().LightChain
	local index = 1
	local previous = lastName and table.find(chain, lastName)
	if previous and os.clock() <= lastEndsAt + Config.ComboResetTime then
		index = previous % #chain + 1
	end
	if not canAfford(chain[index]) then return false end
	Net.Action:FireServer("Attack", "Light")
	startMove(chain[index])
	return true
end

local function release()
	if not chargeStart then return end
	local held = os.clock() - chargeStart
	Net.Action:FireServer("Attack", "ChargeRelease")
	startMove(if held >= weapon().ChargeMin and canAfford("Charged") then "Charged" else "Heavy")
end

local function tryCharge(): boolean
	if not ready() then return false end
	local air = weapon().AirHeavy
	if air and airborne() and highEnoughToSlam() and canAfford(air) then
		Net.Action:FireServer("Attack", "AirHeavy")
		startMove(air)
		return true
	end
	if not canAfford("Heavy") then return false end
	clearMove()
	chargeStart = os.clock()
	Net.Action:FireServer("Attack", "ChargeStart")
	AnimationController.PlayPlaceholderCharge()
	if not heavyHeld then release() end
	return true
end

local function canBlock(): boolean
	return humanoid.Health > 0
		and chargeStart == nil
		and not DodgeController.IsDodging()
		and not CombatController.BlocksDodge()
		and CombatStates.CanAct(character:GetAttribute("CombatState") or CombatStates.Idle, "Block")
end

local function endBlock(notifyServer: boolean)
	if not blockDir then return end
	blockDir = nil
	MovementController.SetSpeedModifier("Block", nil)
	if not current and not chargeStart then
		MovementController.SetFacingOverride(nil)
		AnimationController.StopPlaceholder()
	end
	if notifyServer then
		Net.Action:FireServer("Block", false)
	end
end

local function startBlock()
	clearMove()
	blockDir = aimDirection()
	if not LockOnController.GetTarget() then
		blockDir = flat(root.CFrame.LookVector).Unit
	end
	Net.Action:FireServer("Block", true)
	AnimationController.PlayPlaceholderHold("Block")
end

local function stepBlock(state: string?)
	if blockDir then
		if current or chargeStart or DodgeController.IsDodging() or INTERRUPT[state] then
			endBlock(false)
		elseif not blockHeld then
			endBlock(true)
		else
			if LockOnController.GetTarget() then blockDir = aimDirection() end
			MovementController.SetSpeedModifier("Block", BlockConfig.MoveSpeed)
			MovementController.SetFacingOverride(blockDir)
		end
	elseif blockHeld and canBlock() then
		startBlock()
	end
end

local function trySpecial(): boolean
	local special = weapon() and weapon().Special
	if not special or not ready() or not canAfford(special) then return false end
	Net.Action:FireServer("Attack", "Special")
	startMove(special)
	return true
end

local function step()
	if not character or not lunge then return end
	local now = os.clock()
	local state = character:GetAttribute("CombatState")
	if (current or chargeStart) and (DodgeController.IsDodging() or INTERRUPT[state]) then
		cancel()
	end
	stepBlock(state)

	if queued then
		if now - queued.At > Config.BufferWindow then
			queued = nil
		elseif (queued.Kind == "Light" and tryLight()) or (queued.Kind == "Heavy" and tryCharge())
			or (queued.Kind == "Special" and trySpecial()) then
			queued = nil
		end
	end

	if chargeStart then
		local w = weapon()
		if now - chargeStart >= w.ChargeMaxHold then
			release()
		else
			MovementController.SetSpeedModifier("Attack", w.ChargeMoveSpeed)
			MovementController.SetFacingOverride(LockOnController.GetTarget() and aimDirection() or nil)
			return
		end
	end

	if not current then return end
	if now >= current.EndsAt then
		clearMove()
		return
	end
	local move = current.Move
	local t = now - current.StartedAt
	local committed = t < move.Windup + move.Active
	MovementController.SetSpeedModifier("Attack", if committed then move.MoveSpeed else move.RecoverySpeed)
	local facing = if committed then current.Dir else nil
	if facing and move.SpinTurns and t >= move.Windup then
		local angle = math.min((t - move.Windup) / move.Active, 1) * move.SpinTurns * 2 * math.pi
		facing = CFrame.Angles(0, -angle, 0):VectorToWorldSpace(current.Dir)
	end
	MovementController.SetFacingOverride(facing)

	if move.Plunge and committed and airborne() then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, -move.Plunge, v.Z)
	end

	local lungeStart, lungeEnd = move.Windup * 0.5, move.Windup + move.Active
	if t >= lungeStart and t < lungeEnd then
		local span = lungeEnd - lungeStart
		local v = slideAlongWalls(current.Dir * (move.Lunge / span) * 2 * (1 - (t - lungeStart) / span))
		lunge.PlaneVelocity = Vector2.new(v.X, v.Z)
		lunge.Enabled = true
	else
		lunge.Enabled = false
	end
end

local function requestEquip(weaponName: string?)
	if weaponName and character and not CombatController.IsAttacking()
		and character:GetAttribute("Weapon") ~= weaponName
		and CombatStates.CanAct(character:GetAttribute("CombatState") or CombatStates.Idle, "Equip") then
		Net.Action:FireServer("Equip", weaponName)
	end
end

-- True while a swing is committed (windup + active): dodge is locked out until recovery.
function CombatController.BlocksDodge(): boolean
	if not current then return false end
	return os.clock() - current.StartedAt < current.Move.Windup + current.Move.Active
end

function CombatController.IsBlocking(): boolean
	return blockDir ~= nil
end

function CombatController.IsAttacking(): boolean
	return current ~= nil or chargeStart ~= nil
end

function CombatController.Init(controllers)
	MovementController = controllers.MovementController
	LockOnController = controllers.LockOnController
	DodgeController = controllers.DodgeController
	AnimationController = controllers.AnimationController
	HudController = controllers.HudController
end

function CombatController.Start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	ContextActionService:BindAction("LightAttack", function(_, inputState)
		if inputState == Enum.UserInputState.Begin and character and not tryLight() then
			queued = { Kind = "Light", At = os.clock() }
			if ready() then HudController.FlashStamina() end
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(Config.LightKeys))

	ContextActionService:BindAction("HeavyAttack", function(_, inputState)
		if not character then return Enum.ContextActionResult.Sink end
		if inputState == Enum.UserInputState.Begin then
			heavyHeld = true
			if not tryCharge() then
				queued = { Kind = "Heavy", At = os.clock() }
				if ready() then HudController.FlashStamina() end
			end
		else
			heavyHeld = false
			release()
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(Config.HeavyKeys))

	ContextActionService:BindAction("SpecialAttack", function(_, inputState)
		if inputState == Enum.UserInputState.Begin and character and not trySpecial() then
			queued = { Kind = "Special", At = os.clock() }
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(Config.SpecialKeys))

	ContextActionService:BindAction("Block", function(_, inputState)
		blockHeld = inputState == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(BlockConfig.Keys))

	ContextActionService:BindAction("EquipWeapon", function(_, inputState, input)
		if inputState ~= Enum.UserInputState.Begin or not character then return Enum.ContextActionResult.Pass end
		local equipped = character:GetAttribute("Weapon")
		local slot = table.find(Config.LoadoutKeys, input.KeyCode)
		local target
		if slot then
			-- Pressing the equipped weapon's key again puts it away (fists).
			target = if Config.Loadout[slot] == equipped then Config.Unarmed else Config.Loadout[slot]
		else
			-- Cycle: weapons in order, then fists, then back to the first.
			local index = table.find(Config.Loadout, equipped)
			target = if not index then Config.Loadout[1] elseif index == #Config.Loadout then Config.Unarmed else Config.Loadout[index + 1]
		end
		requestEquip(target)
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(table.move(Config.CycleKeys, 1, #Config.CycleKeys, #Config.LoadoutKeys + 1, table.clone(Config.LoadoutKeys))))

	RunService:BindToRenderStep("CombatController", Enum.RenderPriority.Input.Value + 3, step)
end

return CombatController
