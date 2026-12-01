local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.MovementConfig).Camera
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local CameraController = {}

local movement
local yaw, pitch = 0, Config.StartPitch
local pivot: Vector3?
local armLength = math.huge
local closeness = 0
local lockTarget: Model?
local freeCursor = false
local gamepadLook = Vector2.zero

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude

local function alpha(sharpness: number, dt: number): number
	return 1 - math.exp(-sharpness * dt)
end

local function shortest(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

local function targetPosition(target: Model): Vector3
	local part = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	return if part then part.Position else target:GetPivot().Position
end

local function step(dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = if freeCursor then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = freeCursor

	local locked = lockTarget ~= nil and lockTarget.Parent ~= nil
	local desiredCloseness = 0

	if locked then
		local toTarget = targetPosition(lockTarget) + Vector3.new(0, Config.LockFocusHeight - Config.PivotHeight, 0) - root.Position
		local flatDistance = Vector2.new(toTarget.X, toTarget.Z).Magnitude
		desiredCloseness = math.clamp((Config.LockFarDistance - flatDistance) / (Config.LockFarDistance - Config.LockCloseDistance), 0, 1)
		local a = alpha(Config.FocusSharpness, dt)
		if flatDistance > 1 then
			yaw += shortest(yaw, math.atan2(-toTarget.X, -toTarget.Z)) * a
		end
		local trackedPitch = math.atan2(toTarget.Y, math.max(flatDistance, Config.LockCloseDistance)) + Config.FocusPitchOffset
		local desiredPitch = trackedPitch + (Config.LockClosePitch - trackedPitch) * closeness
		pitch += (math.clamp(desiredPitch, Config.MinPitch, Config.LockMaxPitch) - pitch) * a
	else
		local look = gamepadLook * Config.GamepadSensitivity * dt
		if not freeCursor then
			look += UserInputService:GetMouseDelta() * Config.MouseSensitivity * UserGameSettings.MouseSensitivity
		end
		yaw -= look.X
		pitch = math.clamp(pitch - look.Y, Config.MinPitch, Config.MaxPitch)
	end

	closeness += (desiredCloseness - closeness) * alpha(Config.LockCloseSharpness, dt)

	local desiredPivot = root.Position + Vector3.new(0, Config.PivotHeight + Config.LockCloseExtraHeight * closeness, 0)
	if not pivot or (desiredPivot - pivot).Magnitude > Config.SnapDistance then
		pivot = desiredPivot
	else
		local h, v = alpha(Config.FollowSharpness, dt), alpha(Config.VerticalFollowSharpness, dt)
		local d = desiredPivot - pivot
		pivot += Vector3.new(d.X * h, d.Y * v, d.Z * h)
	end

	local rotation = CFrame.fromOrientation(pitch, yaw, 0)
	local arm = rotation:VectorToWorldSpace(Vector3.new(Config.ShoulderOffset, 0, Config.Distance + Config.LockCloseExtraDistance * closeness))
	castParams.FilterDescendantsInstances = { character }
	local hit = workspace:Spherecast(pivot, Config.CollisionRadius, arm, castParams)
	local allowed = if hit then hit.Distance else arm.Magnitude
	if allowed < armLength then
		armLength = allowed
	else
		armLength += (allowed - armLength) * alpha(Config.CollisionReturnSharpness, dt)
	end

	camera.CFrame = CFrame.new(pivot + arm.Unit * armLength) * rotation

	local fov = if movement.IsSprinting() then Config.SprintFOV else Config.FOV
	camera.FieldOfView += (fov - camera.FieldOfView) * alpha(Config.FOVSharpness, dt)
end

local function onCharacter(character: Model)
	pivot = nil
	lockTarget = nil
	local root = character:WaitForChild("HumanoidRootPart")
	local look = root.CFrame.LookVector
	yaw = math.atan2(-look.X, -look.Z)
	pitch = Config.StartPitch
end

function CameraController.Init(controllers)
	movement = controllers.MovementController
end

function CameraController.Start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Config.FreeCursorKey then
			freeCursor = not freeCursor
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local stick = Vector2.new(input.Position.X, -input.Position.Y)
			gamepadLook = if stick.Magnitude > Config.GamepadDeadzone then stick else Vector2.zero
		end
	end)

	RunService:BindToRenderStep("CameraController", Enum.RenderPriority.Camera.Value + 1, step)
end

function CameraController.SetLockTarget(target: Model?)
	lockTarget = target
end

function CameraController.SetCursorFree(free: boolean)
	freeCursor = free
end

function CameraController.GetLockTarget(): Model?
	return lockTarget
end

function CameraController.GetYaw(): number
	return yaw
end

return CameraController
