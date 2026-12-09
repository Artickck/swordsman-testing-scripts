--[[ Cutscenes: visual timeline editor for SceneConfig.Scenes (played by SceneService / SceneController). Browser on the
	left (New, Duplicate, Rename = display name only, Delete), Save / Cancel (revert) in the header like every tab. The
	detail panel has transport controls, the timeline (Cutscene/Timeline), an inspector for the selected key or event,
	validation (Cutscene/Check) and the scene settings. The viewport preview (Cutscene/Preview) drives the Studio camera
	and poses actor copies in Edit mode. Scene ids are permanent (saved as the "Scene:<id>" seen flag in player progress).
	Playback holds the clock at a Wait while its actor walks, as the game does. ]]
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")

local Kit = require(script.Parent.Parent.Kit)
local Form = require(script.Parent.Parent.Form)
local Store = require(script.Parent.Parent.Store)
local World = require(script.Parent.Parent.World)
local U = require(script.Parent.Parent.Util)
local C = script.Parent.Parent.Cutscene
local D = require(C.Data)
local Eval = require(C.Eval)
local Check = require(C.Check)
local Preview = require(C.Preview)
local Timeline = require(C.Timeline)

local P = Kit.colors()
local Tab = { name = "Cutscenes", key = "Cutscenes", renameName = true, canHideList = true }
Tab.empty = "Select a cutscene on the left, or press New to start one. Each scene saves into SceneConfig, the format the scene runtime plays."

local ui = { id = nil, t = 0, pps = 60, sel = nil, playing = false, loop = false, preview = false, camera = true, checks = false, scrollX = 0, closed = {} }
local live = {}

local turnSpeed, homes = D.turnSpeed, D.homes

local function playerPoint(def) return (def.Origin or Vector3.zero) + Vector3.new(0, 4.5, 0) end

local function speakerName(def)
	return function(speaker)
		local a = speaker and def.Actors and def.Actors[speaker]
		return if D.isPlayer(a) then "(player's name)" elseif a then D.npcName(a.Npc) else speaker
	end
end

-- Actor states at scene time t (held: seconds of a Wait hold at t already played, during playback).
local function actorsAt(def, t: number, h, held: number?)
	return Eval.actors(def, t, h or homes(def), turnSpeed(), nil, { WaitLimit = D.defaults().WaitLimit, Held = held })
end

local function stopPlayback()
	ui.playing = false
	ui.hold = nil
	if live.playConn then live.playConn:Disconnect() live.playConn = nil end
	if live.playBtn then live.playBtn.Text = "Play" end
end

local function refreshPreview()
	local def = live.draft
	if not def or not Preview.isActive() then return end
	local h = live.homes or homes(def)
	local states = actorsAt(def, ui.t, h, ui.hold and ui.hold.Held)
	local points = Eval.points(states)
	points.Player = playerPoint(def)
	local cf, fov = Eval.shot(def, ui.t, points, D.defaults().Fov)
	local speaker, text = Eval.subtitle(def, ui.t, speakerName(def))
	Preview.update(def, ui.t, states, cf, fov, speaker, text, { camera = ui.camera, id = live.id })
	Preview.environment(Eval.env(def, ui.t), Eval.objects(def, ui.t))
end

local function refreshMarkers()
	local def = live.draft
	if not def then return Preview.markers(nil) end
	local h = live.homes or homes(def)
	local points = Eval.points(actorsAt(def, ui.t, h))
	points.Player = playerPoint(def)
	Preview.markers(def, ui.sel, h, points)
end

local function setTime(t: number, follow: boolean?)
	ui.t = math.clamp(t, 0, tonumber(live.draft and live.draft.Duration) or 0)
	if live.timeline then live.timeline.setTime(ui.t, follow) end
	if live.timeLabel and live.draft then
		local fps = D.fps(live.draft)
		live.timeLabel.Text = D.timecode(ui.t, fps) .. "  /  " .. D.timecode(tonumber(live.draft.Duration) or 0, fps)
	end
	refreshPreview()
end

local function startPlayback()
	local def = live.draft
	if not def then return end
	if ui.t >= (tonumber(def.Duration) or 0) - 1e-3 then setTime(0) end
	ui.playing = true
	if live.playBtn then live.playBtn.Text = "Pause" end
	local last = ui.t
	live.playConn = RunService.Heartbeat:Connect(function(dt)
		local d = live.draft
		if not d then return stopPlayback() end
		local dur = tonumber(d.Duration) or 0
		if ui.hold then -- a Wait holds the clock while its actor walks (the other actors keep going)
			ui.hold.Held += dt
			if ui.hold.Held < ui.hold.Len then return refreshPreview() end
			ui.hold = nil
		end
		local t = ui.t + dt
		for _, e in d.Events or {} do
			local len = live.holds and live.holds[e]
			if len and len > 0 and e.T > last and e.T <= t then
				t = e.T
				ui.hold = { Held = 0, Len = len }
				break
			end
		end
		if Preview.isActive() then
			for _, e in d.Events or {} do
				if e.Sound ~= nil and e.T > last and e.T <= t then Preview.playSound(e.Sound, e.Volume) end
			end
		end
		if t >= dur then
			if ui.loop then t = 0 else
				setTime(dur, true)
				return stopPlayback()
			end
		end
		last = t
		setTime(t, true)
	end)
end

local function edited()
	D.sort(live.draft)
	live.ctx.dirty()
	live.ctx.rerender()
end

----------------------------------------------------------------------------------------------------------------------
-- Browser

function Tab.items()
	local out = {}
	local scenes = D.scenes()
	for _, id in U.keys(scenes) do
		local s = scenes[id]
		local off = s.Enabled == false
		table.insert(out, { id = id, label = s.Name or id,
			sub = ("%s · %ss · %d keys, %d events%s"):format(id, U.fmt(tonumber(s.Duration) or 0), #(s.Camera or {}), #(s.Events or {}), if off then " · disabled" else ""),
			color = if off then P.dim else nil })
	end
	return out
end

function Tab.load(id)
	local s = D.scenes()[id]
	return s and D.normalize(U.deepCopy(s))
end

function Tab.onSelect(id)
	if id ~= ui.id then
		stopPlayback()
		Preview.endPick()
		ui.id, ui.t, ui.sel, ui.scrollX, ui.fit = id, 0, nil, 0, true
	end
	if id == nil then
		live.draft = nil
		Preview.stop()
		Preview.markers(nil)
	end
end

function Tab.onLeave()
	stopPlayback()
	ui.preview = false
	Preview.shutdown()
end

----------------------------------------------------------------------------------------------------------------------
-- Inspector helpers

local function ctxFor(ctx)
	return {
		refs = ctx.refs, error = ctx.error, rerender = ctx.rerender, status = ctx.status,
		dirty = function()
			ctx.dirty()
			refreshMarkers()
			refreshPreview()
		end,
	}
end

local function vec3Row(holder, label: string, tbl, key: string, ctx, opts)
	opts = opts or {}
	local row = Kit.row(holder, label, opts.tip)
	local line = Kit.hrow(row, 4)
	local origin = if opts.absolute then Vector3.zero else (live.draft.Origin or Vector3.zero)
	local boxes = {}
	local function show(v: Vector3?)
		local parts = if v then { v.X, v.Y, v.Z } else { nil, nil, nil }
		for i, b in boxes do b.Text = if parts[i] ~= nil then U.fmt(parts[i], 2) else "" end
	end
	for i, axis in { "X", "Y", "Z" } do
		boxes[i] = Kit.textbox(line, "", function(text)
			local n = tonumber(text)
			local v = tbl[key] or Vector3.zero
			if not n then show(tbl[key]) return end
			local parts = { v.X, v.Y, v.Z }
			parts[i] = n
			tbl[key] = Vector3.new(parts[1], parts[2], parts[3])
			ctx.dirty()
			if opts.onChange then opts.onChange() end
		end, { width = 64, placeholder = axis })
	end
	show(tbl[key])
	Kit.button(line, "Pick in world", function()
		Preview.pick(origin + (tbl[key] or Vector3.zero), function(world)
			tbl[key] = if opts.absolute then D.round(world) else D.round(world - origin)
			show(tbl[key])
			ctx.dirty()
		end)
		ctx.status("Move the yellow ball with Studio's Move tool (W). Press Done when it's in place.")
	end)
	Kit.button(line, "At camera focus", function()
		tbl[key] = if opts.absolute then D.round(World.cameraTarget().Position) else D.round(World.cameraTarget().Position - origin)
		show(tbl[key])
		ctx.dirty()
		if opts.onChange then opts.onChange() end
	end)
	if Preview.picking() then Kit.button(line, "Done", function() Preview.endPick() ctx.rerender() end, { kind = "primary" }) end
	if opts.clear then Kit.button(line, "Clear", function() tbl[key] = nil ctx.dirty() ctx.rerender() end) end
	return row
end

local function timeRow(holder, ref, ctx)
	local fps = D.fps(live.draft)
	local row = Kit.row(holder, "Time (seconds)")
	local line = Kit.hrow(row, 6)
	Kit.textbox(line, U.fmt(ref.T or 0, 4), function(text)
		local n = tonumber(text)
		if not n or n < 0 then return ctx.rerender() end
		ref.T = D.clean(D.snap(n, fps))
		edited()
	end, { width = 90 })
	Kit.note(line, ("frame %d  ·  %s"):format(math.round((ref.T or 0) * fps), D.timecode(ref.T or 0, fps))).Size = UDim2.new(0, 220, 0, 24)
	Kit.button(line, "Move to playhead", function() ref.T = D.clean(D.snap(ui.t, fps)) edited() end)
	Kit.button(line, "Playhead here", function() setTime(ref.T or 0) end)
end

local function actorOptions(def, withPlayer: boolean?)
	local out = {}
	for _, name in D.actorNames(def) do table.insert(out, { value = name, label = name .. "  (" .. D.actorLabel(def.Actors[name]) .. ")" }) end
	if withPlayer then table.insert(out, { value = "Player", label = "Player (the player's character)" }) end
	return out
end

local KIND_FAMILY = { MoveTo = D.MOVE, Face = D.MOVE, Wait = D.MOVE, Play = D.ANIM, Stop = D.ANIM, Idle = D.ANIM, Vfx = { "Vfx", "Shake" }, Shake = { "Vfx", "Shake" },
	Env = D.ENV, Show = D.ENV, Hide = D.ENV }
local ENV_LABELS = { ClockTime = "Clock time (0-24)", Brightness = "Brightness", Ambient = "Ambient", OutdoorAmbient = "Outdoor ambient", FogColor = "Fog color",
	FogEnd = "Fog end (studs)", Density = "Density (0-1)", Haze = "Haze (0-10)", Color = "Color", Contrast = "Contrast", Saturation = "Saturation", TintColor = "Tint" }

local function retype(e, kind: string, def)
	local t, actor, path = e.T, D.actorOf(e), e.Show or e.Hide
	table.clear(e)
	e.T = t
	if kind == "Env" then
		e.Env, e.Dur = { ClockTime = 18 }, 1
	elseif kind == "Show" or kind == "Hide" then
		e[kind] = path or "Workspace"
	elseif kind == "Wait" then
		e.Wait = actor
	elseif table.find(D.MOVE, kind) or table.find(D.ANIM, kind) then
		e.Actor, e.Do = actor, kind
		if kind == "MoveTo" then e.Position = Vector3.zero end
		if kind == "Face" then e.Target = "Player" end
		if kind == "Play" then e.Animation = D.actorClips(def.Actors[actor])[1] or "Idle" end
	elseif kind == "Vfx" then
		e.Vfx, e.At = "Dust", Vector3.zero
	elseif kind == "Shake" then
		e.Shake = 1
	end
end

local function cameraFromView(key, def)
	local cam = workspace.CurrentCamera.CFrame
	local origin = def.Origin or Vector3.zero
	key.Position = D.round(cam.Position - origin)
	if key.Target == nil then
		local focus = World.cameraTarget().Position
		local dist = math.clamp((focus - cam.Position).Magnitude, 4, 200)
		key.LookAt = D.round(cam.Position + cam.LookVector * dist - origin)
	end
	key.Fov = math.round(workspace.CurrentCamera.FieldOfView)
end

-- "r, g, b" (0-255) box for an optional Color3; empty removes it.
local function colorRow(holder, label: string, tbl, key: string, ctx)
	local line = Kit.hrow(Kit.row(holder, label), 4)
	local c = tbl[key]
	local text = if typeof(c) == "Color3" then ("%d, %d, %d"):format(math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255)) else ""
	Kit.textbox(line, text, function(input)
		if input == "" then
			tbl[key] = nil
		else
			local r, g, b = input:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
			if not r then return ctx.rerender() end
			tbl[key] = Color3.fromRGB(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255))
		end
		ctx.dirty()
		ctx.rerender()
	end, { width = 120, placeholder = "r, g, b (unchanged)" })
	if typeof(c) == "Color3" then Kit.new("Frame", { BackgroundColor3 = c, BorderSizePixel = 0, Size = UDim2.fromOffset(24, 24), Parent = line }) end
end

-- Fields of one Env table (or group): numbers through Form, colors through colorRow. Empty fields mean "unchanged".
local function envFields(card, tbl, fields, ctx)
	local schema = {}
	for _, f in fields do
		if f.kind == "number" then table.insert(schema, { key = f.key, label = ENV_LABELS[f.key] or f.key, kind = "number", optional = true, placeholder = "unchanged" }) end
	end
	Form.render(card, tbl, schema, ctx)
	for _, f in fields do
		if f.kind == "Color3" then colorRow(card, ENV_LABELS[f.key] or f.key, tbl, f.key, ctx) end
	end
end

local function inspector(holder, def, ctx)
	local ref = ui.sel
	local isKey = ref and def.Camera and table.find(def.Camera, ref)
	local isEvent = ref and def.Events and table.find(def.Events, ref)
	if not (isKey or isEvent) then
		ui.sel = nil
		local card = Kit.card(holder, "Inspector")
		Kit.note(card, "Click a key or event on the timeline to edit it. Press + on a track to add one at the playhead. Drag items to retime them; they snap to the frame rate.")
		return
	end
	local fctx = ctxFor(ctx)
	local function remove()
		local list = if isKey then def.Camera else def.Events
		table.remove(list, table.find(list, ref))
		ui.sel = nil
		Preview.endPick()
		edited()
	end
	local function duplicate()
		local copy = U.deepCopy(ref)
		copy.T = D.clean(D.snap(ui.t, D.fps(def)))
		table.insert(if isKey then def.Camera else def.Events, copy)
		ui.sel = copy
		edited()
	end
	if isKey then
		local card = Kit.card(holder, ("Camera key %d"):format(table.find(def.Camera, ref)), {
			{ "Set from current view", function() cameraFromView(ref, def) fctx.dirty() ctx.rerender() end, "primary" },
			{ "View this key", function()
				local h = homes(def)
				local points = Eval.points(Eval.actors(def, ref.T, h, turnSpeed()))
				points.Player = playerPoint(def)
				Preview.view(Eval.keyCFrame(def, ref, points), ref.Fov or D.defaults().Fov)
			end },
			{ "Copy to playhead", duplicate },
			{ "Delete", remove, "danger" },
		})
		timeRow(card, ref, ctx)
		vec3Row(card, "Camera position", ref, "Position", fctx, { tip = "Relative to the scene origin" })
		local aimRow = Kit.row(card, "Aim at")
		local aim = if ref.Target ~= nil then ref.Target else "__point"
		local opts = { { value = "__point", label = "A point (look-at below)" } }
		for _, o in actorOptions(def, true) do table.insert(opts, o) end
		Kit.dropdown(aimRow, aim, function() return opts end, function(v)
			if v == "__point" then
				ref.Target = nil
				ref.LookAt = ref.LookAt or Vector3.zero
			else
				ref.Target, ref.LookAt = v, nil
			end
			fctx.dirty()
			ctx.rerender()
		end)
		if ref.Target == nil then vec3Row(card, "Look at", ref, "LookAt", fctx, { tip = "Relative to the scene origin" }) end
		Form.render(card, ref, {
			{ key = "Fov", label = "Field of view", kind = "number", optional = true, min = 1, max = 120, placeholder = tostring(D.defaults().Fov) },
			{ key = "Ease", label = "Ease into this key", kind = "enum", allowEmpty = true, emptyLabel = "(Sine)", options = function() return D.EASES end,
				tip = "How the camera moves from the previous key to this one (in and out)" },
			{ key = "Cut", label = "Cut to this key", kind = "bool", optional = true, tip = "Jump here instead of moving from the previous key" },
		}, fctx)
		if ref.Target == "Player" then Kit.note(card, "The player isn't in the world in Edit mode: the preview aims at a point 4.5 studs above the scene origin.") end
		return
	end
	local kind = D.kind(ref)
	local actor = D.actorOf(ref)
	local card = Kit.card(holder, kind .. (if actor then "  ·  " .. tostring(actor) else ""), {
		{ "Copy to playhead", duplicate },
		{ "Delete", remove, "danger" },
	})
	timeRow(card, ref, ctx)
	local family = KIND_FAMILY[kind]
	if family then
		local r = Kit.row(card, "Type")
		Kit.dropdown(r, kind, function() return family end, function(v) retype(ref, v, def) fctx.dirty() ctx.rerender() end)
	end
	if actor ~= nil then
		local r = Kit.row(card, "Actor")
		Kit.dropdown(r, actor, function() return actorOptions(def) end, function(v)
			if ref.Wait ~= nil then ref.Wait = v else ref.Actor = v end
			fctx.dirty()
			ctx.rerender()
		end)
	end
	if kind == "MoveTo" then
		vec3Row(card, "Walk to", ref, "Position", fctx, { tip = "Relative to the scene origin; the height is ignored (the NPC keeps its own)" })
		Form.render(card, ref, { { key = "Speed", label = "Speed (studs/s)", kind = "number", optional = true, min = 0.5, max = 40, placeholder = "6", rerender = true } }, fctx)
		local arrive = live.arrivals and live.arrivals[ref]
		if arrive then Kit.note(card, ("Arrives at %ss (%s)."):format(U.fmt(arrive, 2), D.timecode(arrive, D.fps(def)))) end
		local a = def.Actors[actor]
		if a and not D.isPlayer(a) and not table.find(D.actorClips(a), "Walk") then
			Kit.note(card, ("The %s animation set has no Walk clip, so the walk borrows %s.Walk (Run from %d studs/s)."):format(D.actorSet(a), D.walkFallback(), D.RUN_SPEED))
		end
	elseif kind == "Face" then
		local r = Kit.row(card, "Face")
		local opts = { { value = "__point", label = "A point (below)" } }
		for _, o in actorOptions(def, true) do table.insert(opts, o) end
		Kit.dropdown(r, if ref.Target ~= nil then ref.Target else "__point", function() return opts end, function(v)
			if v == "__point" then ref.Target, ref.Position = nil, ref.Position or Vector3.zero else ref.Target, ref.Position = v, nil end
			fctx.dirty()
			ctx.rerender()
		end)
		if ref.Target == nil then vec3Row(card, "Point", ref, "Position", fctx) end
	elseif kind == "Wait" then
		local hold = live.holds and live.holds[ref]
		Kit.note(card, ("Holds the scene clock until this actor finishes walking (at most %ss); the camera and later events wait, other actors keep moving.%s"):format(
			D.defaults().WaitLimit, if hold then (" Here it holds %ss."):format(U.fmt(hold, 2)) else " Here the actor isn't walking, so it doesn't hold."))
	elseif kind == "Play" then
		local a = def.Actors[actor]
		local clips = D.actorClips(a)
		if type(ref.Animation) == "string" and not table.find(clips, ref.Animation) then clips = table.clone(clips) table.insert(clips, 1, ref.Animation) end
		Form.render(card, ref, {
			{ key = "Animation", label = "Clip", kind = "enum", options = function() return clips end, rerender = true },
			{ key = "Animation", label = "Or Set.Clip", kind = "string", placeholder = "Villager.Shrug", rerender = true },
			{ key = "Loop", label = "Loop", kind = "bool", optional = true, rerender = true },
		}, fctx)
		Kit.note(card, ("Clips come from the actor's animation set (%s)%s, or any set as Set.Clip. The clip plays until the next Play, Stop or Idle for this actor."):format(
			D.actorSet(a), if D.isPlayer(a) then "; in game the player's current weapon set" else ""))
	elseif kind == "Stop" then
		Kit.note(card, "Stops the actor's scripted clip (keeps walking and facing).")
	elseif kind == "Idle" then
		Kit.note(card, "Stops the clip, the walk and the facing. At the end of the scene actors walk home on their own (Reset actors).")
	elseif kind == "Text" then
		Form.render(card, ref, {
			{ key = "Speaker", label = "Speaker", kind = "string", optional = true, tip = "An actor name shows that NPC's name; any other text shows as written", rerender = true },
			{ key = "Text", label = "Line", kind = "text", rerender = true },
			{ key = "Duration", label = "Shown for (s)", kind = "number", optional = true, min = 0.1, placeholder = U.fmt(2 + #tostring(ref.Text or "") * 0.04, 2), rerender = true },
		}, fctx)
		local names = D.actorNames(def)
		if #names > 0 then Kit.note(card, "Actors: " .. table.concat(names, ", ")) end
	elseif kind == "Sound" then
		local r = Kit.row(card, "Sound")
		local opts = D.sounds()
		if type(ref.Sound) == "string" and not table.find(opts, ref.Sound) then table.insert(opts, 1, ref.Sound) end
		Kit.dropdown(r, ref.Sound, function() return opts end, function(v) ref.Sound = v fctx.dirty() ctx.rerender() end)
		Form.render(card, ref, {
			{ key = "Sound", label = "Or asset id", kind = "string", placeholder = "rbxassetid://123", rerender = true },
			{ key = "Volume", label = "Volume", kind = "number", optional = true, min = 0, max = 10, placeholder = "0.6" },
		}, fctx)
		Kit.button(Kit.hrow(card), "Play sound", function()
			if not Preview.playSound(ref.Sound, ref.Volume) then ctx.error("No sound id for " .. tostring(ref.Sound)) end
		end)
	elseif kind == "Vfx" then
		Form.render(card, ref, {
			{ key = "Vfx", label = "Effect", kind = "enum", options = function() return D.VFX end },
			{ key = "Scale", label = "Scale", kind = "number", optional = true, min = 0.1, max = 10, placeholder = "1" },
		}, fctx)
		vec3Row(card, "At", ref, "At", fctx, { tip = "Relative to the scene origin" })
		Kit.note(card, "Effects run on the player's screen in game; the editor marks where they go.")
	elseif kind == "Shake" then
		Form.render(card, ref, {
			{ key = "Shake", label = "Amplitude (deg)", kind = "number", min = 0 },
			{ key = "Frequency", label = "Frequency", kind = "number", optional = true, min = 0, placeholder = "14" },
			{ key = "Decay", label = "Decay", kind = "number", optional = true, min = 0, placeholder = "0.5" },
		}, fctx)
	elseif kind == "Env" then
		if type(ref.Env) ~= "table" then ref.Env = {} end
		Form.render(card, ref, {
			{ key = "Dur", label = "Blend over (s)", kind = "number", optional = true, min = 0, placeholder = "0 (instant)" },
			{ key = "Ease", label = "Ease", kind = "enum", allowEmpty = true, emptyLabel = "(Sine)", options = function() return D.EASES end },
		}, fctx)
		envFields(card, ref.Env, D.ENV_FIELDS, fctx)
		for _, g in D.ENV_GROUPS do
			local sub = Kit.card(card, g.key)
			local group = ref.Env[g.key] or {}
			local gctx = table.clone(fctx)
			gctx.dirty = function()
				ref.Env[g.key] = if next(group) then group else nil
				fctx.dirty()
			end
			envFields(sub, group, g.fields, gctx)
		end
		Kit.note(card, "Only this player's view changes, blended over their graphics settings, and everything goes back when the scene ends (finished, skipped or cancelled). Later Env events blend on top of earlier ones. The grade shows only with Color grading on.")
	elseif kind == "Show" or kind == "Hide" then
		Form.render(card, ref, { { key = kind, label = "Object path", kind = "string", placeholder = "Workspace.Props.Gate", rerender = true } }, fctx)
		local line = Kit.hrow(card, 4)
		Kit.button(line, "Use selection", function()
			local sel = Selection:Get()[1]
			if not sel then return ctx.error("Select the object in the Explorer first") end
			ref[kind] = sel:GetFullName()
			fctx.dirty()
			ctx.rerender()
		end)
		Kit.button(line, "Select it", function()
			local inst = type(ref[kind]) == "string" and D.resolve(ref[kind])
			if inst then Selection:Set({ inst }) else ctx.error("Nothing at " .. tostring(ref[kind])) end
		end)
		Kit.note(card, if kind == "Hide" then "Hides the object for this player only (no collisions, effects off) until the scene ends."
			else "Shows the object for this player until the scene ends: a Workspace object's invisible parts get their ShownTransparency attribute (or 0); an object kept in ReplicatedStorage is shown as a local copy. Names in the path must be unique among their siblings.")
	else
		Kit.note(card, "Unknown event, kept as is: " .. table.concat(U.keys(ref), ", "), P.warn)
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Timeline items

local function itemsFor(def, rowIds)
	local arrivals = live.arrivals or {}
	local duration = tonumber(def.Duration) or 0
	return function(rowId)
		local out = {}
		if rowId == "camera" then
			for i, key in def.Camera or {} do
				table.insert(out, { ref = key, t = tonumber(key.T) or 0, cut = key.Cut == true, text = "Cam " .. i .. (if key.Target then " → " .. key.Target else "") })
			end
			return out
		end
		local events = def.Events or {}
		for i, e in events do
			local row = D.rowOf(e)
			if not rowIds[row] then row = "other" end
			if row ~= rowId then continue end
			local k, t = D.kind(e), tonumber(e.T) or 0
			local item = { ref = e, t = t, text = k }
			if k == "MoveTo" then
				local at = arrivals[e]
				item.dur = math.max(math.min(at or duration, duration) - t, 0)
				item.text = "walk" .. (if e.Speed then " " .. U.fmt(e.Speed) else "") .. (if not at or at > duration then " (still walking at the end)" else "")
			elseif k == "Play" then
				local stop = duration
				for j = i + 1, #events do
					local o = events[j]
					if o.Actor == e.Actor and (o.Do == "Play" or o.Do == "Stop" or o.Do == "Idle") then stop = tonumber(o.T) or stop break end
				end
				local a = def.Actors and def.Actors[e.Actor]
				local len = a and not e.Loop and D.clipLengths[D.actorSet(a) .. "/" .. tostring(e.Animation)]
				if len then stop = math.min(stop, t + len) end
				item.dur, item.text = math.max(stop - t, 0.05), tostring(e.Animation) .. (if e.Loop then " (loop)" else "")
			elseif k == "Text" then
				item.dur = D.textDuration(e)
				item.text = (if e.Speaker then tostring(e.Speaker) .. ": " else "") .. tostring(e.Text)
			elseif k == "Sound" then
				item.text = tostring(e.Sound)
			elseif k == "Vfx" then
				item.text = tostring(e.Vfx)
			elseif k == "Shake" then
				item.text = "shake " .. U.fmt(e.Shake)
			elseif k == "Face" then
				item.text = "face " .. (if e.Target then tostring(e.Target) else "point")
			elseif k == "Wait" then
				local hold = live.holds and live.holds[e]
				item.text = if hold then ("wait (holds %ss)"):format(U.fmt(hold, 1)) else "wait"
			elseif k == "Env" then
				item.dur = tonumber(e.Dur) or 0
				item.text = "env " .. table.concat(U.keys(type(e.Env) == "table" and e.Env or {}), ", ")
			elseif k == "Show" or k == "Hide" then
				item.text = k:lower() .. " " .. (tostring(e[k]):match("([^%.]+)$") or "")
			else
				item.text = k:lower()
			end
			table.insert(out, item)
		end
		return out
	end
end

local function addAt(def, rowId: string)
	local t = D.clean(D.snap(ui.t, D.fps(def)))
	local origin = def.Origin or Vector3.zero
	local new
	if rowId == "camera" then
		new = { T = t }
		cameraFromView(new, def)
		def.Camera = def.Camera or {}
		table.insert(def.Camera, new)
	else
		local actor = rowId:match("^%a+:(.+)$")
		if rowId:find("^move:") then
			local s = actorsAt(def, t)[actor]
			local from = if s then s.CFrame.Position else origin
			local fwd = if s then s.CFrame.LookVector else Vector3.new(0, 0, -1)
			new = { T = t, Actor = actor, Do = "MoveTo", Position = D.round(from + fwd * 8 - origin) }
		elseif rowId:find("^anim:") then
			local clips = D.actorClips(def.Actors[actor])
			local pick = clips[1]
			for _, c in clips do if c ~= "Idle" then pick = c break end end
			new = { T = t, Actor = actor, Do = "Play", Animation = pick or "Idle" }
		elseif rowId == "dialogue" then
			new = { T = t, Text = "...", Speaker = D.actorNames(def)[1] }
		elseif rowId == "audio" then
			new = { T = t, Sound = D.sounds()[1] or "Slam" }
		elseif rowId == "vfx" then
			new = { T = t, Vfx = "Dust", At = Vector3.zero }
		elseif rowId == "env" then
			new = { T = t, Env = { ClockTime = 18 }, Dur = 1 }
		end
		if not new then return end
		def.Events = def.Events or {}
		table.insert(def.Events, new)
	end
	ui.sel = new
	edited()
end

----------------------------------------------------------------------------------------------------------------------
-- Settings

local function section(holder, key: string, title: string, build: (GuiObject) -> ())
	local open = not ui.closed[key]
	local card = Kit.card(holder, nil)
	local head = Kit.new("TextButton", { Text = (if open then "▾  " else "▸  ") .. title, Font = Kit.FontBold, TextSize = 16, TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 0, Parent = card })
	head.Activated:Connect(function()
		ui.closed[key] = open or nil
		live.ctx.rerender()
	end)
	if open then build(card) end
end

local function renameActor(def, old: string, new: string)
	def.Actors[new], def.Actors[old] = def.Actors[old], nil
	for _, e in def.Events or {} do
		if e.Actor == old then e.Actor = new end
		if e.Wait == old then e.Wait = new end
		if e.Target == old then e.Target = new end
		if e.Speaker == old then e.Speaker = new end
	end
	for _, k in def.Camera or {} do
		if k.Target == old then k.Target = new end
	end
end

local function actorUses(def, name: string): number
	local n = 0
	for _, e in def.Events or {} do
		if e.Actor == name or e.Wait == name or e.Target == name or e.Speaker == name then n += 1 end
	end
	for _, k in def.Camera or {} do if k.Target == name then n += 1 end end
	return n
end

local function actorName(def, except: string?)
	return function(text)
		if not U.isIdent(text) then return "Use letters, digits and _ only, starting with a letter" end
		if text == "Player" then return "Player is reserved for the player's own character" end
		if text ~= except and def.Actors and def.Actors[text] then return text .. " is already in this scene" end
		return nil
	end
end

local function settings(holder, def, ctx)
	local fctx = ctxFor(ctx)
	section(holder, "scene", "Scene", function(card)
		Form.render(card, def, {
			{ key = "Name", label = "Display name", kind = "string", rerender = true },
			{ key = "Description", label = "Description", kind = "text", optional = true },
			{ key = "Enabled", label = "Enabled", kind = "bool", default = true, rerender = true, tip = "Disabled scenes never play in game (drafts)" },
			{ key = "Duration", label = "Duration (s)", kind = "number", min = 0.1, max = 600, rerender = true },
			{ key = "Fps", label = "Frame rate", kind = "enum", options = function() return { 24, 25, 30, 60 } end, rerender = true, tip = "Editor only: snapping and timecode" },
		}, fctx)
		vec3Row(card, "Origin", def, "Origin", fctx, { absolute = true, onChange = function() ctx.rerender() end,
			tip = "World point every position in the scene is relative to. Moving it moves the whole scene." })
		Kit.note(card, "Id: <b>" .. tostring(ctx.id) .. "</b> (permanent; saved in player progress as " .. D.defaults().FlagPrefix .. tostring(ctx.id) .. ")")
	end)
	section(holder, "actors", "Actors  (" .. U.count(def.Actors) .. ")", function(card)
		def.Actors = def.Actors or {}
		local hasPlayer = false
		for _, name in D.actorNames(def) do
			local a = def.Actors[name]
			if D.isPlayer(a) then
				hasPlayer = true
				local sub = Kit.card(card, name .. "  (the player)", {
					{ "Rename", function()
						Kit.prompt("Rename actor " .. name, "New actor name (events, camera aims and speakers follow):", name, actorName(def, name), function(new)
							if new == name then return end
							renameActor(def, name, new)
							fctx.dirty()
							ctx.rerender()
						end)
					end },
					{ "Remove", function()
						def.Actors[name] = nil
						fctx.dirty()
						ctx.rerender()
					end, "danger" },
				})
				Kit.note(sub, ("A copy of the player's character that this scene moves and animates (the real one is hidden and locked meanwhile). It starts where the player stands when the scene begins; the preview puts a generic rig at the origin and uses the %s set."):format(D.PLAYER_SET))
				continue
			end
			local sub = Kit.card(card, name, {
				{ "Rename", function()
					Kit.prompt("Rename actor " .. name, "New actor name (events, camera aims and speakers follow):", name, actorName(def, name), function(new)
						if new == name then return end
						renameActor(def, name, new)
						fctx.dirty()
						ctx.rerender()
					end)
				end },
				{ "Go to", function()
					local m = D.marker(a.Npc)
					if m then World.focus(m) end
				end },
				{ "Remove", function()
					local uses = actorUses(def, name)
					Kit.confirm("Remove actor " .. name, if uses > 0 then ("%d keys or events use %s. They stay and show under Unassigned until you fix them."):format(uses, name) else "Remove " .. name .. " from this scene?", "Remove", function()
						def.Actors[name] = nil
						fctx.dirty()
						ctx.rerender()
					end)
				end, "danger" },
			})
			Form.render(sub, a, { { key = "Npc", label = "NPC", kind = "enum", options = function() return ctx.refs.npcs() end, rerender = true } }, fctx)
			local m = D.marker(a.Npc)
			Kit.note(sub, ("%s · animation set %s · %s"):format(D.npcName(a.Npc), D.animSet(a.Npc),
				if m then "starts at its marker" else "<font color='#e6a028'>no marker in Workspace (place it in the NPCs tab)</font>"))
		end
		local addRow = Kit.hrow(card)
		Kit.button(addRow, "+ Add actor", function()
			local npcs = ctx.refs.npcs()
			if #npcs == 0 then return ctx.error("No NPCs in NPCConfig") end
			Kit.prompt("Add actor", "Actor name used in this scene (e.g. Elder):", "", actorName(def), function(name)
				def.Actors[name] = { Npc = npcs[1] }
				fctx.dirty()
				ctx.rerender()
			end)
		end)
		if not hasPlayer then
			Kit.button(addRow, "+ Add the player", function()
				Kit.prompt("Add the player as an actor", "Actor name used in this scene (e.g. Hero):", "Hero", actorName(def), function(name)
					def.Actors[name] = { Player = true }
					fctx.dirty()
					ctx.rerender()
				end)
			end)
		end
		Kit.note(card, "Actors are NPCs the scene directs, plus optionally the player. Each NPC starts where it stands in the world, and only this player sees it move. Player (the reserved name) still means the real character as a camera or face target.")
	end)
	section(holder, "playback", "Playback and skip", function(card)
		Form.render(card, def, {
			{ key = "Once", label = "Play once per player", kind = "bool", default = true },
			{ key = "Audience", label = "Who sees it", kind = "enum", allowEmpty = true, emptyLabel = "(the player it starts for)", options = function() return { "Everyone" } end },
			{ key = "Skippable", label = "Skippable", kind = "bool", default = true, rerender = true },
			{ key = "SkipConfirm", label = "Press twice to skip", kind = "bool", optional = true, visible = function(t) return t.Skippable ~= false end },
			{ key = "MinSkipTime", label = "Can skip after (s)", kind = "number", optional = true, min = 0, placeholder = "0", visible = function(t) return t.Skippable ~= false end },
			{ key = "MaxDuration", label = "Server time limit (s)", kind = "number", optional = true, min = 0.1, placeholder = U.fmt((tonumber(def.Duration) or 0) + D.defaults().Grace),
				tip = "The server finishes the scene by itself after this" },
			{ key = "HideHud", label = "Hide the HUD", kind = "bool", default = true },
			{ key = "Letterbox", label = "Letterbox bars", kind = "bool", default = true, rerender = true },
			{ key = "Invulnerable", label = "Player invulnerable", kind = "bool", default = true },
			{ key = "ResetActors", label = "Actors walk home after", kind = "bool", default = true },
			{ key = "BlendOut", label = "Camera blend back (s)", kind = "number", optional = true, min = 0, placeholder = U.fmt(D.defaults().BlendOut) },
		}, fctx)
		local lockRow = Kit.row(card, "Lock the player's")
		local line = Kit.hrow(lockRow, 6)
		local all = def.Lock == nil or def.Lock == "All"
		Kit.checkbox(line, all, function(v)
			def.Lock = if v then nil else { "Attack", "Interact" }
			fctx.dirty()
			ctx.rerender()
		end, "Everything")
		if not all and type(def.Lock) == "table" then
			for _, c in D.LOCKS do
				Kit.checkbox(line, table.find(def.Lock, c) ~= nil, function(v)
					local i = table.find(def.Lock, c)
					if v and not i then table.insert(def.Lock, c) elseif not v and i then table.remove(def.Lock, i) end
					fctx.dirty()
				end, c)
			end
		end
	end)
	section(holder, "trigger", "Trigger and conditions", function(card)
		local trig = def.Trigger
		local r = Kit.row(card, "Starts on", "Optional. Scenes can also start from a trigger or dialogue action (PlayScene) or code")
		Kit.dropdown(r, trig and trig.On, function() return D.TRIGGERS end, function(v)
			def.Trigger = if v then { On = v } else nil
			fctx.dirty()
			ctx.rerender()
		end, { allowEmpty = true, emptyLabel = "(nothing: started elsewhere)" })
		if trig and trig.On then
			local targets = Check.triggerTargets(trig.On)
			local tr = Kit.row(card, "Target")
			if targets then
				Kit.dropdown(tr, trig.Target, function() return targets end, function(v) trig.Target = v fctx.dirty() end, { allowEmpty = true, emptyLabel = "(any)" })
			else
				Kit.textbox(tr, trig.Target or "", function(t) trig.Target = if t == "" then nil else t fctx.dirty() end)
			end
		end
		Form.render(card, def, { { key = "If", label = "Only if (all must pass for the player)", kind = "conds" } }, fctx)
		local refs = D.references(ctx.id)
		Kit.note(card, if #refs > 0 then "Also started or awaited by: " .. table.concat(refs, "; ") else "No trigger or dialogue references this scene yet.")
	end)
	section(holder, "complete", "When it ends", function(card)
		Kit.note(card, "Run once by the server when the scene finishes or is skipped (not on replays, not when cancelled by death or leaving).")
		Form.render(card, def, { { key = "OnComplete", label = "Completion actions", kind = "actions" } }, fctx)
	end)
end

----------------------------------------------------------------------------------------------------------------------
-- Detail panel

local function checksCard(holder, id, def)
	local list = Check.run(id, def)
	local counts = { Error = 0, Warning = 0, Info = 0 }
	for _, r in list do counts[r.level] += 1 end
	local card = Kit.card(holder, ("Validation: %d errors, %d warnings, %d notes"):format(counts.Error, counts.Warning, counts.Info), {
		{ if ui.checks then "Hide" else "Show", function() ui.checks = not ui.checks live.ctx.rerender() end },
	})
	if not ui.checks then
		if counts.Error > 0 then Kit.note(card, if def.Enabled == false then "This draft has errors. It saves, but the game would refuse it once enabled." else "Fix the errors before saving: the game refuses an enabled scene with errors.", P.danger) end
		return
	end
	if #list == 0 then Kit.note(card, "No problems found.", P.ok) end
	for _, r in list do
		Kit.label(card, ("<font color='%s'><b>%s</b></font>  %s"):format(if r.level == "Error" then "#c44038" elseif r.level == "Warning" then "#e6a028" else "#8a8a8a", r.level, r.text))
	end
end

function Tab.render(holder, draft, ctx)
	local Shell = require(script.Parent.Parent.Shell)
	live.draft, live.ctx, live.id = draft, ctx, ctx.id
	if ui.id ~= ctx.id then Tab.onSelect(ctx.id) end
	D.sort(draft)
	live.homes = homes(draft)
	live.arrivals, live.holds = Eval.arrivals(draft, live.homes, turnSpeed(), D.defaults().WaitLimit)
	if live.timeline then live.timeline.destroy() end
	local fps = D.fps(draft)
	local duration = tonumber(draft.Duration) or 0
	ui.t = math.clamp(ui.t, 0, duration)
	local function fit()
		local width = holder.AbsoluteSize.X - 150 - 90
		if width > 100 and duration > 0 then ui.pps = math.clamp(width / duration, 8, 600) end
	end
	if ui.fit then
		ui.fit = false
		fit()
	end

	-- title + transport
	local top = Kit.hrow(holder, 8)
	Kit.label(top, ("<b>%s</b>  <font color='#8a8a8a'>%s · %s FPS%s</font>"):format(tostring(draft.Name or ctx.id), tostring(ctx.id), tostring(fps),
		if draft.Enabled == false then " · <font color='#e6a028'>disabled</font>" else ""), { Size = UDim2.new(0, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.X, TextWrapped = false, TextSize = 17 })
	local transport = Kit.hrow(holder, 4)
	Kit.button(transport, "|<", function() setTime(0) end)
	Kit.button(transport, "<", function() setTime(D.snap(ui.t, fps) - 1 / fps) end)
	live.playBtn = Kit.button(transport, if ui.playing then "Pause" else "Play", function()
		if ui.playing then stopPlayback() else startPlayback() end
	end, { kind = "primary", width = 64 })
	Kit.button(transport, ">", function() setTime(D.snap(ui.t, fps) + 1 / fps) end)
	Kit.button(transport, ">|", function() setTime(duration) end)
	live.timeLabel = Kit.label(transport, "", { Font = Enum.Font.Code, TextSize = 16, Size = UDim2.new(0, 230, 0, 24), AutomaticSize = Enum.AutomaticSize.None, TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center })
	Kit.checkbox(transport, ui.loop, function(v) ui.loop = v end, "Loop")
	local tools = Kit.hrow(holder, 4)
	Kit.checkbox(tools, ui.preview, function(v)
		ui.preview = v
		if v then Preview.start() refreshPreview() else stopPlayback() Preview.stop() end
		ctx.status(if v then "Preview on: the Studio camera follows the scene. Turn it off to get your camera back." else "Preview off: camera restored.")
	end, "Preview in viewport")
	Kit.checkbox(tools, ui.camera, function(v) ui.camera = v refreshPreview() end, "Camera follows")
	Kit.button(tools, "Zoom -", function() ui.pps = math.max(ui.pps / 1.5, 8) ctx.rerender() end)
	Kit.button(tools, "Zoom +", function() ui.pps = math.min(ui.pps * 1.5, 600) ctx.rerender() end)
	Kit.button(tools, "Fit", function() ui.fit = true ctx.rerender() end)
	Kit.button(tools, "Validate", function() ui.checks = true ctx.rerender() end)
	Kit.button(tools, "Revert", function()
		if not Shell.isDirty() then return ctx.status("Nothing to revert.") end
		Shell.cancel()
	end)
	Kit.button(tools, if Shell.listHidden() then "Show list" else "Hide list", function() Shell.setListHidden(not Shell.listHidden()) end)

	-- timeline
	local rows = D.rows(draft)
	local rowIds = {}
	for _, r in rows do rowIds[r.id] = true end
	live.timeline = Timeline.build(holder, {
		def = draft, st = ui, fps = fps, rows = rows, root = Kit.overlay and Kit.overlay.Parent or holder,
		items = itemsFor(draft, rowIds),
		onSelect = function(ref)
			if ref == ui.sel then return end
			ui.sel = ref
			Preview.endPick()
			ctx.rerender()
		end,
		onTime = function(t) setTime(t) end,
		onDrag = function() refreshPreview() end,
		onEdited = function() edited() end,
		onAdd = function(rowId) addAt(draft, rowId) end,
	})
	setTime(ui.t)
	inspector(holder, draft, ctx)
	checksCard(holder, ctx.id, draft)
	settings(holder, draft, ctx)
	refreshMarkers()
	refreshPreview()
end

----------------------------------------------------------------------------------------------------------------------
-- Save / browser actions

local function clean(draft)
	D.sort(draft)
	if type(draft.Trigger) == "table" and draft.Trigger.On == nil then draft.Trigger = nil end
	if draft.Description == "" then draft.Description = nil end
	return draft
end

function Tab.validate(id, draft)
	if draft.Enabled == false then return {} end
	return Check.errors(Check.run(id, draft))
end

function Tab.save(id, draft)
	clean(draft)
	return { Store.write("SceneConfig", { { op = "set", path = { "Scenes", id }, value = draft } }, "Cutscene " .. id) }
end

Tab.create = {
	label = "New cutscene",
	hint = "Scene id: permanent, never shown to players, saved in their progress (e.g. VillageAttack). The display name is set separately and can change any time.",
	newDraft = function(id) return D.newScene(id) end,
}

function Tab.duplicate(srcId, src)
	local copy = D.normalize(U.deepCopy(src))
	copy.Name = tostring(src.Name or srcId) .. " (copy)"
	copy.Enabled = false
	return copy
end

function Tab.delete(id)
	return Store.write("SceneConfig", { { op = "delete", path = { "Scenes", id } } }, "Delete cutscene " .. id)
end

-- Rename changes the display name only: the id is permanent.
function Tab.displayName(id) return (D.scenes()[id] or {}).Name or id end
function Tab.rename(id, name)
	return Store.write("SceneConfig", { { op = "set", path = { "Scenes", id, "Name" }, value = name } }, "Rename cutscene " .. id)
end

function Tab.references(id) return table.concat(D.references(id), ", ") end

function Tab.checks()
	local out = {}
	for _, id in U.keys(D.scenes()) do
		local def = D.normalize(U.deepCopy(D.scenes()[id]))
		for _, r in Check.run(id, def) do
			if r.level ~= "Info" or def.Enabled ~= false then table.insert(out, { level = r.level, text = "Cutscene " .. id .. ": " .. r.text, id = id }) end
		end
	end
	return out
end

-- For scripted tests: the open draft and UI state.
Tab.internals = { ui = ui, live = live, addAt = addAt, setTime = setTime, refreshPreview = refreshPreview }

return Tab
