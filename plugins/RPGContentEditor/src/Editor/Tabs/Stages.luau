-- Story Stages (stage manager): every StoryConfig stage, what moves players into it (TriggerConfig triggers and dialogue
-- actions with SetStoryStage), what its conditions gate, and how it is saved. Adds/removes "ways in" as TriggerConfig
-- triggers; stage definitions themselves stay in StoryConfig (ids are saved in player profiles, never renamed here).
local Kit = require(script.Parent.Parent.Kit)
local Store = require(script.Parent.Parent.Store)
local Refs = require(script.Parent.Parent.Refs)
local U = require(script.Parent.Parent.Util)

local P = Kit.colors()
local Tab = { name = "Story Stages", key = "Stages" }
Tab.empty = "Select a stage on the left to see what moves players into it."

local EVENTS = {
	{ value = "QuestComplete", label = "Quest completed" },
	{ value = "Discover", label = "Checkpoint / place discovered" },
	{ value = "ZoneEnter", label = "Zone entered" },
	{ value = "ZoneLeave", label = "Zone left" },
	{ value = "Talk", label = "Talked to NPC" },
	{ value = "Interact", label = "Object used" },
	{ value = "EncounterClear", label = "Encounter cleared" },
	{ value = "SceneComplete", label = "Scene finished" },
}
local TARGETS = {
	QuestComplete = Refs.quests, Discover = Refs.places, ZoneEnter = Refs.zones, ZoneLeave = Refs.zones,
	Talk = Refs.npcs, Interact = Refs.interactIds, EncounterClear = Refs.encounters,
}

local function story() return Store.get("StoryConfig") or { Lines = {} } end
local function triggers() local t = Store.get("TriggerConfig") return t and t.Triggers or {} end
local function lineOf(a) return a.Story or story().Default end

local function split(id: string) return id:match("^([^/]+)/(.+)$") end

local function questName(id)
	local q = Store.get("QuestConfig")
	local def = q and q.Quests[id]
	return if def then (def.Name or id) .. " (" .. id .. ")" else tostring(id) .. " <font color='#e6a028'>(unknown quest)</font>"
end

local function npcName(id)
	local n = Store.get("NPCConfig")
	local def = n and n.Npcs[id]
	return if def then (def.Name or id) .. " (" .. id .. ")" else tostring(id)
end

local function whenText(def)
	local t = def.Target
	local any = "<i>any</i>"
	if def.On == "QuestComplete" then return "Quest " .. (if t then questName(t) else any) .. " is completed" end
	if def.On == "Discover" then
		local kind = if t and table.find(Refs.checkpoints(), t) then "checkpoint" elseif t and table.find(Refs.zones(), t) then "zone" else "place"
		return "Player discovers " .. kind .. " " .. (t or any)
	end
	if def.On == "ZoneEnter" then return "Player enters zone " .. (t or any) end
	if def.On == "ZoneLeave" then return "Player leaves zone " .. (t or any) end
	if def.On == "Talk" then return "Player talks to " .. (if t then npcName(t) else any) end
	if def.On == "Interact" then return "Player uses " .. (t or any) end
	if def.On == "EncounterClear" then return "Player clears encounter " .. (t or any) end
	if def.On == "SceneComplete" then return "Scene " .. (t or any) .. " finishes" end
	return "Unknown event " .. tostring(def.On)
end

-- Short readable text for a condition list.
local function condText(c): string
	if type(c) ~= "table" then return tostring(c) end
	if #c > 0 then
		local parts = {}
		for _, sub in c do table.insert(parts, condText(sub)) end
		return table.concat(parts, " and ")
	end
	if c.All then return "(" .. condText(c.All) .. ")" end
	if c.Any then
		local parts = {}
		for _, sub in c.Any do table.insert(parts, condText(sub)) end
		return "(" .. table.concat(parts, " or ") .. ")"
	end
	if c.Not then return "not " .. condText(c.Not) end
	if c.StoryStage then return ("stage %s %s"):format(c.StoryStage, (c.State or "Reached"):lower()) end
	if c.Quest or c.QuestState then return ("quest %s %s"):format(c.Quest or c.QuestState, c.State or "Completed") end
	if c.Flag then return "flag " .. c.Flag end
	if c.NotFlag then return "no flag " .. c.NotFlag end
	if c.Level then return "level " .. (if type(c.Level) == "number" then c.Level .. "+" else "range") end
	if c.Discovered then return "discovered " .. c.Discovered end
	if c.Npc then return "NPC " .. c.Npc .. " met" end
	if c.WorldState then return "world " .. c.WorldState end
	if c.Item then return "has " .. c.Item end
	return "condition"
end

-- Every way into a stage: { kind = "trigger"|"dialogue"|"start", text, id?, editable? }
local function waysInto(lineId: string, stageId: string)
	local out = {}
	local line = story().Lines[lineId]
	if line and line.AutoStart and (line.Initial or (line.Stages[1] and line.Stages[1].Id)) == stageId then
		table.insert(out, { kind = "start", text = "Every player starts here when their save first loads (AutoStart)." })
	end
	for _, id in U.keys(triggers(), true) do
		local def = triggers()[id]
		for _, a in def.Actions or {} do
			if a.SetStoryStage == stageId and lineOf(a) == lineId then
				local extra = {}
				if def.If then table.insert(extra, "only if " .. condText(def.If)) end
				if def.Enabled == false then table.insert(extra, "<font color='#e6a028'>disabled</font>") end
				if def.Repeat then table.insert(extra, "repeatable") end
				if a.Force then table.insert(extra, "forced (skips story rules)") end
				table.insert(out, { kind = "trigger", id = id, editable = #def.Actions == 1, text = whenText(def)
					.. (if #extra > 0 then "  ·  " .. table.concat(extra, ", ") else "") .. ("  <font color='#8a8a8a'>[trigger %s]</font>"):format(id) })
			end
		end
	end
	local dlg = Store.get("DialogueConfig")
	for _, hit in Refs.dialogueActions("SetStoryStage") do
		local d = dlg.Dialogues[hit.dialogue]
		local node = d and d.Nodes[hit.node]
		local stageLine = story().Default
		for _, a in (node and node.Actions) or {} do if a.SetStoryStage == hit.target then stageLine = lineOf(a) end end
		for _, o in (node and node.Options) or {} do for _, a in o.Actions or {} do if a.SetStoryStage == hit.target then stageLine = lineOf(a) end end end
		if hit.target == stageId and stageLine == lineId then
			local npcs = Refs.npcsUsingDialogue(hit.dialogue)
			table.insert(out, { kind = "dialogue", id = hit.dialogue, text = ("Dialogue choice: %s, node %s%s"):format(hit.dialogue, hit.node,
				if #npcs > 0 then " (" .. table.concat(npcs, ", ") .. ")" else "") })
		end
	end
	return out
end

-- Places that test this stage in their conditions (what the stage unlocks or hides).
local function gatedBy(lineId: string, stageId: string)
	local out = {}
	local function scan(value, where, depth)
		if type(value) ~= "table" or depth > 12 then return end
		if value.StoryStage == stageId and (value.Story or story().Default) == lineId then
			table.insert(out, where .. "  (" .. (value.State or "Reached") .. ")")
			return
		end
		for k, v in value do scan(v, where, depth + 1) end
	end
	local sources = {
		{ "QuestConfig", "Quests", "Quest" }, { "DialogueConfig", "Dialogues", "Dialogue" }, { "NPCConfig", "Npcs", "NPC" },
		{ "WorldStateConfig", "States", "World state" }, { "WorldStateConfig", "Gates", "Gate" }, { "TriggerConfig", "Triggers", "Trigger" },
	}
	for _, s in sources do
		local data = Store.get(s[1])
		for _, id in U.keys(data and data[s[2]], true) do
			local def = data[s[2]][id]
			scan(if s[1] == "TriggerConfig" then def.If else def, s[3] .. " " .. id, 0)
		end
	end
	for lid, line in story().Lines do
		for _, st in line.Stages or {} do scan(st.Requires, ("Stage %s/%s requires it"):format(lid, st.Id), 0) end
	end
	return out
end

function Tab.items()
	local out = {}
	for _, lineId in U.keys(story().Lines, true) do
		local line = story().Lines[lineId]
		for index, st in line.Stages or {} do
			local ways = waysInto(lineId, st.Id)
			local tags = {}
			if st.Final then table.insert(tags, "final") end
			table.insert(tags, if #ways == 0 then "no way in" else (#ways .. (if #ways == 1 then " way in" else " ways in")))
			table.insert(out, { id = lineId .. "/" .. st.Id, label = ("%d. %s"):format(index, st.Name or st.Id),
				sub = lineId .. "/" .. st.Id .. "  ·  " .. table.concat(tags, ", "), color = if #ways == 0 then P.warn else nil })
		end
	end
	return out
end

function Tab.load(id)
	local lineId, stageId = split(id)
	local line = lineId and story().Lines[lineId]
	if not line then return nil end
	for index, st in line.Stages do
		if st.Id == stageId then return { Line = lineId, Index = index, Stage = U.deepCopy(st), On = "QuestComplete" } end
	end
	return nil
end

local function freeId(base: string): string
	base = base:gsub("[^%w_]", "_")
	local id, n = base, 1
	while triggers()[id] do
		n += 1
		id = base .. "_" .. n
	end
	return id
end

local function addWay(holder, draft, ctx)
	local card = Kit.card(holder, "Add a way into this stage")
	local row = Kit.row(card, "When")
	Kit.dropdown(row, draft.On, function() return EVENTS end, function(v)
		draft.On, draft.Target = v, nil
		ctx.rerender()
	end, { width = 240 })
	local targetRow = Kit.row(card, "Which", "Leave empty to react to any")
	if TARGETS[draft.On] then
		Kit.dropdown(targetRow, draft.Target, TARGETS[draft.On], function(v) draft.Target = v end, { allowEmpty = true, emptyLabel = "(any)", width = 240 })
	else
		Kit.textbox(targetRow, draft.Target or "", function(v) draft.Target = if U.trim(v) == "" then nil else U.trim(v) end, { placeholder = "scene id" })
	end
	local line = story().Lines[draft.Line]
	if line and (line.Transitions or "Forward") == "Sequential" and draft.Index > 1 then
		Kit.note(card, ("This story is Sequential: the move only happens for players currently at <b>%s</b>; anyone else is refused (nothing breaks)."):format(line.Stages[draft.Index - 1].Id))
	end
	Kit.button(Kit.hrow(card), "Add", function()
		local stageId = draft.Stage.Id
		local def = { On = draft.On, Target = draft.Target, Actions = { { SetStoryStage = stageId, Story = if draft.Line ~= story().Default then draft.Line else nil } } }
		local id = freeId("Stage_" .. stageId .. "_" .. (draft.Target or draft.On))
		local ok, msg = Store.write("TriggerConfig", { { op = "set", path = { "Triggers", id }, value = def } }, "Way into stage " .. stageId)
		if ok then
			ctx.status(("Added trigger %s: %s"):format(id, whenText(def)), P.ok)
			ctx.reload()
		else
			ctx.error(tostring(msg))
		end
	end)
end

function Tab.render(holder, draft, ctx)
	local st, line = draft.Stage, story().Lines[draft.Line]
	if not Store.get("TriggerConfig") then
		Kit.note(holder, "Shared.Config.TriggerConfig is missing: story triggers need Story Milestone 4.", P.danger)
	end
	local info = Kit.card(holder, ("%s  (%s, stage %d of %d)"):format(st.Name or st.Id, draft.Line, draft.Index, #line.Stages))
	Kit.label(info, ("<b>Id:</b> %s   <b>Rule:</b> %s%s"):format(st.Id, line.Transitions or "Forward",
		if st.Final then "   <b>Final</b> (entering it completes the story)" else ""))
	if st.Next then Kit.label(info, "<b>Can only be followed by:</b> " .. table.concat(st.Next, ", ")) end
	if st.Requires then Kit.label(info, "<b>Requires:</b> " .. condText(st.Requires)) end
	local nextStage = line.Stages[draft.Index + 1]
	if nextStage and not st.Final then Kit.label(info, "<b>Next stage:</b> " .. (nextStage.Name or nextStage.Id) .. " (" .. nextStage.Id .. ")") end
	Kit.note(info, "Saved per player: their profile's Story record holds the current stage and when each stage was reached, and it is saved the moment the stage changes (not just on autosave).", P.ok)

	local ways = waysInto(draft.Line, st.Id)
	local waysCard = Kit.card(holder, "What moves players into this stage")
	if #ways == 0 then
		Kit.note(waysCard, "Nothing does yet. Add a way below, or a dialogue choice with the action \"Set story stage\".", P.warn)
	end
	for _, w in ways do
		local row = Kit.hrow(waysCard, 4)
		Kit.label(row, "• " .. w.text, { Size = UDim2.new(1, -150, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
		if w.kind == "dialogue" then
			Kit.button(row, "Open", function() ctx.openTab("Dialogue", w.id) end)
		elseif w.kind == "trigger" and w.editable then
			Kit.button(row, "Remove", function()
				Kit.confirm("Remove way in", ("Delete trigger <b>%s</b> from TriggerConfig (backed up)?"):format(w.id), "Delete", function()
					local ok, msg = Store.write("TriggerConfig", { { op = "delete", path = { "Triggers", w.id } } }, "Remove trigger " .. w.id)
					if ok then ctx.status("Removed " .. w.id, P.ok) ctx.reload() else ctx.error(tostring(msg)) end
				end, true)
			end, { kind = "danger" })
		elseif w.kind == "trigger" then
			Kit.note(row, "has other actions: edit in TriggerConfig")
		end
	end
	addWay(holder, draft, ctx)

	local gated = gatedBy(draft.Line, st.Id)
	local gCard = Kit.card(holder, "Content that checks this stage")
	if #gated == 0 then Kit.note(gCard, "Nothing tests this stage in its conditions yet.") end
	for _, g in gated do Kit.label(gCard, "• " .. g) end
end

function Tab.overview(holder)
	for _, lineId in U.keys(story().Lines, true) do
		local line = story().Lines[lineId]
		local card = Kit.card(holder, ("%s  (%s, %s)"):format(line.Name or lineId, lineId, line.Transitions or "Forward"))
		for index, st in line.Stages or {} do
			local ways = waysInto(lineId, st.Id)
			Kit.label(card, ("<b>%d. %s</b>%s"):format(index, st.Name or st.Id, if st.Final then "  (final)" else ""))
			if #ways == 0 then Kit.note(card, "    no way in yet", P.warn) end
			for _, w in ways do Kit.note(card, "    ← " .. w.text, P.text) end
		end
	end
	Kit.note(holder, "Every player's stage is saved in their profile as soon as it changes.", P.ok)
end

function Tab.references(id)
	local lineId, stageId = split(id)
	return if lineId then table.concat(gatedBy(lineId, stageId), ", ") else ""
end

-- Cross-checks for the Validation tab: { level, text, id }.
function Tab.checks()
	local out = {}
	local stages = {}
	for lineId, line in story().Lines do
		for index, st in line.Stages or {} do
			stages[lineId .. "/" .. st.Id] = true
			local initial = line.Initial or (line.Stages[1] and line.Stages[1].Id)
			if st.Id ~= initial and #waysInto(lineId, st.Id) == 0 then
				table.insert(out, { level = "Warning", text = ("Story stage %s/%s has no way in (no trigger or dialogue sets it)"):format(lineId, st.Id), id = lineId .. "/" .. st.Id })
			end
		end
	end
	local quests = Store.get("QuestConfig")
	for _, id in U.keys(triggers(), true) do
		local def = triggers()[id]
		for _, a in def.Actions or {} do
			if a.SetStoryStage and not stages[lineOf(a) .. "/" .. a.SetStoryStage] then
				table.insert(out, { level = "Error", text = ("Trigger %s sets unknown story stage %s/%s"):format(id, tostring(lineOf(a)), tostring(a.SetStoryStage)) })
			end
		end
		if def.On == "QuestComplete" and def.Target and not (quests and quests.Quests[def.Target]) then
			table.insert(out, { level = "Error", text = ("Trigger %s waits for unknown quest %s"):format(id, def.Target) })
		end
		if def.On == "Discover" and def.Target and not table.find(Refs.zones(), def.Target) and not table.find(Refs.checkpoints(), def.Target) then
			table.insert(out, { level = "Info", text = ("Trigger %s waits for place %s, which isn't a zone or checkpoint in Workspace"):format(id, def.Target) })
		end
	end
	return out
end

return Tab
