-- Option lists of existing definitions (dropdowns + validation). Always read live from configs and Workspace.
local Store = require(script.Parent.Store)
local World = require(script.Parent.World)
local U = require(script.Parent.Util)

local Refs = {}

local function keys(module, field)
	local data = Store.get(module)
	return U.keys(data and data[field])
end

function Refs.items()
	local data = Store.get("ItemConfig")
	local out = {}
	for _, id in U.keys(data and data.Items) do
		local it = data.Items[id]
		table.insert(out, { value = id, label = ("%s  (%s%s)"):format(it.Name or id, it.Category or "?", if it.Rarity then ", " .. it.Rarity else "") })
	end
	return out
end
function Refs.itemIds() return keys("ItemConfig", "Items") end
function Refs.quests() return keys("QuestConfig", "Quests") end
function Refs.npcs() return keys("NPCConfig", "Npcs") end
function Refs.dialogues() return keys("DialogueConfig", "Dialogues") end
function Refs.lootTables() return keys("LootConfig", "Tables") end
function Refs.enemyTypes() return keys("EnemyConfig", "Types") end
function Refs.palettes() return keys("NPCConfig", "Palettes") end
function Refs.templates() return World.templates() end
function Refs.npcTemplates() return World.npcTemplates() end

function Refs.rarities()
	local data = Store.get("RarityConfig")
	return (data and data.Order) or {}
end

function Refs.encounters()
	local out = {}
	for _, f in World.encounters() do table.insert(out, f.Name) end
	return out
end

function Refs.zones()
	local out, seen = {}, {}
	for _, z in World.zones() do
		local id = World.zoneId(z)
		if not seen[id] then seen[id] = true table.insert(out, id) end
	end
	return out
end

function Refs.checkpoints()
	local out = {}
	for _, c in World.checkpoints() do table.insert(out, c:GetAttribute("CheckpointId")) end
	table.sort(out)
	return out
end

-- Discover targets: discoverable zone ids and checkpoint ids (both record discovery).
-- StoryConfig (story thread): stage ids of every line, and line ids.
function Refs.storyStages()
	local data = Store.get("StoryConfig")
	local out = {}
	for lineId, line in (data and data.Lines) or {} do
		for _, st in line.Stages or {} do table.insert(out, { value = st.Id, label = st.Id .. "  (" .. lineId .. ")" }) end
	end
	return out
end
function Refs.storyLines() return keys("StoryConfig", "Lines") end

function Refs.places()
	local out = {}
	for _, z in Refs.zones() do table.insert(out, { value = z, label = z .. "  (zone)" }) end
	for _, c in Refs.checkpoints() do table.insert(out, { value = c, label = c .. "  (checkpoint)" }) end
	return out
end

function Refs.interactIds()
	local out, seen = {}, {}
	for _, i in World.interactables() do
		local t = i:GetAttribute("InteractType")
		if t ~= "Npc" and t ~= "Checkpoint" then
			local id = i:GetAttribute("InteractId") or i.Name
			if not seen[id] then seen[id] = true table.insert(out, id) end
		end
	end
	table.sort(out)
	return out
end

-- Valid objective targets per QuestConfig objective type.
function Refs.objectiveTargets(objType: string)
	if objType == "Kill" then return Refs.enemyTypes() end
	if objType == "Collect" or objType == "Possess" or objType == "Deliver" then return Refs.items() end
	if objType == "Interact" then return Refs.interactIds() end
	if objType == "Talk" then return Refs.npcs() end
	if objType == "Reach" then return Refs.zones() end
	if objType == "Encounter" then return Refs.encounters() end
	if objType == "Discover" then return Refs.places() end
	return {}
end

Refs.ObjectiveTypes = { "Kill", "Collect", "Possess", "Deliver", "Interact", "Talk", "Reach", "Encounter", "Discover" }
Refs.NpcCategories = { "QuestGiver", "Merchant", "Trainer", "Story", "Ambient" }

-- Every dialogue action of a kind, as { dialogue, node, quest }.
function Refs.dialogueActions(kind: string)
	local data = Store.get("DialogueConfig")
	local out = {}
	for id, d in (data and data.Dialogues) or {} do
		for nodeName, node in d.Nodes or {} do
			local function scan(actions)
				for _, a in actions or {} do
					if a[kind] then table.insert(out, { dialogue = id, node = nodeName, target = a[kind] }) end
				end
			end
			scan(node.Actions)
			for _, o in node.Options or {} do scan(o.Actions) end
		end
	end
	return out
end

-- NPC ids whose dialogue is the given dialogue id.
function Refs.npcsUsingDialogue(dialogueId: string)
	local npcs = Store.get("NPCConfig")
	local out = {}
	for id, def in (npcs and npcs.Npcs) or {} do
		if def.Dialogue == dialogueId then table.insert(out, id) end
	end
	table.sort(out)
	return out
end

return Refs
