local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config.LockOnConfig)
local CombatStates = require(ReplicatedStorage.Shared.CombatStates)

local player = Players.LocalPlayer

local LockOnController = {}
local CameraController, MovementController
local target: Model?
local lostSightAt: number?
local lastSwitch = 0
local flick = 0
local stickArmed = true
local marker: BillboardGui

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function rootOf(model: Model): BasePart?
	return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
end

local function playerRoot(): BasePart?
	return player.Character and rootOf(player.Character)
end

local function isValid(model: Model): boolean
	return model.Parent ~= nil and rootOf(model) ~= nil and model:GetAttribute("CombatState") ~= CombatStates.Dead
end

local function hasLineOfSight(origin: Vector3, model: Model): boolean
	rayParams.FilterDescendantsInstances = { player.Character, model }
	return workspace:Raycast(origin, rootOf(model).Position - origin, rayParams) == nil
end

local function candidates(): { Model }
	local root = playerRoot()
	local list = {}
	if not root then return list end
	local camPos = workspace.CurrentCamera.CFrame.Position
	for _, enemy in CollectionService:GetTagged("Enemy") do
		if enemy:IsA("Model") and isValid(enemy) and (rootOf(enemy).Position - root.Position).Magnitude <= Config.AcquireRange and hasLineOfSight(camPos, enemy) then
			table.insert(list, enemy)
		end
	end
	return list
end

local function bestTarget(exclude: Model?): Model?
	local root = playerRoot()
	if not root then return nil end
	local cf = workspace.CurrentCamera.CFrame
	local best, bestScore = nil, math.huge
	for _, enemy in candidates() do
		if enemy ~= exclude then
			local pos = rootOf(enemy).Position
			local dot = cf.LookVector:Dot((pos - cf.Position).Unit)
			if dot >= Config.ViewConeDot then
				local score = (1 - dot) * Config.AngleWeight + (pos - root.Position).Magnitude / Config.AcquireRange
				if score < bestScore then
					best, bestScore = enemy, score
				end
			end
		end
	end
	return best
end

local function setTarget(model: Model?)
	target = model
	lostSightAt = nil
	flick = 0
	local part = model and rootOf(model)
	marker.Adornee = part
	marker.Enabled = part ~= nil
	CameraController.SetLockTarget(model)
	MovementController.SetStrafeMode(model ~= nil, part)
end

local function switchTarget(direction: number)
	local now = os.clock()
	if now - lastSwitch < Config.SwitchCooldown then return end
	local camera = workspace.CurrentCamera
	local current = camera:WorldToViewportPoint(rootOf(target).Position)
	local best, bestDist = nil, math.huge
	for _, enemy in candidates() do
		if enemy ~= target then
			local screen, onScreen = camera:WorldToViewportPoint(rootOf(enemy).Position)
			local dx = screen.X - current.X
			if onScreen and math.sign(dx) == direction then
				local dist = Vector2.new(dx, screen.Y - current.Y).Magnitude
				if dist < bestDist then
					best, bestDist = enemy, dist
				end
			end
		end
	end
	if best then
		lastSwitch = now
		setTarget(best)
	end
end

local function onToggle(_, state)
	if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
	setTarget(if target then nil else bestTarget())
	return Enum.ContextActionResult.Sink
end

local function onInputChanged(input: InputObject)
	if not target then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		flick += input.Delta.X
		if math.abs(flick) >= Config.SwitchMouseThreshold then
			switchTarget(math.sign(flick))
			flick = 0
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local x = input.Position.X
		if stickArmed and math.abs(x) >= Config.SwitchStickThreshold then
			stickArmed = false
			switchTarget(math.sign(x))
		elseif math.abs(x) < Config.SwitchStickThreshold * 0.5 then
			stickArmed = true
		end
	end
end

local function update(dt: number)
	if not target then return end
	flick *= math.exp(-Config.FlickDecay * dt)
	local root = playerRoot()
	if not root then
		setTarget(nil)
	elseif not isValid(target) then
		setTarget(if Config.RetargetOnKill then bestTarget(target) else nil)
	elseif (rootOf(target).Position - root.Position).Magnitude > Config.BreakRange then
		setTarget(nil)
	elseif hasLineOfSight(workspace.CurrentCamera.CFrame.Position, target) then
		lostSightAt = nil
	else
		lostSightAt = lostSightAt or os.clock()
		if os.clock() - lostSightAt > Config.LineOfSightGrace then
			setTarget(nil)
		end
	end
end

local function buildMarker(): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "LockOnMarker"
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.ResetOnSpawn = false
	gui.Size = UDim2.fromOffset(Config.MarkerSize, Config.MarkerSize)
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromScale(1, 1)
	dot.BackgroundColor3 = Config.MarkerColor
	dot.BorderSizePixel = 0
	Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)
	local stroke = Instance.new("UIStroke", dot)
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 1.5
	dot.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

function LockOnController.GetTarget(): Model?
	return target
end

function LockOnController.Init(controllers)
	CameraController = controllers.CameraController
	MovementController = controllers.MovementController
end

function LockOnController.Start()
	marker = buildMarker()
	ContextActionService:BindAction("LockOn", onToggle, false, table.unpack(Config.ToggleInputs))
	UserInputService.InputChanged:Connect(onInputChanged)
	RunService.Heartbeat:Connect(update)
	player.CharacterAdded:Connect(function()
		if target then setTarget(nil) end
	end)
end

return LockOnController
