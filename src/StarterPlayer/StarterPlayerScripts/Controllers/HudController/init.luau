local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.StaminaConfig).Hud
local WeaponConfig = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local TweenService = game:GetService("TweenService")

local SLOT_SIZE = 72
local SLOT_GAP = 8
local EQUIPPED = Color3.fromRGB(235, 210, 120)
local IDLE = Color3.fromRGB(90, 90, 90)

local player = Players.LocalPlayer

-- Stamina bar: reads the server-replicated "Stamina"/"MaxStamina" character attributes.
local HudController = {}
local character: Model?
local frame, fill, trail, stroke
local shown, trailValue, fade = 1, 1, 1
local slots: { [string]: { Frame: Frame, Stroke: UIStroke, Scale: UIScale, Label: TextLabel } } = {}
local weaponConnection: RBXScriptConnection?
local fullSince, flashUntil = 0, 0

local function bar(name: string, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = z
	Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
	f.Parent = frame
	return f
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false

	frame = Instance.new("Frame")
	frame.Name = "Stamina"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = Config.Position
	frame.Size = UDim2.fromOffset(Config.Width, Config.Height)
	frame.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	frame.BorderSizePixel = 0
	Instance.new("UICorner", frame).CornerRadius = UDim.new(1, 0)
	stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 1.5
	stroke.Parent = frame
	frame.Parent = gui

	trail = bar("Trail", Config.TrailColor, 2)
	fill = bar("Fill", Config.Color, 3)

	local loadout = Instance.new("Frame")
	loadout.Name = "Loadout"
	loadout.AnchorPoint = Vector2.new(1, 1)
	loadout.Position = UDim2.new(1, -24, 1, -24)
	loadout.Size = UDim2.fromOffset(#WeaponConfig.Loadout * (SLOT_SIZE + SLOT_GAP), SLOT_SIZE)
	loadout.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, SLOT_GAP)
	layout.Parent = loadout

	for index, weaponName in WeaponConfig.Loadout do
		local slot = Instance.new("Frame")
		slot.Name = weaponName
		slot.LayoutOrder = index
		slot.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		slot.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
		slot.BackgroundTransparency = 0.35
		Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 8)
		local slotStroke = Instance.new("UIStroke")
		slotStroke.Thickness = 2
		slotStroke.Color = IDLE
		slotStroke.Parent = slot
		local scale = Instance.new("UIScale")
		scale.Parent = slot

		local key = Instance.new("TextLabel")
		key.Name = "Key"
		key.BackgroundTransparency = 1
		key.Position = UDim2.fromOffset(6, 4)
		key.Size = UDim2.fromOffset(16, 16)
		key.Font = Enum.Font.GothamBold
		key.TextSize = 14
		key.TextColor3 = Color3.fromRGB(200, 200, 200)
		key.TextXAlignment = Enum.TextXAlignment.Left
		key.Text = tostring(index)
		key.Parent = slot

		local label = Instance.new("TextLabel")
		label.Name = "Name"
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -6)
		label.Size = UDim2.new(1, -8, 0, 32)
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 12
		label.TextWrapped = true
		label.TextYAlignment = Enum.TextYAlignment.Bottom
		label.Text = WeaponConfig.Weapons[weaponName].DisplayName or weaponName
		label.Parent = slot

		slot.Parent = loadout
		slots[weaponName] = { Frame = slot, Stroke = slotStroke, Scale = scale, Label = label }
	end
	loadout.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function step(dt: number)
	if not character then return end
	local now = os.clock()
	local max = character:GetAttribute("MaxStamina") or 1
	local value = math.clamp((character:GetAttribute("Stamina") or max) / max, 0, 1)

	shown += (value - shown) * (1 - math.exp(-20 * dt))
	if shown >= trailValue then
		trailValue = shown
	else
		trailValue += (shown - trailValue) * (1 - math.exp(-3 * dt))
	end
	fill.Size = UDim2.fromScale(shown, 1)
	trail.Size = UDim2.fromScale(trailValue, 1)
	fill.BackgroundColor3 = if value <= 0 or now < flashUntil then Config.ExhaustedColor else Config.Color

	if value < 1 then fullSince = now end
	local target = if now - fullSince > Config.HideDelay then 1 else 0
	fade += (target - fade) * (1 - math.exp(-8 * dt))
	frame.BackgroundTransparency = 0.4 + 0.6 * fade
	fill.BackgroundTransparency = fade
	trail.BackgroundTransparency = 0.3 + 0.7 * fade
	stroke.Transparency = 0.5 + 0.5 * fade
end

local function refreshLoadout(animate: boolean)
	local equipped = character and character:GetAttribute("Weapon")
	for weaponName, slot in slots do
		local on = weaponName == equipped
		slot.Stroke.Color = if on then EQUIPPED else IDLE
		slot.Frame.BackgroundTransparency = if on then 0.1 else 0.3
		slot.Label.TextColor3 = if on then Color3.new(1, 1, 1) else Color3.fromRGB(175, 175, 175)
		if on and animate then
			slot.Scale.Scale = 1.15
			TweenService:Create(slot.Scale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end
end

-- Brief red flash when an action is refused for lack of stamina.
function HudController.FlashStamina()
	flashUntil = os.clock() + 0.35
	fullSince = os.clock()
end

function HudController.Init(controllers) end

function HudController.Start()
	build()
	local function onCharacter(newCharacter: Model)
		character = newCharacter
		shown, trailValue = 1, 1
		if weaponConnection then weaponConnection:Disconnect() end
		weaponConnection = newCharacter:GetAttributeChangedSignal("Weapon"):Connect(function()
			refreshLoadout(true)
		end)
		refreshLoadout(false)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then onCharacter(player.Character) end
	RunService.RenderStepped:Connect(step)
	require(script.DamageNumbers).Start()
end

return HudController
