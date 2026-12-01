local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.AdminConfig)
local AttributeConfig = require(ReplicatedStorage.Shared.Config.AttributeConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local Damage = require(ReplicatedStorage.Shared.Damage)

-- Debug panel (F2). Fly/noclip run locally on the client-owned character; god/stamina/spawns go to AdminService.
local AdminController = {}
local player = Players.LocalPlayer
local CameraController, MovementController
local state = { Fly = false, Noclip = false, God = false, InfStamina = false, Debug = false }
local speedIndex = 1
local speedButton: TextButton
local buttons: { [string]: TextButton } = {}
local panel: Frame
local open = false
local flyVelocity: LinearVelocity?
local collisionBackup: { [BasePart]: boolean } = {}
local attributeLabels: { [string]: TextLabel } = {}
local statsLabel: TextLabel
local nextStatsUpdate = 0
local lastDealt, lastTaken = 0, 0

local ON, OFF = Color3.fromRGB(70, 150, 90), Color3.fromRGB(55, 55, 60)

local function send(command: string, value: any?)
	Net.Action:FireServer("Admin", { Command = command, Value = value })
end

local function setFly(enabled: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if flyVelocity then flyVelocity:Destroy() flyVelocity = nil end
	if not humanoid or not root then return end
	humanoid.PlatformStand = enabled
	if enabled then
		local velocity = Instance.new("LinearVelocity")
		velocity.Name = "AdminFly"
		velocity.Attachment0 = root:FindFirstChild("RootAttachment") or Instance.new("Attachment", root)
		velocity.MaxForce = math.huge
		velocity.VectorVelocity = Vector3.zero
		velocity.Parent = root
		flyVelocity = velocity
	else
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function restoreCollision()
	for part, canCollide in collisionBackup do
		if part.Parent then part.CanCollide = canCollide end
	end
	table.clear(collisionBackup)
end

local function updateStats(character: Model)
	for name, label in attributeLabels do
		label.Text = ("%s  %d"):format(name, player:GetAttribute(name) or 0)
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	-- Preview from base attributes (ignores modifiers; none exist yet).
	local weapon = WeaponConfig.Weapons[character:GetAttribute("Weapon")]
	local scale = Damage.Scale(weapon and weapon.Scaling, player:GetAttributes())
	statsLabel.Text = ("HP %d / %d\nStamina %d / %d\nWeapon base %d  x%.2f   Reduction %d%%\nLast hit dealt %.1f   taken %.1f"):format(
		math.ceil(humanoid.Health), humanoid.MaxHealth,
		math.ceil(character:GetAttribute("Stamina") or 0), character:GetAttribute("MaxStamina") or 0,
		weapon and weapon.BaseDamage or 0, scale,
		math.round((character:GetAttribute("PhysicalDamageReduction") or 0) * 100),
		lastDealt, lastTaken
	)
end

local function stepped()
	local character = player.Character
	if not character then return end
	if open and os.clock() >= nextStatsUpdate then
		nextStatsUpdate = os.clock() + 0.1
		updateStats(character)
	end
	if state.Noclip then
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide then
				if collisionBackup[part] == nil then collisionBackup[part] = true end
				part.CanCollide = false
			end
		end
	end
	if flyVelocity then
		local up = (UserInputService:IsKeyDown(Config.FlyUpKey) and 1 or 0) - (UserInputService:IsKeyDown(Config.FlyDownKey) and 1 or 0)
		local speed = Config.FlySpeed * (if MovementController.IsSprinting() then Config.FlySprintMultiplier else 1)
		flyVelocity.VectorVelocity = (MovementController.GetMoveDirection() + Vector3.new(0, up, 0)) * speed
	end
end

local function refresh(name: string)
	local button = buttons[name]
	button.BackgroundColor3 = if state[name] then ON else OFF
	button.Text = button:GetAttribute("Label") .. (if state[name] then "  ON" else "  OFF")
end

local function toggle(name: string)
	state[name] = not state[name]
	if name == "Fly" then
		setFly(state.Fly)
	elseif name == "Noclip" then
		if not state.Noclip then restoreCollision() end
	elseif name == "Debug" then
		send("Debug", state.Debug)
		return
	else
		send(name, state[name])
	end
	refresh(name)
end

local function applySpeed()
	local scale = Config.SpeedSteps[speedIndex]
	MovementController.SetSpeedModifier("Admin", if scale ~= 1 then scale else nil)
	speedButton.Text = ("Speed  %sx"):format(scale)
	speedButton.BackgroundColor3 = if scale ~= 1 then ON else OFF
end

local function makeButton(parent: Instance, text: string, order: number, onClick: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.LayoutOrder = order
	button.Size = UDim2.new(1, 0, 0, 30)
	button.BackgroundColor3 = OFF
	button.AutoButtonColor = true
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamMedium
	button.TextSize = 14
	button.TextColor3 = Color3.fromRGB(235, 235, 235)
	button.Text = text
	Instance.new("UICorner", button).CornerRadius = UDim.new(0, 6)
	button.Activated:Connect(onClick)
	button.Parent = parent
	return button
end

local function makeText(parent: Instance, order: number, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = size
	label.TextColor3 = Color3.fromRGB(220, 220, 220)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Parent = parent
	return label
end

-- Test-only attribute tuning (not a stat allocation UI): +/- per attribute and a live readout of derived values.
local function buildAttributes(order: number)
	local section = Instance.new("Frame")
	section.LayoutOrder = order
	section.Size = UDim2.new(1, 0, 0, 0)
	section.AutomaticSize = Enum.AutomaticSize.Y
	section.BackgroundTransparency = 1
	section.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = section

	makeText(section, 0, 13).Text = "Attributes"
	for index, name in AttributeConfig.Order do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 26)
		row.BackgroundTransparency = 1
		row.Parent = section
		local label = makeText(row, 0, 13)
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.new(1, -60, 1, 0)
		attributeLabels[name] = label
		for i, delta in { -AttributeConfig.AdminStep, AttributeConfig.AdminStep } do
			local button = makeButton(row, if delta < 0 then "-" else "+", i, function()
				send("Attribute", { Name = name, Delta = delta })
			end)
			button.Size = UDim2.fromOffset(26, 26)
			button.Position = UDim2.new(1, if delta < 0 then -56 else -26, 0, 0)
		end
	end
	statsLabel = makeText(section, 10, 12)
	statsLabel.TextColor3 = Color3.fromRGB(170, 200, 150)
	makeButton(section, "Reset attributes", 11, function() send("ResetAttributes") end)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Admin"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10

	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, 24, 0.5, 0)
	panel.Size = UDim2.fromOffset(200, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	panel.BackgroundTransparency = 0.2
	panel.BorderSizePixel = 0
	panel.Visible = false
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
	local padding = Instance.new("UIPadding")
	for _, side in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		padding[side] = UDim.new(0, 10)
	end
	padding.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = panel

	local title = Instance.new("TextLabel")
	title.LayoutOrder = 0
	title.Size = UDim2.new(1, 0, 0, 22)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.TextColor3 = Color3.fromRGB(235, 210, 120)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "Admin  [" .. Config.ToggleKey.Name .. "]"
	title.Parent = panel

	for order, entry in { { "Fly", "Fly" }, { "Noclip", "No clip" }, { "God", "Inf health" }, { "InfStamina", "Inf stamina" }, { "Debug", "Debug view" } } do
		local name, label = entry[1], entry[2]
		local button = makeButton(panel, label, order, function() toggle(name) end)
		button:SetAttribute("Label", label)
		buttons[name] = button
		refresh(name)
	end
	makeButton(panel, "Heal + refill stamina", 6, function() send("Heal") end)
	speedButton = makeButton(panel, "", 7, function()
		speedIndex = speedIndex % #Config.SpeedSteps + 1
		applySpeed()
	end)
	applySpeed()
	buildAttributes(8)

	for index, enemy in Config.Spawnable do
		makeButton(panel, "Spawn " .. enemy, 10 + index, function() send("Spawn", enemy) end)
	end
	makeButton(panel, "Clear spawned", 100, function() send("ClearSpawned") end).BackgroundColor3 = Color3.fromRGB(120, 50, 50)

	local hint = Instance.new("TextLabel")
	hint.LayoutOrder = 101
	hint.Size = UDim2.new(1, 0, 0, 16)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 11
	hint.TextColor3 = Color3.fromRGB(150, 150, 150)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.Text = ("Fly: WASD, %s up, %s down, Shift fast"):format(Config.FlyUpKey.Name, Config.FlyDownKey.Name)
	hint.Parent = panel

	panel.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function onCharacter(character: Model)
	table.clear(collisionBackup)
	flyVelocity = nil
	if state.Fly then
		character:WaitForChild("HumanoidRootPart")
		character:WaitForChild("Humanoid")
		setFly(true)
	end
end

function AdminController.Init(controllers)
	CameraController = controllers.CameraController
	MovementController = controllers.MovementController
end

function AdminController.Start()
	if not Config.IsAdmin(player) then return end
	build()
	local function syncDebug()
		state.Debug = workspace:GetAttribute("DebugView") == true
		refresh("Debug")
	end
	workspace:GetAttributeChangedSignal("DebugView"):Connect(syncDebug)
	syncDebug()
	player.CharacterAdded:Connect(onCharacter)
	RunService.Stepped:Connect(stepped)
	Net.Event.OnClientEvent:Connect(function(name, attacker, target, info)
		if name ~= "Hit" or typeof(info) ~= "table" then return end
		if attacker == player.Character then lastDealt = info.Damage end
		if target == player.Character then lastTaken = info.Damage end
	end)
	ContextActionService:BindActionAtPriority("ToggleAdmin", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			open = not open
			panel.Visible = open
			CameraController.SetCursorFree(open)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Config.ToggleKey)
end

return AdminController
