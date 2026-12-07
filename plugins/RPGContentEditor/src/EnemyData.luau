-- Enemy type definitions (EnemyConfig.Types) and level math (EnemyLevelConfig), read-only helpers + safe field writes.
local Store = require(script.Parent.Store)
local Source = require(script.Parent.Source)
local U = require(script.Parent.Util)

local E = {}

function E.types()
	local cfg = Store.get("EnemyConfig")
	return (cfg and cfg.Types) or {}
end

-- "table" (literal, editable), "derived" (built from another type with field statements; editable per field) or
-- "code" (made by a function; edit its base type instead).
function E.kind(typeName: string): (string, string?)
	local src = Store.source("EnemyConfig")
	if not src then return "code" end
	local ok, kind, var = pcall(Source.locate, src, { "Types", typeName })
	if not ok then return "code" end
	if kind == "missing" then return "code" end
	return kind, var
end

-- Writes fields of a type ({ key = value }). Types built from it may change too (they're excluded from verification).
function E.setFields(typeName: string, fields: { [string]: any }, label: string): (boolean, any)
	local kind, var = E.kind(typeName)
	if kind == "code" then return false, typeName .. " is built by a function in EnemyConfig; edit its base type" end
	local ops = {}
	for key, value in fields do
		if kind == "table" then
			table.insert(ops, { op = "set", path = { "Types", typeName, key }, value = value })
		else
			if value == nil then return false, "Can't remove " .. key .. " from the derived type " .. typeName end
			table.insert(ops, { op = "statement", var = var, field = key, value = value, anchor = { "Types", typeName } })
		end
	end
	local ignore = {}
	for other in E.types() do
		if other ~= typeName and E.kind(other) ~= "table" then table.insert(ignore, { "Types", other }) end
	end
	return Store.write("EnemyConfig", ops, label, { ignore = ignore })
end

function E.levelConfig()
	return Store.get("EnemyLevelConfig") or {}
end

-- Same formulas as ReplicatedStorage.Shared.EnemyLevel, with a given config table (draft or saved).
function E.stats(def, level: number, elite: boolean, cfg)
	cfg = cfg or E.levelConfig()
	local el = cfg.Elite or {}
	local hpScale = (1 + (level - 1) * (cfg.HealthPerLevel or 0)) * (if elite then el.Health or 1 else 1)
	local dmgScale = (1 + (level - 1) * (cfg.DamagePerLevel or 0)) * (if elite then el.Damage or 1 else 1)
	local defBonus = math.floor((level - 1) * (cfg.DefensePerLevel or 0)) + (if elite then el.Defense or 0 else 0)
	local baseXP = def.XP or 0
	return {
		Health = math.floor((def.Health or 100) * hpScale + 0.5),
		DamageScale = dmgScale,
		Defense = ((def.Attributes and def.Attributes.Defense) or 10) + defBonus,
		XP = math.floor(baseXP * (1 + (level - 1) * (cfg.XPPerLevel or 0)) * (if elite then el.XP or 1 else 1) + 0.5),
	}
end

function E.role(def): string
	if def.Ranged then return "Ranged" end
	if def.Stationary then return "Training" end
	return "Melee"
end

-- Loot table a type rolls (LootService: def.Loot or the type name).
function E.lootTable(typeName: string, def): string
	return (def and def.Loot) or typeName
end

function E.typeOfTemplate(template: string): string?
	local World = require(script.Parent.World)
	return World.templateType(template)
end

function E.summary(points)
	local counts, levels, hp, xp, elites, roles = {}, {}, 0, 0, 0, {}
	local types = E.types()
	for _, p in points do
		if p.Enabled == false then continue end
		local t = E.typeOfTemplate(p.Enemy or "") or p.Enemy
		local def = types[t]
		counts[p.Enemy or "?"] = (counts[p.Enemy or "?"] or 0) + 1
		table.insert(levels, p.Level or 1)
		if p.Elite then elites += 1 end
		if def then
			local s = E.stats(def, p.Level or 1, p.Elite == true)
			hp += s.Health
			xp += s.XP
			local r = E.role(def)
			roles[r] = (roles[r] or 0) + 1
		end
	end
	table.sort(levels)
	return { counts = counts, minLevel = levels[1], maxLevel = levels[#levels], hp = hp, xp = xp, elites = elites, roles = roles, total = #levels }
end

-- Parses a zone Levels string such as "Lv 3-5" or "Lv 4" into (min, max).
function E.parseRange(s: any): (number?, number?)
	if type(s) ~= "string" then return nil end
	local a, b = s:match("(%d+)%s*%-%s*(%d+)")
	if a then return tonumber(a), tonumber(b) end
	local c = s:match("(%d+)")
	if c then return tonumber(c), tonumber(c) end
	return nil
end

E.U = U
return E
