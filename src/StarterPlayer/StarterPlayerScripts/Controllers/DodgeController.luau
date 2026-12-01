local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.DodgeConfig)

local player = Players.LocalPlayer

local DodgeController = {}
local MovementController, LockOnController, CombatController
local character, root, mover, dodgeAlign
local dodgeStart = -math.huge
local dodgeDir = Vector3.zero
local dodgeSpeed = 0
local bufferedUntil = 0

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function onCharacter(newCharacter: Model)
	character = newCharacter
	root = newCharacter:WaitForChild("HumanoidRootPart")
	dodgeStart = -math.huge
	local attachment = Instance.new("Attachment")
	attachment.Name = "DodgeAttachment"
	attachment.Parent = root
	mover = Instance.new("LinearVelocity")
	mover.Name = "DodgeVelocity"
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	mover.PrimaryTangentAxis = Vector3.xAxis
	mover.SecondaryTangentAxis = Vector3.zAxis
	mover.Enabled = false
	mover.Parent = root
	dodgeAlign = Instance.new("AlignOrientation")
	dodgeAlign.Name = "DodgeAlign"
	dodgeAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	dodgeAlign.Attachment0 = attachment
	dodgeAlign.RigidityEnabled = true
	dodgeAlign.Enabled = false
	dodgeAlign.Parent = root
	castParams.FilterDescendantsInstances = { newCharacter }
end

local function stopDodge()
	mover.Enabled = false
	dodgeAlign.Enabled = false
end

-- Removes the part of the velocity that drives into a wall so the dodge slides along it.
local function slideAlongWalls(v: Vector3, dt: number): Vector3
	local speed = v.Magnitude
	if speed < 0.01 then return v end
	local hit = workspace:Spherecast(root.Position, Config.WallCheckRadius, v.Unit * (speed * dt + Config.WallCheckPadding), castParams)
	if not hit or math.abs(hit.Normal.Y) > 0.7 then return v end
	local normal = flat(hit.Normal).Unit
	local into = v:Dot(normal)
	return if into < 0 then v - normal * into else v
end

local function setFacing(direction: Vector3)
	local cf = CFrame.lookAlong(root.Position, direction)
	root.CFrame = cf
	local align = root:FindFirstChild("FacingAlign")
	if align then
		align.CFrame = cf.Rotation
	end
end

-- Returns world dodge direction, facing direction, and distance.
local function resolveDirection(): (Vector3, Vector3, number)
	local move = MovementController.GetMoveDirection()
	local target = LockOnController.GetTarget()
	local targetRoot = target and (target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart)

	if targetRoot then
		local forward = flat(targetRoot.Position - root.Position)
		forward = if forward.Magnitude > 0.1 then forward.Unit else flat(root.CFrame.LookVector).Unit
		if move.Magnitude < 0.2 then
			return -forward, forward, Config.BackstepDistance
		end
		local camForward = flat(workspace.CurrentCamera.CFrame.LookVector).Unit
		local camRight = Vector3.new(-camForward.Z, 0, camForward.X)
		local right = Vector3.new(-forward.Z, 0, forward.X)
		local dir = (right * move:Dot(camRight) + forward * move:Dot(camForward)).Unit
		return dir, forward, Config.Distance
	end

	if move.Magnitude < 0.2 then
		local back = -flat(root.CFrame.LookVector).Unit
		return back, -back, Config.BackstepDistance
	end
	local dir = move.Unit
	return dir, dir, Config.Distance
end

-- The replicated CombatState trails this client's own dodges and swings by a ping; predict the end of both locally.
local function predictedState(): string
	local state = character:GetAttribute("CombatState") or CombatStates.Idle
	if state == CombatStates.Dodging then
		local t = os.clock() - dodgeStart
		if t >= Config.Duration + Config.Recovery then return CombatStates.Idle end
		if t >= Config.Duration then return CombatStates.Recovering end
	elseif state == CombatStates.Attacking and CombatController.IsAttacking() and not CombatController.BlocksDodge() then
		return CombatStates.Recovering
	end
	return state
end

local function canDodge(): boolean
	if not root or not root.Parent then return false end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil
		and humanoid.Health > 0
		and os.clock() - dodgeStart >= Config.Cooldown
		and not CombatController.BlocksDodge()
		and CombatStates.CanAct(predictedState(), "Dodge")
end

local function tryDodge(): boolean
	if not canDodge() then return false end
	local dir, face, distance = resolveDirection()
	dodgeStart = os.clock()
	dodgeDir = dir
	dodgeSpeed = distance * (Config.Falloff + 1) / Config.Duration
	bufferedUntil = 0
	setFacing(face)
	dodgeAlign.CFrame = root.CFrame.Rotation
	mover.MaxForce = root.AssemblyMass * Config.MaxAcceleration
	mover.Enabled = true
	dodgeAlign.Enabled = true
	Net.Action:FireServer("Dodge", dir)
	return true
end

local function step(dt: number)
	if not mover then return end
	if bufferedUntil > 0 and os.clock() <= bufferedUntil then
		tryDodge()
	end
	if not mover.Enabled then return end
	local alpha = (os.clock() - dodgeStart) / Config.Duration
	local state = character:GetAttribute("CombatState")
	if alpha >= 1 or state == CombatStates.Staggered or state == CombatStates.KnockedDown or state == CombatStates.Dead then
		stopDodge()
		return
	end
	local v = slideAlongWalls(dodgeDir * dodgeSpeed * (1 - alpha) ^ Config.Falloff, dt)
	mover.PlaneVelocity = Vector2.new(v.X, v.Z)
end

local function onInput(_, inputState)
	if inputState == Enum.UserInputState.Begin and not tryDodge() then
		bufferedUntil = os.clock() + Config.BufferWindow
	end
	return Enum.ContextActionResult.Sink
end

function DodgeController.PredictedState(): string
	return if character then predictedState() else CombatStates.Idle
end

function DodgeController.IsDodging(): boolean
	return mover ~= nil and mover.Enabled
end

function DodgeController.Init(controllers)
	MovementController = controllers.MovementController
	LockOnController = controllers.LockOnController
	CombatController = controllers.CombatController
end

function DodgeController.Start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	ContextActionService:BindAction("Dodge", onInput, false, table.unpack(Config.Keys))
	RunService:BindToRenderStep("DodgeController", Enum.RenderPriority.Input.Value + 2, step)
end

return DodgeController
