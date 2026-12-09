--[[ Timeline widget for the Cutscenes tab: track names on the left, a horizontally scrolling lane area on the right with a
	time ruler, the playhead, and one item per camera key / event (diamonds for instants, bars for things that last:
	walks, clips, subtitles). Drag an item to retime it (snaps to the scene's frame rate), click it to select, click or drag
	on the ruler or an empty lane to move the playhead. Dragging uses a transparent catcher over the whole widget so the
	mouse can leave the item. env = {
		def, st = { t, pps, sel }, fps, rows, items(rowId) -> { { ref, kind, t, dur?, text? } },
		onSelect(ref?), onTime(t), onEdited(ref), onAdd(rowId), root (widget root frame for the catcher) } ]]
local Kit = require(script.Parent.Parent.Kit)
local D = require(script.Parent.Data)

local P = Kit.colors()
local Timeline = {}

local LABEL_W = 150
local RULER_H = 24
local ROW_H = 24
local SCROLL_H = 10

local ROW_COLORS = {
	camera = Color3.fromRGB(90, 170, 255),
	move = Color3.fromRGB(255, 160, 60),
	anim = Color3.fromRGB(175, 120, 255),
	dialogue = Color3.fromRGB(110, 200, 120),
	audio = Color3.fromRGB(70, 200, 200),
	vfx = Color3.fromRGB(240, 90, 80),
	env = Color3.fromRGB(230, 200, 70),
	other = Color3.fromRGB(150, 150, 150),
}
Timeline.ROW_COLORS = ROW_COLORS

local function rowColor(id: string): Color3
	return ROW_COLORS[id:match("^(%a+)") or "other"] or ROW_COLORS.other
end

local function tickStep(pps: number, fps: number): number
	for _, s in { 1 / fps, 2 / fps, 5 / fps, 0.1, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60 } do
		if s * pps >= 70 then return s end
	end
	return 120
end

local function fmtTick(t: number, step: number): string
	if step >= 1 then
		local s = math.round(t)
		return if s >= 60 then ("%d:%02d"):format(s // 60, s % 60) else s .. "s"
	end
	return (("%.2f"):format(t):gsub("0+$", ""):gsub("%.$", "")) .. "s"
end

function Timeline.build(parent: GuiObject, env)
	local def, st = env.def, env.st
	local rows = env.rows
	local duration = math.max(tonumber(def.Duration) or 1, 0.1)
	local pps = st.pps
	local holder = Kit.frame(parent, { BackgroundTransparency = 0, BackgroundColor3 = P.panel, AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.new(1, 0, 0, RULER_H + #rows * ROW_H + SCROLL_H), ClipsDescendants = true })
	Kit.stroke(holder)
	-- track names
	local names = Kit.new("Frame", { BackgroundColor3 = P.header, BorderSizePixel = 0, Size = UDim2.new(0, LABEL_W, 1, 0), ZIndex = 3, Parent = holder })
	Kit.new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, RULER_H), Position = UDim2.fromOffset(8, 0), Font = Kit.FontBold, TextSize = 13,
		TextColor3 = P.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = "TRACKS", ZIndex = 3, Parent = names })
	for i, row in rows do
		local y = RULER_H + (i - 1) * ROW_H
		local cell = Kit.new("Frame", { BackgroundColor3 = if i % 2 == 0 then P.bg else P.panel, BorderSizePixel = 0, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, ROW_H), ZIndex = 3, Parent = names })
		Kit.new("Frame", { BackgroundColor3 = rowColor(row.id), BorderSizePixel = 0, Size = UDim2.new(0, 3, 1, -4), Position = UDim2.fromOffset(2, 2), ZIndex = 4, Parent = cell })
		Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -38, 1, 0), Font = Kit.FontBold, TextSize = 14,
			TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = row.label, ZIndex = 4, Parent = cell })
		if row.id ~= "other" then
			local add = Kit.new("TextButton", { Text = "+", Font = Kit.FontBold, TextSize = 16, TextColor3 = P.text, BackgroundColor3 = P.button, AutoButtonColor = true,
				Position = UDim2.new(1, -26, 0, 3), Size = UDim2.fromOffset(22, ROW_H - 6), ZIndex = 4, Parent = cell })
			Kit.corner(add)
			add.Activated:Connect(function() env.onAdd(row.id) end)
		end
	end
	-- lanes
	local lanes = Kit.new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(LABEL_W, 0), Size = UDim2.new(1, -LABEL_W, 1, 0),
		CanvasSize = UDim2.fromOffset(duration * pps + 60, 0), ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = SCROLL_H - 2,
		HorizontalScrollBarInset = Enum.ScrollBarInset.None, ElasticBehavior = Enum.ElasticBehavior.Never, ZIndex = 1, Parent = holder })
	lanes.CanvasPosition = Vector2.new(st.scrollX or 0, 0)
	lanes:GetPropertyChangedSignal("CanvasPosition"):Connect(function() st.scrollX = lanes.CanvasPosition.X end)
	local canvasW = duration * pps + 60
	local function xOf(t: number): number return 6 + t * pps end

	local catcher: TextButton? = nil
	local function endCatch()
		if catcher then catcher:Destroy() catcher = nil end
	end
	local function catch(onMove: (number) -> (), onUp: () -> ())
		endCatch()
		catcher = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 200, Parent = env.root })
		local finished = false
		local function up()
			if finished then return end
			finished = true
			endCatch()
			onUp()
		end
		catcher.MouseMoved:Connect(function(x) onMove(x) end)
		catcher.MouseButton1Up:Connect(up)
		catcher.MouseLeave:Connect(up)
	end

	-- ruler
	local ruler = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = P.header, BorderSizePixel = 0, Size = UDim2.fromOffset(canvasW, RULER_H), ZIndex = 1, Parent = lanes })
	local step = tickStep(pps, env.fps)
	local n = 0
	local t = 0
	while t <= duration + 1e-6 and n < 2000 do
		local x = xOf(t)
		Kit.new("Frame", { BackgroundColor3 = P.dim, BorderSizePixel = 0, Position = UDim2.fromOffset(x, RULER_H - 8), Size = UDim2.fromOffset(1, 8), ZIndex = 2, Parent = ruler })
		Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(x + 3, 1), Size = UDim2.fromOffset(60, 14), Font = Kit.Font, TextSize = 13, TextColor3 = P.dim,
			TextXAlignment = Enum.TextXAlignment.Left, Text = fmtTick(t, step), ZIndex = 2, Parent = ruler })
		for k = 1, 4 do
			local mt = t + step * k / 5
			if mt > duration then break end
			Kit.new("Frame", { BackgroundColor3 = P.dim, BorderSizePixel = 0, BackgroundTransparency = 0.5, Position = UDim2.fromOffset(xOf(mt), RULER_H - 4), Size = UDim2.fromOffset(1, 4), ZIndex = 2, Parent = ruler })
		end
		t += step
		n += 1
	end
	-- end of scene shading
	Kit.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromOffset(xOf(duration), RULER_H),
		Size = UDim2.fromOffset(60, #rows * ROW_H), ZIndex = 1, Parent = lanes })

	local function timeAt(x: number): number
		return math.clamp(D.snap((x - ruler.AbsolutePosition.X - 6) / pps, env.fps), 0, duration)
	end
	local function scrubFrom(x: number)
		env.onTime(timeAt(x))
		catch(function(mx) env.onTime(timeAt(mx)) end, function() end)
	end
	ruler.MouseButton1Down:Connect(scrubFrom)

	local itemFrames = {}
	for i, row in rows do
		local y = RULER_H + (i - 1) * ROW_H
		local lane = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = if i % 2 == 0 then P.bg else P.panel, BackgroundTransparency = 0.2, BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(canvasW, ROW_H), ZIndex = 1, Parent = lanes })
		lane.MouseButton1Down:Connect(function(x)
			env.onSelect(nil)
			scrubFrom(x)
		end)
		local color = rowColor(row.id)
		local items = env.items(row.id)
		if row.id == "camera" then
			for k = 2, #items do
				local a, b = items[k - 1], items[k]
				if not b.ref.Cut and b.t > a.t then
					Kit.new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromOffset(xOf(a.t), ROW_H / 2 - 1),
						Size = UDim2.fromOffset((b.t - a.t) * pps, 3), ZIndex = 2, Parent = lane })
				end
			end
		end
		local labelAt = {}
		for _, it in items do
			local sel = st.sel == it.ref
			local isBar = it.dur and it.dur > 0
			local w = if isBar then math.max(it.dur * pps, 8) else 16
			local btn = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = if isBar then 0.15 else 1, BackgroundColor3 = color,
				Position = UDim2.fromOffset(if isBar then xOf(it.t) else xOf(it.t) - 8, if isBar then 4 else 4), Size = UDim2.fromOffset(w, ROW_H - 8), ZIndex = if sel then 6 else 4, Parent = lane })
			if isBar then
				Kit.corner(btn, 3)
				local s = Kit.stroke(btn, if sel then Color3.new(1, 1, 1) else color:Lerp(Color3.new(0, 0, 0), 0.4))
				s.Thickness = if sel then 2 else 1
				Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -6, 1, 0), Font = Kit.FontBold, TextSize = 12, TextColor3 = Color3.new(0.05, 0.05, 0.05),
					TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = it.text or "", ZIndex = btn.ZIndex + 1, Parent = btn })
			else
				local diamond = Kit.new("Frame", { BackgroundColor3 = if sel then Color3.new(1, 1, 1) else color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(if it.cut then 4 else 10, if it.cut then 14 else 10), Rotation = if it.cut then 0 else 45, ZIndex = btn.ZIndex, Parent = btn })
				Kit.stroke(diamond, Color3.new(0, 0, 0)).Transparency = 0.4
				local same = labelAt[math.round(it.t * 1000)]
				if same and it.text then
					same.Text ..= " + " .. it.text
				elseif it.text and it.text ~= "" then
					labelAt[math.round(it.t * 1000)] = Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(15, 0), Size = UDim2.fromOffset(120, ROW_H - 8), Font = Kit.Font, TextSize = 12, TextColor3 = P.dim,
						TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = it.text, ZIndex = 3, Parent = btn })
				end
			end
			itemFrames[it.ref] = btn
			btn.MouseButton1Down:Connect(function(x)
				local startT = it.ref.T
				local baseX = btn.Position.X.Offset
				local moved = false
				env.onSelect(it.ref)
				catch(function(mx)
					if not moved and math.abs(mx - x) < 3 then return end
					moved = true
					local nt = math.clamp(D.clean(D.snap(startT + (mx - x) / pps, env.fps)), 0, duration)
					it.ref.T = nt
					btn.Position = UDim2.fromOffset(baseX + (nt - startT) * pps, btn.Position.Y.Offset)
					env.onDrag(it.ref, nt)
				end, function()
					if moved and it.ref.T ~= startT then env.onEdited(it.ref) end
				end)
			end)
		end
	end
	-- playhead
	local head = Kit.new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 80, 70), BorderSizePixel = 0, Size = UDim2.fromOffset(2, RULER_H + #rows * ROW_H), ZIndex = 8, Parent = lanes })
	local knob = Kit.new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 80, 70), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(1, 0), Size = UDim2.fromOffset(10, 8), ZIndex = 8, Parent = head })
	Kit.corner(knob, 2)

	local api = {}
	function api.setTime(time: number, follow: boolean?)
		head.Position = UDim2.fromOffset(xOf(time) - 1, 0)
		if follow then
			local x = xOf(time)
			local view = lanes.AbsoluteSize.X
			if x < lanes.CanvasPosition.X or x > lanes.CanvasPosition.X + view - 20 then
				lanes.CanvasPosition = Vector2.new(math.max(0, x - 40), 0)
			end
		end
	end
	function api.destroy() endCatch() end
	api.frames = itemFrames
	api.setTime(st.t)
	return api
end

return Timeline
