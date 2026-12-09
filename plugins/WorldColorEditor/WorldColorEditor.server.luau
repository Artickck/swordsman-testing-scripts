-- World Colors: a small Studio plugin for tinting grass, foliage and dirt/stone in the world.
-- Chosen colours are stored as attributes on ReplicatedStorage.WorldColors so they survive restarts
-- and can be re-applied after ServerStorage.ArenaBuilders.StartingArea rebuilds the map.

local CHS = game:GetService("ChangeHistoryService")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if RunService:IsRunning() then return end

local ROOTS = { "StartingArea", "StartingAreaDressing" }
local STORE_NAME = "WorldColors"

local function hex(h) return Color3.fromHex(h) end

local function canopyKind(p)
	local c = p.Color
	return if c.G < 0.5 then "DeepCanopy" else "Canopy"
end

local function under(p, name)
	local a = p.Parent
	while a and a ~= workspace do
		if a.Name == name then return true end
		a = a.Parent
	end
	return false
end

-- Each entry: Key (attribute name), Label, Default colour, and either Material (terrain) or Match(part) -> bool.
-- Store-only entries (no Material/Match) are read by systems at runtime, e.g. the grass system.
local SECTIONS = {
	{ Title = "Grass", Rows = {
		{ Key = "TerrainGrass", Label = "Grass ground", Default = hex("6f7e3e"), Material = Enum.Material.Grass },
		{ Key = "TerrainLeafyGrass", Label = "Forest grass ground", Default = hex("6a8640"), Material = Enum.Material.LeafyGrass },
		{ Key = "GrassClumps", Label = "Grass clumps (grass system)", Default = hex("6f8a45") },
	} },
	{ Title = "Foliage", Rows = {
		{ Key = "Canopy", Label = "Tree leaves", Default = hex("5a9650"), Match = function(p)
			return (p.Name == "Canopy" or p.Name == "CanopyChunk") and (p:GetAttribute("WCGroup") or canopyKind(p)) == "Canopy"
		end },
		{ Key = "DeepCanopy", Label = "Deep forest leaves", Default = hex("37643c"), Match = function(p)
			return (p.Name == "Canopy" or p.Name == "CanopyChunk") and (p:GetAttribute("WCGroup") or canopyKind(p)) == "DeepCanopy"
		end },
		{ Key = "Trunk", Label = "Tree trunks", Default = hex("64503c"), Match = function(p)
			return p.Name == "Trunk" or p.Name == "TrunkChunk"
		end },
	} },
	{ Title = "Dirt & stone", Rows = {
		{ Key = "TerrainGround", Label = "Dirt / paths", Default = hex("8c8268"), Material = Enum.Material.Ground },
		{ Key = "TerrainMud", Label = "Mud", Default = hex("797062"), Material = Enum.Material.Mud },
		{ Key = "TerrainRock", Label = "Terrain rock + rock parts", Default = hex("636466"), Material = Enum.Material.Rock, Match = function(p)
			return p.Name == "Rock" or p.Name == "RockChunk"
		end },
		{ Key = "TerrainPavement", Label = "Village paving", Default = hex("8f9087"), Material = Enum.Material.Pavement },
		{ Key = "Boulders", Label = "Boulders & stepping stones", Default = hex("7d7d82"), Match = function(p)
			return p.Name == "HuntingBoulder" or p.Name == "SteppingStone" or p.Name == "DeepRock"
		end },
		{ Key = "RuinsStone", Label = "Ruins stone", Default = hex("96969b"), Match = function(p)
			return (p.Name == "BrokenWall" or p.Name == "Pillar") and under(p, "Ruins")
		end },
	} },
}

local function store()
	local s = RS:FindFirstChild(STORE_NAME)
	if not s then
		s = Instance.new("Configuration")
		s.Name = STORE_NAME
		s.Parent = RS
	end
	return s
end

local function partsFor(row)
	local list = {}
	if not row.Match then return list end
	for _, rootName in ROOTS do
		local root = workspace:FindFirstChild(rootName)
		if root then
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") and row.Match(d) then table.insert(list, d) end
			end
		end
	end
	return list
end

local cache = {}
local function cachedParts(row, refresh)
	if refresh or not cache[row.Key] then
		local list = partsFor(row)
		for _, p in list do
			if p.Name == "Canopy" or p.Name == "CanopyChunk" then p:SetAttribute("WCGroup", row.Key) end
		end
		cache[row.Key] = list
	end
	return cache[row.Key]
end

local function applyRow(row, color)
	if row.Material then workspace.Terrain:SetMaterialColor(row.Material, color) end
	for _, p in cachedParts(row) do
		if p.Parent then p.Color = color end
	end
	store():SetAttribute(row.Key, color)
end

local function current(row)
	local v = store():GetAttribute(row.Key)
	if typeof(v) == "Color3" then return v end
	if row.Material then return workspace.Terrain:GetMaterialColor(row.Material) end
	local parts = cachedParts(row)
	return if parts[1] then parts[1].Color else row.Default
end

-- UI ----------------------------------------------------------------------------------------------

local toolbar = plugin:CreateToolbar("World Colors")
local button = toolbar:CreateButton("World Colors", "Tint grass, foliage, dirt and stone", "rbxassetid://4458901886")
button.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGui("WorldColorEditor",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 320, 520, 280, 300))
widget.Title = "World Colors"
button.Click:Connect(function() widget.Enabled = not widget.Enabled end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function() button:SetActive(widget.Enabled) end)

local theme = settings().Studio.Theme
local function tc(c) return theme:GetColor(c) end

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.fromScale(1, 1)
scroll.BackgroundColor3 = tc(Enum.StudioStyleGuideColor.MainBackground)
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new()
scroll.Parent = widget
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 14), UDim.new(0, 8), UDim.new(0, 8)
pad.Parent = scroll
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = scroll

local order = 0
local function nextOrder() order += 1 return order end

local function text(parent, str, size, bold)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Text = str
	t.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSans
	t.TextSize = size
	t.TextColor3 = tc(Enum.StudioStyleGuideColor.MainText)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Parent = parent
	return t
end

local function smallButton(parent, str, w)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(w, 22)
	b.Text = str
	b.Font = Enum.Font.SourceSans
	b.TextSize = 14
	b.AutoButtonColor = true
	b.BackgroundColor3 = tc(Enum.StudioStyleGuideColor.Button)
	b.TextColor3 = tc(Enum.StudioStyleGuideColor.ButtonText)
	b.BorderColor3 = tc(Enum.StudioStyleGuideColor.ButtonBorder)
	b.Parent = parent
	return b
end

local dragging -- { Update = fn(x01), Finish = fn() }
local recording

local function beginEdit(name)
	if recording then return end
	local ok, id = pcall(CHS.TryBeginRecording, CHS, name)
	recording = ok and id or nil
end

local function endEdit()
	if recording then
		pcall(CHS.FinishRecording, CHS, recording, Enum.FinishRecordingOperation.Commit)
		recording = nil
	end
end

local function stopDrag()
	if dragging then
		dragging = nil
		endEdit()
	end
end

local function slider(parent, y, onChange)
	local bar = Instance.new("TextButton")
	bar.Text = ""
	bar.AutoButtonColor = false
	bar.Position = UDim2.fromOffset(0, y)
	bar.Size = UDim2.new(1, 0, 0, 12)
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	bar.BorderColor3 = tc(Enum.StudioStyleGuideColor.Border)
	bar.Parent = parent
	local grad = Instance.new("UIGradient")
	grad.Parent = bar
	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(4, 16)
	knob.Position = UDim2.fromScale(0, 0.5)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderColor3 = Color3.new(0, 0, 0)
	knob.BorderSizePixel = 1
	knob.Parent = bar
	local function at()
		local m = widget:GetRelativeMousePosition()
		return math.clamp((m.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
	end
	bar.MouseButton1Down:Connect(function()
		beginEdit("World Colors")
		dragging = { Update = function() onChange(at()) end }
		onChange(at())
	end)
	bar.MouseButton1Up:Connect(function() stopDrag() end)
	return {
		Set = function(v) knob.Position = UDim2.fromScale(v, 0.5) end,
		Gradient = grad,
	}
end

local rows = {}

local function buildRow(row)
	local f = Instance.new("Frame")
	f.LayoutOrder = nextOrder()
	f.Size = UDim2.new(1, 0, 0, 96)
	f.BackgroundColor3 = tc(Enum.StudioStyleGuideColor.Item)
	f.BorderSizePixel = 0
	f.Parent = scroll
	local inner = Instance.new("UIPadding")
	inner.PaddingLeft, inner.PaddingRight, inner.PaddingTop = UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 4)
	inner.Parent = f

	local swatch = Instance.new("Frame")
	swatch.Size = UDim2.fromOffset(28, 28)
	swatch.BorderColor3 = tc(Enum.StudioStyleGuideColor.Border)
	swatch.Parent = f

	local name = text(f, row.Label, 15, true)
	name.Position = UDim2.fromOffset(36, 0)
	name.Size = UDim2.new(1, -36, 0, 16)
	local info = text(f, "", 12)
	info.Position = UDim2.fromOffset(36, 15)
	info.Size = UDim2.new(1, -150, 0, 14)
	info.TextColor3 = tc(Enum.StudioStyleGuideColor.DimmedText)

	local hexBox = Instance.new("TextBox")
	hexBox.Size = UDim2.fromOffset(62, 18)
	hexBox.Position = UDim2.new(1, -112, 0, 13)
	hexBox.Font = Enum.Font.Code
	hexBox.TextSize = 13
	hexBox.ClearTextOnFocus = false
	hexBox.BackgroundColor3 = tc(Enum.StudioStyleGuideColor.InputFieldBackground)
	hexBox.TextColor3 = tc(Enum.StudioStyleGuideColor.MainText)
	hexBox.BorderColor3 = tc(Enum.StudioStyleGuideColor.InputFieldBorder)
	hexBox.Parent = f

	local reset = smallButton(f, "Reset", 44)
	reset.Size = UDim2.fromOffset(44, 18)
	reset.Position = UDim2.new(1, -44, 0, 13)

	local hsv = { 0, 0, 0 }
	local sliders = {}
	local state = { Row = row }

	local function refresh(color, fromHsv)
		if not fromHsv then
			local h, s, v = color:ToHSV()
			hsv = { h, s, v }
		end
		swatch.BackgroundColor3 = color
		hexBox.Text = "#" .. color:ToHex()
		sliders[1].Set(hsv[1]); sliders[2].Set(hsv[2]); sliders[3].Set(hsv[3])
		sliders[1].Gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHSV(0, hsv[2], hsv[3])),
			ColorSequenceKeypoint.new(1 / 6, Color3.fromHSV(1 / 6, hsv[2], hsv[3])),
			ColorSequenceKeypoint.new(2 / 6, Color3.fromHSV(2 / 6, hsv[2], hsv[3])),
			ColorSequenceKeypoint.new(3 / 6, Color3.fromHSV(3 / 6, hsv[2], hsv[3])),
			ColorSequenceKeypoint.new(4 / 6, Color3.fromHSV(4 / 6, hsv[2], hsv[3])),
			ColorSequenceKeypoint.new(5 / 6, Color3.fromHSV(5 / 6, hsv[2], hsv[3])),
			ColorSequenceKeypoint.new(1, Color3.fromHSV(1, hsv[2], hsv[3])),
		})
		sliders[2].Gradient.Color = ColorSequence.new(Color3.fromHSV(hsv[1], 0, hsv[3]), Color3.fromHSV(hsv[1], 1, hsv[3]))
		sliders[3].Gradient.Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.fromHSV(hsv[1], hsv[2], 1))
	end

	local function set(color, fromHsv)
		applyRow(row, color)
		refresh(color, fromHsv)
	end

	for i, label in { "H", "S", "V" } do
		local y = 36 + (i - 1) * 19
		local l = text(f, label, 12)
		l.Position = UDim2.fromOffset(0, y - 1)
		l.Size = UDim2.fromOffset(12, 14)
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Position = UDim2.fromOffset(16, 0)
		holder.Size = UDim2.new(1, -16, 1, 0)
		holder.Parent = f
		sliders[i] = slider(holder, y, function(v)
			hsv[i] = v
			set(Color3.fromHSV(hsv[1], hsv[2], hsv[3]), true)
		end)
	end

	hexBox.FocusLost:Connect(function()
		local ok, c = pcall(Color3.fromHex, (hexBox.Text:gsub("#", "")))
		if ok then
			beginEdit("World Colors")
			set(c)
			endEdit()
		else
			refresh(current(row))
		end
	end)
	reset.MouseButton1Click:Connect(function()
		beginEdit("World Colors")
		set(row.Default)
		endEdit()
	end)

	function state.Sync(refreshParts)
		local n = #cachedParts(row, refreshParts)
		local bits = {}
		if row.Material then table.insert(bits, "terrain") end
		if row.Match then table.insert(bits, n .. " parts") end
		if not row.Material and not row.Match then table.insert(bits, "stored for runtime") end
		info.Text = table.concat(bits, " + ")
		refresh(current(row))
	end
	function state.Apply() applyRow(row, current(row)) end
	function state.Reset() set(row.Default) end
	table.insert(rows, state)
end

local top = Instance.new("Frame")
top.LayoutOrder = nextOrder()
top.Size = UDim2.new(1, 0, 0, 24)
top.BackgroundTransparency = 1
top.Parent = scroll
local topLayout = Instance.new("UIListLayout")
topLayout.FillDirection = Enum.FillDirection.Horizontal
topLayout.Padding = UDim.new(0, 6)
topLayout.Parent = top
local applyAll = smallButton(top, "Re-apply all", 90)
local rescan = smallButton(top, "Rescan", 60)
local resetAll = smallButton(top, "Reset all", 70)

local hint = text(scroll, "Re-apply all after rebuilding StartingArea. Terrain colours are global.", 12)
hint.LayoutOrder = nextOrder()
hint.Size = UDim2.new(1, 0, 0, 28)
hint.TextWrapped = true
hint.TextColor3 = tc(Enum.StudioStyleGuideColor.DimmedText)

for _, section in SECTIONS do
	local h = text(scroll, section.Title, 17, true)
	h.LayoutOrder = nextOrder()
	h.Size = UDim2.new(1, 0, 0, 20)
	for _, row in section.Rows do buildRow(row) end
end

local function syncAll(refreshParts)
	for _, r in rows do r.Sync(refreshParts) end
end

applyAll.MouseButton1Click:Connect(function()
	beginEdit("World Colors re-apply")
	syncAll(true)
	for _, r in rows do r.Apply() end
	endEdit()
end)
rescan.MouseButton1Click:Connect(function() syncAll(true) end)
resetAll.MouseButton1Click:Connect(function()
	beginEdit("World Colors reset")
	for _, r in rows do r.Reset() end
	endEdit()
end)

scroll.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then stopDrag() end
end)
widget.WindowFocusReleased:Connect(stopDrag)
RunService.Heartbeat:Connect(function()
	if dragging then dragging.Update() end
end)

widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	if widget.Enabled then syncAll(true) end
end)
if widget.Enabled then syncAll(true) end
