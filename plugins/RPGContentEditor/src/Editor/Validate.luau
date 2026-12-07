-- Cross-system checks. Each result: { level = "Error"|"Warning"|"Info", text, tab?, id?, inst? }.
local Store = require(script.Parent.Store)
local World = require(script.Parent.World)
local Refs = require(script.Parent.Refs)
local U = require(script.Parent.Util)
local E = require(script.Parent.EnemyData)

local Validate = {}

function Validate.run(tabs)
	local out = {}
	local function add(level, text, tab, id, inst) table.insert(out, { level = level, text = text, tab = tab, id = id, inst = inst }) end
	local byKey = {}
	for _, t in tabs do if t.key then byKey[t.key] = t end end

	-- configs load
	local names = { "EnemyConfig", "EnemyLevelConfig", "EncounterConfig", "LootConfig", "ItemConfig", "RarityConfig", "NPCConfig", "DialogueConfig", "QuestConfig", "WorldConfig" }
	for _, n in names do
		local data, err = Store.get(n)
		if not data then add("Error", "Config " .. n .. " doesn't load: " .. tostring(err)) end
	end
	local lootCfg, items, npcCfg, dlgCfg, questCfg = Store.get("LootConfig"), Store.get("ItemConfig"), Store.get("NPCConfig"), Store.get("DialogueConfig"), Store.get("QuestConfig")
	if not (lootCfg and items and npcCfg and dlgCfg and questCfg) then return out end
	local types = E.types()
	local maxLevel = E.levelConfig().MaxLevel or 50
	local templates = Refs.templates()

	-- spawn points
	for _, p in World.allPoints() do
		local enemy = p:GetAttribute("Enemy")
		if not table.find(templates, enemy) then
			add("Error", ("Spawn %s uses enemy %s, which isn't a template in ServerStorage.Enemies"):format(p:GetFullName(), tostring(enemy)), "Spawns", p, p)
		elseif not types[World.templateType(enemy) or ""] then
			add("Warning", ("Spawn %s: template %s has no EnemyConfig AI type (passive dummy)"):format(p.Name, enemy), "Spawns", p, p)
		end
		local lvl = p:GetAttribute("Level")
		if lvl ~= nil and (type(lvl) ~= "number" or lvl < 1 or lvl > maxLevel or lvl ~= math.floor(lvl)) then
			add("Error", ("Spawn %s has invalid level %s (1-%d)"):format(p.Name, tostring(lvl), maxLevel), "Spawns", p, p)
		end
	end
	-- encounters
	local encNames = {}
	for _, f in World.encounters() do
		if encNames[f.Name] then add("Error", "Two encounters are named " .. f.Name .. " (quests can't tell them apart)", "Encounters", f, f) end
		encNames[f.Name] = true
		local pts = World.points(f)
		local live = 0
		for _, p in pts do if p:GetAttribute("Enabled") ~= false then live += 1 end end
		if #pts == 0 then
			add("Error", "Encounter " .. f.Name .. " has no spawn points", "Encounters", f, f)
		elseif live == 0 then
			add("Warning", "Encounter " .. f.Name .. " has every spawn point disabled", "Encounters", f, f)
		end
		local c = World.center(f)
		local z = c and World.zoneAt(c)
		if c and not z then add("Info", "Encounter " .. f.Name .. " is outside every zone", "Encounters", f, f) end
		local lo, hi = E.parseRange(z and z:GetAttribute("Levels"))
		if lo then
			for _, p in pts do
				local l = p:GetAttribute("Level") or 1
				if l < lo - 1 or l > hi + 1 then
					add("Warning", ("%s: %s is level %d but zone %s is %s"):format(f.Name, p.Name, l, World.zoneId(z), z:GetAttribute("Levels")), "Spawns", p, p)
				end
			end
		end
	end
	-- loot
	local Loot = byKey.Loot
	local used = {}
	for t, def in types do
		local tbl = E.lootTable(t, def)
		used[tbl] = true
		if def.Loot and not lootCfg.Tables[def.Loot] then
			add("Error", ("Enemy type %s uses loot table %s, which doesn't exist"):format(t, def.Loot), "Levels", t)
		elseif not lootCfg.Tables[tbl] and (def.XP or 0) > 0 then
			add("Info", ("Enemy type %s drops nothing (no loot table named %s)"):format(t, tbl), "Levels", t)
		end
	end
	for id, tbl in lootCfg.Tables do
		for _, problem in Loot.problems(tbl) do add("Error", "Loot table " .. id .. ": " .. problem, "Loot", id) end
		if not used[id] then add("Info", "Loot table " .. id .. " isn't used by any enemy type", "Loot", id) end
	end
	-- NPCs
	local markersBy = {}
	for _, m in World.npcMarkers() do
		local id = m:GetAttribute("NpcId")
		if typeof(id) ~= "string" or not npcCfg.Npcs[id] then
			add("Error", ("NPC marker %s points at unknown NPC %s"):format(m:GetFullName(), tostring(id)), nil, nil, m)
		else
			markersBy[id] = (markersBy[id] or 0) + 1
		end
	end
	local npcTemplates = Refs.npcTemplates()
	for id, def in npcCfg.Npcs do
		if def.Dialogue and not dlgCfg.Dialogues[def.Dialogue] then add("Error", ("NPC %s uses missing dialogue %s"):format(id, def.Dialogue), "NPCs", id) end
		if not table.find(npcTemplates, def.Template or id) then add("Error", ("NPC %s uses missing template %s"):format(id, tostring(def.Template)), "NPCs", id) end
		if not markersBy[id] then add("Warning", "NPC " .. id .. " isn't placed in the world", "NPCs", id) end
		if (markersBy[id] or 0) > 1 then add("Warning", "NPC " .. id .. " has " .. markersBy[id] .. " markers; only one spawns", "NPCs", id) end
		if not def.Dialogue then add("Info", "NPC " .. id .. " has no dialogue", "NPCs", id) end
	end
	-- dialogue
	local Dialogue = byKey.Dialogue
	for id, d in dlgCfg.Dialogues do
		for _, problem in Dialogue.problems(d) do add("Error", "Dialogue " .. id .. ": " .. problem, "Dialogue", id) end
		if #Refs.npcsUsingDialogue(id) == 0 then add("Info", "Dialogue " .. id .. " isn't used by any NPC", "Dialogue", id) end
	end
	-- quests
	local Quests = byKey.Quests
	local starts, completes = {}, {}
	for _, a in Refs.dialogueActions("StartQuest") do starts[a.target] = true end
	for _, a in Refs.dialogueActions("CompleteQuest") do completes[a.target] = completes[a.target] or {} table.insert(completes[a.target], a.dialogue) end
	for id, q in questCfg.Quests do
		for _, problem in Quests.problems(id, q) do add("Error", "Quest " .. id .. ": " .. problem, "Quests", id) end
		if not starts[id] then add("Warning", "Quest " .. id .. " is never started (no dialogue Start quest action)", "Quests", id) end
		if q.TurnIn then
			local npc = npcCfg.Npcs[q.TurnIn]
			local ok = npc and npc.Dialogue and completes[id] and table.find(completes[id], npc.Dialogue)
			if npc and not ok then add("Error", ("Quest %s turns in at %s, but %s's dialogue has no Complete quest action for it"):format(id, q.TurnIn, q.TurnIn), "Quests", id) end
		end
	end
	-- prerequisite cycles
	local function prereqs(q)
		local list = {}
		for _, c in q.Prerequisites or {} do if c.Quest then table.insert(list, c.Quest) end end
		return list
	end
	for id in questCfg.Quests do
		local seen, stack = {}, { { id, { id } } }
		while #stack > 0 do
			local cur = table.remove(stack)
			local q = questCfg.Quests[cur[1]]
			for _, p in (q and prereqs(q)) or {} do
				if p == id then
					add("Error", "Quest prerequisite loop: " .. table.concat(cur[2], " -> ") .. " -> " .. id, "Quests", id)
					stack = {}
					break
				end
				if not seen[p] then
					seen[p] = true
					local path = table.clone(cur[2])
					table.insert(path, p)
					table.insert(stack, { p, path })
				end
			end
		end
	end
	-- zones and checkpoints
	local zoneIds = {}
	for _, z in World.zones() do
		zoneIds[World.zoneId(z)] = true
		if not z:GetAttribute("Levels") then add("Info", "Zone " .. World.zoneId(z) .. " has no level range", "World", z, z) end
	end
	if next(zoneIds) == nil then add("Warning", "No zone parts found (ZoneService will warn at start)") end
	local cpIds, hasDefault = {}, false
	for _, c in World.checkpoints() do
		local id = c:GetAttribute("CheckpointId")
		if cpIds[id] then add("Error", "Duplicate checkpoint id " .. tostring(id), "World", c, c) end
		cpIds[id] = true
		if c:GetAttribute("Default") then hasDefault = true end
	end
	if not hasDefault and next(cpIds) then add("Warning", "No checkpoint is marked Default (new players use the place's SpawnLocation)") end
	-- interactables
	for _, i in World.interactables() do
		local rq, ri = i:GetAttribute("RequiresQuest"), i:GetAttribute("RequiresItem")
		if rq and not questCfg.Quests[rq] then add("Error", ("%s requires missing quest %s"):format(i:GetFullName(), rq), nil, nil, i) end
		if ri and not items.Items[ri] then add("Error", ("%s requires missing item %s"):format(i:GetFullName(), ri), nil, nil, i) end
	end
	local spawns = workspace:FindFirstChild("ItemSpawns")
	for _, s in (spawns and spawns:GetChildren()) or {} do
		local item = s:GetAttribute("ItemId")
		if item and not items.Items[item] then add("Error", ("Item spawn %s uses missing item %s"):format(s.Name, item), nil, nil, s) end
	end
	-- editor leaks
	for _, root in { workspace, game:GetService("ReplicatedStorage"), game:GetService("StarterGui"), game:GetService("ServerScriptService"), game:GetService("StarterPlayer") } do
		for _, d in root:GetDescendants() do
			if d.Name == "RPGContentEditorMarkers" or d:IsA("HandleAdornment") and d:GetAttribute("ContentEditor") then
				add("Error", "Editor object found in the place: " .. d:GetFullName(), nil, nil, d)
			end
		end
	end
	-- tab-provided checks (Story Stages: stages with no way in, triggers naming unknown stages/quests/places)
	for _, t in tabs do
		if t.checks then
			local ok, list = pcall(t.checks)
			if not ok then add("Error", t.name .. " checks failed: " .. tostring(list)) else
				for _, r in list do add(r.level, r.text, t.key, r.id) end
			end
		end
	end
	local order = { Error = 1, Warning = 2, Info = 3 }
	table.sort(out, function(a, b)
		if order[a.level] ~= order[b.level] then return order[a.level] < order[b.level] end
		return a.text < b.text
	end)
	return out
end

Validate.U = U
return Validate
