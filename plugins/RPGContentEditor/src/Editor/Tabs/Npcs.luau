--[[ NPCs: NPCConfig.Npcs entries (who they are) + their NPCSpawn markers in Workspace (where they stand).
	Category is organizational; MaxDistance is the interaction prompt range (InteractionService attribute). ]]
local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Refs = require(script.Parent.Parent.Refs)
local Store = require(script.Parent.Parent.Store)
local World = require(script.Parent.Parent.World)
local Markers = require(script.Parent.Parent.Markers)
local U = require(script.Parent.Parent.Util)

local P = Kit.colors()
local Tab = { name = "NPCs", key = "NPCs" }

local function cfg() return Store.get("NPCConfig") or { Npcs = {} } end

local function markersOf(id)
	local out = {}
	for _, m in World.npcMarkers() do if m:GetAttribute("NpcId") == id then table.insert(out, m) end end
	return out
end

function Tab.items()
	local out = {}
	for _, id in U.keys(cfg().Npcs) do
		local def = cfg().Npcs[id]
		local n = #markersOf(id)
		table.insert(out, { id = id, sub = ("%s · %s%s · %s"):format(def.Name or id, def.Category or "uncategorized", if def.Dialogue then " · " .. def.Dialogue else " · no dialogue",
			if n == 0 then "not placed" elseif n == 1 then "placed" else n .. " markers!" ), color = if n == 0 then P.dim else nil })
	end
	return out
end

function Tab.load(id)
	local def = cfg().Npcs[id]
	if not def then return nil end
	local d = U.deepCopy(def)
	d._enabled = {}
	for _, m in markersOf(id) do d._enabled[m] = m:GetAttribute("Enabled") ~= false end
	return d
end

local function questsFor(id, dialogue)
	local q = Store.get("QuestConfig")
	local offers, turnins, talks = {}, {}, {}
	for _, a in Refs.dialogueActions("StartQuest") do if a.dialogue == dialogue then table.insert(offers, a.target) end end
	for qid, quest in (q and q.Quests) or {} do
		if quest.TurnIn == id then table.insert(turnins, qid) end
		for _, o in quest.Objectives or {} do if o.Type == "Talk" and o.Target == id then table.insert(talks, qid) end end
	end
	table.sort(offers) table.sort(turnins) table.sort(talks)
	return offers, turnins, talks
end

function Tab.render(holder, draft, ctx)
	local id = ctx.id
	Form.render(holder, draft, {
		{ key = "Name", label = "Display name", kind = "string" },
		{ key = "Category", label = "Category", kind = "enum", allowEmpty = true, options = function() return Refs.NpcCategories end, tip = "Organizational only (no merchant/trainer gameplay exists yet)" },
		{ key = "Template", label = "Template", kind = "enum", options = function() return Refs.npcTemplates() end, tip = "Model in ServerStorage.NPCs" },
		{ key = "Dialogue", label = "Dialogue", kind = "enum", allowEmpty = true, emptyLabel = "(none: prompt does nothing)", options = function() return Refs.dialogues() end, rerender = true },
		{ key = "Palette", label = "Clothing palette", kind = "enum", allowEmpty = true, emptyLabel = "(Farmer)", options = function() return Refs.palettes() end },
		{ key = "Skin", label = "Skin tone", kind = "int", min = 1, max = #((cfg().Skins) or { 1 }), optional = true, placeholder = "1" },
		{ key = "Anchored", label = "Stationary", kind = "bool", default = true, tip = "Off unanchors the root; there is no NPC walking behaviour yet" },
		{ key = "MaxDistance", label = "Interaction range", kind = "number", min = 1, optional = true, placeholder = "default (InteractionConfig)", tip = "Studs from the NPC the Talk prompt appears" },
	}, ctx)
	-- placement
	local card = Kit.card(holder, "Placement (NPCSpawn markers)")
	local markers = if ctx.isNew then {} else markersOf(id)
	if #markers == 0 then Kit.note(card, "Not placed: the NPC won't appear in the world.", P.warn) end
	if #markers > 1 then Kit.note(card, "More than one marker: NPCService keeps one live NPC per id, extra markers are ignored.", P.warn) end
	for _, m in markers do
		local row = Kit.hrow(card, 4)
		local pos = m.Position
		Kit.note(row, ("%s  (%d, %d, %d)"):format(m:GetFullName():gsub("^Workspace%.", ""), pos.X, pos.Y, pos.Z)).Size = UDim2.new(1, 0, 0, 20)
		Kit.checkbox(row, draft._enabled[m] ~= false, function(v) draft._enabled[m] = v ctx.dirty() end, "Enabled")
		Kit.button(row, "Select", function() World.select(m) Markers.select(m) end)
		Kit.button(row, "Focus", function() World.focus(m) end)
		Kit.button(row, "Move to camera target", function()
			local ok, err = World.commit("Move NPC " .. id, function()
				World.backup(m)
				m.CFrame = World.cameraTarget() * CFrame.new(0, m.Size.Y / 2, 0)
			end)
			if ok then ctx.status("Moved " .. id .. "'s marker (Ctrl+Z undoes).", P.ok) Markers.refresh() ctx.rerender() else ctx.error(err) end
		end)
		Kit.button(row, "Remove marker", function()
			Kit.confirm("Remove marker", "Remove this placement of <b>" .. id .. "</b>? (backed up)", "Remove", function()
				local ok, err = World.commit("Remove NPC marker " .. id, function()
					World.backup(m)
					m:Destroy()
				end)
				if ok then Markers.refresh() ctx.rerender() else ctx.error(err) end
			end)
		end, { kind = "danger" })
	end
	if not ctx.isNew then
		Kit.button(Kit.hrow(card), "Place at camera target", function()
			local ok, err = World.commit("Place NPC " .. id, function()
				local existing = World.npcMarkers()[1]
				local parent = if existing then existing.Parent else workspace
				local m = World.markerPart(id, World.cameraTarget() * CFrame.new(0, 0.1, 0), Vector3.new(2, 0.2, 2), Markers.Colors.NPCs, 1)
				m:SetAttribute("NpcId", id)
				CollectionService:AddTag(m, (cfg().SpawnTag or "NPCSpawn"))
				m.Parent = parent
				World.select(m)
			end)
			if ok then ctx.status("Placed " .. id .. " (marker faces away from the camera; rotate it to aim the NPC).", P.ok) Markers.refresh() ctx.rerender() else ctx.error(err) end
		end)
	else
		Kit.note(card, "Save the NPC first, then place it.")
	end
	-- quests + preview
	local offers, turnins, talks = questsFor(id, draft.Dialogue)
	local qc = Kit.card(holder, "Quests")
	Kit.label(qc, "<b>Gives (via its dialogue's Start quest actions):</b> " .. (if #offers > 0 then table.concat(offers, ", ") else "none"))
	Kit.label(qc, "<b>Turn-in for:</b> " .. (if #turnins > 0 then table.concat(turnins, ", ") else "none"))
	if #talks > 0 then Kit.label(qc, "<b>Talk objective in:</b> " .. table.concat(talks, ", ")) end
	Kit.note(qc, "To offer a quest, add a Start quest action to a dialogue option (Dialogue tab). To make this NPC the turn-in, set Turn in at on the quest.")
	local dlg = draft.Dialogue and (Store.get("DialogueConfig") or {}).Dialogues
	local d = dlg and dlg[draft.Dialogue]
	local pc = Kit.card(holder, "Preview")
	Kit.label(pc, ("<b>%s</b>%s  ·  prompt: \"Talk\""):format(draft.Name or id, if draft.Category then "  (" .. draft.Category .. ")" else ""))
	if d then
		local first = d.Start and d.Start[#d.Start]
		local node = first and d.Nodes and d.Nodes[first.Node]
		Kit.note(pc, "Default greeting: " .. (if node and node.Lines then "\"" .. tostring(node.Lines[1]) .. "\"" else "?"), P.text)
	end
end

function Tab.validate(_, draft)
	local out = {}
	if not draft.Name or draft.Name == "" then table.insert(out, "Display name is required") end
	if not table.find(Refs.npcTemplates(), draft.Template or "") then table.insert(out, "Pick a template") end
	if draft.Dialogue and not table.find(Refs.dialogues(), draft.Dialogue) then table.insert(out, "Unknown dialogue " .. draft.Dialogue) end
	return out
end

local function clean(draft)
	local d = U.deepCopy(draft)
	for k in draft do if type(k) == "string" and k:sub(1, 1) == "_" then d[k] = nil end end
	return d
end

function Tab.save(id, draft, isNew, original)
	local ok, msg = Store.write("NPCConfig", { { op = "set", path = { "Npcs", id }, value = clean(draft) } }, "NPC " .. id)
	if not ok then return { false, msg } end
	if not isNew then
		local changed = {}
		for m, v in draft._enabled or {} do
			if m.Parent and (original._enabled[m] ~= v) then table.insert(changed, m) end
		end
		if #changed > 0 then
			local okW, err = World.commit("NPC markers " .. id, function()
				for _, m in changed do
					World.backup(m)
					m:SetAttribute("Enabled", if draft._enabled[m] then nil else false)
				end
			end)
			if not okW then return { false, err } end
			Markers.refresh()
		end
	end
	return { true }
end

Tab.create = { label = "New NPC", newDraft = function(id) return { Name = id, Template = Refs.npcTemplates()[1] or "Villager", Palette = "Farmer", Skin = 1, _enabled = {} } end }
function Tab.duplicate(_, src)
	local d = U.deepCopy(src)
	d._enabled = {}
	return d
end
function Tab.delete(id)
	local ok, msg = Store.write("NPCConfig", { { op = "delete", path = { "Npcs", id } } }, "Delete NPC " .. id)
	if not ok then return false, msg end
	local markers = markersOf(id)
	if #markers > 0 then
		return World.commit("Delete NPC markers " .. id, function()
			for _, m in markers do
				World.backup(m)
				m:Destroy()
			end
		end)
	end
	return true
end
function Tab.rename(id, to)
	local ok, msg = Store.write("NPCConfig", { { op = "rename", path = { "Npcs", id }, to = to } }, "Rename NPC " .. id)
	if not ok then return false, msg end
	return World.commit("Rename NPC markers " .. id, function()
		for _, m in markersOf(id) do
			World.backup(m)
			m:SetAttribute("NpcId", to)
			if m.Name == id then m.Name = to end
		end
	end)
end
function Tab.references(id)
	local _, turnins, talks = questsFor(id, nil)
	local refs = {}
	if #turnins > 0 then table.insert(refs, "turn-in of " .. table.concat(turnins, ", ")) end
	if #talks > 0 then table.insert(refs, "Talk objectives in " .. table.concat(talks, ", ")) end
	return table.concat(refs, "; ")
end
function Tab.onSelect(id)
	local m = id and markersOf(id)[1]
	Markers.select(m)
end

return Tab
