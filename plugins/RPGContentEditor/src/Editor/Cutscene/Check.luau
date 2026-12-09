--[[ Cutscene validation. Errors are the rules SceneService refuses a scene for at server start (so an enabled scene with an
	error never plays); warnings and notes catch authoring mistakes the runtime silently tolerates (keys after the end,
	clips the actor's animation set doesn't have, NPCs not placed in Workspace...). Each result: { level, text }. ]]
local Store = require(script.Parent.Parent.Store)
local Refs = require(script.Parent.Parent.Refs)
local U = require(script.Parent.Parent.Util)
local D = require(script.Parent.Data)
local Eval = require(script.Parent.Eval)

local Check = {}

local STEPS = { MoveTo = true, Face = true, Play = true, Stop = true, Idle = true }
local VFX = { Dust = true, Ring = true, GroundSlam = true, Shockwave = true }
local LOCK = {}
for _, c in D.LOCKS do LOCK[c] = true end
local TRIGGER = {}
for _, c in D.TRIGGERS do TRIGGER[c] = true end

local function num(v) return typeof(v) == "number" and v == v and v >= 0 and v ~= math.huge end

local function triggerTargets(on: string): { string }?
	if on == "ZoneEnter" or on == "ZoneLeave" then return Refs.zones() end
	if on == "QuestComplete" then return Refs.quests() end
	if on == "Talk" then return Refs.npcs() end
	if on == "Interact" then return Refs.interactIds() end
	if on == "EncounterClear" then return Refs.encounters() end
	if on == "SceneComplete" then
		local out = {}
		for id in D.scenes() do table.insert(out, id) end
		table.sort(out)
		return out
	end
	if on == "Discover" then
		local out = {}
		for _, p in Refs.places() do table.insert(out, p.value) end
		return out
	end
	return nil
end
Check.triggerTargets = triggerTargets

function Check.run(id: string, def): { { level: string, text: string } }
	local out = {}
	local function err(t) table.insert(out, { level = "Error", text = t }) end
	local function warn(t) table.insert(out, { level = "Warning", text = t }) end
	local function info(t) table.insert(out, { level = "Info", text = t }) end
	local prefix = D.defaults().FlagPrefix
	if type(id) ~= "string" or #id == 0 or #(prefix .. id) > 64 then err("The id is too long (the saved flag " .. prefix .. "<id> must fit in 64 characters)") end
	if type(def.Name) ~= "string" or def.Name == "" then warn("No display name") end
	if not num(def.Duration) or def.Duration <= 0 then err("Duration must be above 0 seconds") end
	local duration = if num(def.Duration) then def.Duration else 0
	if def.MaxDuration ~= nil and (not num(def.MaxDuration) or def.MaxDuration < duration) then err("Max duration is below the duration") end
	if def.Fps ~= nil and not (num(def.Fps) and def.Fps >= 1 and def.Fps <= 240) then warn("Frame rate should be between 1 and 240") end
	if def.Lock ~= nil and def.Lock ~= "All" then
		if type(def.Lock) ~= "table" then err("Lock must be All or a list") else
			for _, c in def.Lock do if not LOCK[c] then err("Unknown lock category " .. tostring(c)) end end
		end
	end
	if def.Origin ~= nil and typeof(def.Origin) ~= "Vector3" then err("Origin must be a position") end
	local npcs = (Store.get("NPCConfig") or {}).Npcs or {}
	local actors = def.Actors or {}
	for name, actor in actors do
		if name == "Player" then err("An actor can't be named Player (that name means the player's own character)")
		elseif type(actor) ~= "table" or not npcs[actor.Npc] then err(("Actor %s: unknown NPC %s"):format(tostring(name), tostring(type(actor) == "table" and actor.Npc)))
		elseif not D.marker(actor.Npc) then warn(("Actor %s: NPC %s has no marker in Workspace, so its steps are skipped in game"):format(name, actor.Npc)) end
	end
	local function actorOk(name) return name == "Player" or actors[name] ~= nil end
	local cam = def.Camera or {}
	if #cam == 0 then info("No camera keys: the camera stays where the player's camera was") end
	local last = -1
	for i, key in cam do
		local tag = ("Camera key %d"):format(i)
		if not num(key.T) or key.T < last then err(tag .. ": needs a time, in order") end
		if typeof(key.Position) ~= "Vector3" then err(tag .. ": needs a position") end
		if key.Target ~= nil and not actorOk(key.Target) then err(tag .. ": aims at unknown actor " .. tostring(key.Target)) end
		if key.LookAt ~= nil and typeof(key.LookAt) ~= "Vector3" then err(tag .. ": look-at must be a position") end
		if key.Ease ~= nil and not table.find(D.EASES, key.Ease) and not pcall(function() return Enum.EasingStyle[key.Ease] end) then err(tag .. ": unknown easing " .. tostring(key.Ease)) end
		if key.Fov ~= nil and (not num(key.Fov) or key.Fov < 1 or key.Fov > 120) then err(tag .. ": field of view must be 1-120") end
		if num(key.T) then
			if key.T > duration then warn(tag .. (" at %ss is after the end (%ss)"):format(key.T, duration)) end
			last = key.T
		end
	end
	if #cam > 0 and num(cam[1].T) and cam[1].T > 0 then info("The first camera key is at " .. cam[1].T .. "s; the camera holds that shot from the start") end
	local sounds = {}
	for _, k in D.sounds() do sounds[k] = true end
	last = -1
	for i, e in def.Events or {} do
		local tag = ("Event %d (%s)"):format(i, D.kind(e))
		if type(e) ~= "table" or not num(e.T) or e.T < last then err(tag .. ": needs a time, in order") continue end
		last = e.T
		if e.T > duration then warn(tag .. (" at %ss is after the end, so it never runs"):format(e.T)) end
		if e.Do then
			if not STEPS[e.Do] then err(tag .. ": unknown step") continue end
			if not actors[e.Actor] then err(tag .. ": unknown actor " .. tostring(e.Actor)) continue end
			if e.Do == "MoveTo" and typeof(e.Position) ~= "Vector3" then err(tag .. ": needs a position") end
			if e.Do == "MoveTo" and e.Speed ~= nil and not num(e.Speed) then err(tag .. ": speed must be a number") end
			if e.Do == "Face" and e.Position == nil and not actorOk(e.Target) then err(tag .. ": needs a position or a target") end
			if e.Do == "Play" then
				if type(e.Animation) ~= "string" then err(tag .. ": needs an animation")
				elseif not table.find(D.clips(actors[e.Actor].Npc), e.Animation) then
					warn(("%s: %s's animation set (%s) has no clip %s"):format(tag, e.Actor, D.animSet(actors[e.Actor].Npc), e.Animation))
				end
			end
		elseif e.Wait ~= nil then
			if not actors[e.Wait] then err(tag .. ": waits for unknown actor " .. tostring(e.Wait)) end
		elseif e.Text ~= nil then
			if type(e.Text) ~= "string" then err(tag .. ": text must be text") elseif e.Text == "" then warn(tag .. ": empty line") end
		elseif e.Sound ~= nil then
			if type(e.Sound) ~= "string" then err(tag .. ": sound must be a key or rbxassetid") elseif not sounds[e.Sound] and not e.Sound:find("^rbxassetid://%d+$") then
				warn(tag .. ": " .. e.Sound .. " isn't a VfxConfig sound with an Id")
			end
		elseif e.Vfx ~= nil then
			if not VFX[e.Vfx] or typeof(e.At) ~= "Vector3" then err(tag .. ": needs a known effect and a position") end
		elseif e.Shake ~= nil then
			if not num(e.Shake) then err(tag .. ": shake must be a number") end
		else
			err(tag .. ": unknown event")
		end
	end
	local arrivals = Eval.arrivals(def, D.homes(def), D.turnSpeed())
	for i, e in def.Events or {} do
		if type(e) == "table" and e.Do == "MoveTo" and actors[e.Actor] and num(e.T) and e.T <= duration then
			local at = arrivals[e]
			if not at or at > duration + 1e-3 then
				warn(("Event %d (MoveTo): %s is still walking when the scene ends%s"):format(i, tostring(e.Actor), if at then (" (arrives at %ss)"):format(U.fmt(at, 1)) else ""))
			end
		end
	end
	if def.If ~= nil and type(def.If) ~= "table" then err("Conditions must be a list") end
	for i, a in def.OnComplete or {} do
		if type(a) ~= "table" or next(a) == nil then err(("Completion action %d is empty"):format(i)) end
		if type(a) == "table" and a.SetStoryStage then
			local ok = false
			for _, s in Refs.storyStages() do if s.value == a.SetStoryStage then ok = true end end
			if not ok then err(("Completion action %d sets unknown story stage %s"):format(i, tostring(a.SetStoryStage))) end
		end
		for _, key in { "StartQuest", "CompleteQuest", "AbandonQuest" } do
			if type(a) == "table" and a[key] and not table.find(Refs.quests(), a[key]) then err(("Completion action %d: unknown quest %s"):format(i, tostring(a[key]))) end
		end
		if type(a) == "table" and a.PlayScene and not D.scenes()[a.PlayScene] then err(("Completion action %d plays unknown scene %s"):format(i, tostring(a.PlayScene))) end
	end
	if def.Trigger ~= nil then
		if type(def.Trigger) ~= "table" or not TRIGGER[def.Trigger.On] then
			err("Trigger: unknown event " .. tostring(type(def.Trigger) == "table" and def.Trigger.On))
		elseif def.Trigger.Target ~= nil then
			local list = triggerTargets(def.Trigger.On)
			if list and not table.find(list, def.Trigger.Target) then warn(("Trigger target %s isn't a known %s target"):format(tostring(def.Trigger.Target), def.Trigger.On)) end
		end
	end
	if def.Enabled ~= false and def.Trigger == nil and #D.references(id) == 0 then info("Nothing starts this scene yet (no trigger, and no trigger or dialogue plays it)") end
	if def.Enabled == false then info("Disabled: it never plays in game until you enable it") end
	return out
end

function Check.errors(list): { string }
	local out = {}
	for _, r in list do if r.level == "Error" then table.insert(out, r.text) end end
	return out
end

return Check
