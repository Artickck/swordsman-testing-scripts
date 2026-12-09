--[[ Studio viewport preview for the Cutscenes tab (Edit mode, nothing saved with the place). While on it:
	- drives workspace.CurrentCamera along the camera keys (restored exactly when preview turns off),
	- poses copies of each actor's NPC template (painted like NPCService does; the player actor on a generic R15 rig) with
	  Animator:StepAnimations, so clips show without pressing Play (walks borrow the fallback set's Walk/Run like the game),
	- applies Env events to Lighting / Atmosphere / the base grade and Hide events (LocalTransparencyModifier) to the edit
	  view, outlining Show targets; all put back when preview stops (turn preview off before saving the place),
	- draws letterbox bars and the current subtitle over the viewport, and in-world markers for camera keys, walk targets
	  and VFX points (adornments in CoreGui).
	Actor copies and the position handle sit in a Workspace folder with Archivable = false: never saved or published, and
	removed when preview stops, the scene closes or the plugin unloads. ]]
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Selection = game:GetService("Selection")
local SoundService = game:GetService("SoundService")

local Store = require(script.Parent.Parent.Store)
local D = require(script.Parent.Data)

local Preview = {}
Preview.FOLDER = "RPGContentEditorCutscenePreview"
local state = { active = false, saved = nil, actors = {}, sceneKey = nil, pick = nil }
local envSaved: { [Instance]: { [string]: any } } = {} -- original values of everything the Env preview changed
local hiddenSaved: { [Instance]: number } = {} -- original LocalTransparencyModifier of parts a Hide preview covers
local showMarks: { [string]: Instance } = {}
local gui: Folder? = nil
local overlay: ScreenGui? = nil
local markerFolder: Folder? = nil
local world: Folder? = nil

local COLORS = {
	Camera = Color3.fromRGB(90, 170, 255),
	Move = Color3.fromRGB(255, 160, 60),
	Vfx = Color3.fromRGB(240, 80, 80),
	Origin = Color3.fromRGB(235, 235, 235),
	Selected = Color3.fromRGB(255, 255, 120),
	Env = Color3.fromRGB(230, 200, 70),
}
Preview.COLORS = COLORS

local function guiFolder(): Folder
	if gui and gui.Parent then return gui end
	local f = Instance.new("Folder")
	f.Name = "RPGContentEditorCutscene"
	f.Archivable = false
	f.Parent = CoreGui
	gui = f
	return f
end

local function worldFolder(): Folder
	if world and world.Parent then return world end
	local f = Instance.new("Folder")
	f.Name = Preview.FOLDER
	f.Archivable = false
	f.Parent = workspace
	world = f
	return f
end

local function buildOverlay(): ScreenGui
	if overlay and overlay.Parent then return overlay end
	local g = Instance.new("ScreenGui")
	g.Name = "CutscenePreviewOverlay"
	g.Archivable = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 50
	local function bar(name, y)
		local f = Instance.new("Frame")
		f.Name, f.BackgroundColor3, f.BorderSizePixel = name, Color3.new(0, 0, 0), 0
		f.AnchorPoint, f.Position, f.Size = Vector2.new(0, y), UDim2.fromScale(0, y), UDim2.fromScale(1, 0.1)
		f.Parent = g
	end
	bar("Top", 0)
	bar("Bottom", 1)
	local function label(name, size, pos, textSize, color)
		local l = Instance.new("TextLabel")
		l.Name, l.BackgroundTransparency, l.Size, l.Position = name, 1, size, pos
		l.Font, l.TextSize, l.TextColor3, l.TextWrapped, l.Text = Enum.Font.SourceSansSemibold, textSize, color, true, ""
		l.TextStrokeTransparency = 0.5
		l.Parent = g
		return l
	end
	label("Speaker", UDim2.new(0.6, 0, 0, 24), UDim2.new(0.2, 0, 0.8, -6), 20, Color3.fromRGB(235, 200, 120))
	label("Line", UDim2.new(0.6, 0, 0, 52), UDim2.new(0.2, 0, 0.8, 18), 22, Color3.new(1, 1, 1))
	local badge = label("Badge", UDim2.fromOffset(420, 22), UDim2.fromOffset(12, 8), 16, Color3.fromRGB(255, 210, 90))
	badge.TextXAlignment = Enum.TextXAlignment.Left
	badge.ZIndex = 2
	g.Parent = guiFolder()
	overlay = g
	return g
end

local function restoreEnv()
	for inst, props in envSaved do
		for prop, value in props do pcall(function() (inst :: any)[prop] = value end) end
	end
	table.clear(envSaved)
	for inst, value in hiddenSaved do
		if inst.Parent then inst.LocalTransparencyModifier = value end
	end
	table.clear(hiddenSaved)
	for _, mark in showMarks do mark:Destroy() end
	table.clear(showMarks)
end

local function envTargets(): { [string]: Instance? }
	local gcfg = Store.get("GraphicsConfig")
	return { Atmosphere = Lighting:FindFirstChildOfClass("Atmosphere"), Grade = Lighting:FindFirstChild((gcfg and gcfg.BaseGradeName) or "BaseGrade") }
end

-- Env layers (Eval.env) blended over the edit view's own values, and Show/Hide states (Eval.objects).
function Preview.environment(layers, objects)
	if not state.active then return end
	local targets = envTargets()
	local want: { [Instance]: { [string]: any } } = {}
	local function layer(inst: Instance?, list, fields, alpha: number)
		if not inst or type(list) ~= "table" then return end
		for _, f in fields do
			local target = list[f.key]
			if typeof(target) ~= (if f.kind == "Color3" then "Color3" else "number") then continue end
			envSaved[inst] = envSaved[inst] or {}
			if envSaved[inst][f.key] == nil then envSaved[inst][f.key] = (inst :: any)[f.key] end
			want[inst] = want[inst] or {}
			local from = if want[inst][f.key] ~= nil then want[inst][f.key] else envSaved[inst][f.key]
			want[inst][f.key] = if type(from) == "number" then from + (target - from) * alpha else from:Lerp(target, alpha)
		end
	end
	for _, l in layers do
		layer(Lighting, l.Env, D.ENV_FIELDS, l.Alpha)
		for _, g in D.ENV_GROUPS do layer(targets[g.key], l.Env[g.key], g.fields, l.Alpha) end
	end
	for inst, props in envSaved do
		for prop, value in props do
			local v = if want[inst] and want[inst][prop] ~= nil then want[inst][prop] else value
			pcall(function() (inst :: any)[prop] = v end)
		end
	end
	local hide = {}
	for path, mode in objects do
		local inst = D.resolve(path)
		if not inst then continue end
		if mode == "Hide" and inst:IsDescendantOf(workspace) then
			local all = inst:GetDescendants()
			table.insert(all, inst)
			for _, d in all do
				if d:IsA("BasePart") or d:IsA("Decal") then
					hide[d] = true
					if hiddenSaved[d] == nil then hiddenSaved[d] = d.LocalTransparencyModifier end
					d.LocalTransparencyModifier = 1
				end
			end
		elseif mode == "Show" and not showMarks[path] and (inst:IsA("PVInstance")) then
			local h = Instance.new("Highlight")
			h.Adornee = inst
			h.FillColor, h.OutlineColor, h.FillTransparency = COLORS.Env, COLORS.Env, 0.6
			h.Archivable = false
			h.Parent = guiFolder()
			showMarks[path] = h
		end
	end
	for d, value in hiddenSaved do
		if not hide[d] then
			if d.Parent then d.LocalTransparencyModifier = value end
			hiddenSaved[d] = nil
		end
	end
	for path, mark in showMarks do
		if objects[path] ~= "Show" then mark:Destroy() showMarks[path] = nil end
	end
end

local function clearActors()
	for _, a in state.actors do
		for _, track in a.tracks do pcall(function() track:Stop(0) track:Destroy() end) end
		a.model:Destroy()
	end
	table.clear(state.actors)
	state.sceneKey = nil
end

function Preview.isActive(): boolean return state.active end

function Preview.start()
	if state.active then return end
	local cam = workspace.CurrentCamera
	state.saved = { CFrame = cam.CFrame, Fov = cam.FieldOfView, Focus = cam.Focus }
	state.active = true
	buildOverlay().Enabled = true
end

function Preview.stop()
	if not state.active then return end
	state.active = false
	clearActors()
	if overlay then overlay.Enabled = false end
	restoreEnv()
	local cam = workspace.CurrentCamera
	if state.saved then
		cam.CFrame, cam.FieldOfView, cam.Focus = state.saved.CFrame, state.saved.Fov, state.saved.Focus
	end
	state.saved = nil
end

-- Everything off and removed (tab left, widget closed, plugin unloading).
function Preview.shutdown()
	Preview.endPick()
	Preview.stop()
	if gui then gui:Destroy() gui, overlay, markerFolder = nil, nil, nil end
	if world then world:Destroy() world = nil end
end

-- name: a clip of the actor's set or "Set.Clip".
local function track(a, name: string): AnimationTrack?
	if a.tracks[name] then return a.tracks[name] end
	local set, clipName = name:match("^(.-)%.(.+)$")
	local folder = D.clipFolder(set or a.set)
	local clip = folder and folder:FindFirstChild(clipName or name)
	if not (clip and clip:IsA("Animation")) then return nil end
	local ok, t = pcall(function() return a.animator:LoadAnimation(clip) end)
	if not ok then return nil end
	a.tracks[name] = t
	a.names[t] = name
	return t
end

local function buildActor(name: string, actor)
	local npcId = actor.Npc
	local template = if D.isPlayer(actor) then D.playerRig() else D.template(npcId)
	if not template then return nil end
	local model = template:Clone() :: Model
	model.Name = "Preview_" .. name
	model.Archivable = false
	local def = not D.isPlayer(actor) and D.npcDef(npcId)
	local look = ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("NpcLook")
	if look and def then pcall(function() require(look).Paint(model, def) end) end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanQuery, p.CanTouch, p.Locked = false, false, false, true
		elseif p:IsA("Script") or p:IsA("LocalScript") then
			p:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then root.Anchored = true end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
	local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid))
	model.Parent = worldFolder()
	return { model = model, root = root, animator = animator, set = D.actorSet(actor), tracks = {}, names = {}, npc = npcId }
end

-- Rebuilds the actor copies when the scene's cast changes.
local function syncActors(def)
	local parts = {}
	for _, name in D.actorNames(def) do
		local a = def.Actors[name]
		table.insert(parts, name .. "=" .. (if D.isPlayer(a) then "<player>" else tostring(type(a) == "table" and a.Npc)))
	end
	local key = table.concat(parts, ";")
	if key == state.sceneKey then return end
	clearActors()
	state.sceneKey = key
	for name, a in def.Actors or {} do
		if D.isPlayer(a) or (type(a) == "table" and D.npcDef(a.Npc)) then
			local built = buildActor(name, a)
			if built then state.actors[name] = built end
		end
	end
end

local function pose(a, s, t: number)
	if a.root then
		local model = a.model
		model:PivotTo(s.CFrame * a.root.CFrame:ToObjectSpace(model:GetPivot()))
	end
	if not a.animator then return end
	local want = {}
	local idle = track(a, "Idle")
	if idle then want[idle] = { time = t, loop = true, prio = Enum.AnimationPriority.Idle } end
	if s.Moving then
		local gait = if (s.Speed or 6) >= D.RUN_SPEED then "Run" else "Walk"
		local fallback = D.walkFallback() .. "."
		local walk = track(a, gait) or track(a, "Walk") or track(a, fallback .. gait) or track(a, fallback .. "Walk")
		if walk then want[walk] = { time = t, loop = true, prio = Enum.AnimationPriority.Movement } end
	end
	if s.Anim then
		local act = track(a, s.Anim.Name)
		if act then
			local et = t - s.Anim.Start
			local len = act.Length
			if s.Anim.Loop or len <= 0 or et <= len then
				want[act] = { time = if s.Anim.Loop and len > 0 then et % len else math.min(et, math.max(len - 1e-3, 0)), loop = s.Anim.Loop, prio = Enum.AnimationPriority.Action }
			end
		end
	end
	for _, tr in a.tracks do
		local w = want[tr]
		if w then
			tr.Priority = w.prio
			tr.Looped = w.loop
			if not tr.IsPlaying then tr:Play(0, 1, 0) end
			tr:AdjustSpeed(0)
			local len = tr.Length
			tr.TimePosition = if len > 0 and w.loop then w.time % len else w.time
			if len > 0 then D.clipLengths[a.set .. "/" .. a.names[tr]] = len end
		elseif tr.IsPlaying then
			tr:Stop(0)
		end
	end
	pcall(function() a.animator:StepAnimations(0) end)
end

--[[ Shows the scene at time t: states from Eval.actors, shot = (cf, fov) or nil, subtitle = (speaker, text).
	opts.camera = drive the Studio camera. ]]
function Preview.update(def, t: number, states, cf: CFrame?, fov: number?, speaker: string?, text: string?, opts)
	if not state.active then return end
	syncActors(def)
	for name, a in state.actors do
		local s = states[name]
		if s and a.model.Parent then pose(a, s, t) end
	end
	local g = buildOverlay()
	local bars = def.Letterbox ~= false
	g.Top.Visible, g.Bottom.Visible = bars, bars
	g.Speaker.Text, g.Line.Text = speaker or "", text or ""
	g.Badge.Text = ("CUTSCENE PREVIEW  %s  %s / %s"):format(tostring(opts.id or ""), D.timecode(t, D.fps(def)), D.timecode(tonumber(def.Duration) or 0, D.fps(def)))
	if opts.camera and cf then
		local cam = workspace.CurrentCamera
		cam.CFrame = cf
		cam.Focus = cf * CFrame.new(0, 0, -20)
		if fov then cam.FieldOfView = math.clamp(fov, 1, 120) end
	end
end

-- Moves the Studio camera to a shot (used by "View this key" outside preview too).
function Preview.view(cf: CFrame, fov: number?)
	local cam = workspace.CurrentCamera
	cam.CFrame = cf
	cam.Focus = cf * CFrame.new(0, 0, -20)
	if fov then cam.FieldOfView = math.clamp(fov, 1, 120) end
end

local function adorn(class, props)
	local a = Instance.new(class)
	a.Adornee = workspace.Terrain
	for k, v in props do a[k] = v end
	a.Parent = markerFolder
	return a
end

local function label(text: string, at: Vector3, color: Color3)
	local b = Instance.new("BillboardGui")
	b.Adornee = workspace.Terrain
	b.Size = UDim2.fromOffset(160, 18)
	b.StudsOffsetWorldSpace = at
	b.AlwaysOnTop = true
	b.MaxDistance = 400
	b.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 12
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.4
	t.Text = text
	t.Parent = b
	b.Parent = markerFolder
end

local function line(a: Vector3, b: Vector3, color: Color3, thickness: number?)
	local d = b - a
	if d.Magnitude < 0.05 then return end
	adorn("LineHandleAdornment", { CFrame = CFrame.lookAt(a, b), Length = d.Magnitude, Thickness = thickness or 2, Color3 = color, Transparency = 0.2, AlwaysOnTop = true, ZIndex = 1 })
end

local function dot(at: Vector3, color: Color3, radius: number)
	adorn("SphereHandleAdornment", { CFrame = CFrame.new(at), Radius = radius, Color3 = color, Transparency = 0.15, AlwaysOnTop = true, ZIndex = 2 })
end

--[[ In-world markers for the open scene: origin, camera keys (with aim lines and the path between them), each actor's
	walk targets in order, and VFX points. selected = the key/event table to highlight. homes = actor start CFrames. ]]
function Preview.markers(def, selected, homes, points)
	local f = guiFolder()
	if markerFolder then markerFolder:Destroy() end
	markerFolder = Instance.new("Folder")
	markerFolder.Name = "Markers"
	markerFolder.Parent = f
	if not def then return end
	local origin = def.Origin or Vector3.zero
	dot(origin, COLORS.Origin, 0.6)
	label("Origin", origin + Vector3.new(0, 1.5, 0), COLORS.Origin)
	local prev
	for i, key in def.Camera or {} do
		if typeof(key.Position) ~= "Vector3" then continue end
		local pos = origin + key.Position
		local sel = key == selected
		local color = if sel then COLORS.Selected else COLORS.Camera
		dot(pos, color, if sel then 1 else 0.6)
		label(("Cam %d  %ss%s"):format(i, tostring(key.T), if key.Cut then " cut" else ""), pos + Vector3.new(0, 1.6, 0), color)
		local look = (key.Target and points[key.Target]) or (typeof(key.LookAt) == "Vector3" and origin + key.LookAt)
		if look then
			local dir = look - pos
			line(pos, pos + dir.Unit * math.min(dir.Magnitude, 12), color, if sel then 4 else 2)
		end
		if prev and not key.Cut then line(prev, pos, COLORS.Camera, 1) end
		prev = pos
	end
	local lastPos = {}
	for name, home in homes do lastPos[name] = home.Root.Position end
	for _, e in def.Events or {} do
		local sel = e == selected
		if e.Do == "MoveTo" and typeof(e.Position) == "Vector3" then
			local at = origin + e.Position
			local color = if sel then COLORS.Selected else COLORS.Move
			dot(at, color, if sel then 0.9 else 0.55)
			label(("%s walks  %ss"):format(tostring(e.Actor), tostring(e.T)), at + Vector3.new(0, 1.5, 0), color)
			local from = lastPos[e.Actor]
			if from then line(Vector3.new(from.X, at.Y, from.Z), at, color, 2) end
			lastPos[e.Actor] = at
		elseif e.Do == "Face" and typeof(e.Position) == "Vector3" then
			local at = origin + e.Position
			dot(at, if sel then COLORS.Selected else COLORS.Move, 0.4)
			label(tostring(e.Actor) .. " faces", at + Vector3.new(0, 1.2, 0), COLORS.Move)
		elseif e.Vfx ~= nil and typeof(e.At) == "Vector3" then
			local at = origin + e.At
			local color = if sel then COLORS.Selected else COLORS.Vfx
			dot(at, color, if sel then 0.9 else 0.55)
			label(("%s  %ss"):format(tostring(e.Vfx), tostring(e.T)), at + Vector3.new(0, 1.5, 0), color)
		end
	end
end

-- Position handle: a ball you move with Studio's Move tool. onMove(worldPosition) runs as it moves.
function Preview.pick(at: Vector3, onMove: (Vector3) -> ())
	Preview.endPick()
	local p = Instance.new("Part")
	p.Name = "CutscenePositionHandle"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(1.6, 1.6, 1.6)
	p.Material = Enum.Material.Neon
	p.Color = COLORS.Selected
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Archivable = false
	p.Position = at
	p.Parent = worldFolder()
	local conn = p:GetPropertyChangedSignal("CFrame"):Connect(function() onMove(p.Position) end)
	state.pick = { part = p, conn = conn }
	Selection:Set({ p })
end

function Preview.picking(): boolean return state.pick ~= nil end

function Preview.endPick()
	local pick = state.pick
	state.pick = nil
	if not pick then return end
	pick.conn:Disconnect()
	if table.find(Selection:Get(), pick.part) then Selection:Set({}) end
	pick.part:Destroy()
end

function Preview.playSound(key: string?, volume: number?)
	local id = D.soundId(key)
	if not id then return false end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.Parent = guiFolder()
	SoundService:PlayLocalSound(s)
	task.delay(8, function() s:Destroy() end)
	return true
end

return Preview
