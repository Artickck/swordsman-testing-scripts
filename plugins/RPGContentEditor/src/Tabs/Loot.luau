-- Loot Tables: LootConfig.Tables (rolled by LootService on an enemy's death). Saves only the edited table entry.
local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Store = require(script.Parent.Parent.Store)
local Refs = require(script.Parent.Parent.Refs)
local U = require(script.Parent.Parent.Util)
local E = require(script.Parent.Parent.EnemyData)

local P = Kit.colors()
local Tab = { name = "Loot Tables", key = "Loot" }

local function cfg() return Store.get("LootConfig") or { Tables = {} } end

local function usedBy(id)
	local out = {}
	for t, def in E.types() do
		if E.lootTable(t, def) == id then table.insert(out, t) end
	end
	table.sort(out)
	return out
end

function Tab.items()
	local out = {}
	for _, id in U.keys(cfg().Tables) do
		local t = cfg().Tables[id]
		local users = usedBy(id)
		table.insert(out, { id = id, sub = ("%d drops, %d guaranteed · %s"):format(#(t.Drops or {}), #(t.Guaranteed or {}), if #users > 0 then table.concat(users, ", ") else "unassigned"),
			color = if #users == 0 then P.dim else nil })
	end
	return out
end

function Tab.load(id) return U.deepCopy(cfg().Tables[id]) end

local function itemName(id)
	local items = Store.get("ItemConfig")
	local it = items and items.Items[id]
	return if it then it.Name or id else tostring(id) .. " (missing)"
end

local entrySchema = function(withChance)
	local s = {
		{ key = "Item", label = "Item", kind = "enum", options = function() return Refs.items() end },
	}
	if withChance then
		table.insert(s, { key = "Chance", label = "Chance (0-1)", kind = "number", min = 0, max = 1, tip = "Rolled independently for every kill",
			suffix = function(t) return if type(t.Chance) == "number" then "= " .. U.pct(t.Chance) else "" end, rerender = true })
	end
	table.insert(s, { key = "Min", label = "Min quantity", kind = "int", optional = true, min = 1, placeholder = "1" })
	table.insert(s, { key = "Max", label = "Max quantity", kind = "int", optional = true, min = 1, placeholder = "= Min" })
	table.insert(s, { key = "Rarity", label = "Fixed rarity", kind = "enum", allowEmpty = true, emptyLabel = "(rolled by RarityConfig weights)", options = function() return Refs.rarities() end,
		tip = "Only gear with rarity/levels (weapons, armor) uses this" })
	return s
end

local function avgCount(e)
	local mn = e.Min or 1
	local mx = math.max(e.Max or mn, mn)
	return (mn + mx) / 2
end

local function preview(holder, draft)
	local card = Kit.card(holder, "Drop preview (per kill)")
	local nothing = 1
	for _, e in draft.Guaranteed or {} do
		Kit.label(card, ("<b>Always</b>  %s  ×%s"):format(itemName(e.Item), if (e.Max or e.Min or 1) ~= (e.Min or 1) then (e.Min or 1) .. "-" .. (e.Max or 1) else tostring(e.Min or 1)))
	end
	local expected = 0
	for _, e in draft.Drops or {} do
		local c = if type(e.Chance) == "number" then e.Chance else 0
		nothing *= (1 - math.clamp(c, 0, 1))
		expected += c * avgCount(e)
		Kit.label(card, ("%s  <b>%s</b>  ×%s%s"):format(U.pct(c), itemName(e.Item), if (e.Max or e.Min or 1) ~= (e.Min or 1) then (e.Min or 1) .. "-" .. (e.Max or 1) else tostring(e.Min or 1),
			if e.Rarity then "  (" .. e.Rarity .. ")" else ""))
	end
	if #(draft.Guaranteed or {}) == 0 then
		Kit.note(card, ("Chance of no drop at all: <b>%s</b>   ·   average random items per kill: %s"):format(U.pct(nothing), U.fmt(expected, 2)))
	else
		Kit.note(card, ("Average random items per kill: %s (plus the guaranteed ones)"):format(U.fmt(expected, 2)))
	end
	local rar = Store.get("RarityConfig")
	if rar then
		local total, parts = 0, {}
		local weights = (cfg().WeaponDrops and cfg().WeaponDrops.RarityWeights) or nil
		for _, id in rar.Order do total += (if weights then weights[id] or 0 else rar.Tiers[id].DropWeight) end
		for _, id in rar.Order do
			local w = if weights then weights[id] or 0 else rar.Tiers[id].DropWeight
			if w > 0 then table.insert(parts, id .. " " .. U.pct(w / total)) end
		end
		Kit.note(card, "Gear without a fixed rarity rolls: " .. table.concat(parts, ", ") .. " (RarityConfig, unchanged here).")
	end
	local simOut = Kit.frame(card)
	Kit.list(simOut, 2)
	Kit.button(Kit.hrow(card), "Simulate 1,000 kills", function()
		Kit.clear(simOut)
		local rng = Random.new()
		local got, kills = {}, 1000
		for _ = 1, kills do
			for _, e in draft.Guaranteed or {} do got[e.Item] = (got[e.Item] or 0) + rng:NextInteger(e.Min or 1, math.max(e.Max or e.Min or 1, e.Min or 1)) end
			for _, e in draft.Drops or {} do
				if type(e.Chance) == "number" and rng:NextNumber() < e.Chance then
					got[e.Item] = (got[e.Item] or 0) + rng:NextInteger(e.Min or 1, math.max(e.Max or e.Min or 1, e.Min or 1))
				end
			end
		end
		for _, item in U.keys(got) do
			Kit.note(simOut, ("%s: %d total (%s per kill)"):format(itemName(item), got[item], U.fmt(got[item] / kills, 3)), P.text)
		end
		if next(got) == nil then Kit.note(simOut, "Nothing dropped in 1,000 kills.", P.warn) end
	end)
end

function Tab.render(holder, draft, ctx)
	local users = usedBy(ctx.id)
	Kit.label(holder, "<b>Used by enemy types:</b> " .. (if #users > 0 then table.concat(users, ", ") else "<font color='#e6a028'>none</font>"))
	local assign = Kit.hrow(holder)
	Kit.note(assign, "Assign to enemy type:").Size = UDim2.new(0, 140, 0, 24)
	Kit.dropdown(assign, nil, function() return Refs.enemyTypes() end, function(t)
		if not t then return end
		if ctx.isNew then return ctx.error("Save the table first, then assign it.") end
		Kit.confirm("Assign loot table", ("Make <b>%s</b> drop from <b>%s</b>? This sets EnemyConfig.Types.%s.Loot (backed up)."):format(t, ctx.id, t), "Assign", function()
			local ok, msg = E.setFields(t, { Loot = ctx.id }, "Loot table of " .. t)
			if ok then ctx.status(t .. " now uses loot table " .. ctx.id, P.ok) ctx.rerender() else ctx.error(tostring(msg)) end
		end, false)
	end, { allowEmpty = true, emptyLabel = "(choose an enemy type)", width = 220 })
	Kit.note(holder, "Encounter- or boss-specific loot isn't supported by LootService yet: drops come from the enemy's type.")
	preview(holder, draft)
	Form.render(holder, draft, {
		{ key = "Guaranteed", label = "Guaranteed drops", kind = "list", item = entrySchema(false), itemName = "guaranteed drop",
			newItem = function() return { Item = Refs.itemIds()[1] } end, title = function(e) return itemName(e.Item) end },
		{ key = "Drops", label = "Random drops (each rolled independently)", kind = "list", item = entrySchema(true), itemName = "drop",
			newItem = function() return { Item = Refs.itemIds()[1], Chance = 0.1 } end, title = function(e) return itemName(e.Item) .. (if type(e.Chance) == "number" then "  " .. U.pct(e.Chance) else "") end },
	}, ctx)
	Kit.note(holder, "Chances are saved exactly as entered: nothing is normalized or rescaled.")
end

function Tab.problems(draft)
	local out = {}
	local items = Store.get("ItemConfig")
	local rar = Store.get("RarityConfig")
	local function check(list, what, chance)
		for i, e in list or {} do
			local tag = what .. " #" .. i
			if not (items and items.Items[e.Item]) then table.insert(out, tag .. ": unknown item " .. tostring(e.Item)) end
			if chance and (type(e.Chance) ~= "number" or e.Chance <= 0 or e.Chance > 1) then table.insert(out, tag .. ": chance must be above 0 and at most 1") end
			if e.Min and e.Min < 1 then table.insert(out, tag .. ": Min must be at least 1") end
			if e.Max and (e.Max < (e.Min or 1)) then table.insert(out, tag .. ": Max is below Min") end
			if e.Rarity and not (rar and rar.Tiers[e.Rarity]) then table.insert(out, tag .. ": unknown rarity " .. tostring(e.Rarity)) end
		end
	end
	check(draft.Guaranteed, "Guaranteed", false)
	check(draft.Drops, "Drop", true)
	return out
end

function Tab.validate(_, draft) return Tab.problems(draft) end

function Tab.save(id, draft) return { Store.write("LootConfig", { { op = "set", path = { "Tables", id }, value = draft } }, "Loot table " .. id) } end

Tab.create = { label = "New loot table", newDraft = function() return { Drops = {} } end }
function Tab.duplicate(_, src) return U.deepCopy(src) end
function Tab.delete(id) return Store.write("LootConfig", { { op = "delete", path = { "Tables", id } } }, "Delete loot table " .. id) end
function Tab.rename(id, to) return Store.write("LootConfig", { { op = "rename", path = { "Tables", id }, to = to } }, "Rename loot table " .. id) end
function Tab.references(id)
	local u = usedBy(id)
	return if #u > 0 then "enemy types " .. table.concat(u, ", ") else ""
end

return Tab
