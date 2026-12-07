--[[ Schema-driven form renderer. A schema is a list of fields:
	{ key, label, kind, tip?, optional?, options?, allowEmpty?, item?, newItem?, title?, min?, max?, readonly?, visible? }
	kinds: string, text (multiline), number, int, bool, enum, list (of item schema or "string"), group (nested table),
	conds (QuestConfig conditions), actions (DialogueConfig actions), custom (render = fn(holder, tbl, ctx)).
	Unknown keys in the edited table are never touched, so data the form doesn't expose is preserved.
	ctx = { dirty = fn(), rerender = fn(), refs = Refs } ]]
local Kit = require(script.Parent.Kit)
local U = require(script.Parent.Util)

local Form = {}
local P = Kit.colors()

local render

local function setValue(tbl, field, v, ctx)
	if field.optional and (v == "" or v == nil) then v = nil end
	tbl[field.key] = v
	ctx.dirty()
	if field.onChange then field.onChange(v, tbl) end
	if field.rerender then ctx.rerender() end
end

local CONDITIONS = {
	{ value = "Quest", label = "Quest state", fields = {
		{ key = "Quest", label = "Quest", kind = "enum", options = function(ctx) return ctx.refs.quests() end },
		{ key = "State", label = "State", kind = "enum", allowEmpty = true, emptyLabel = "(Completed)", options = function() return { "NotStarted", "Available", "Active", "ReadyToTurnIn", "Started", "Completed" } end },
	} },
	{ value = "Level", label = "Player level at least", fields = { { key = "Level", label = "Level", kind = "int", min = 1 } } },
	{ value = "Item", label = "Has item", fields = {
		{ key = "Item", label = "Item", kind = "enum", options = function(ctx) return ctx.refs.items() end },
		{ key = "Count", label = "Count", kind = "int", optional = true, min = 1 },
	} },
	{ value = "Flag", label = "Flag set", fields = { { key = "Flag", label = "Flag", kind = "string" } } },
	{ value = "NotFlag", label = "Flag not set", fields = { { key = "NotFlag", label = "Flag", kind = "string" } } },
	{ value = "StoryStage", label = "Story stage", fields = {
		{ key = "StoryStage", label = "Stage", kind = "enum", options = function(ctx) return ctx.refs.storyStages() end },
		{ key = "Story", label = "Story line", kind = "enum", allowEmpty = true, emptyLabel = "(default line)", options = function(ctx) return ctx.refs.storyLines() end },
		{ key = "State", label = "State", kind = "enum", allowEmpty = true, emptyLabel = "(Reached)", options = function() return { "Reached", "Current", "NotReached" } end },
	} },
	{ value = "Discovered", label = "Discovered place", fields = { { key = "Discovered", label = "Place id", kind = "enum", options = function(ctx) return ctx.refs.places() end } } },
}
local ACTIONS = {
	{ value = "StartQuest", label = "Start quest", fields = { { key = "StartQuest", label = "Quest", kind = "enum", options = function(ctx) return ctx.refs.quests() end } } },
	{ value = "CompleteQuest", label = "Complete (turn in) quest", fields = { { key = "CompleteQuest", label = "Quest", kind = "enum", options = function(ctx) return ctx.refs.quests() end } } },
	{ value = "AbandonQuest", label = "Abandon quest", fields = { { key = "AbandonQuest", label = "Quest", kind = "enum", options = function(ctx) return ctx.refs.quests() end } } },
	{ value = "SetFlag", label = "Set flag", fields = { { key = "SetFlag", label = "Flag", kind = "string" } } },
	{ value = "ClearFlag", label = "Clear flag", fields = { { key = "ClearFlag", label = "Flag", kind = "string" } } },
	{ value = "Discover", label = "Discover place", fields = { { key = "Discover", label = "Place id", kind = "enum", options = function(ctx) return ctx.refs.places() end } } },
	{ value = "SetStoryStage", label = "Set story stage", fields = {
		{ key = "SetStoryStage", label = "Stage", kind = "enum", options = function(ctx) return ctx.refs.storyStages() end },
		{ key = "Story", label = "Story line", kind = "enum", allowEmpty = true, emptyLabel = "(default line)", options = function(ctx) return ctx.refs.storyLines() end },
	} },
}
Form.CONDITIONS, Form.ACTIONS = CONDITIONS, ACTIONS

-- The variant an entry matches, or nil when it has keys or value shapes the form can't show (Any/Not/All, QuestState,
-- numeric flag comparisons, Level tables...): those are shown read-only so nothing is lost.
local function variantOf(variants, entry)
	for _, v in variants do
		if entry[v.value] ~= nil then
			local known = { Text = true }
			for _, f in v.fields do known[f.key] = true end
			for k, val in entry do
				if not known[k] or type(val) == "table" then return nil end
			end
			return v
		end
	end
	return nil
end

-- Conditions / actions: a list of single-key tables. Complex ones (Any/Not/All) are shown read-only and preserved.
local function variantList(holder, list, variants, ctx, what)
	for i, entry in list do
		local v = variantOf(variants, entry)
		local card = Kit.card(holder, nil, {
			{ "Remove", function() table.remove(list, i) ctx.dirty() ctx.rerender() end },
		})
		if not v then
			Kit.note(card, "Advanced " .. what .. " (" .. table.concat(U.keys(entry), ", ") .. "): kept as is, edit it in the script.", P.warn)
		else
			local typeRow = Kit.row(card, "Type")
			Kit.dropdown(typeRow, v.value, function() return variants end, function(newType)
				table.clear(entry)
				entry[newType] = if newType == "Level" then 1 elseif newType == "Value" then true else ""
				ctx.dirty()
				ctx.rerender()
			end)
			render(card, entry, v.fields, ctx)
			if what == "condition" then
				render(card, entry, { { key = "Text", label = "Fail message", kind = "string", optional = true, tip = "Shown to the player when this check fails" } }, ctx)
			end
		end
	end
	local add = Kit.hrow(holder)
	Kit.button(add, "+ Add " .. what, function()
		local first = variants[1].value
		table.insert(list, { [first] = if first == "Level" then 1 else "" })
		ctx.dirty()
		ctx.rerender()
	end)
end

render = function(holder, tbl, schema, ctx)
	for _, field in schema do
		if field.visible and not field.visible(tbl) then continue end
		local kind = field.kind
		local value = tbl[field.key]
		if kind == "custom" then
			field.render(holder, tbl, ctx)
			continue
		end
		if kind == "list" or kind == "group" or kind == "conds" or kind == "actions" then
			local section = Kit.frame(holder)
			Kit.list(section, 3)
			Kit.label(section, field.label, { Font = Kit.FontBold, TextColor3 = P.dim })
			if field.tip then Kit.note(section, field.tip) end
			local inner = Kit.frame(section)
			Kit.list(inner, 4)
			Kit.new("UIPadding", { Parent = inner, PaddingLeft = UDim.new(0, 10) })
			if kind == "group" then
				if type(value) ~= "table" then
					value = {}
					tbl[field.key] = value
				end
				render(inner, value, field.item, ctx)
				if field.pruneEmpty then
					tbl[field.key] = value
				end
			else
				local list = value
				if type(list) ~= "table" then
					list = {}
					tbl[field.key] = list
				end
				if kind == "conds" then
					variantList(inner, list, CONDITIONS, ctx, "condition")
				elseif kind == "actions" then
					variantList(inner, list, ACTIONS, ctx, "action")
				elseif field.item == "string" then
					for i, s in list do
						local r = Kit.hrow(inner, 4)
						local tb = Kit.textbox(r, s, function(t) list[i] = t ctx.dirty() end, { multiline = field.multiline, width = 0 })
						tb.Size = UDim2.new(1, -150, 0, tb.Size.Y.Offset)
						Kit.button(r, "^", function() if i > 1 then list[i], list[i - 1] = list[i - 1], list[i] ctx.dirty() ctx.rerender() end end)
						Kit.button(r, "v", function() if i < #list then list[i], list[i + 1] = list[i + 1], list[i] ctx.dirty() ctx.rerender() end end)
						Kit.button(r, "X", function() table.remove(list, i) ctx.dirty() ctx.rerender() end, { kind = "danger" })
					end
					Kit.button(Kit.hrow(inner), "+ Add " .. (field.itemName or "line"), function() table.insert(list, "") ctx.dirty() ctx.rerender() end)
				else
					for i, entry in list do
						local title = if field.title then field.title(entry, i) else ("#" .. i)
						local card = Kit.card(inner, title, {
							{ "^", function() if i > 1 then list[i], list[i - 1] = list[i - 1], list[i] ctx.dirty() ctx.rerender() end end },
							{ "v", function() if i < #list then list[i], list[i + 1] = list[i + 1], list[i] ctx.dirty() ctx.rerender() end end },
							{ "Remove", function() table.remove(list, i) ctx.dirty() ctx.rerender() end, "danger" },
						})
						render(card, entry, field.item, ctx)
					end
					Kit.button(Kit.hrow(inner), "+ Add " .. (field.itemName or "entry"), function()
						table.insert(list, if field.newItem then field.newItem(tbl) else {})
						ctx.dirty()
						ctx.rerender()
					end)
				end
			end
			continue
		end
		local row = Kit.row(holder, field.label, field.tip)
		if field.readonly then
			Kit.label(row, if value == nil then "-" else tostring(value), { TextColor3 = P.dim, Size = UDim2.new(1, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.None })
		elseif kind == "string" or kind == "text" then
			Kit.textbox(row, if value == nil then "" else tostring(value), function(t) setValue(tbl, field, t, ctx) end, { multiline = kind == "text", placeholder = field.placeholder })
		elseif kind == "number" or kind == "int" then
			local box
			box = Kit.textbox(row, if value == nil then "" else U.fmt(value, 6), function(t)
				if t == "" and field.optional then
					setValue(tbl, field, nil, ctx)
					return
				end
				local n = tonumber(t)
				if n and kind == "int" then n = math.floor(n) end
				if not n or (field.min and n < field.min) or (field.max and n > field.max) then
					box.Text = if tbl[field.key] == nil then "" else U.fmt(tbl[field.key], 6)
					if ctx.error then ctx.error(field.label .. ": enter a number" .. (if field.min then " >= " .. field.min else "") .. (if field.max then " <= " .. field.max else "")) end
					return
				end
				setValue(tbl, field, n, ctx)
			end, { placeholder = field.placeholder, width = 120 })
			if field.suffix then Kit.note(row, field.suffix(tbl)).Position = UDim2.fromOffset(128, 4) end
		elseif kind == "bool" then
			local default = field.default == true
			Kit.checkbox(row, if value == nil then default else value == true, function(v)
				if field.default ~= nil and v == default then
					v = nil
				elseif field.optional and not v then
					v = nil
				end
				setValue(tbl, field, v, ctx)
			end)
		elseif kind == "enum" then
			Kit.dropdown(row, value, function() return field.options(ctx, tbl) end, function(v) setValue(tbl, field, v, ctx) end, { allowEmpty = field.allowEmpty, emptyLabel = field.emptyLabel })
		end
	end
end

Form.render = render

return Form
