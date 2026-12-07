--[[ Quests: QuestConfig.Quests (QuestService). Objective types are exactly the ones QuestService.Objectives implements.
	RecommendedLevel is editor/info only (QuestService doesn't read it); use a Level prerequisite to enforce one. ]]
local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Refs = require(script.Parent.Parent.Refs)
local Store = require(script.Parent.Parent.Store)
local U = require(script.Parent.Parent.Util)

local P = Kit.colors()
local Tab = { name = "Quests", key = "Quests" }

local function cfg() return Store.get("QuestConfig") or { Quests = {} } end

local function givers(id)
	local out = {}
	for _, a in Refs.dialogueActions("StartQuest") do
		if a.target == id then
			local npcs = Refs.npcsUsingDialogue(a.dialogue)
			table.insert(out, if #npcs > 0 then table.concat(npcs, "/") else a.dialogue .. " (no NPC)")
		end
	end
	local seen, uniq = {}, {}
	for _, g in out do if not seen[g] then seen[g] = true table.insert(uniq, g) end end
	return uniq
end

local function prereqQuests(q)
	local out = {}
	local function scan(list)
		for _, c in list or {} do
			if c.Quest then table.insert(out, c.Quest) end
			if c.Any then scan(c.Any) end
			if c.All then scan(c.All) end
		end
	end
	scan(q.Prerequisites)
	return out
end

local function unlocks(id)
	local out = {}
	for qid, q in cfg().Quests do
		if table.find(prereqQuests(q), id) then table.insert(out, qid) end
	end
	table.sort(out)
	return out
end

function Tab.items()
	local out = {}
	for _, id in U.keys(cfg().Quests) do
		local q = cfg().Quests[id]
		local g = givers(id)
		table.insert(out, { id = id, label = id, sub = ("%s · %s · %d objectives"):format(q.Name or "?", if #g > 0 then g[1] else "no giver", #(q.Objectives or {})) })
	end
	return out
end

function Tab.load(id) return U.deepCopy(cfg().Quests[id]) end

local function itemName(id)
	local items = Store.get("ItemConfig")
	local it = items and items.Items[id]
	return if it then it.Name or id else tostring(id)
end

local function npcName(id)
	local n = Store.get("NPCConfig")
	local def = n and n.Npcs[id]
	return if def then def.Name or id else tostring(id)
end

local function objectiveText(o)
	if o.Text and o.Text ~= "" then return o.Text end
	local t = tostring(o.Target or "any enemy")
	return ("%s %s%s"):format(o.Type, if o.Type == "Talk" then npcName(o.Target) elseif o.Type == "Collect" or o.Type == "Deliver" or o.Type == "Possess" then itemName(o.Target) else t,
		if (o.Count or 1) > 1 then " ×" .. o.Count else "")
end

local function playerPreview(holder, draft, id)
	local card = Kit.card(holder, "Player's view")
	Kit.label(card, "<b>" .. tostring(draft.Name or id) .. "</b>" .. (if draft.RecommendedLevel then "   <font color='#999'>(recommended level " .. draft.RecommendedLevel .. ")</font>" else ""))
	if draft.Description then Kit.note(card, draft.Description, P.text) end
	for _, o in draft.Objectives or {} do
		Kit.label(card, ("[  ] %s  (0/%d)"):format(objectiveText(o), o.Count or 1))
	end
	local rewards = {}
	local r = draft.Rewards or {}
	if r.XP then table.insert(rewards, r.XP .. " XP") end
	for _, it in r.Items or {} do
		table.insert(rewards, ("%s%s%s"):format(if (it.Count or 1) > 1 then it.Count .. "× " else "", itemName(it.Id), if it.Rarity or it.Level then " (" .. (it.Rarity or "") .. (if it.Level then " L" .. it.Level else "") .. ")" else ""))
	end
	Kit.label(card, "<b>Rewards:</b> " .. (if #rewards > 0 then table.concat(rewards, ", ") else "none"))
	Kit.label(card, "<b>Hand in:</b> " .. (if draft.TurnIn then "talk to " .. npcName(draft.TurnIn) else "completes as soon as every objective is done"))
end

local function targetOptions(o)
	return Refs.objectiveTargets(o.Type)
end

function Tab.render(holder, draft, ctx)
	local id = ctx.id
	local g = givers(id)
	local pre, un = prereqQuests(draft), unlocks(id)
	local chain = Kit.card(holder, "Chain")
	Kit.label(chain, "<b>Given by:</b> " .. (if #g > 0 then table.concat(g, ", ") else "<font color='#e6a028'>nobody (no dialogue has a Start quest action for it)</font>"))
	Kit.label(chain, "<b>Requires:</b> " .. (if #pre > 0 then table.concat(pre, ", ") else "nothing") .. "     <b>Unlocks:</b> " .. (if #un > 0 then table.concat(un, ", ") else "nothing"))
	playerPreview(holder, draft, id)
	Form.render(holder, draft, {
		{ key = "Name", label = "Title", kind = "string", rerender = true },
		{ key = "Description", label = "Description", kind = "text", optional = true },
		{ key = "RecommendedLevel", label = "Recommended level", kind = "int", min = 1, optional = true, tip = "Info only: the game doesn't read it. Add a Level prerequisite to enforce it." },
		{ key = "TurnIn", label = "Turn in at", kind = "enum", allowEmpty = true, emptyLabel = "(completes automatically)", options = function() return Refs.npcs() end,
			tip = "That NPC's dialogue needs a Complete quest action" },
		{ key = "Repeatable", label = "Repeatable", kind = "bool", optional = true },
		{ key = "Abandonable", label = "Can abandon", kind = "bool", default = true },
		{ key = "Prerequisites", label = "Prerequisites (all must pass to start)", kind = "conds" },
		{ key = "Objectives", label = "Objectives (all active at once, any order)", kind = "list", itemName = "objective", rerender = true,
			title = function(o, i) return i .. ". " .. objectiveText(o) end,
			newItem = function(q) return { Id = "obj" .. (#(q.Objectives or {}) + 1), Type = "Kill" } end,
			item = {
				{ key = "Id", label = "Id", kind = "string", tip = "Unique within the quest (saved progress uses it)" },
				{ key = "Type", label = "Type", kind = "enum", options = function() return Refs.ObjectiveTypes end, rerender = true,
					onChange = function(_, o) o.Target, o.Group = nil, nil end },
				{ key = "Target", label = "Target", kind = "enum", allowEmpty = true, emptyLabel = "(any enemy)", options = function(_, o) return targetOptions(o) end, rerender = true },
				{ key = "Group", label = "Only in encounter", kind = "enum", allowEmpty = true, emptyLabel = "(anywhere)", options = function() return Refs.encounters() end,
					visible = function(o) return o.Type == "Kill" end },
				{ key = "Count", label = "Count", kind = "int", min = 1, optional = true, placeholder = "1", rerender = true },
				{ key = "Text", label = "Tracker text", kind = "string", optional = true, rerender = true },
			} },
		{ key = "Rewards", label = "Rewards", kind = "group", item = {
			{ key = "XP", label = "XP", kind = "int", min = 0, optional = true, rerender = true },
			{ key = "Items", label = "Items", kind = "list", itemName = "reward item", rerender = true,
				title = function(it) return itemName(it.Id) end,
				newItem = function() return { Id = Refs.itemIds()[1] } end,
				item = {
					{ key = "Id", label = "Item", kind = "enum", options = function() return Refs.items() end, rerender = true },
					{ key = "Count", label = "Count", kind = "int", min = 1, optional = true, placeholder = "1" },
					{ key = "Rarity", label = "Rarity", kind = "enum", allowEmpty = true, options = function() return Refs.rarities() end },
					{ key = "Level", label = "Item level", kind = "int", min = 1, optional = true },
				} },
		} },
		{ key = "CompletionFlag", label = "Sets flag on completion", kind = "string", optional = true },
	}, ctx)
	if draft.Rewards and draft.Rewards.Flags then Kit.note(holder, "Reward flags are kept as they are (edit them in the script).") end
	Kit.note(holder, "Missing objective features (not in QuestService): sequential objectives, optional objectives, timers. They'd be new Objectives/QuestService code.")
end

function Tab.problems(id, draft)
	local out = {}
	if not draft.Name or draft.Name == "" then table.insert(out, "Title is required") end
	if not draft.Objectives or #draft.Objectives == 0 then table.insert(out, "Needs at least one objective") end
	local ids = {}
	for i, o in draft.Objectives or {} do
		local w = "Objective " .. i
		if not o.Id or o.Id == "" then table.insert(out, w .. ": id is required") end
		if o.Id and ids[o.Id] then table.insert(out, w .. ": duplicate id " .. o.Id) end
		ids[o.Id or ""] = true
		if not table.find(Refs.ObjectiveTypes, o.Type) then table.insert(out, w .. ": unknown type " .. tostring(o.Type)) end
		if o.Target == nil and o.Type ~= "Kill" then table.insert(out, w .. ": pick a target") end
		if o.Target ~= nil then
			local found = false
			for _, opt in targetOptions(o) do
				if (type(opt) == "table" and opt.value == o.Target) or opt == o.Target then found = true break end
			end
			if not found then table.insert(out, w .. ": target " .. tostring(o.Target) .. " doesn't exist") end
		end
	end
	local items = Store.get("ItemConfig")
	for i, it in (draft.Rewards and draft.Rewards.Items) or {} do
		if not (items and items.Items[it.Id]) then table.insert(out, "Reward item " .. i .. ": unknown item " .. tostring(it.Id)) end
	end
	if draft.TurnIn and not table.find(Refs.npcs(), draft.TurnIn) then table.insert(out, "Turn-in NPC " .. draft.TurnIn .. " doesn't exist") end
	for _, q in prereqQuests(draft) do
		if q == id then table.insert(out, "A quest can't require itself") end
		if not cfg().Quests[q] and q ~= id then table.insert(out, "Prerequisite quest " .. q .. " doesn't exist") end
	end
	return out
end

function Tab.validate(id, draft) return Tab.problems(id, draft) end
function Tab.save(id, draft) return { Store.write("QuestConfig", { { op = "set", path = { "Quests", id }, value = draft } }, "Quest " .. id) } end

Tab.create = { label = "New quest", newDraft = function() return { Name = "New quest", Objectives = { { Id = "obj1", Type = "Kill", Count = 3 } }, Rewards = { XP = 50 } } end }
function Tab.duplicate(_, src) return U.deepCopy(src) end
function Tab.delete(id) return Store.write("QuestConfig", { { op = "delete", path = { "Quests", id } } }, "Delete quest " .. id) end
function Tab.rename(id, to) return Store.write("QuestConfig", { { op = "rename", path = { "Quests", id }, to = to } }, "Rename quest " .. id) end
function Tab.references(id)
	local refs = {}
	local g = givers(id)
	if #g > 0 then table.insert(refs, "given by " .. table.concat(g, ", ")) end
	local u = unlocks(id)
	if #u > 0 then table.insert(refs, "prerequisite of " .. table.concat(u, ", ")) end
	local done = Refs.dialogueActions("CompleteQuest")
	for _, a in done do if a.target == id then table.insert(refs, "turned in via dialogue " .. a.dialogue) break end end
	table.insert(refs, "player saves that hold progress for it")
	return table.concat(refs, "; ")
end

return Tab
