local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local ContextActionService = game:GetService("ContextActionService")

local Config = ReplicatedStorage.Shared.Config
local MovementConfig = require(Config.MovementConfig)
local LockOnConfig = require(Config.LockOnConfig)
local DodgeConfig = require(Config.DodgeConfig)
local BlockConfig = require(Config.BlockConfig)
local WeaponConfig = require(Config.WeaponConfig)

local TOGGLE_KEY = Enum.KeyCode.Period
local WIDTH = 270
local NAME_WIDTH = 0.62
local ROW_HEIGHT = 24
local KEY_COLOR = Color3.fromRGB(235, 210, 120)

local ALIASES = {
	MouseButton1 = "LMB",
	MouseButton2 = "RMB",
	MouseButton3 = "MMB",
	LeftShift = "Shift",
	LeftControl = "Ctrl",
	LeftAlt = "Alt",
	One = "1",
	Two = "2",
	Three = "3",
	Period = ".",
}

-- Right-side key reference, built from the live input configs. Toggle with ".".
local ControlsController = {}
local panel: Frame
local hint: TextLabel
local visible = true

local function keys(list: { EnumItem }): string
	local names = {}
	for _, input in list do
		if not (input.Name:find("^Button") or input.Name:find("^Thumbstick")) then
			table.insert(names, ALIASES[input.Name] or input.Name)
		end
	end
	return table.concat(names, " / ")
end

local function rows()
	return {
		{ "Move", "W A S D" },
		{ "Sprint", keys(MovementConfig.SprintKeys) },
		{ "Jump", keys(MovementConfig.JumpKeys) },
		{ "Dodge", keys(DodgeConfig.Keys) },
		{ "Lock on", keys(LockOnConfig.ToggleInputs) },
		{ "Light attack", keys(WeaponConfig.LightKeys) },
		{ "Heavy (hold: charge)", keys(WeaponConfig.HeavyKeys) },
		{ "Special", keys(WeaponConfig.SpecialKeys) },
		{ "Block (tap: parry)", keys(BlockConfig.Keys) },
		{ "Switch weapon", keys(WeaponConfig.LoadoutKeys) },
		{ "Free cursor", keys({ MovementConfig.Camera.FreeCursorKey }) },
	}
end

local function label(parent: Instance, text: string, xAlign: Enum.TextXAlignment, color: Color3, font: Enum.Font): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	local right = xAlign == Enum.TextXAlignment.Right
	l.Size = UDim2.fromScale(if right then 1 - NAME_WIDTH else NAME_WIDTH, 1)
	l.Position = if right then UDim2.fromScale(NAME_WIDTH, 0) else UDim2.new()
	l.Font = font
	l.TextSize = 14
	l.TextColor3 = color
	l.TextXAlignment = xAlign
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = text
	l.Parent = parent
	return l
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Controls"
	gui.ResetOnSpawn = false

	local list = rows()
	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, -24, 0.5, 0)
	panel.Size = UDim2.fromOffset(WIDTH, (#list + 1) * ROW_HEIGHT + 20)
	panel.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	panel.BackgroundTransparency = 0.35
	panel.BorderSizePixel = 0
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	for index, row in list do
		local line = Instance.new("Frame")
		line.BackgroundTransparency = 1
		line.LayoutOrder = index
		line.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		label(line, row[1], Enum.TextXAlignment.Left, Color3.fromRGB(210, 210, 210), Enum.Font.GothamMedium)
		label(line, row[2], Enum.TextXAlignment.Right, KEY_COLOR, Enum.Font.GothamBold)
		line.Parent = panel
	end

	local footer = Instance.new("Frame")
	footer.BackgroundTransparency = 1
	footer.LayoutOrder = #list + 1
	footer.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	label(footer, "Hide controls", Enum.TextXAlignment.Left, Color3.fromRGB(140, 140, 140), Enum.Font.Gotham).TextSize = 12
	label(footer, ".", Enum.TextXAlignment.Right, Color3.fromRGB(140, 140, 140), Enum.Font.GothamBold).TextSize = 12
	footer.Parent = panel
	panel.Parent = gui

	hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(1, 0.5)
	hint.Position = UDim2.new(1, -24, 0.5, 0)
	hint.Size = UDim2.fromOffset(120, 22)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 12
	hint.TextColor3 = Color3.fromRGB(200, 200, 200)
	hint.TextStrokeTransparency = 0.6
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.Text = "[.] Controls"
	hint.Visible = false
	hint.Parent = gui

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function ControlsController.SetVisible(show: boolean)
	visible = show
	hint.Visible = not show
	local x = if show then -24 else WIDTH + 40
	TweenService:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Position = UDim2.new(1, x, 0.5, 0) }):Play()
end

function ControlsController.Init(controllers) end

function ControlsController.Start()
	build()
	-- Roblox's emote wheel also listens on "."; this game has no emotes.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
	ContextActionService:BindActionAtPriority("ToggleControls", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			ControlsController.SetVisible(not visible)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, TOGGLE_KEY)
end

return ControlsController
