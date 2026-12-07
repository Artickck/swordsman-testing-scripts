--[[ Enemy Spawns: every spawn point part (children of "Encounter" folders, plus the old Arena.EnemySpawns). A point's
	attributes are what EnemyService reads: Enemy (template), Level, Elite, DisplayName; Enabled = false skips it. ]]
local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Refs = require(script.Parent.Parent.Refs)
local World = require(script.Parent.Parent.World)
local Markers = require(script.Parent.Parent.Markers)
local U = require(script.Parent.Parent.Util)
local E = require(script.Parent.Parent.EnemyData)

local P = Kit.colors()
local Tab = { name = "Enemy Spawns", key = "Spawns" }
local ATTRS = { "Enemy", "Level", "Elite", "DisplayName", "Enabled" }

local function isEncounterPoint(p) return p.Parent and p.Parent:HasTag("Encounter") end

function Tab.items()
	local out = {}
	for _, p in World.allPoints() do
		local where = if isEncounterPoint(p) then p.Parent.Name else "Old arena"
		table.insert(out, { id = p, label = p.Name, sub = ("%s L%s%s · %s%s"):format(tostring(p:GetAttribute("Enemy")), tostring(p:GetAttribute("Level") or 1),
			if p:GetAttribute("Elite") then " Elite" else "", where, if p:GetAttribute("Enabled") == false then " · OFF" else ""),
			color = if p:GetAttribute("Enabled") == false then P.dim else nil })
	end
	return out
end

function Tab.load(id)
	if typeof(id) ~= "Instance" or not id.Parent then return nil end
	local d = {}
	for _, a in ATTRS do d[a] = id:GetAttribute(a) end
	d.Encounter = if isEncounterPoint(id) then id.Parent else nil
	return d
end

local function schema(isEnc)
	local lvl = E.levelConfig()
	return {
		{ key = "Enemy", label = "Enemy", kind = "enum", options = function() return Refs.templates() end, tip = "Template in ServerStorage.Enemies", rerender = true },
		{ key = "Level", label = "Level", kind = "int", min = 1, max = lvl.MaxLevel or 50, optional = true, placeholder = tostring(lvl.DefaultLevel or 1), rerender = true },
		{ key = "Elite", label = "Elite", kind = "bool", optional = true, rerender = true },
		{ key = "DisplayName", label = "Display name", kind = "string", optional = true, placeholder = "(type's default)" },
		{ key = "Enabled", label = "Enabled", kind = "bool", default = true },
		{ key = "Encounter", label = "Encounter", kind = "enum", visible = function() return isEnc end, options = function()
			local o = {}
			for _, f in World.encounters() do table.insert(o, { value = f, label = f.Name }) end
			return o
		end, tip = "Moving a point to another encounter reparents it (it keeps its position)" },
	}
end

function Tab.render(holder, draft, ctx)
	local inst = if typeof(ctx.id) == "Instance" then ctx.id else nil
	local tools = Kit.hrow(holder)
	if inst then
		Kit.button(tools, "Select in viewport", function() World.select(inst) end)
		Kit.button(tools, "Focus camera", function() World.focus(inst) end)
		Kit.button(tools, "Move to camera target", function()
			local ok, err = World.commit("Move spawn " .. inst.Name, function()
				World.backup(inst)
				inst.CFrame = World.cameraTarget() * CFrame.new(0, inst.Size.Y / 2, 0)
			end)
			if ok then ctx.status("Moved " .. inst.Name .. " to the camera target (Ctrl+Z undoes).", P.ok) Markers.refresh() else ctx.error(err) end
		end)
		Kit.note(holder, "Drag the point with Studio's Move/Rotate tools for fine placement: its top face is the ground, its front faces the way the enemy looks.")
	else
		Kit.note(holder, "New spawn: it is placed at the camera target (centre of the viewport) when you press Save.", P.warn)
	end
	Form.render(holder, draft, schema(draft.Encounter ~= nil or ctx.isNew), ctx)
	local t = E.typeOfTemplate(draft.Enemy or "")
	local def = t and E.types()[t]
	if def then
		local s = E.stats(def, draft.Level or (E.levelConfig().DefaultLevel or 1), draft.Elite == true)
		Kit.label(holder, ("<b>Result:</b> %s (%s, %s) · %d HP · damage ×%s · Defense %d · %d XP · drops from loot table %s"):format(draft.DisplayName or def.DisplayName or t, t, E.role(def),
			s.Health, U.fmt(s.DamageScale, 2), s.Defense, s.XP, E.lootTable(t, def)))
		Kit.note(holder, ("Detection (from the %s type, edit in Enemy Levels): aggro %s studs, leash %s studs."):format(t, tostring(def.AggroRange), tostring(def.LeashRange)))
	elseif draft.Enemy then
		Kit.note(holder, "Template " .. tostring(draft.Enemy) .. " has no AI type with stats.", P.warn)
	end
	if inst and inst.Parent and not isEncounterPoint(inst) then
		Kit.note(holder, "Old arena point: respawns CombatConfig.Enemy.RespawnDelay after death. The arena is parked at server start (DevOnly).")
	end
	Kit.card(holder, "Not supported by the current enemy system")
	Kit.note(holder, "Each point spawns exactly one enemy at a fixed level. Level ranges, spawn count/max active per point, spawn radius/spacing, patrol routes and per-point aggro aren't read by EnemyService, so they aren't offered. Respawn timing and activation radius are per encounter (Encounters tab).")
end

function Tab.validate(_, draft)
	local out = {}
	if not table.find(Refs.templates(), draft.Enemy) then table.insert(out, "Pick an enemy template") end
	if draft.Level and (draft.Level < 1 or draft.Level > (E.levelConfig().MaxLevel or 50)) then table.insert(out, "Level out of range") end
	return out
end

local function apply(p, draft)
	for _, a in ATTRS do p:SetAttribute(a, draft[a]) end
end

function Tab.save(id, draft, isNew)
	if isNew then
		local folder = draft.Encounter
		if not folder or not folder.Parent then return { false, "Pick the encounter this spawn belongs to" } end
		local created
		local ok, err = World.commit("New spawn " .. id, function()
			World.backup(folder)
			local base = if draft._dupOf and draft._dupOf.Parent then draft._dupOf.CFrame * CFrame.new(4, 0, 0) else World.cameraTarget() * CFrame.new(0, 0.5, 0)
			local p = if draft._dupOf and draft._dupOf.Parent then draft._dupOf:Clone() else World.markerPart(id, base, Vector3.new(4, 1, 4), Markers.Colors.Spawns)
			p.Name, p.CFrame = id, base
			apply(p, draft)
			p.Parent = folder
			created = p
		end)
		if not ok then return { false, err } end
		require(script.Parent.Parent.Shell).setNewId(created)
		World.select(created)
		return { true, "Created " .. id .. " in " .. folder.Name }
	end
	local p = id
	local ok, err = World.commit("Edit spawn " .. p.Name, function()
		World.backup(p.Parent or p)
		apply(p, draft)
		if draft.Encounter and draft.Encounter ~= p.Parent and draft.Encounter.Parent then p.Parent = draft.Encounter end
	end)
	return { ok, err }
end

Tab.create = {
	label = "New spawn point", hint = "Name for the spawn point part, e.g. HuntingGrounds_Dummy4. It goes into the chosen encounter at the camera target.",
	idRule = function(t) return if U.trim(t) == "" then "Enter a name" else nil end,
	newDraft = function()
		local encs = World.encounters()
		local sel = game:GetService("Selection"):Get()[1]
		local enc = if sel and sel:HasTag("Encounter") then sel elseif sel and sel.Parent and sel.Parent:HasTag("Encounter") then sel.Parent else encs[1]
		return { Enemy = "Dummy", Level = 1, Encounter = enc }
	end,
}
function Tab.duplicate(id, src)
	local d = U.deepCopy(src)
	d._dupOf = id
	return d
end
function Tab.delete(p)
	local folder = p.Parent
	return World.commit("Delete spawn " .. p.Name, function()
		World.backup(folder or p)
		p:Destroy()
	end)
end
function Tab.references(p)
	if isEncounterPoint(p) and #World.points(p.Parent) == 1 then return "it is the last point of encounter " .. p.Parent.Name end
	return ""
end
function Tab.onSelect(id) if typeof(id) == "Instance" then Markers.select(id) end end

return Tab
