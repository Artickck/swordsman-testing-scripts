--[[ Dialogue: DialogueConfig.Dialogues (run by DialogueService). Structured editor: start rules, nodes with lines,
	actions, options and links, plus a step-through preview. Same format, no new runtime. ]]
local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Refs = require(script.Parent.Parent.Refs)
local Store = require(script.Parent.Parent.Store)
local U = require(script.Parent.Parent.Util)

local P = Kit.colors()
local Tab = { name = "Dialogue", key = "Dialogue" }

local function cfg() return Store.get("DialogueConfig") or { Dialogues = {} } end

function Tab.items()
	local out = {}
	for _, id in U.keys(cfg().Dialogues) do
		local d = cfg().Dialogues[id]
		local npcs = Refs.npcsUsingDialogue(id)
		table.insert(out, { id = id, sub = ("%d nodes · %s"):format(U.count(d.Nodes), if #npcs > 0 then table.concat(npcs, ", ") else "no NPC"), color = if #npcs == 0 then P.dim else nil })
	end
	return out
end

function Tab.load(id) return U.deepCopy(cfg().Dialogues[id]) end

local function nodeNames(draft) return U.keys(draft.Nodes) end

local function actionText(a)
	for k, v in a do
		if k ~= "Value" then return k .. " " .. tostring(v) end
	end
	return "?"
end

local function condText(list)
	local parts = {}
	for _, c in list or {} do
		if c.Quest then table.insert(parts, ("%s is %s"):format(c.Quest, c.State or "Completed"))
		elseif c.Level then table.insert(parts, "level >= " .. c.Level)
		elseif c.Item then table.insert(parts, "has " .. (c.Count or 1) .. "× " .. c.Item)
		elseif c.Flag then table.insert(parts, "flag " .. c.Flag)
		elseif c.NotFlag then table.insert(parts, "not flag " .. c.NotFlag)
		elseif c.Discovered then table.insert(parts, "discovered " .. c.Discovered)
		elseif c.StoryStage then table.insert(parts, ("story %s %s"):format(c.State or "Reached", c.StoryStage))
		else table.insert(parts, "complex condition") end
	end
	return table.concat(parts, " and ")
end

-- Step-through preview. Conditions aren't evaluated (there's no player): you pick the start rule and every option shows.
local function previewCard(holder, draft)
	local card = Kit.card(holder, "Preview conversation")
	local body = Kit.frame(card)
	Kit.list(body, 3)
	local function show(nodeName, lineIndex)
		Kit.clear(body)
		local node = draft.Nodes[nodeName]
		if not node then
			Kit.note(body, "Missing node: " .. tostring(nodeName), P.danger)
			return
		end
		Kit.note(body, "Node " .. nodeName .. (if node.Actions and #node.Actions > 0 then "   (runs: " .. table.concat((function() local t = {} for _, a in node.Actions do table.insert(t, actionText(a)) end return t end)(), ", ") .. ")" else ""))
		local line = (node.Lines or {})[lineIndex]
		Kit.label(body, "<b>NPC:</b> " .. (if line then line:gsub("{player}", "<i>Player</i>") else "<i>(no lines)</i>"))
		local row = Kit.hrow(body, 4)
		if node.Lines and lineIndex < #node.Lines then
			Kit.button(row, "Continue", function() show(nodeName, lineIndex + 1) end)
		elseif node.Options and #node.Options > 0 then
			for _, o in node.Options do
				local extra = {}
				if o.If and #o.If > 0 then table.insert(extra, "if " .. condText(o.If)) end
				for _, a in o.Actions or {} do table.insert(extra, actionText(a)) end
				Kit.button(row, o.Text .. (if #extra > 0 then "  [" .. table.concat(extra, "; ") .. "]" else ""), function()
					if o.Close or not o.Next then
						Kit.clear(body)
						Kit.note(body, "Conversation closed.")
					else
						show(o.Next, 1)
					end
				end)
			end
		elseif node.Next then
			Kit.button(row, "Continue", function() show(node.Next, 1) end)
		else
			Kit.button(row, "Close", function() Kit.clear(body) Kit.note(body, "Conversation closed.") end)
		end
	end
	local starts = Kit.hrow(card, 4)
	Kit.note(starts, "Start from:").Size = UDim2.new(0, 80, 0, 24)
	for i, rule in draft.Start or {} do
		Kit.button(starts, ("%d. %s%s"):format(i, tostring(rule.Node), if rule.If and #rule.If > 0 then "  (if " .. condText(rule.If) .. ")" else ""), function() show(rule.Node, 1) end)
	end
end

local function optionSchema(draft)
	return {
		{ key = "Text", label = "Player says", kind = "string" },
		{ key = "If", label = "Only shown if", kind = "conds" },
		{ key = "Actions", label = "Actions when chosen", kind = "actions" },
		{ key = "Next", label = "Goes to", kind = "enum", allowEmpty = true, emptyLabel = "(nothing)", options = function() return nodeNames(draft) end },
		{ key = "Close", label = "Closes dialogue", kind = "bool", optional = true },
		{ key = "Fail", label = "If an action fails, go to", kind = "enum", allowEmpty = true, emptyLabel = "(stay and show the reason)", options = function() return nodeNames(draft) end },
	}
end

function Tab.render(holder, draft, ctx)
	draft.Nodes = draft.Nodes or {}
	draft.Start = draft.Start or {}
	local npcs = Refs.npcsUsingDialogue(ctx.id)
	Kit.label(holder, "<b>Spoken by:</b> " .. (if #npcs > 0 then table.concat(npcs, ", ") else "<font color='#e6a028'>no NPC uses this dialogue</font>"))
	local assign = Kit.hrow(holder)
	Kit.note(assign, "Assign to NPC:").Size = UDim2.new(0, 110, 0, 24)
	Kit.dropdown(assign, nil, function() return Refs.npcs() end, function(npc)
		if not npc then return end
		if ctx.isNew then return ctx.error("Save the dialogue first, then assign it.") end
		Kit.confirm("Assign dialogue", ("Make <b>%s</b> use dialogue <b>%s</b>? This sets NPCConfig.Npcs.%s.Dialogue (backed up)."):format(npc, ctx.id, npc), "Assign", function()
			local ok, msg = Store.write("NPCConfig", { { op = "set", path = { "Npcs", npc, "Dialogue" }, value = ctx.id } }, "Dialogue of " .. npc)
			if ok then ctx.status(npc .. " now uses " .. ctx.id, P.ok) ctx.rerender() else ctx.error(tostring(msg)) end
		end, false)
	end, { allowEmpty = true, emptyLabel = "(choose an NPC)", width = 220 })
	Kit.note(holder, "Use {player} in a line for the player's name. Conditions are checked per player on the server each time the dialogue opens.")
	previewCard(holder, draft)
	Form.render(holder, draft, {
		{ key = "Start", label = "Start rules (first rule whose conditions pass opens)", kind = "list", itemName = "start rule",
			title = function(r, i) return i .. ". -> " .. tostring(r.Node) end,
			newItem = function() return { Node = nodeNames(draft)[1] } end,
			item = {
				{ key = "If", label = "If", kind = "conds" },
				{ key = "Node", label = "Open node", kind = "enum", options = function() return nodeNames(draft) end, rerender = true },
			} },
	}, ctx)
	Kit.heading(holder, "Nodes")
	for _, name in nodeNames(draft) do
		local node = draft.Nodes[name]
		local card = Kit.card(holder, name, {
			{ "Rename", function()
				Kit.prompt("Rename node " .. name, "New node name (links to it are updated):", name, function(t)
					if not U.isIdent(t) then return "Letters, digits and _ only" end
					if draft.Nodes[t] then return t .. " already exists" end
					return nil
				end, function(t)
					draft.Nodes[t], draft.Nodes[name] = node, nil
					for _, r in draft.Start do if r.Node == name then r.Node = t end end
					for _, n in draft.Nodes do
						if n.Next == name then n.Next = t end
						for _, o in n.Options or {} do
							if o.Next == name then o.Next = t end
							if o.Fail == name then o.Fail = t end
						end
					end
					ctx.dirty()
					ctx.rerender()
				end)
			end },
			{ "Delete", function()
				Kit.confirm("Delete node", "Delete node <b>" .. name .. "</b>? Links to it will show as errors until fixed.", "Delete", function()
					draft.Nodes[name] = nil
					ctx.dirty()
					ctx.rerender()
				end)
			end, "danger" },
		})
		Form.render(card, node, {
			{ key = "Lines", label = "Lines (shown one by one)", kind = "list", item = "string", multiline = true, itemName = "line" },
			{ key = "Actions", label = "Actions when this node opens", kind = "actions" },
			{ key = "Next", label = "After the last line, continue to", kind = "enum", allowEmpty = true, emptyLabel = "(close, unless options)", options = function() return nodeNames(draft) end,
				visible = function(n) return not (n.Options and #n.Options > 0) end },
			{ key = "Options", label = "Player choices", kind = "list", itemName = "choice", item = optionSchema(draft),
				title = function(o, i) return i .. ". \"" .. tostring(o.Text) .. "\"" .. (if o.Close then " (closes)" elseif o.Next then " -> " .. o.Next else "") end,
				newItem = function() return { Text = "...", Close = true } end, rerender = true },
		}, ctx)
	end
	Kit.button(Kit.hrow(holder), "+ Add node", function()
		Kit.prompt("New node", "Node name:", "", function(t)
			if not U.isIdent(t) then return "Letters, digits and _ only" end
			if draft.Nodes[t] then return t .. " already exists" end
			return nil
		end, function(t)
			draft.Nodes[t] = { Lines = { "" } }
			ctx.dirty()
			ctx.rerender()
		end)
	end)
end

function Tab.problems(draft)
	local out = {}
	local nodes = draft.Nodes or {}
	local quests = Store.get("QuestConfig")
	local function questOk(q) return quests and quests.Quests[q] ~= nil end
	if not draft.Start or #draft.Start == 0 then table.insert(out, "Needs at least one start rule") end
	for i, r in draft.Start or {} do
		if not nodes[r.Node] then table.insert(out, ("Start rule %d opens missing node %s"):format(i, tostring(r.Node))) end
	end
	local function checkActions(where, list)
		for _, a in list or {} do
			for _, k in { "StartQuest", "CompleteQuest", "AbandonQuest" } do
				if a[k] and not questOk(a[k]) then table.insert(out, where .. ": unknown quest " .. tostring(a[k])) end
			end
			for _, k in { "SetFlag", "ClearFlag", "Discover" } do
				if a[k] == "" then table.insert(out, where .. ": " .. k .. " needs a value") end
			end
		end
	end
	for name, n in nodes do
		if (not n.Lines or #n.Lines == 0) and not (n.Options and #n.Options > 0) then table.insert(out, "Node " .. name .. " has no lines or choices") end
		for _, l in n.Lines or {} do if U.trim(l) == "" then table.insert(out, "Node " .. name .. " has an empty line") break end end
		if n.Next and not nodes[n.Next] then table.insert(out, ("Node %s continues to missing node %s"):format(name, n.Next)) end
		checkActions("Node " .. name, n.Actions)
		for i, o in n.Options or {} do
			local w = ("Node %s choice %d"):format(name, i)
			if not o.Text or U.trim(o.Text) == "" then table.insert(out, w .. " has no text") end
			if o.Next and not nodes[o.Next] then table.insert(out, w .. " goes to missing node " .. o.Next) end
			if o.Fail and not nodes[o.Fail] then table.insert(out, w .. " fails to missing node " .. o.Fail) end
			checkActions(w, o.Actions)
			for _, c in o.If or {} do if c.Quest and not questOk(c.Quest) then table.insert(out, w .. ": condition on unknown quest " .. tostring(c.Quest)) end end
		end
	end
	for i, r in draft.Start or {} do
		for _, c in r.If or {} do if c.Quest and not questOk(c.Quest) then table.insert(out, ("Start rule %d: condition on unknown quest %s"):format(i, tostring(c.Quest))) end end
	end
	return out
end

function Tab.validate(_, draft) return Tab.problems(draft) end
function Tab.save(id, draft) return { Store.write("DialogueConfig", { { op = "set", path = { "Dialogues", id }, value = draft } }, "Dialogue " .. id) } end

Tab.create = { label = "New dialogue", newDraft = function() return { Start = { { Node = "Hello" } }, Nodes = { Hello = { Lines = { "Hello, {player}." } } } } end }
function Tab.duplicate(_, src) return U.deepCopy(src) end
function Tab.delete(id) return Store.write("DialogueConfig", { { op = "delete", path = { "Dialogues", id } } }, "Delete dialogue " .. id) end
function Tab.rename(id, to) return Store.write("DialogueConfig", { { op = "rename", path = { "Dialogues", id }, to = to } }, "Rename dialogue " .. id) end
function Tab.references(id)
	local n = Refs.npcsUsingDialogue(id)
	return if #n > 0 then "NPCs " .. table.concat(n, ", ") else ""
end

return Tab
