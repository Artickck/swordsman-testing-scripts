--[[ Encounters: Folders tagged "Encounter" (EnemyService.Encounters). Folder attributes override EncounterConfig.Defaults;
	child parts are the spawn points. Combat behaviour (group attack slots, AI) is untouched. ]]
local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Refs = require(script.Parent.Parent.Refs)
local Store = require(script.Parent.Parent.Store)
local World = require(script.Parent.Parent.World)
local Markers = require(script.Parent.Parent.Markers)
local U = require(script.Parent.Parent.Util)
local E = require(script.Parent.Parent.EnemyData)

local P = Kit.colors()
local Tab = { name = "Encounters", key = "Encounters" }
local SETTINGS = { "ActivationRadius", "DeactivationRadius", "DespawnDelay", "RespawnDelay", "Enabled" }
local POINT = { "Enemy", "Level", "Elite", "DisplayName", "Enabled" }

local function defaults() return (Store.get("EncounterConfig") or {}).Defaults or {} end

function Tab.items()
	local out = {}
	for _, f in World.encounters() do
		local pts = {}
		for _, p in World.points(f) do table.insert(pts, { Enemy = p:GetAttribute("Enemy"), Level = p:GetAttribute("Level"), Elite = p:GetAttribute("Elite"), Enabled = p:GetAttribute("Enabled") }) end
		local s = E.summary(pts)
		local z = World.center(f) and World.zoneAt(World.center(f) :: Vector3)
		table.insert(out, { id = f, label = f.Name, sub = ("%d enemies · L%s-%s · %s%s"):format(s.total, tostring(s.minLevel or "?"), tostring(s.maxLevel or "?"), if z then World.zoneId(z) else "no zone",
			if f:GetAttribute("Enabled") == false then " · OFF" else ""), color = if f:GetAttribute("Enabled") == false then P.dim else nil })
	end
	return out
end

function Tab.load(f)
	if typeof(f) ~= "Instance" or not f.Parent then return nil end
	local d = { Points = {} }
	for _, a in SETTINGS do d[a] = f:GetAttribute(a) end
	for _, p in World.points(f) do
		local e = { _inst = p }
		for _, a in POINT do e[a] = p:GetAttribute(a) end
		table.insert(d.Points, e)
	end
	return d
end

local function questRefs(name)
	local q = Store.get("QuestConfig")
	local out = {}
	for id, quest in (q and q.Quests) or {} do
		for _, o in quest.Objectives or {} do
			if (o.Type == "Encounter" and o.Target == name) or (o.Type == "Kill" and o.Group == name) then table.insert(out, id) break end
		end
	end
	table.sort(out)
	return out
end

local function compositionCard(holder, draft)
	local s = E.summary(draft.Points)
	local card = Kit.card(holder, "Composition preview")
	local parts = {}
	for _, t in U.keys(s.counts) do table.insert(parts, s.counts[t] .. "× " .. t) end
	Kit.label(card, ("<b>%s</b>  ·  levels %s-%s  ·  %d elite"):format(if #parts > 0 then table.concat(parts, ", ") else "empty", tostring(s.minLevel or "-"), tostring(s.maxLevel or "-"), s.elites))
	local roles = {}
	for r, n in s.roles do table.insert(roles, n .. " " .. r:lower()) end
	Kit.label(card, ("Roles: %s  ·  total HP %d  ·  total XP %d"):format(if #roles > 0 then table.concat(roles, ", ") else "-", s.hp, s.xp))
	local cfg = Store.get("EnemyConfig")
	local g = cfg and cfg.Group
	if g then
		Kit.note(card, ("Group combat (EnemyConfig.Group, unchanged): at most %d melee + %d ranged attack at once; the rest circle and wait."):format(g.MaxAttackers or 0, g.MaxRanged or 0))
	end
	Kit.note(card, "Difficulty comes from the composition (types, levels, elites); there is no separate difficulty setting. Bosses aren't a separate enemy class yet.")
end

function Tab.render(holder, draft, ctx)
	local f = if typeof(ctx.id) == "Instance" then ctx.id else nil
	local d = defaults()
	local tools = Kit.hrow(holder)
	if f then
		Kit.button(tools, "Select folder", function() World.select(f) end)
		Kit.button(tools, "Focus camera", function() World.focus(f) end)
		Kit.button(tools, "Move to camera target", function()
			Kit.confirm("Move encounter", "Move every spawn point of <b>" .. f.Name .. "</b> so the group is centred on the camera target (keeps their layout)?", "Move", function()
				local center = World.center(f)
				if not center then return end
				local target = World.cameraTarget().Position
				local ok, err = World.commit("Move encounter " .. f.Name, function()
					World.backup(f)
					local delta = target - center
					for _, p in World.points(f) do p.CFrame = p.CFrame + Vector3.new(delta.X, target.Y - p.Position.Y + p.Size.Y / 2, delta.Z) end
				end)
				if ok then ctx.status("Moved " .. f.Name .. " (Ctrl+Z undoes).", P.ok) Markers.refresh() else ctx.error(err) end
			end, false)
		end)
		local center = World.center(f)
		local z = center and World.zoneAt(center)
		Kit.label(holder, ("<b>Zone:</b> %s%s   ·   <b>Completion:</b> every spawned enemy killed (fires quest Encounter objectives)"):format(if z then World.zoneId(z) else "none",
			if z and z:GetAttribute("Levels") then " (" .. z:GetAttribute("Levels") .. ")" else ""))
		local qs = questRefs(f.Name)
		if #qs > 0 then Kit.label(holder, "<b>Quests using it:</b> " .. table.concat(qs, ", ")) end
	else
		Kit.note(holder, "New encounter: created at the camera target when you press Save, with points laid out in a ring.", P.warn)
	end
	compositionCard(holder, draft)
	local function ph(k) return "default " .. tostring(d[k]) end
	Form.render(holder, draft, {
		{ key = "Enabled", label = "Enabled", kind = "bool", default = true, tip = "Off: the encounter never spawns" },
		{ key = "ActivationRadius", label = "Activation radius", kind = "number", min = 1, optional = true, placeholder = ph("ActivationRadius"), tip = "Spawns when a player comes this close to the centre", rerender = true },
		{ key = "DeactivationRadius", label = "Reset radius", kind = "number", min = 1, optional = true, placeholder = ph("DeactivationRadius"), tip = "Survivors despawn (group resets) when nobody is this close..." },
		{ key = "DespawnDelay", label = "Reset delay (s)", kind = "number", min = 0, optional = true, placeholder = ph("DespawnDelay"), tip = "...for this many seconds" },
		{ key = "RespawnDelay", label = "Respawn delay (s)", kind = "number", min = -1, optional = true, placeholder = ph("RespawnDelay"), tip = "After being cleared; -1 = never respawns" },
		{ key = "Points", label = "Enemies (one spawn point each)", kind = "list", itemName = "enemy", rerender = true,
			title = function(p, i) return ("%d. %s L%s%s%s"):format(i, tostring(p.Enemy), tostring(p.Level or 1), if p.Elite then " Elite" else "", if p._inst then "" else "  (new)") end,
			newItem = function(t) local last = t.Points[#t.Points] return { Enemy = (last and last.Enemy) or "Dummy", Level = (last and last.Level) or 1 } end,
			item = {
				{ key = "Enemy", label = "Enemy", kind = "enum", options = function() return Refs.templates() end, rerender = true },
				{ key = "Level", label = "Level", kind = "int", min = 1, max = E.levelConfig().MaxLevel or 50, optional = true, placeholder = "1", rerender = true },
				{ key = "Elite", label = "Elite", kind = "bool", optional = true, rerender = true },
				{ key = "DisplayName", label = "Display name", kind = "string", optional = true, placeholder = "(type's default)" },
				{ key = "Enabled", label = "Enabled", kind = "bool", default = true, rerender = true },
			} },
	}, ctx)
	Kit.note(holder, "New enemies are placed in a ring around the encounter centre; move them afterwards in Enemy Spawns or with Studio's tools.")
end

function Tab.validate(_, draft)
	local out = {}
	if #draft.Points == 0 then table.insert(out, "An encounter needs at least one enemy") end
	for i, p in draft.Points do
		if not table.find(Refs.templates(), p.Enemy) then table.insert(out, "Enemy #" .. i .. ": pick a template") end
	end
	if draft.ActivationRadius and draft.DeactivationRadius and draft.DeactivationRadius < draft.ActivationRadius then
		table.insert(out, "Reset radius should not be smaller than the activation radius")
	end
	return out
end

local function setPoint(p, e)
	for _, a in POINT do p:SetAttribute(a, e[a]) end
end

local function ringCFrame(center: Vector3, i: number, n: number, y: number)
	local angle = (i - 1) / math.max(n, 1) * math.pi * 2
	local pos = Vector3.new(center.X + math.cos(angle) * 6, y, center.Z + math.sin(angle) * 6)
	return CFrame.lookAt(pos, Vector3.new(center.X, y, center.Z))
end

local function writePoints(f, draft, center: Vector3)
	local keep = {}
	local newCount = 0
	for _, e in draft.Points do if not e._inst then newCount += 1 end end
	local placed = 0
	for _, e in draft.Points do
		local p = e._inst
		if not p or not p.Parent then
			placed += 1
			p = World.markerPart(f.Name .. "_" .. tostring(e.Enemy) .. (#World.points(f) + 1), ringCFrame(center, placed, newCount, center.Y), Vector3.new(4, 1, 4), Markers.Colors.Spawns)
			p.Parent = f
		end
		setPoint(p, e)
		keep[p] = true
	end
	for _, p in World.points(f) do
		if not keep[p] then p:Destroy() end
	end
end

local function encounterParent(): Instance
	local existing = World.encounters()[1]
	return if existing then existing.Parent :: Instance else workspace
end

function Tab.save(id, draft, isNew)
	if isNew then
		local created
		local ok, err = World.commit("New encounter " .. id, function()
			local f
			if draft._dupOf and draft._dupOf.Parent then
				f = draft._dupOf:Clone()
				f.Name = id
				f.Parent = encounterParent()
				local center = World.center(f)
				local target = World.cameraTarget().Position
				for _, p in World.points(f) do p.CFrame = p.CFrame + (target - center) end
				for i, e in draft.Points do e._inst = World.points(f)[i] end
			else
				f = Instance.new("Folder")
				f.Name = id
				CollectionService:AddTag(f, "Encounter")
				f.Parent = encounterParent()
			end
			for _, a in SETTINGS do f:SetAttribute(a, draft[a]) end
			local t = World.cameraTarget().Position
			writePoints(f, draft, World.center(f) or Vector3.new(t.X, t.Y + 0.5, t.Z))
			created = f
		end)
		if not ok then return { false, err } end
		require(script.Parent.Parent.Shell).setNewId(created)
		return { true, "Created encounter " .. id .. " at the camera target" }
	end
	local f = id
	local ok, err = World.commit("Edit encounter " .. f.Name, function()
		World.backup(f)
		for _, a in SETTINGS do f:SetAttribute(a, draft[a]) end
		local center = World.center(f) or (World.cameraTarget().Position + Vector3.new(0, 0.5, 0))
		writePoints(f, draft, center)
	end)
	return { ok, err }
end

Tab.create = {
	label = "New encounter", hint = "Encounter name (quests reference it by this name):",
	idRule = function(t)
		if not t:match("^[%a_][%w_]*$") then return "Letters, digits and _ only" end
		for _, f in World.encounters() do if f.Name == t then return t .. " already exists" end end
		return nil
	end,
	newDraft = function() return { Points = { { Enemy = "Dummy", Level = 1 }, { Enemy = "Dummy", Level = 1 }, { Enemy = "Dummy", Level = 1 } } } end,
}
function Tab.duplicate(f, src)
	local d = U.deepCopy(src)
	for _, p in d.Points do p._inst = nil end
	d._dupOf = f
	return d
end
function Tab.delete(f)
	return World.commit("Delete encounter " .. f.Name, function()
		World.backup(f)
		f:Destroy()
	end)
end
function Tab.rename(f, to)
	return World.commit("Rename encounter " .. f.Name, function()
		World.backup(f)
		f.Name = to
	end)
end
function Tab.references(f)
	local q = questRefs(f.Name)
	return if #q > 0 then "quests " .. table.concat(q, ", ") else ""
end
function Tab.onSelect(id) if typeof(id) == "Instance" then Markers.select(id) end end

return Tab
