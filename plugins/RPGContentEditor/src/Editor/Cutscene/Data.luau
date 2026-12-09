--[[ Cutscene data helpers for the Cutscenes tab. Scenes live in the runtime's own format, ReplicatedStorage.Shared.Config.
	SceneConfig.Scenes[id] (SceneService / SceneController), so the editor writes nothing the game has to convert. Editor-only
	keys the runtime ignores: Description, Fps. Track layout: Camera keys, then per actor a move row (MoveTo/Face/Wait) and an
	animation row (Play/Stop/Idle), then Dialogue (Text), Audio (Sound), VFX (Vfx/Shake) and Environment (Env/Show/Hide).
	An actor is an NPC ({ Npc }) or the player's stand-in ({ Player = true }, previewed on a generic R15 rig). ]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Store = require(script.Parent.Parent.Store)
local World = require(script.Parent.Parent.World)
local U = require(script.Parent.Parent.Util)

local D = {}

D.MOVE = { "MoveTo", "Face", "Wait" }
D.ANIM = { "Play", "Stop", "Idle" }
D.VFX = { "Dust", "Ring", "GroundSlam", "Shockwave" }
D.LOCKS = { "Move", "Jump", "Dodge", "Slide", "Attack", "Block", "Spells", "Inventory", "Interact" }
D.TRIGGERS = { "ZoneEnter", "ZoneLeave", "Interact", "Talk", "QuestComplete", "Discover", "EncounterClear", "SceneComplete" }
D.EASES = { "Sine", "Quad", "Cubic", "Quart", "Quint", "Exponential", "Circular", "Linear", "Back", "Elastic", "Bounce" }
D.FPS = 30
D.ENV = { "Env", "Show", "Hide" }
-- Env fields the runtime accepts (SceneService): top level, then Atmosphere / Grade groups. kind: number | Color3
D.ENV_FIELDS = {
	{ key = "ClockTime", kind = "number" }, { key = "Brightness", kind = "number" }, { key = "Ambient", kind = "Color3" },
	{ key = "OutdoorAmbient", kind = "Color3" }, { key = "FogColor", kind = "Color3" }, { key = "FogEnd", kind = "number" },
}
D.ENV_GROUPS = {
	{ key = "Atmosphere", fields = { { key = "Density", kind = "number" }, { key = "Haze", kind = "number" }, { key = "Color", kind = "Color3" } } },
	{ key = "Grade", fields = { { key = "Brightness", kind = "number" }, { key = "Contrast", kind = "number" }, { key = "Saturation", kind = "number" },
		{ key = "TintColor", kind = "Color3" } } },
}
D.PLAYER_SET = "Unarmed" -- clips listed and previewed for the player actor (in game: the player's current weapon set)
D.RUN_SPEED = 12 -- NpcAnimator: Run clip from this speed

function D.cfg() return Store.get("SceneConfig") or { Scenes = {} } end
function D.scenes() return D.cfg().Scenes or {} end

function D.defaults()
	local c = D.cfg()
	return { Fov = c.DefaultFov or 70, BlendOut = c.BlendOut or 0.6, Grace = c.Grace or 10, WaitLimit = c.WaitLimit or 12, FlagPrefix = c.FlagPrefix or "Scene:" }
end

function D.fps(def): number
	local f = tonumber(def.Fps)
	return if f and f >= 1 and f <= 240 then f else D.FPS
end

function D.snap(t: number, fps: number): number
	return math.round(math.max(t, 0) * fps) / fps
end

-- Seconds rounded for storage (frame-exact for the usual rates, no float noise in the config text).
function D.clean(t: number): number
	return math.round(t * 10000) / 10000
end

function D.timecode(t: number, fps: number): string
	local frames = math.round(math.max(t, 0) * fps)
	local f = math.round(fps)
	local secs = frames // f
	return ("%02d:%02d:%02d:%02d"):format(secs // 3600, (secs // 60) % 60, secs % 60, frames % f)
end

function D.kind(e): string
	if e.Do then return e.Do end
	if e.Wait ~= nil then return "Wait" end
	if e.Text ~= nil then return "Text" end
	if e.Sound ~= nil then return "Sound" end
	if e.Vfx ~= nil then return "Vfx" end
	if e.Shake ~= nil then return "Shake" end
	if e.Env ~= nil then return "Env" end
	if e.Show ~= nil then return "Show" end
	if e.Hide ~= nil then return "Hide" end
	return "Unknown"
end

function D.actorOf(e): string?
	return if e.Wait ~= nil then e.Wait else e.Actor
end

function D.rowOf(e): string
	local k = D.kind(e)
	if table.find(D.MOVE, k) then return "move:" .. tostring(D.actorOf(e)) end
	if table.find(D.ANIM, k) then return "anim:" .. tostring(e.Actor) end
	if k == "Text" then return "dialogue" end
	if k == "Sound" then return "audio" end
	if k == "Vfx" or k == "Shake" then return "vfx" end
	if table.find(D.ENV, k) then return "env" end
	return "other"
end

function D.actorNames(def): { string }
	return U.keys(def.Actors or {})
end

function D.rows(def)
	local out = { { id = "camera", label = "Camera" } }
	for _, name in D.actorNames(def) do
		table.insert(out, { id = "move:" .. name, label = name .. "  move", actor = name })
		table.insert(out, { id = "anim:" .. name, label = name .. "  anim", actor = name })
	end
	table.insert(out, { id = "dialogue", label = "Dialogue" })
	table.insert(out, { id = "audio", label = "Audio" })
	table.insert(out, { id = "vfx", label = "VFX" })
	table.insert(out, { id = "env", label = "Environment" })
	local other = false
	for _, e in def.Events or {} do
		if D.rowOf(e) == "other" or (D.actorOf(e) and not (def.Actors or {})[D.actorOf(e)]) then other = true end
	end
	if other then table.insert(out, { id = "other", label = "Unassigned" }) end
	return out
end

-- Stable sort by T (the runtime refuses keys/events out of order).
local function sortByT(list)
	if type(list) ~= "table" then return end
	local index = {}
	for i, v in list do index[v] = i end
	table.sort(list, function(a, b)
		local ta, tb = tonumber(a.T) or 0, tonumber(b.T) or 0
		if ta ~= tb then return ta < tb end
		return index[a] < index[b]
	end)
end

function D.sort(def)
	sortByT(def.Camera)
	sortByT(def.Events)
end

-- Draft shape the editor works on: conditions as a list, keys and events in order.
function D.normalize(def)
	if type(def.If) == "table" and def.If[1] == nil and next(def.If) ~= nil then def.If = { def.If } end
	D.sort(def)
	return def
end

function D.npcDef(npcId: string?)
	local cfg = Store.get("NPCConfig")
	return npcId and cfg and cfg.Npcs and cfg.Npcs[npcId]
end

function D.npcName(npcId: string?): string
	local d = D.npcDef(npcId)
	return (d and d.Name) or tostring(npcId)
end

function D.animSet(npcId: string?): string
	local d = D.npcDef(npcId)
	return (d and d.AnimSet) or "Villager"
end

function D.clipFolder(set: string): Folder?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local anims = assets and assets:FindFirstChild("Animations")
	return anims and anims:FindFirstChild(set)
end

local function clipsOf(set: string): { string }
	local out = {}
	local f = D.clipFolder(set)
	for _, a in (f and f:GetChildren()) or {} do
		if a:IsA("Animation") then table.insert(out, a.Name) end
	end
	table.sort(out)
	return out
end

function D.clips(npcId: string?): { string }
	return clipsOf(D.animSet(npcId))
end

function D.isPlayer(actor): boolean
	return type(actor) == "table" and actor.Player == true
end

function D.actorSet(actor): string
	return if D.isPlayer(actor) then D.PLAYER_SET else D.animSet(type(actor) == "table" and actor.Npc or nil)
end

function D.actorClips(actor): { string }
	return clipsOf(D.actorSet(actor))
end

function D.actorLabel(actor): string
	return if D.isPlayer(actor) then "the player" else D.npcName(type(actor) == "table" and actor.Npc or nil)
end

-- A Play clip resolves: the actor's own set, or "Set.Clip" from any set.
function D.clipExists(actor, name: string): boolean
	local set, clip = name:match("^(.-)%.(.+)$")
	if set then
		local f = D.clipFolder(set)
		return f ~= nil and f:FindFirstChild(clip) ~= nil
	end
	return table.find(D.actorClips(actor), name) ~= nil
end

-- The set MoveTo borrows Walk/Run from when the actor's own set has none (AnimationConfig.UnarmedSet).
function D.walkFallback(): string
	local cfg = Store.get("AnimationConfig")
	return (cfg and cfg.UnarmedSet) or "Unarmed"
end

-- The object a Show/Hide path names, resolved the way SceneController does (first child of each name).
function D.resolve(path: string): Instance?
	local inst: Instance? = game
	for name in path:gmatch("[^%.]+") do inst = inst and inst:FindFirstChild(name) end
	return if inst ~= game then inst else nil
end

-- Generic R15 rig for previewing the player actor.
function D.playerRig(): Model?
	local npcs = ServerStorage:FindFirstChild("NPCs")
	return (ServerStorage:FindFirstChild("AnimRigBody") or (npcs and npcs:FindFirstChild("Villager"))) :: Model?
end

function D.template(npcId: string?): Model?
	local d = D.npcDef(npcId)
	local f = ServerStorage:FindFirstChild("NPCs")
	return f and d and f:FindFirstChild(d.Template or npcId) :: Model?
end

function D.marker(npcId: string?): BasePart?
	for _, m in World.npcMarkers() do
		if m:GetAttribute("NpcId") == npcId then return m end
	end
	return nil
end

local rigCache = {}
-- Root and head heights of an NPC's template above its feet (NPCService spawns it standing on the marker's top).
function D.rig(npcId: string?)
	local t = D.template(npcId)
	if not t then return { rootAbove = 3, headAbove = 1.5 } end
	local cached = rigCache[t]
	if cached then return cached end
	local box, size = t:GetBoundingBox()
	local feet = box.Position.Y - size.Y / 2
	local root = t:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = t:FindFirstChild("Head") :: BasePart?
	local rootY = if root then root.Position.Y else t:GetPivot().Position.Y
	cached = { rootAbove = rootY - feet, headAbove = if head then head.Position.Y - rootY else 1.5 }
	rigCache[t] = cached
	return cached
end

-- Root CFrame an actor starts from (its NPC marker), or nil when the NPC isn't placed in Workspace.
function D.home(npcId: string?): CFrame?
	local m = D.marker(npcId)
	if not m then return nil end
	local ground = m.CFrame * CFrame.new(0, m.Size.Y / 2, 0)
	local look = m.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local pos = ground.Position + Vector3.new(0, D.rig(npcId).rootAbove, 0)
	return if flat.Magnitude > 0.01 then CFrame.lookAt(pos, pos + flat) else CFrame.new(pos)
end

-- Actor start points for Eval.actors: { [actor] = { Root = CFrame, Head = height above root } } (placed NPCs only).
function D.homes(def)
	local out = {}
	for name, a in def.Actors or {} do
		local cf = type(a) == "table" and D.home(a.Npc)
		if cf then out[name] = { Root = cf, Head = D.rig(a.Npc).headAbove } end
	end
	return out
end

function D.turnSpeed(): number
	local cfg = Store.get("NPCConfig")
	return (cfg and cfg.TurnSpeed) or 6
end

-- Clip lengths in seconds by "<set>/<clip>", learned from the preview once a clip has loaded (timeline bar lengths).
D.clipLengths = {}

-- VfxConfig sound keys that play (have an Id).
function D.sounds(): { string }
	local cfg = Store.get("VfxConfig")
	local out = {}
	for k, v in (cfg and cfg.Sounds) or {} do
		if type(v) == "table" and v.Id ~= nil then table.insert(out, k) end
	end
	table.sort(out)
	return out
end

function D.soundId(key: string?): string?
	if type(key) ~= "string" then return nil end
	if key:find("^rbxassetid://") then return key end
	local cfg = Store.get("VfxConfig")
	local v = cfg and cfg.Sounds and cfg.Sounds[key]
	local id = type(v) == "table" and v.Id
	if type(id) == "table" then id = id[1] end
	if type(id) == "number" then id = "rbxassetid://" .. id end
	return if type(id) == "string" then id else nil
end

function D.textDuration(e): number
	return tonumber(e.Duration) or (2 + #tostring(e.Text or "") * 0.04)
end

function D.prettyName(id: string): string
	return (id:gsub("(%l)(%u)", "%1 %2"):gsub("_", " "))
end

local function r1(n: number): number return math.round(n * 10) / 10 end
function D.round(v: Vector3): Vector3 return Vector3.new(r1(v.X), r1(v.Y), r1(v.Z)) end

function D.newScene(id: string)
	local focus = World.cameraTarget().Position
	local cam = workspace.CurrentCamera.CFrame
	local origin = D.round(focus)
	return {
		Name = D.prettyName(id), Description = "", Enabled = false, Duration = 10, Fps = D.FPS, Skippable = true,
		Origin = origin, Actors = {},
		Camera = { { T = 0, Position = D.round(cam.Position - origin), LookAt = Vector3.zero, Fov = D.defaults().Fov } },
		Events = {},
	}
end

-- Where other content starts or waits for a scene: { text } lines.
function D.references(id: string): { string }
	local out = {}
	local trig = Store.get("TriggerConfig")
	for tid, t in (trig and trig.Triggers) or {} do
		for _, a in t.Actions or {} do
			if a.PlayScene == id then table.insert(out, "trigger " .. tid .. " plays it") end
		end
		if t.On == "SceneComplete" and t.Target == id then table.insert(out, "trigger " .. tid .. " runs when it ends") end
	end
	local dlg = Store.get("DialogueConfig")
	for did, d in (dlg and dlg.Dialogues) or {} do
		for nodeName, node in d.Nodes or {} do
			local function scan(list)
				for _, a in list or {} do
					if a.PlayScene == id then table.insert(out, ("dialogue %s/%s plays it"):format(did, nodeName)) end
				end
			end
			scan(node.Actions)
			for _, o in node.Options or {} do scan(o.Actions) end
		end
	end
	for sid, s in D.scenes() do
		for _, a in s.OnComplete or {} do
			if a.PlayScene == id and sid ~= id then table.insert(out, "scene " .. sid .. " plays it when it ends") end
		end
	end
	table.sort(out)
	return out
end

return D
