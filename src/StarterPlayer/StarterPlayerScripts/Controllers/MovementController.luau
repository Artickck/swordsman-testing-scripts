local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.MovementConfig)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local MovementController = {}

local character, humanoid, root, align
local velocity = Vector3.zero
local moveDirection = Vector3.zero
local sprintHeld = false
local jumpHeld = false
local sprinting = false
local strafeEnabled = false
local strafeTarget: BasePart?
local speedModifiers: { [string]: number } = {}
local facingOverride: Vector3?
local animation
local airJumps = 0
local flipDirection = "Front"

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function yawOf(v: Vector3): number
	return math.atan2(-v.X, -v.Z)
end

local function readMoveInput(): Vector2
	local x, y = 0, 0
	if not UserInputService:GetFocusedTextBox() then
		for key, axis in Config.MoveKeys do
			if UserInputService:IsKeyDown(key) then
				x += axis.X
				y += axis.Y
			end
		end
	end
	local input = Vector2.new(x, y)
	for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if state.KeyCode == Enum.KeyCode.Thumbstick1 then
			local stick = Vector2.new(state.Position.X, state.Position.Y)
			if stick.Magnitude > Config.GamepadDeadzone then
				input += stick
			end
		end
	end
	return if input.Magnitude > 1 then input.Unit else input
end

local function onCharacter(newCharacter: Model)
	align = nil
	character = newCharacter
	humanoid = newCharacter:WaitForChild("Humanoid")
	root = newCharacter:WaitForChild("HumanoidRootPart")
	humanoid.AutoRotate = false
	velocity = Vector3.zero
	airJumps = 0

	local attachment = Instance.new("Attachment")
	attachment.Name = "FacingAttachment"
	attachment.Parent = root

	local newAlign = Instance.new("AlignOrientation")
	newAlign.Name = "FacingAlign"
	newAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	newAlign.Attachment0 = attachment
	newAlign.RigidityEnabled = true
	newAlign.CFrame = CFrame.Angles(0, yawOf(root.CFrame.LookVector), 0)
	newAlign.Parent = root
	align = newAlign
end

local function step(dt: number)
	if not align or humanoid.Health <= 0 then
		return
	end

	local state = character:GetAttribute("CombatState")
	local blocked = Config.BlockedStates[state]

	local forward = flat(camera.CFrame.LookVector).Unit
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local input = readMoveInput()
	local target = if blocked then Vector3.zero else right * input.X + forward * input.Y
	moveDirection = target
	if input.Y > 0.5 then
		flipDirection = "Front"
	elseif input.Y < -0.5 then
		flipDirection = "Back"
	end
	if humanoid.FloorMaterial ~= Enum.Material.Air then
		airJumps = 0
	end
	if jumpHeld and not blocked then
		humanoid.Jump = true
	end

	local rate = target.Magnitude >= velocity.Magnitude and Config.Acceleration or Config.Deceleration
	velocity = velocity:Lerp(target, 1 - math.exp(-rate * dt))
	humanoid:Move(velocity, false)

	sprinting = sprintHeld and not blocked and target.Magnitude > 0.5
	local speedScale = 1
	for _, scale in speedModifiers do
		speedScale *= scale
	end
	humanoid.WalkSpeed = (sprinting and Config.SprintSpeed or Config.WalkSpeed) * speedScale

	local canTurn = not Config.NoTurnStates[state]
	align.Enabled = canTurn
	if not canTurn then
		return
	end

	if facingOverride then
		align.CFrame = CFrame.Angles(0, yawOf(facingOverride), 0)
		return
	end

	local face, turnSpeed
	if Config.FaceTargetWhenLocked and strafeEnabled and strafeTarget and strafeTarget.Parent then
		face, turnSpeed = flat(strafeTarget.Position - root.Position), Config.StrafeTurnSpeed
	elseif velocity.Magnitude > 0.1 then
		face, turnSpeed = velocity, Config.TurnSpeed
	end
	if face and face.Magnitude > 0.05 then
		local current = yawOf(root.CFrame.LookVector)
		local delta = (yawOf(face) - current + math.pi) % (2 * math.pi) - math.pi
		align.CFrame = CFrame.Angles(0, current + delta * (1 - math.exp(-turnSpeed * dt)), 0)
	end
end

local function jump()
	if not align or Config.BlockedStates[character:GetAttribute("CombatState")] then
		return
	end
	if humanoid.FloorMaterial ~= Enum.Material.Air then
		humanoid.Jump = true
	elseif airJumps < Config.AirJumps and humanoid:GetState() ~= Enum.HumanoidStateType.Swimming then
		airJumps += 1
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * workspace.Gravity * Config.AirJumpHeight), v.Z)
		local clip = "Flip" .. flipDirection
		if animation.HasClip(clip) then
			animation.Play(clip, 0.05)
		end
	end
end

function MovementController.Init(controllers)
	animation = controllers.AnimationController
end

function MovementController.Start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	ContextActionService:BindAction("Sprint", function(_, inputState)
		sprintHeld = inputState == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(Config.SprintKeys))

	ContextActionService:BindAction("Jump", function(_, inputState)
		jumpHeld = inputState == Enum.UserInputState.Begin
		if jumpHeld then
			jump()
		end
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(Config.JumpKeys))

	RunService:BindToRenderStep("MovementController", Enum.RenderPriority.Input.Value + 1, step)
end

function MovementController.SetStrafeMode(enabled: boolean, faceTarget: BasePart?)
	strafeEnabled = enabled
	strafeTarget = enabled and faceTarget or nil
end

-- Combat slowdowns: multiplier per source key, nil removes it.
function MovementController.SetSpeedModifier(key: string, scale: number?)
	speedModifiers[key] = scale
end

-- Snaps facing to a flat direction and ignores movement turning until cleared with nil.
function MovementController.SetFacingOverride(direction: Vector3?)
	facingOverride = if direction and direction.Magnitude > 0.05 then direction else nil
end

function MovementController.GetMoveDirection(): Vector3
	return moveDirection
end

function MovementController.IsSprinting(): boolean
	return sprinting
end

return MovementController
