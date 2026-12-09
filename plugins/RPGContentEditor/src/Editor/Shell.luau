--[[ Editor window: left navigation, per-tab list (search, New/Duplicate/Delete) and detail panel (Save/Cancel),
	unsaved-change tracking with confirmation, status bar, marker toggles. Tabs are modules in Tabs/ (see Tabs/README
	contract in each module header). ]]
local Kit = require(script.Parent.Kit)
local U = require(script.Parent.Util)
local Refs = require(script.Parent.Refs)
local Store = require(script.Parent.Store)
local Markers = require(script.Parent.Markers)

local P = Kit.colors()

local Shell = {}
Shell.tabs = {}
local state = { tab = nil, id = nil, draft = nil, original = nil, isNew = false, dirty = false, search = "", listHidden = false }
local ui = {}

local function status(text: string, color: Color3?)
	if ui.status then
		ui.status.Text = text
		ui.status.TextColor3 = color or P.dim
	end
end
Shell.status = status

local function refreshDirty()
	if ui.dirtyLabel then
		ui.dirtyLabel.Text = if state.dirty then "● Unsaved changes" else ""
	end
	for _, t in Shell.tabs do
		if t.navButton then
			t.navButton.Text = "  " .. t.name .. (if t == state.tab and state.dirty then "  ●" else "")
		end
	end
	if ui.saveBtn then
		Kit.setEnabled(ui.saveBtn, state.dirty)
		Kit.setEnabled(ui.cancelBtn, state.dirty)
	end
end

local function guard(fn: () -> ())
	if not state.dirty then return fn() end
	Kit.confirm("Unsaved changes", "Discard the unsaved changes to <b>" .. tostring(state.id) .. "</b>?", "Discard", function()
		state.dirty = false
		refreshDirty()
		fn()
	end)
end
Shell.guard = guard

local renderList, renderDetail

local function ctxFor()
	local ctx
	ctx = {
		refs = Refs,
		id = state.id,
		isNew = state.isNew,
		original = state.original,
		dirty = function()
			if not state.dirty then
				state.dirty = true
				refreshDirty()
			end
		end,
		rerender = function() task.defer(renderDetail, true) end,
		error = function(msg) status(msg, P.danger) end,
		status = status,
		reload = function()
			state.dirty = false
			Shell.open(state.tab, state.id)
		end,
		openTab = function(name, id) Shell.reveal(name, id) end,
	}
	return ctx
end

renderDetail = function(keepScroll: boolean?)
	local body = ui.detail
	local pos = body.CanvasPosition
	Kit.clear(body)
	local tab = state.tab
	if tab.full then
		tab.render(body, ctxFor())
		return
	end
	if state.id == nil or state.draft == nil then
		Kit.note(body, if tab.empty then tab.empty else "Select an entry on the left, or create a new one.")
		if tab.overview then tab.overview(body, ctxFor()) end
		ui.title.Text = tab.name
		return
	end
	ui.title.Text = tab.name .. "  /  " .. tostring(state.id) .. (if state.isNew then "  (new, not saved yet)" else "")
	local ok, err = pcall(tab.render, body, state.draft, ctxFor())
	if not ok then
		Kit.note(body, "This panel hit an error: " .. tostring(err), P.danger)
		warn("[ContentEditor]", err)
	end
	if keepScroll then
		task.defer(function() body.CanvasPosition = pos end)
	end
end

local function listItems()
	local tab = state.tab
	if not tab.items then return {} end
	local ok, items = pcall(tab.items)
	if not ok then
		status("Couldn't list " .. tab.name .. ": " .. tostring(items), P.danger)
		return {}
	end
	return items
end

renderList = function()
	local holder = ui.list
	Kit.clear(holder)
	local q = state.search:lower()
	for _, item in listItems() do
		local text = item.label or tostring(item.id)
		if q ~= "" and not (text:lower():find(q, 1, true) or (item.sub or ""):lower():find(q, 1, true) or tostring(item.id):lower():find(q, 1, true)) then continue end
		local sel = item.id == state.id
		local b = Kit.new("TextButton", {
			Text = "", AutoButtonColor = true, BackgroundColor3 = if sel then P.selected else P.bg, BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, if item.sub then 36 else 22), LayoutOrder = 0, Parent = holder,
		})
		Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 1), Size = UDim2.new(1, -8, 0, 18), Font = Kit.FontBold, TextSize = 15,
			TextColor3 = item.color or P.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = text, Parent = b })
		if item.sub then
			Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 18), Size = UDim2.new(1, -8, 0, 16), Font = Kit.Font, TextSize = 13,
				TextColor3 = P.dim, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = item.sub, Parent = b })
		end
		b.Activated:Connect(function()
			if item.id == state.id then return end
			guard(function() Shell.open(state.tab, item.id) end)
		end)
	end
end
Shell.refreshList = function() if ui.list then renderList() end end

local function layout()
	local tab = state.tab
	local hide = tab.full or (tab.canHideList and state.listHidden)
	ui.listPanel.Visible = not hide
	ui.detailHolder.Position = if hide then UDim2.fromOffset(0, 0) else UDim2.fromOffset(232, 0)
	ui.detailHolder.Size = if hide then UDim2.fromScale(1, 1) else UDim2.new(1, -232, 1, 0)
end

function Shell.open(tab, id, draft, isNew)
	if state.tab and state.tab ~= tab and state.tab.onLeave then pcall(state.tab.onLeave) end
	state.tab, state.id, state.isNew = tab, id, isNew == true
	state.dirty = isNew == true
	if id ~= nil and draft == nil and not tab.full then
		local ok, loaded = pcall(tab.load, id)
		if not ok or loaded == nil then
			status("Couldn't load " .. tostring(id) .. ": " .. tostring(loaded), P.danger)
			state.id, state.draft, state.original = nil, nil, nil
		else
			state.draft, state.original = loaded, U.deepCopy(loaded)
		end
	else
		state.draft, state.original = draft, if isNew then nil else U.deepCopy(draft)
	end
	for _, t in Shell.tabs do
		if t.navButton then t.navButton.BackgroundColor3 = if t == tab then P.selected else P.bg end
	end
	layout()
	ui.saveBar.Visible = not tab.full
	ui.newBtn.Visible = tab.create ~= nil
	ui.dupBtn.Visible = tab.duplicate ~= nil
	ui.delBtn.Visible = tab.delete ~= nil
	ui.renBtn.Visible = tab.rename ~= nil
	Kit.clear(ui.listTools)
	if tab.listTools then tab.listTools(ui.listTools, ctxFor()) end
	if tab.onSelect then pcall(tab.onSelect, state.id, state.draft) end
	renderList()
	renderDetail()
	refreshDirty()
	ui.detail.CanvasPosition = Vector2.zero
end

function Shell.reveal(tabName: string, id: any)
	for _, t in Shell.tabs do
		if t.name == tabName or t.key == tabName then
			if t == state.tab and id == state.id then return end
			guard(function() Shell.open(t, id) end)
			return
		end
	end
end

function Shell.isDirty(): boolean return state.dirty end

local function idRule(tab)
	return function(text)
		if text == "" then return "Enter an id" end
		if tab.create and tab.create.idRule then return tab.create.idRule(text) end
		if not U.isIdent(text) then return "Use letters, digits and _ only (no spaces), starting with a letter" end
		for _, item in listItems() do
			if item.id == text then return text .. " already exists" end
		end
		return nil
	end
end

local function doSave()
	local tab = state.tab
	if not state.dirty or not state.draft then return end
	local problems = if tab.validate then tab.validate(state.id, state.draft) else {}
	if #problems > 0 then
		status("Not saved: " .. table.concat(problems, "  |  "), P.danger)
		Kit.dialog("Fix these before saving", "• " .. table.concat(problems, "\n• "), { { "OK" } })
		return
	end
	U.pruneEmpty(state.draft, state.original)
	local ok, result = pcall(tab.save, state.id, state.draft, state.isNew, state.original)
	if not ok then
		status("Save failed: " .. tostring(result), P.danger)
		return
	end
	local saved, msg = result, nil
	if type(result) == "table" then saved, msg = result[1], result[2] end
	if saved == false then
		status("Not saved: " .. tostring(msg), P.danger)
		Kit.dialog("Not saved", tostring(msg), { { "OK" } })
		return
	end
	if type(msg) ~= "string" then msg = nil end
	state.dirty, state.isNew = false, false
	status("Saved " .. tostring(state.id) .. (if msg then ". " .. msg else ". Backup in ServerStorage.Backups."), P.ok)
	local id = state.newId or state.id
	state.newId = nil
	Shell.open(tab, id)
	Markers.refresh()
end

local function doCancel()
	if not state.dirty then return end
	Kit.confirm("Cancel edits", "Throw away the unsaved changes to <b>" .. tostring(state.id) .. "</b>? The saved data is unchanged.", "Discard", function()
		state.dirty = false
		if state.isNew then
			Shell.open(state.tab, nil)
		else
			Shell.open(state.tab, state.id)
		end
		status("Changes discarded.")
	end)
end

function Shell.build(widget: DockWidgetPluginGui, tabs)
	Shell.tabs = tabs
	local root = Kit.new("Frame", { BackgroundColor3 = P.bg, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = widget })
	widget.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- navigation
	local nav = Kit.new("Frame", { BackgroundColor3 = P.panel, BorderSizePixel = 0, Size = UDim2.new(0, 160, 1, -22), Parent = root })
	Kit.list(nav, 1)
	Kit.new("UIPadding", { Parent = nav, PaddingTop = UDim.new(0, 6) })
	Kit.label(nav, "  RPG CONTENT", { Font = Kit.FontBold, TextColor3 = P.dim, TextSize = 13, LayoutOrder = -1 })
	for i, t in tabs do
		local b = Kit.new("TextButton", { Text = "  " .. t.name, Font = Kit.FontBold, TextSize = 15, TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left,
			BackgroundColor3 = P.bg, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = i, Parent = nav })
		t.navButton = b
		b.Activated:Connect(function()
			if t == state.tab then return end
			guard(function() Shell.open(t, nil) end)
		end)
	end
	local mk = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 100, Parent = nav })
	Kit.list(mk, 0)
	Kit.new("UIPadding", { Parent = mk, PaddingTop = UDim.new(0, 14), PaddingLeft = UDim.new(0, 8) })
	Kit.label(mk, "VIEWPORT MARKERS", { Font = Kit.FontBold, TextColor3 = P.dim, TextSize = 13 })
	for _, key in { "Spawns", "Encounters", "Zones", "NPCs", "Checkpoints" } do
		local cb = Kit.checkbox(mk, Markers.Visible[key], function(v)
			Markers.Visible[key] = v
			Markers.refresh()
		end, key)
		cb.TextColor3 = Markers.Colors[key]
	end
	Kit.note(mk, "Editor-only: drawn in CoreGui, never saved or published.")
	-- main area
	local main = Kit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(160, 0), Size = UDim2.new(1, -160, 1, -22), Parent = root })
	local header = Kit.new("Frame", { BackgroundColor3 = P.header, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 32), Parent = main })
	ui.title = Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -380, 1, 0), Font = Kit.FontBold, TextSize = 17,
		TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", Parent = header })
	ui.saveBar = Kit.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 4), Size = UDim2.new(0, 370, 0, 24), Parent = header })
	local sl = Kit.list(ui.saveBar, 6, true)
	sl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	ui.dirtyLabel = Kit.label(ui.saveBar, "", { TextColor3 = P.warn, Size = UDim2.new(0, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.X, TextWrapped = false })
	ui.cancelBtn = Kit.button(ui.saveBar, "Cancel", doCancel)
	ui.saveBtn = Kit.button(ui.saveBar, "Save", doSave, { kind = "primary" })
	local content = Kit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 1, -32), Parent = main })
	-- list panel
	ui.listPanel = Kit.new("Frame", { BackgroundColor3 = P.panel, BorderSizePixel = 0, Size = UDim2.new(0, 230, 1, 0), Parent = content })
	local search = Kit.new("TextBox", { PlaceholderText = "Search...", Text = "", Font = Kit.Font, TextSize = 15, TextColor3 = P.text, PlaceholderColor3 = P.dim, BackgroundColor3 = P.input,
		ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, 24), Parent = ui.listPanel })
	Kit.corner(search)
	Kit.new("UIPadding", { Parent = search, PaddingLeft = UDim.new(0, 5) })
	search:GetPropertyChangedSignal("Text"):Connect(function()
		state.search = search.Text
		renderList()
	end)
	local tools = Kit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 34), Size = UDim2.new(1, -12, 0, 24), AutomaticSize = Enum.AutomaticSize.Y, Parent = ui.listPanel })
	local tl = Kit.list(tools, 4, true)
	tl.Wraps = true
	ui.newBtn = Kit.button(tools, "New", function()
		local tab = state.tab
		guard(function()
			Kit.prompt(tab.create.label or "New entry", tab.create.hint or "Unique id (used by other content to reference it):", tab.create.default or "", idRule(tab), function(id)
				Shell.open(tab, id, tab.create.newDraft(id), true)
				status("New " .. id .. ": fill it in and press Save.")
			end)
		end)
	end)
	ui.dupBtn = Kit.button(tools, "Duplicate", function()
		local tab = state.tab
		if state.id == nil then return status("Select something to duplicate first.", P.warn) end
		guard(function()
			local src = tab.load(state.id)
			Kit.prompt("Duplicate " .. tostring(state.id), "Id for the copy:", tostring(state.id) .. "Copy", idRule(tab), function(id)
				Shell.open(tab, id, tab.duplicate(state.id, src, id), true)
				status("Copy of " .. tostring(state.id) .. " created as " .. id .. ": press Save to keep it.")
			end)
		end)
	end)
	ui.renBtn = Kit.button(tools, "Rename", function()
		local tab = state.tab
		if state.id == nil or state.isNew then return status("Select a saved entry to rename.", P.warn) end
		guard(function()
			local old = state.id
			if tab.renameName then
				Kit.prompt("Rename " .. tostring(old), "Display name. The id <b>" .. tostring(old) .. "</b> never changes.", tab.displayName(old), function(text)
					return if U.trim(text) == "" then "Enter a name" else nil
				end, function(name)
					local ok, msg = tab.rename(old, U.trim(name))
					if ok == false then return status("Rename failed: " .. tostring(msg), P.danger) end
					status("Renamed " .. tostring(old) .. " to \"" .. U.trim(name) .. "\"", P.ok)
					Shell.open(tab, old)
				end)
				return
			end
			local warning = if tab.references then tab.references(old) else nil
			Kit.prompt("Rename " .. tostring(old), "New id." .. (if warning and warning ~= "" then "\n<font color='#e6a028'>Referenced by: " .. warning .. ". Those references are NOT renamed; Validation will list them.</font>" else ""),
				tostring(old), idRule(tab), function(id)
					local ok, msg = tab.rename(old, id)
					if ok == false then return status("Rename failed: " .. tostring(msg), P.danger) end
					status("Renamed to " .. id, P.ok)
					Shell.open(tab, if typeof(old) == "Instance" then old else id)
					Markers.refresh()
				end)
		end)
	end)
	ui.delBtn = Kit.button(tools, "Delete", function()
		local tab = state.tab
		if state.id == nil then return end
		if state.isNew then
			state.dirty = false
			return Shell.open(tab, nil)
		end
		local id = state.id
		local warning = if tab.references then tab.references(id) else nil
		Kit.confirm("Delete " .. tostring(id), "This removes <b>" .. tostring(id) .. "</b> (a backup is kept in ServerStorage.Backups)."
			.. (if warning and warning ~= "" then "\n<font color='#e6a028'>Still referenced by: " .. warning .. "</font>" else ""), "Delete", function()
			local ok, msg = tab.delete(id)
			if ok == false then return status("Delete failed: " .. tostring(msg), P.danger) end
			state.dirty = false
			status("Deleted " .. tostring(id) .. ".", P.ok)
			Shell.open(tab, nil)
			Markers.refresh()
		end)
	end)
	ui.listTools = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 0), Position = UDim2.fromOffset(6, 62), AutomaticSize = Enum.AutomaticSize.Y, Parent = ui.listPanel })
	local ltl = Kit.list(ui.listTools, 4, true)
	ltl.Wraps = true
	ui.list = Kit.new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 94), Size = UDim2.new(1, 0, 1, -94), CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = ui.listPanel })
	Kit.list(ui.list, 1)
	-- detail
	ui.detailHolder = Kit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(232, 0), Size = UDim2.new(1, -232, 1, 0), Parent = content })
	ui.detail = Kit.scroll(ui.detailHolder)
	-- status bar
	local bar = Kit.new("Frame", { BackgroundColor3 = P.header, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 22), Parent = root })
	ui.status = Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), Font = Kit.Font, TextSize = 14, TextColor3 = P.dim,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Ready. Edits are saved into the existing config modules and Workspace content; each save is backed up and undoable (Ctrl+Z).", Parent = bar })
	-- overlay for dropdowns and dialogs
	Kit.overlay = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 50, Parent = root })
	Store.onChanged(function() if ui.list then renderList() end end)
	Shell.open(tabs[1], nil)
end

-- Tabs that can use the whole width (canHideList) toggle the entry list.
function Shell.listHidden(): boolean return state.listHidden end
function Shell.setListHidden(hidden: boolean)
	state.listHidden = hidden
	if state.tab then
		layout()
		renderDetail(true)
	end
end
Shell.cancel = doCancel
function Shell.rerender() if state.tab and ui.detail then renderDetail(true) end end

-- Called when the window closes or the plugin unloads: lets the open tab clean up (camera, preview objects).
function Shell.leave()
	if state.tab and state.tab.onLeave then pcall(state.tab.onLeave) end
end

-- Rename hook for tabs that change an id while saving (so the shell reopens the new id).
function Shell.setNewId(id) state.newId = id end

-- For the loader's scripted UI tests.
Shell.internals = { state = state, ui = ui, save = doSave, items = listItems }

return Shell
