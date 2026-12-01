-- Client-side visuals for AI enemies: plays the weapon clip set of the enemy's equipped weapon.
-- Locomotion blends by speed; attack clips follow the Brain's "Telegraph" attribute so each clip's
-- contact key lands when the server's windup ends. Purely cosmetic: hit timing stays on the server.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local EnemyConfig = require(ReplicatedStorage.Shared.Config.EnemyConfig)

-- Enemy attack name -> player clip for each hit of that attack.
local CLIP_FOR = {
	Sweep = { "Light1", "Light2" },
	Slam = { "GroundSlam" },
	Lunge = { "RunAttack" },
}
local REACTION_STATES = { Staggered = true, KnockedDown = true, Dead = true }
local WALK_SPEED, RUN_SPEED = 16, 25
local FADE_ATTACK, FADE_LOCO = 0.1, 0.15
-- Circling/strafing/backing off: how much the walk/run blends in (1 = full). Walk/Run only drive hips and legs now,
-- so the arms always keep the idle guard.
local STRAFE_LOCO_WEIGHT = 1

local EnemyAnimator = {}
local enemies = {}
local AnimationController

local function stopAttack(e, fade)
	if e.attack then
		e.attack:Stop(fade or 0.2)
		e.attack = nil
	end
end

local function setWeight(track, weight)
	if track and math.abs(track.WeightTarget - weight) > 0.02 then
		track:AdjustWeight(math.max(weight, 0.001), FADE_LOCO)
	end
end

-- Time of a clip's "Contact" marker, read from its KeyframeSequence (for clips with no WeaponConfig move entry).
local contactCache = {}
local function contactTime(weaponKey, clip)
	local key = weaponKey .. "." .. clip
	if contactCache[key] == nil then
		contactCache[key] = false
		local folder = ReplicatedStorage.Assets.Animations:FindFirstChild(weaponKey)
		local sequence = folder and folder:FindFirstChild(clip) and folder[clip]:FindFirstChildWhichIsA("KeyframeSequence")
		if sequence then
			for _, keyframe in sequence:GetKeyframes() do
				for _, marker in keyframe:GetMarkers() do
					if marker.Name == "Contact" then contactCache[key] = keyframe.Time end
				end
			end
		end
	end
	return contactCache[key] or nil
end

local function onTelegraph(e)
	local name = e.model:GetAttribute("Telegraph")
	if not name then
		-- Windup over: the swing plays out at authored speed.
		if e.attack then e.attack:AdjustSpeed(1) end
		return
	end
	if name ~= e.attackName then
		e.attackName, e.hit = name, 0
	end
	e.hit += 1
	local clips = CLIP_FOR[name]
	local clip = clips and clips[e.hit]
	local track = clip and e.tracks[clip]
	if not track then return end

	local def = EnemyConfig.Types[e.model:GetAttribute("AI")]
	local hitDef = def and def.Attacks[name] and def.Attacks[name].Hits[e.hit]
	local weapon = WeaponConfig.Weapons[e.weaponKey]
	local move = weapon and weapon.Moves and weapon.Moves[clip]
	local contact = if move then move.Windup else contactTime(e.weaponKey, clip)
	local speed = if hitDef and contact and hitDef.Windup > 0 then contact / hitDef.Windup else 1

	stopAttack(e, FADE_ATTACK)
	track:Play(FADE_ATTACK, 1, math.clamp(speed, 0.25, 3))
	e.attack = track
end

local function loadFor(e)
	for _, track in e.tracks do track:Destroy() end
	e.tracks, e.attack = {}, nil
	e.weaponKey = e.model:GetAttribute("Weapon")
	AnimationController.UpdateGripIK(e.model)
	if not e.weaponKey then return end
	e.tracks = AnimationController.LoadClips(e.animator, e.weaponKey)
	for _, name in { "Idle", "Walk", "Run" } do
		local t = e.tracks[name]
		if t then t:Play(0, if name == "Idle" then 1 else 0.001) end
	end
end

local function add(model)
	if enemies[model] or not model:GetAttribute("AI") then return end
	local humanoid = model:WaitForChild("Humanoid", 5)
	local root = model:WaitForChild("HumanoidRootPart", 5)
	if not (humanoid and root) or not model:IsDescendantOf(workspace) then return end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local e = { model = model, humanoid = humanoid, root = root, animator = animator, tracks = {}, hit = 0 }
	enemies[model] = e
	e.conns = {
		model:GetAttributeChangedSignal("Weapon"):Connect(function() loadFor(e) end),
		model:GetAttributeChangedSignal("Telegraph"):Connect(function() onTelegraph(e) end),
		model:GetAttributeChangedSignal("CombatState"):Connect(function()
			local state = model:GetAttribute("CombatState")
			if state == "Attacking" then
				e.attackName, e.hit = nil, 0
			elseif state == "Dodging" then
				-- Same dodge clips as the player; the Brain sets DodgeDir (Back/Left/Right) before entering Dodging.
				local track = e.tracks["Dodge" .. (model:GetAttribute("DodgeDir") or "Back")]
				if track then
					stopAttack(e, 0.05)
					local speed = track.Length > 0 and track.Length / (EnemyConfig.Dodge.Time + 0.15) or 1
					track:Play(0.05, 1, math.clamp(speed, 0.5, 2))
					e.attack = track
				end
			elseif REACTION_STATES[state] then
				stopAttack(e, 0.08)
			end
		end),
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(workspace) then
				for _, c in e.conns do c:Disconnect() end
				for _, track in e.tracks do track:Destroy() end
				enemies[model] = nil
			end
		end),
	}
	loadFor(e)
end

local function step()
	for _, e in enemies do
		local idle, walk, run = e.tracks.Idle, e.tracks.Walk, e.tracks.Run
		if idle and not idle.IsPlaying then
			if os.clock() >= (e.nextReload or 0) then
				e.nextReload = os.clock() + 1
				loadFor(e)
			end -- a default Animate script or respawn cleared them
		elseif idle then
			local v = e.root.AssemblyLinearVelocity
			local speed = Vector3.new(v.X, 0, v.Z).Magnitude
			local forward = if speed > 0.1 then Vector3.new(v.X, 0, v.Z).Unit:Dot(e.root.CFrame.LookVector) else 1
			local walkW = math.clamp(speed / 4, 0, 1)
				* (STRAFE_LOCO_WEIGHT + (1 - STRAFE_LOCO_WEIGHT) * math.clamp((forward - 0.4) / 0.4, 0, 1))
			local runW = if run then math.clamp((speed - WALK_SPEED) / (RUN_SPEED - WALK_SPEED), 0, 1) else 0
			-- Idle stays at full weight: Walk/Run carry only hips and legs, so the arms and weapon keep Idle's pose.
			setWeight(idle, 1)
			setWeight(walk, walkW * (1 - runW))
			setWeight(run, walkW * runW)
			if walk then walk:AdjustSpeed(math.clamp(speed / WALK_SPEED, 0.5, 1.2)) end
			if run then run:AdjustSpeed(math.clamp(speed / RUN_SPEED, 0.7, 1.3)) end
		end
	end
end

-- Parried: the weapon's Recoil clip (kept out of e.attack so the Staggered stop doesn't cut it). false if none.
function EnemyAnimator.PlayRecoil(model: Model): boolean
	local e = enemies[model]
	local track = e and e.tracks.Recoil
	if not track then return false end
	stopAttack(e, 0.05)
	track:Play(0.05)
	return true
end

function EnemyAnimator.Start(controller)
	AnimationController = controller
	for _, model in CollectionService:GetTagged("Enemy") do task.spawn(add, model) end
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(function(model) task.spawn(add, model) end)
	RunService.PreSimulation:Connect(step)
end

return EnemyAnimator
