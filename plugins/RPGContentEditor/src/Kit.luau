-- Small widget kit for the editor (Studio-themed). Every builder returns the created instance(s).
local Kit = {}

local theme = settings().Studio.Theme
local C = Enum.StudioStyleGuideColor
local function col(c, m) return theme:GetColor(c, m) end

Kit.Font = Enum.Font.SourceSans
Kit.FontBold = Enum.Font.SourceSansSemibold
function Kit.colors()
	return {
		bg = col(C.MainBackground),
		panel = col(C.ViewPortBackground),
		input = col(C.InputFieldBackground),
		border = col(C.Border),
		text = col(C.MainText),
		dim = col(C.DimmedText),
		button = col(C.Button),
		hover = col(C.Button, Enum.StudioStyleGuideModifier.Hover),
		accent = Color3.fromRGB(0, 122, 204),
		danger = Color3.fromRGB(196, 64, 56),
		warn = Color3.fromRGB(230, 160, 40),
		ok = Color3.fromRGB(80, 170, 90),
		header = col(C.Titlebar),
		selected = col(C.TableItem, Enum.StudioStyleGuideModifier.Selected),
	}
end
local P = Kit.colors()

Kit.overlay = nil :: Frame? -- set by the shell: full-widget frame for popups and dialogs

function Kit.new(class: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(class)
	for k, v in props or {} do
		if k ~= "Parent" then inst[k] = v end
	end
	for _, c in children or {} do c.Parent = inst end
	if props and props.Parent then inst.Parent = props.Parent end
	return inst
end

function Kit.pad(parent, px: number?, py: number?)
	return Kit.new("UIPadding", { Parent = parent, PaddingLeft = UDim.new(0, px or 6), PaddingRight = UDim.new(0, px or 6), PaddingTop = UDim.new(0, py or 4), PaddingBottom = UDim.new(0, py or 4) })
end

function Kit.list(parent, gap: number?, horizontal: boolean?)
	return Kit.new("UIListLayout", { Parent = parent, Padding = UDim.new(0, gap or 4), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical, VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top })
end

function Kit.corner(parent, r: number?) return Kit.new("UICorner", { Parent = parent, CornerRadius = UDim.new(0, r or 3) }) end

function Kit.stroke(parent, color: Color3?)
	return Kit.new("UIStroke", { Parent = parent, Color = color or P.border, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local order = 0
local function nextOrder() order += 1 return order end

function Kit.frame(parent, props)
	local f = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder(), Parent = parent })
	for k, v in props or {} do f[k] = v end
	return f
end

function Kit.label(parent, text: string, props)
	local l = Kit.new("TextLabel", {
		BackgroundTransparency = 1, Font = Kit.Font, TextSize = 15, TextColor3 = P.text, Text = text, TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder(), RichText = true, Parent = parent,
	})
	for k, v in props or {} do l[k] = v end
	return l
end

function Kit.heading(parent, text: string)
	local l = Kit.label(parent, text, { Font = Kit.FontBold, TextSize = 17 })
	Kit.new("UIPadding", { Parent = l, PaddingTop = UDim.new(0, 6) })
	return l
end

function Kit.note(parent, text: string, color: Color3?)
	return Kit.label(parent, text, { TextColor3 = color or P.dim, TextSize = 14 })
end

function Kit.button(parent, text: string, onClick: () -> (), opts)
	opts = opts or {}
	local bg = if opts.kind == "primary" then P.accent elseif opts.kind == "danger" then P.danger else P.button
	local b = Kit.new("TextButton", {
		Text = text, Font = Kit.FontBold, TextSize = 14, TextColor3 = if opts.kind then Color3.new(1, 1, 1) else P.text, BackgroundColor3 = bg,
		AutoButtonColor = true, Size = UDim2.new(0, opts.width or 0, 0, 24), AutomaticSize = if opts.width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = nextOrder(), Parent = parent,
	})
	Kit.corner(b)
	Kit.stroke(b)
	Kit.new("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
	b.Activated:Connect(function()
		if b:GetAttribute("Disabled") then return end
		onClick()
	end)
	return b
end

function Kit.setEnabled(b: GuiObject, enabled: boolean)
	b:SetAttribute("Disabled", not enabled)
	b.BackgroundTransparency = if enabled then 0 else 0.6
end

function Kit.hrow(parent, gap: number?)
	local f = Kit.frame(parent, { AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 24) })
	local l = Kit.list(f, gap or 6, true)
	l.Wraps = true
	return f
end

-- Labeled form row: returns the content holder (right side).
function Kit.row(parent, labelText: string, tip: string?)
	local f = Kit.frame(parent, { Size = UDim2.new(1, 0, 0, 24) })
	local l = Kit.label(f, labelText, { Size = UDim2.new(0, 150, 0, 24), AutomaticSize = Enum.AutomaticSize.None, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = P.dim })
	if tip then l.Text = labelText .. " <font color='#888'>(?)</font>" end
	local holder = Kit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(154, 0), Size = UDim2.new(1, -154, 0, 24), AutomaticSize = Enum.AutomaticSize.Y, Parent = f })
	if tip then
		local t = Kit.note(f, tip)
		t.Position = UDim2.fromOffset(154, 26)
		t.Size = UDim2.new(1, -154, 0, 0)
		f.Size = UDim2.new(1, 0, 0, 24)
	end
	return holder, f
end

function Kit.textbox(parent, value: string, onCommit: (string) -> (), opts)
	opts = opts or {}
	local b = Kit.new("TextBox", {
		Text = value or "", PlaceholderText = opts.placeholder or "", Font = Kit.Font, TextSize = 15, TextColor3 = P.text, PlaceholderColor3 = P.dim,
		BackgroundColor3 = P.input, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = if opts.multiline then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
		MultiLine = opts.multiline == true, TextWrapped = opts.multiline == true,
		Size = UDim2.new(if opts.width then 0 else 1, opts.width or 0, 0, if opts.multiline then 44 else 24), AutomaticSize = if opts.multiline then Enum.AutomaticSize.Y else Enum.AutomaticSize.None,
		LayoutOrder = nextOrder(), Parent = parent,
	})
	Kit.corner(b)
	Kit.stroke(b)
	Kit.new("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), PaddingTop = UDim.new(0, if opts.multiline then 4 else 0), PaddingBottom = UDim.new(0, if opts.multiline then 4 else 0) })
	b.FocusLost:Connect(function()
		if b.Text ~= value then
			value = b.Text
			onCommit(b.Text)
		end
	end)
	if opts.live then
		b:GetPropertyChangedSignal("Text"):Connect(function() opts.live(b.Text) end)
	end
	return b
end

function Kit.checkbox(parent, value: boolean, onChange: (boolean) -> (), text: string?)
	local b = Kit.new("TextButton", {
		Text = (if value then "[x] " else "[  ] ") .. (text or ""), Font = Kit.Font, TextSize = 15, TextColor3 = P.text, BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = nextOrder(), Parent = parent,
	})
	b.Activated:Connect(function()
		value = not value
		b.Text = (if value then "[x] " else "[  ] ") .. (text or "")
		onChange(value)
	end)
	return b
end

-- Dropdown with a search box. options() -> { { value, label } } or { string }. allowEmpty adds "(none)".
function Kit.dropdown(parent, value: any, options: () -> { any }, onChange: (any) -> (), opts)
	opts = opts or {}
	local function norm()
		local out = {}
		if opts.allowEmpty then table.insert(out, { value = nil, label = opts.emptyLabel or "(none)" }) end
		for _, o in options() do
			if type(o) == "table" then table.insert(out, { value = o.value, label = o.label or tostring(o.value) }) else table.insert(out, { value = o, label = tostring(o) }) end
		end
		return out
	end
	local function labelFor(v)
		for _, o in norm() do
			if o.value == v then return o.label end
		end
		return if v == nil then (opts.emptyLabel or "(none)") else tostring(v) .. "  (missing!)"
	end
	local b = Kit.new("TextButton", {
		Text = labelFor(value) .. "  v", Font = Kit.Font, TextSize = 15, TextColor3 = P.text, BackgroundColor3 = P.input, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(if opts.width then 0 else 1, opts.width or 0, 0, 24), LayoutOrder = nextOrder(), Parent = parent,
	})
	Kit.corner(b)
	Kit.stroke(b)
	Kit.new("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) })
	b.Activated:Connect(function()
		local overlay = Kit.overlay
		if not overlay then return end
		overlay:ClearAllChildren()
		overlay.Visible = true
		local shade = Kit.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = overlay })
		local abs = b.AbsolutePosition - overlay.AbsolutePosition
		local w = math.max(b.AbsoluteSize.X, 220)
		local h = math.min(300, overlay.AbsoluteSize.Y - 10)
		local y = abs.Y + 26
		if y + h > overlay.AbsoluteSize.Y then y = math.max(4, abs.Y - h - 2) end
		local x = math.min(abs.X, overlay.AbsoluteSize.X - w - 4)
		local box = Kit.new("Frame", { BackgroundColor3 = P.bg, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 5, Parent = overlay })
		Kit.stroke(box, P.accent)
		local search = Kit.new("TextBox", { PlaceholderText = "Search...", Text = "", Font = Kit.Font, TextSize = 15, TextColor3 = P.text, PlaceholderColor3 = P.dim, BackgroundColor3 = P.input, ClearTextOnFocus = false,
			Size = UDim2.new(1, -8, 0, 24), Position = UDim2.fromOffset(4, 4), ZIndex = 6, TextXAlignment = Enum.TextXAlignment.Left, Parent = box })
		local scroll = Kit.new("ScrollingFrame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 1, -32), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ZIndex = 6, Parent = box })
		Kit.list(scroll, 0)
		local function fill()
			for _, c in scroll:GetChildren() do if c:IsA("GuiObject") then c:Destroy() end end
			local q = search.Text:lower()
			for _, o in norm() do
				if q == "" or o.label:lower():find(q, 1, true) or tostring(o.value):lower():find(q, 1, true) then
					local item = Kit.new("TextButton", { Text = "  " .. o.label, Font = Kit.Font, TextSize = 15, TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left,
						BackgroundColor3 = if o.value == value then P.selected else P.bg, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 22), ZIndex = 7, Parent = scroll })
					item.Activated:Connect(function()
						overlay.Visible = false
						overlay:ClearAllChildren()
						if o.value ~= value then
							value = o.value
							b.Text = labelFor(value) .. "  v"
							onChange(value)
						end
					end)
				end
			end
		end
		search:GetPropertyChangedSignal("Text"):Connect(fill)
		fill()
		shade.Activated:Connect(function()
			overlay.Visible = false
			overlay:ClearAllChildren()
		end)
		search:CaptureFocus()
	end)
	return b
end

function Kit.scroll(parent, props)
	local s = Kit.new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 8, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = parent,
	})
	for k, v in props or {} do s[k] = v end
	Kit.list(s, 4)
	Kit.pad(s, 8, 6)
	return s
end

-- Bordered card for a list row (objective, drop, dialogue node...). Returns the card frame.
function Kit.card(parent, title: string?, tools: { { string, () -> (), string? } }?)
	local card = Kit.frame(parent, { BackgroundTransparency = 0, BackgroundColor3 = P.panel })
	Kit.corner(card, 4)
	Kit.stroke(card)
	Kit.pad(card, 6, 5)
	Kit.list(card, 3)
	if title or tools then
		local top = Kit.hrow(card, 4)
		if title then Kit.label(top, title, { Font = Kit.FontBold, Size = UDim2.new(0, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.X, TextWrapped = false }) end
		for _, t in tools or {} do Kit.button(top, t[1], t[2], { kind = t[3] }) end
	end
	return card
end

function Kit.clear(holder: Instance)
	for _, c in holder:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

-- Modal confirm. buttons = { { text, fn, kind } }.
function Kit.dialog(title: string, message: string, buttons)
	local overlay = Kit.overlay
	if not overlay then return end
	overlay:ClearAllChildren()
	overlay.Visible = true
	Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1), Parent = overlay })
	local box = Kit.new("Frame", { BackgroundColor3 = P.bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(420, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 5, Parent = overlay })
	Kit.stroke(box, P.accent)
	Kit.pad(box, 12, 10)
	Kit.list(box, 8)
	Kit.label(box, title, { Font = Kit.FontBold, TextSize = 17, ZIndex = 6 })
	Kit.label(box, message, { ZIndex = 6 })
	local row = Kit.hrow(box, 8)
	local function close()
		overlay.Visible = false
		overlay:ClearAllChildren()
	end
	for _, spec in buttons do
		local b = Kit.button(row, spec[1], function()
			close()
			if spec[2] then spec[2]() end
		end, { kind = spec[3] })
		b.ZIndex = 6
	end
	return box
end

function Kit.confirm(title: string, message: string, yesText: string, onYes: () -> (), danger: boolean?)
	Kit.dialog(title, message, { { yesText, onYes, if danger == false then "primary" else "danger" }, { "Cancel" } })
end

-- Text prompt (e.g. a new id). validate(text) -> errorMessage?
function Kit.prompt(title: string, message: string, default: string, validate: (string) -> string?, onOk: (string) -> ())
	local box = Kit.dialog(title, message, {})
	if not box then return end
	local err
	local input = Kit.textbox(box, default, function() end)
	input.ZIndex = 6
	err = Kit.note(box, "", P.danger)
	err.ZIndex = 6
	local row = Kit.hrow(box, 8)
	local function close()
		Kit.overlay.Visible = false
		Kit.overlay:ClearAllChildren()
	end
	Kit.button(row, "OK", function()
		local text = input.Text
		local problem = validate(text)
		if problem then
			err.Text = problem
			return
		end
		close()
		onOk(text)
	end, { kind = "primary" }).ZIndex = 6
	Kit.button(row, "Cancel", close).ZIndex = 6
	input:CaptureFocus()
end

return Kit
