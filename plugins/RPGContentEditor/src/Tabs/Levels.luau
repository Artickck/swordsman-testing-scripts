--[[ Enemy Levels & Difficulty: EnemyLevelConfig coefficients (the formula itself stays in Shared.EnemyLevel) and per-type
	base stats in EnemyConfig.Types. Only changed fields are written. ]]
local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Store = require(script.Parent.Parent.Store)
local Refs = require(script.Parent.Parent.Refs)
local World = require(script.Parent.Parent.World)
local U = require(script.Parent.Parent.Util)
local E = require(script.Parent.Parent.EnemyData)

local P = Kit.colors()
local Tab = { name = "Enemy Levels", key = "Levels" }
local SCALING = "(Scaling rules)"
local preview = { level = 5, elite = false }

local SCALE_KEYS = { "DefaultLevel", "MaxLevel", "HealthPerLevel", "DamagePerLevel", "DefensePerLevel", "XPPerLevel" }

function Tab.items()
	local out = { { id = SCALING, sub = "Level formula coefficients + Elite modifiers" } }
	local types = E.types()
	for _, t in U.keys(types) do
		local def = types[t]
		local kind = E.kind(t)
		table.insert(out, { id = t, label = t .. (if kind == "code" then "  (derived)" else ""), sub = ("%s · %s HP · %s XP · %s"):format(def.DisplayName or t, tostring(def.Health), tostring(def.XP), E.role(def)),
			color = if kind == "code" then P.dim else nil })
	end
	return out
end

function Tab.load(id)
	if id == SCALING then
		local c = E.levelConfig()
		local d = {}
		for _, k in SCALE_KEYS do d[k] = c[k] end
		d.Elite = U.deepCopy(c.Elite or {})
		return d
	end
	local def = E.types()[id]
	if not def then return nil end
	return {
		DisplayName = def.DisplayName, Health = def.Health, XP = def.XP, Loot = def.Loot, AggroRange = def.AggroRange, LeashRange = def.LeashRange,
		Strength = def.Attributes and def.Attributes.Strength, Defense = def.Attributes and def.Attributes.Defense,
	}
end

local function statTable(holder, def, cfg, title)
	local card = Kit.card(holder, title)
	local lv = { 1, 3, 5, 10, 20, cfg.MaxLevel or 50 }
	local lines = { "<font face='RobotoMono'>Level   HP      Dmg x   Def   XP      | Elite HP   Dmg x   XP</font>" }
	for _, l in lv do
		local n, e = E.stats(def, l, false, cfg), E.stats(def, l, true, cfg)
		table.insert(lines, ("<font face='RobotoMono'>%-7d %-7d %-7s %-5d %-7d | %-10d %-7s %d</font>"):format(l, n.Health, U.fmt(n.DamageScale, 2), n.Defense, n.XP, e.Health, U.fmt(e.DamageScale, 2), e.XP))
	end
	Kit.label(card, table.concat(lines, "\n"))
	return card
end

local function encounterUse(typeName)
	local out = {}
	for _, f in World.encounters() do
		for _, p in World.points(f) do
			if World.templateType(p:GetAttribute("Enemy")) == typeName then
				local z = World.zoneAt(p.Position)
				table.insert(out, ("%s L%s%s in %s%s"):format(f.Name, tostring(p:GetAttribute("Level") or 1), if p:GetAttribute("Elite") then " Elite" else "",
					if z then World.zoneId(z) else "no zone", if z and z:GetAttribute("Levels") then " (" .. z:GetAttribute("Levels") .. ")" else ""))
			end
		end
	end
	return out
end

local function renderScaling(holder, draft, ctx)
	Kit.note(holder, "These numbers feed the existing formulas (Shared.EnemyLevel). The formulas themselves aren't editable here:\n"
		.. "HP = Base × (1 + (L−1) × HealthPerLevel)   ·   Damage = Base × (1 + (L−1) × DamagePerLevel)\n"
		.. "Defense = Base + floor((L−1) × DefensePerLevel)   ·   XP = Base × (1 + (L−1) × XPPerLevel)   ·   Elite multiplies HP/Damage/XP and adds Defense.")
	Kit.note(holder, "Changing these rebalances every enemy in the game.", P.warn)
	Form.render(holder, draft, {
		{ key = "DefaultLevel", label = "Default level", kind = "int", min = 1, rerender = true },
		{ key = "MaxLevel", label = "Max level", kind = "int", min = 1, rerender = true },
		{ key = "HealthPerLevel", label = "Health per level", kind = "number", min = 0, rerender = true },
		{ key = "DamagePerLevel", label = "Damage per level", kind = "number", min = 0, rerender = true },
		{ key = "DefensePerLevel", label = "Defense per level", kind = "number", min = 0, rerender = true },
		{ key = "XPPerLevel", label = "XP per level", kind = "number", min = 0, rerender = true },
		{ key = "Elite", label = "Elite modifiers", kind = "group", item = {
			{ key = "Health", label = "Health ×", kind = "number", min = 0, rerender = true },
			{ key = "Damage", label = "Damage ×", kind = "number", min = 0, rerender = true },
			{ key = "Defense", label = "Defense +", kind = "number", min = 0, rerender = true },
			{ key = "XP", label = "XP ×", kind = "number", min = 0, rerender = true },
		} },
	}, ctx)
	Kit.note(holder, "Bosses: no boss modifier exists in the enemy system yet (only Elite).")
	local types = E.types()
	for _, t in U.keys(types) do
		if E.kind(t) ~= "code" then statTable(holder, types[t], draft, "Preview with these numbers: " .. t) end
	end
end

local function renderType(holder, draft, ctx)
	local def = E.types()[ctx.id]
	local kind, var = E.kind(ctx.id)
	Kit.label(holder, ("<b>Role:</b> %s   ·   <b>Loot table:</b> %s   ·   <b>Weapon:</b> %s"):format(E.role(def), E.lootTable(ctx.id, def), tostring(def.Weapon or def.HitWeapon or "-")))
	if kind == "code" then
		Kit.note(holder, ctx.id .. " is built by a helper function in EnemyConfig (training dummy). Edit the type it's based on instead; it's read-only here.", P.warn)
	elseif kind == "derived" then
		Kit.note(holder, ("%s is a copy of another type with overrides (`%s.Field = ...` in EnemyConfig). Saving writes/updates those override lines."):format(ctx.id, var), P.warn)
	else
		local derived = {}
		for t in E.types() do if t ~= ctx.id and E.kind(t) ~= "table" then table.insert(derived, t) end end
		if #derived > 0 then Kit.note(holder, "Types built from other types (" .. table.concat(derived, ", ") .. ") inherit any field they don't override.") end
	end
	Form.render(holder, draft, {
		{ key = "DisplayName", label = "Display name", kind = "string", readonly = kind == "code" },
		{ key = "Health", label = "Base health (L1)", kind = "number", min = 1, readonly = kind == "code", rerender = true },
		{ key = "XP", label = "Base XP (L1)", kind = "number", min = 0, readonly = kind == "code", rerender = true },
		{ key = "Strength", label = "Strength", kind = "number", min = 0, readonly = kind == "code", tip = "Attack scaling input (Shared.Damage)" },
		{ key = "Defense", label = "Defense", kind = "number", min = 0, readonly = kind == "code", rerender = true },
		{ key = "AggroRange", label = "Aggro range", kind = "number", min = 0, readonly = kind == "code", tip = "Detection distance (studs)" },
		{ key = "LeashRange", label = "Leash range", kind = "number", min = 0, readonly = kind == "code" },
		{ key = "Loot", label = "Loot table", kind = "enum", allowEmpty = true, emptyLabel = "(table named " .. ctx.id .. ")", options = function() return Refs.lootTables() end, readonly = kind == "code" },
	}, ctx)
	local row = Kit.hrow(holder)
	Kit.note(row, "Preview level:").Size = UDim2.new(0, 100, 0, 24)
	Kit.textbox(row, tostring(preview.level), function(t)
		preview.level = math.clamp(math.floor(tonumber(t) or 1), 1, E.levelConfig().MaxLevel or 50)
		ctx.rerender()
	end, { width = 60 })
	Kit.checkbox(row, preview.elite, function(v) preview.elite = v ctx.rerender() end, "Elite")
	local merged = table.clone(def)
	merged.Health, merged.XP = draft.Health, draft.XP
	merged.Attributes = { Strength = draft.Strength, Defense = draft.Defense }
	local s = E.stats(merged, preview.level, preview.elite)
	Kit.label(holder, ("<b>Level %d%s:</b>  %d HP  ·  damage ×%s  ·  Defense %d  ·  %d XP"):format(preview.level, if preview.elite then " Elite" else "", s.Health, U.fmt(s.DamageScale, 2), s.Defense, s.XP))
	statTable(holder, merged, E.levelConfig(), "Stats by level")
	local uses = encounterUse(ctx.id)
	local card = Kit.card(holder, "Placed in encounters (vs zone level ranges)")
	if #uses == 0 then Kit.note(card, "Not used by any encounter.") end
	for _, u in uses do Kit.label(card, u) end
end

function Tab.render(holder, draft, ctx)
	if ctx.id == SCALING then renderScaling(holder, draft, ctx) else renderType(holder, draft, ctx) end
end

function Tab.validate(id, draft)
	local out = {}
	if id == SCALING then
		if (draft.MaxLevel or 0) < (draft.DefaultLevel or 1) then table.insert(out, "Max level is below the default level") end
		return out
	end
	if E.kind(id) == "code" then table.insert(out, id .. " is read-only here") end
	if draft.Loot and not table.find(Refs.lootTables(), draft.Loot) then table.insert(out, "Unknown loot table " .. draft.Loot) end
	return out
end

function Tab.save(id, draft, _, original)
	if id == SCALING then
		local ops = {}
		for _, k in SCALE_KEYS do
			if draft[k] ~= original[k] then table.insert(ops, { op = "set", path = { k }, value = draft[k] }) end
		end
		for k, v in draft.Elite or {} do
			if (original.Elite or {})[k] ~= v then table.insert(ops, { op = "set", path = { "Elite", k }, value = v }) end
		end
		return { Store.write("EnemyLevelConfig", ops, "Enemy level scaling") }
	end
	local fields = {}
	for _, k in { "DisplayName", "Health", "XP", "Loot", "AggroRange", "LeashRange" } do
		if draft[k] ~= original[k] then fields[k] = draft[k] end
	end
	if draft.Strength ~= original.Strength or draft.Defense ~= original.Defense then
		local attrs = U.deepCopy(E.types()[id].Attributes or {})
		attrs.Strength, attrs.Defense = draft.Strength, draft.Defense
		fields.Attributes = attrs
	end
	if next(fields) == nil then return { true } end
	return { E.setFields(id, fields, "Enemy stats " .. id) }
end

function Tab.onSelect() end

return Tab
