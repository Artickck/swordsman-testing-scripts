local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local WeaponConfig = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local MovementConfig = require(ReplicatedStorage.Shared.Config.MovementConfig)

local player = Players.LocalPlayer

-- Real clips: ReplicatedStorage.Assets.Animations.<WeaponKey>.<ClipName> (clip names = WeaponConfig move keys).
-- A clip with an empty AnimationId falls back to the procedural placeholder below.
-- Placeholder: joint offsets layered on the Animator's Transform (local only, not replicated).
-- Joints are AnimationConstraints (avatar joint upgrade). Poses are Euler degrees per joint, per weapon Style.
local function v(x, y, z) return Vector3.new(x, y, z) end

local STYLES = {
	TwoHanded = {
		Rest = { RightShoulder = v(-20, 0, 8), LeftShoulder = v(-15, 0, 35), Waist = Vector3.zero },
		Light1 = {
			Wind = { RightShoulder = v(100, 0, 75), LeftShoulder = v(95, 0, 95), Waist = v(0, -35, 0) },
			Strike = { RightShoulder = v(70, 0, -50), LeftShoulder = v(70, 0, -20), Waist = v(0, 40, 0) },
		},
		Light2 = {
			Wind = { RightShoulder = v(80, 0, -55), LeftShoulder = v(80, 0, -30), Waist = v(0, 40, 0) },
			Strike = { RightShoulder = v(85, 0, 80), LeftShoulder = v(85, 0, 100), Waist = v(0, -40, 0) },
		},
		Light3 = {
			Wind = { RightShoulder = v(170, 0, 15), LeftShoulder = v(160, 0, -20), Waist = v(12, -10, 0) },
			Strike = { RightShoulder = v(35, 0, 0), LeftShoulder = v(35, 0, 15), Waist = v(-25, 5, 0) },
		},
		Heavy = {
			Wind = { RightShoulder = v(195, 0, 0), LeftShoulder = v(185, 0, 15), Waist = v(18, 0, 0) },
			Strike = { RightShoulder = v(15, 0, 0), LeftShoulder = v(15, 0, 25), Waist = v(-35, 0, 0) },
		},
		Charged = {
			Wind = { RightShoulder = v(205, 0, 0), LeftShoulder = v(195, 0, 15), Waist = v(25, -15, 0) },
			Strike = { RightShoulder = v(5, 0, 0), LeftShoulder = v(5, 0, 25), Waist = v(-40, 0, 0) },
		},
		Block = {
			Hold = { RightShoulder = v(55, 0, -20), RightWrist = v(0, 0, 60), LeftShoulder = v(80, 0, 40), LeftElbow = v(40, 0, 0), Waist = v(0, 15, 0) },
		},
	},
	OneHanded = {
		Rest = { RightShoulder = v(-10, 0, 10), LeftShoulder = v(0, 0, -8), Waist = Vector3.zero },
		AirSlash = {
			Wind = { RightShoulder = v(175, 0, 10), LeftShoulder = v(40, 0, -30), Waist = v(15, -10, 0) },
			Strike = { RightShoulder = v(30, 0, 0), LeftShoulder = v(10, 0, -20), Waist = v(-30, 5, 0) },
		},
		WideSlash = {
			Wind = { RightShoulder = v(95, 0, 95), LeftShoulder = v(30, 0, -50), Waist = v(0, -60, 0) },
			Strike = { RightShoulder = v(90, 0, -85), LeftShoulder = v(20, 0, -30), Waist = v(0, 60, 0) },
		},
		Light1 = {
			Wind = { RightShoulder = v(100, 0, 75), Waist = v(0, -30, 0) },
			Strike = { RightShoulder = v(70, 0, -50), Waist = v(0, 35, 0) },
		},
		Light2 = {
			Wind = { RightShoulder = v(80, 0, -55), Waist = v(0, 35, 0) },
			Strike = { RightShoulder = v(85, 0, 80), Waist = v(0, -35, 0) },
		},
		Light3 = {
			Wind = { RightShoulder = v(165, 0, 10), Waist = v(10, -10, 0) },
			Strike = { RightShoulder = v(40, 0, 0), Waist = v(-20, 5, 0) },
		},
		Heavy = {
			Wind = { RightShoulder = v(120, 0, 85), LeftShoulder = v(30, 0, -40), Waist = v(0, -50, 0) },
			Strike = { RightShoulder = v(80, 0, -70), LeftShoulder = v(20, 0, -20), Waist = v(0, 55, 0) },
		},
		Charged = {
			Wind = { RightShoulder = v(60, 0, 30), LeftShoulder = v(40, 0, -30), Waist = v(0, -35, 0) },
			Strike = { RightShoulder = v(90, 0, -5), LeftShoulder = v(10, 0, -20), Waist = v(-10, 25, 0) },
		},
		Block = {
			Hold = { RightShoulder = v(55, 0, -20), RightWrist = v(0, 0, 60), LeftShoulder = v(80, 0, 40), LeftElbow = v(40, 0, 0), Waist = v(0, 15, 0) },
		},
	},
	-- Fists: loose guard at rest; left jab, right cross, left hook, right uppercut (heavy), front kick (R).
	Unarmed = {
		Rest = { RightShoulder = v(45, 0, -15), LeftShoulder = v(50, 0, 15), Waist = v(0, -10, 0) },
		Light1 = {
			Wind = { LeftShoulder = v(55, 0, 15), RightShoulder = v(50, 0, -20), Waist = v(0, 5, 0) },
			Strike = { LeftShoulder = v(92, 0, 5), RightShoulder = v(50, 0, -20), Waist = v(0, -22, 0) },
		},
		Light2 = {
			Wind = { RightShoulder = v(40, 0, -5), LeftShoulder = v(55, 0, 20), Waist = v(0, -20, 0) },
			Strike = { RightShoulder = v(92, 0, -8), LeftShoulder = v(45, 0, 20), Waist = v(0, 32, 0) },
		},
		Light3 = {
			Wind = { LeftShoulder = v(75, 0, -45), RightShoulder = v(50, 0, -20), Waist = v(0, 30, 0) },
			Strike = { LeftShoulder = v(88, 0, 50), RightShoulder = v(50, 0, -20), Waist = v(0, -42, 0) },
		},
		Heavy = {
			Wind = { RightShoulder = v(15, 0, 20), LeftShoulder = v(55, 0, 20), Waist = v(12, 25, 0) },
			Strike = { RightShoulder = v(150, 0, -10), LeftShoulder = v(45, 0, 20), Waist = v(-15, -30, 0) },
		},
		Charged = {
			Wind = { RightShoulder = v(30, 0, 30), LeftShoulder = v(55, 0, 20), Waist = v(0, 40, 0) },
			Strike = { RightShoulder = v(95, 0, -5), LeftShoulder = v(30, 0, 20), Waist = v(-10, -35, 0) },
		},
		RunAttack = {
			Wind = { RightShoulder = v(60, 0, 20), LeftShoulder = v(30, 0, 10), Waist = v(0, 25, 0) },
			Strike = { RightShoulder = v(95, 0, 0), LeftShoulder = v(20, 0, 10), Waist = v(-10, -30, 0) },
		},
		FrontKick = {
			Wind = { RightHip = v(70, 0, 0), RightShoulder = v(40, 0, -10), LeftShoulder = v(55, 0, 15), Waist = v(8, 0, 0) },
			Strike = { RightHip = v(88, 0, 0), RightShoulder = v(20, 0, 10), LeftShoulder = v(55, 0, 15), Waist = v(18, 0, 0) },
		},
		Block = {
			Hold = { RightShoulder = v(100, 0, -35), LeftShoulder = v(100, 0, 35), Waist = v(-5, 0, 0) },
		},
	},
}

local CHARGE_RAISE = 0.25
local HOLD_RAISE = 0.08
local STRIKE_HOLD = 0.35

local FADE_FROM_IDLE, FADE_COMBO, FADE_OUT, FADE_LOCO = 0.12, 0.08, 0.15, 0.12
local MARKERS = { "Contact", "TrailOn", "TrailOff", "Footstep", "Impact" }
local PRIORITY = {
	Idle = Enum.AnimationPriority.Idle,
	Walk = Enum.AnimationPriority.Movement,
	Run = Enum.AnimationPriority.Movement,
	BlockImpact = Enum.AnimationPriority.Action2,
	Parry = Enum.AnimationPriority.Action2,
	GuardBreak = Enum.AnimationPriority.Action3,
	DodgeForward = Enum.AnimationPriority.Action3,
	DodgeBack = Enum.AnimationPriority.Action3,
	DodgeLeft = Enum.AnimationPriority.Action3,
	DodgeRight = Enum.AnimationPriority.Action3,
	IdleFidget1 = Enum.AnimationPriority.Movement, -- over Idle; stopped as soon as the player moves or acts
	IdleFidget2 = Enum.AnimationPriority.Movement,
	Jump = Enum.AnimationPriority.Movement, -- airborne: played by updateAir from the Humanoid state
	Fall = Enum.AnimationPriority.Movement,
	Land = Enum.AnimationPriority.Action, -- hips and legs only
	FlipFront = Enum.AnimationPriority.Action2, -- double-jump flips (MovementController plays them)
	FlipBack = Enum.AnimationPriority.Action2,
	BackHandspring = Enum.AnimationPriority.Action3, -- backward dodge (players)
	Recoil = Enum.AnimationPriority.Action3, -- attacker side of a parry
}
local LOOPED = { Idle = true, Walk = true, Run = true, ChargeHold = true, BlockHold = true, Fall = true }
local HOLD_CLIPS = { Block = { "BlockStart", "BlockHold" } }
local AIRBORNE = { [Enum.HumanoidStateType.Freefall] = true, [Enum.HumanoidStateType.Jumping] = true }

local AnimationController = {}
local character: Model?
local humanoid: Humanoid?
local root: BasePart?
local joints: { [string]: { Joint: AnimationConstraint, Written: CFrame?, Source: CFrame } } = {}
local playing -- { Name, Move, StartedAt, Charge }
local tracks: { [string]: AnimationTrack } = {}
local action: AnimationTrack?
local markerListeners = {}
local nextReload = 0
local dodgeWasOn = false

-- Variation. A combo restarted while a finisher is still in its follow-through uses the chain opener (it flows out
-- of that pose, same Contact time) instead of the plain opener. Standing still for a while plays a random fidget.
local CHAIN = { Light1 = { Clip = "Light1Chain", After = "Light3", Before = 0.7 } } -- Before: fraction of the finisher's length
local FIDGETS = { "IdleFidget1", "IdleFidget2" }
local FIDGET_DELAY = { 6, 10 } -- seconds of standing still, random in this range
local fidget: AnimationTrack? = nil
local lastFidget: string? = nil
local fidgetAt = 0

-- Movement lean: the body tilts into velocity, acceleration and turns, more while sprinting. Degrees.
local LEAN = {
	PerSpeed = 0.28, -- pitch/roll per stud/s of velocity
	SprintExtra = 7, -- extra forward pitch at full sprint
	PerAccel = 0.45, -- per stud/s^2 of (smoothed) acceleration
	AccelMax = 7,
	TurnBank = 0.014, -- roll per (rad/s * stud/s) while turning
	TurnMax = 9,
	MaxPitch = 18,
	MaxRoll = 14,
	Response = 9, -- higher = snappier
	RootShare = 0.6, -- the rest goes to the Waist
	HipCounter = 0.85, -- legs keep most of their own angle so the feet stay under the body
}
local lean = Vector3.zero
local leanFor: { [string]: Vector3 } = {}
local rootOffsets: { [string]: CFrame } = {}
local lastFlatVel = Vector3.zero
local smoothAccel = Vector3.zero
local lastYaw: number? = nil

-- Studio only: a clip slot with no AnimationId but a KeyframeSequence child previews it locally (unpublished).
local previewIds = {}
local function previewAnimation(anim: Animation): Animation?
	local ks = RunService:IsStudio() and anim:FindFirstChildOfClass("KeyframeSequence")
	if not ks then return nil end
	local preview = Instance.new("Animation")
	preview.Name = anim.Name
	previewIds[ks] = previewIds[ks] or game:GetService("KeyframeSequenceProvider"):RegisterKeyframeSequence(ks)
	preview.AnimationId = previewIds[ks]
	return preview
end

-- Loads every clip in Assets.Animations.<weaponKey> onto an animator (published ID, or Studio preview).
function AnimationController.LoadClips(animator: Animator, weaponKey: string?): { [string]: AnimationTrack }
	local loaded = {}
	local folder = ReplicatedStorage.Assets.Animations:FindFirstChild(weaponKey or "")
	if not folder then return loaded end
	for _, anim in folder:GetChildren() do
		local source = anim:IsA("Animation") and (if anim.AnimationId ~= "" then anim else previewAnimation(anim))
		if source then
			local track = animator:LoadAnimation(source)
			track.Priority = PRIORITY[anim.Name] or Enum.AnimationPriority.Action
			track.Looped = LOOPED[anim.Name] == true
			loaded[anim.Name] = track
		end
	end
	return loaded
end

local function loadTracks()
	for _, track in tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(tracks)
	action = nil
	fidget = nil
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then return end
	for name, track in AnimationController.LoadClips(animator, character:GetAttribute("Weapon")) do
		for _, marker in MARKERS do
			track:GetMarkerReachedSignal(marker):Connect(function(param)
				for _, listener in markerListeners do task.spawn(listener, name, marker, param) end
			end)
		end
		tracks[name] = track
	end
	for _, name in { "Idle", "Walk", "Run" } do
		if tracks[name] then tracks[name]:Play(0, if name == "Idle" then 1 else 0.001) end
	end
end

local function setWeight(track: AnimationTrack?, weight: number)
	if track and math.abs(track.WeightTarget - weight) > 0.02 then
		track:AdjustWeight(math.max(weight, 0.001), FADE_LOCO)
	end
end

-- Jump / Fall / Land (Christian, 2026-12-01). Jump plays on takeoff and hands off to the Fall loop as it reaches its
-- last pose (which is Fall's first); walking off a ledge goes straight to Fall. Land (hips and legs only) plays after
-- a real drop, and a double-jump flip still playing on touchdown is cut. All come from the weapon's clip set.
local LAND_MIN_AIR = 0.3 -- seconds airborne before landing plays the knee bend
local airborneAt: number? = nil
local function updateAir(state: Enum.HumanoidStateType)
	local jump, fall, land = tracks.Jump, tracks.Fall, tracks.Land
	if AIRBORNE[state] then
		if not airborneAt then
			airborneAt = os.clock()
			if land and land.IsPlaying then land:Stop(0.05) end
			if state == Enum.HumanoidStateType.Jumping and jump then jump:Play(0.08) end
		end
		local jumping = jump ~= nil and jump.IsPlaying and jump.TimePosition < jump.Length - 0.1
		if fall and not fall.IsPlaying and not jumping then
			fall:Play(if jump and jump.IsPlaying then 0.1 else 0.2)
		end
	elseif airborneAt then
		local airTime = os.clock() - airborneAt
		airborneAt = nil
		if jump and jump.IsPlaying then jump:Stop(0.1) end
		if fall and fall.IsPlaying then fall:Stop(0.12) end
		if action and action.IsPlaying and (action == tracks.FlipFront or action == tracks.FlipBack) then AnimationController.Stop(0.1) end
		if land and airTime >= LAND_MIN_AIR then land:Play(0.04) end
	end
end

local function updateLocomotion()
	local idle, walk, run = tracks.Idle, tracks.Walk, tracks.Run
	if not (idle or walk or run) then return end
	-- The character's Animate script stops and destroys every playing track when it starts; reload if ours were hit.
	if not ((idle or walk or run) :: AnimationTrack).IsPlaying and os.clock() >= nextReload then
		nextReload = os.clock() + 1
		loadTracks()
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local moving = math.min(speed / MovementConfig.WalkSpeed, 1)
	local sprint = if run then math.clamp((speed - MovementConfig.WalkSpeed) / (MovementConfig.SprintSpeed - MovementConfig.WalkSpeed), 0, 1) else 0
	local grounded = if AIRBORNE[humanoid:GetState()] then 0 else 1
	updateAir(humanoid:GetState())
	-- Idle stays at full weight under Walk/Run: their clips carry only the hips and legs (Builder.lockUpper), so the
	-- head, arms and weapon keep Idle's pose while moving. Walk/Run (higher priority) take over the legs by weight.
	setWeight(idle, grounded)
	setWeight(walk, moving * (1 - sprint) * grounded)
	setWeight(run, moving * sprint * grounded)
	if walk then walk:AdjustSpeed(math.clamp(speed / MovementConfig.WalkSpeed, 0.5, 1.3)) end
	if run then run:AdjustSpeed(math.clamp(speed / MovementConfig.SprintSpeed, 0.7, 1.3)) end

	-- Idle fidgets: only while standing still and out of combat; any movement or action cuts them off.
	local now = os.clock()
	local busy = moving > 0.05 or grounded == 0 or (action ~= nil and action.IsPlaying) or playing ~= nil
		or (character:GetAttribute("CombatState") or "Idle") ~= "Idle"
	if busy then
		if fidget then fidget:Stop(0.2) end
		fidget = nil
		fidgetAt = 0
	elseif not (fidget and fidget.IsPlaying) then
		if fidgetAt == 0 then
			fidgetAt = now + FIDGET_DELAY[1] + math.random() * (FIDGET_DELAY[2] - FIDGET_DELAY[1])
		elseif now >= fidgetAt then
			local options = {}
			for _, name in FIDGETS do
				if tracks[name] and name ~= lastFidget then table.insert(options, name) end
			end
			local name = options[math.random(math.max(#options, 1))]
			if name then
				fidget = tracks[name]
				fidget:Play(0.3)
				lastFidget = name
			end
			fidgetAt = 0
		end
	end
end

-- Dodge clip on the frame DodgeController's mover switches on, picked from the dash direction relative to facing.
local function updateDodge()
	local mover = root:FindFirstChild("DodgeVelocity")
	local on = mover ~= nil and mover.Enabled
	if on and not dodgeWasOn then
		local v = mover.PlaneVelocity
		local dir = root.CFrame:VectorToObjectSpace(Vector3.new(v.X, 0, v.Y))
		local name = if math.abs(dir.X) > math.abs(dir.Z)
			then (if dir.X > 0 then "DodgeRight" else "DodgeLeft")
			else (if dir.Z > 0 then "DodgeBack" else "DodgeForward")
		-- Backward dodges flip into a back handspring where the weapon has one (players only; enemies keep DodgeBack).
		if name == "DodgeBack" and tracks.BackHandspring then name = "BackHandspring" end
		if tracks[name] then tracks[name]:Play(0.05) end
	end
	dodgeWasOn = on
end

local function style()
	local weapon = character and WeaponConfig.Weapons[character:GetAttribute("Weapon")]
	return STYLES[weapon and weapon.Style or "TwoHanded"]
end

local function onCharacter(newCharacter: Model)
	character = newCharacter
	table.clear(joints)
	table.clear(tracks)
	table.clear(rootOffsets)
	playing, action = nil, nil
	humanoid = newCharacter:WaitForChild("Humanoid")
	root = newCharacter:WaitForChild("HumanoidRootPart")
	for name, parent in { RightShoulder = "RightUpperArm", LeftShoulder = "LeftUpperArm", Waist = "UpperTorso", RightWrist = "RightHand", LeftElbow = "LeftLowerArm", Root = "LowerTorso", LeftHip = "LeftUpperLeg", RightHip = "RightUpperLeg" } do
		local joint = newCharacter:WaitForChild(parent):WaitForChild(name)
		joints[name] = { Joint = joint, Source = joint.Transform }
	end
	newCharacter:GetAttributeChangedSignal("Weapon"):Connect(function()
		if character == newCharacter then loadTracks() end
	end)
	loadTracks()
end

local function poseAt(set, joint: string): Vector3
	local rest = if tracks.Idle or (action and action.IsPlaying) then Vector3.zero else set.Rest[joint] or Vector3.zero
	local poses = playing and set[playing.Name]
	if not poses then return rest end
	if playing.Hold then
		local a = math.min((os.clock() - playing.StartedAt) / HOLD_RAISE, 1)
		return rest:Lerp(poses.Hold[joint] or rest, 1 - (1 - a) ^ 2)
	end
	local wind = poses.Wind[joint] or rest
	local strike = poses.Strike[joint] or rest
	local t = os.clock() - playing.StartedAt

	if playing.Charge then
		local a = math.min(t / CHARGE_RAISE, 1)
		local shake = math.min(t, 1.2) * 2
		local jitter = Vector3.new(math.noise(t * 25, 1) * shake, 0, math.noise(t * 25, 2) * shake)
		return rest:Lerp(wind, 1 - (1 - a) ^ 3) + jitter
	end

	local move = playing.Move
	local windup, activeEnd = move.Windup, move.Windup + move.Active
	if t < windup then
		local a = t / windup
		return rest:Lerp(wind, 1 - (1 - a) ^ 3)
	elseif t < activeEnd then
		return wind:Lerp(strike, ((t - windup) / move.Active) ^ 2)
	end
	local a = math.clamp((t - activeEnd - move.Recovery * STRIKE_HOLD) / (move.Recovery * (1 - STRIKE_HOLD)), 0, 1)
	return strike:Lerp(rest, a * a * (3 - 2 * a))
end

local function updateLean(dt: number)
	dt = math.max(dt, 1 / 240)
	local v = root.AssemblyLinearVelocity
	local flat = Vector3.new(v.X, 0, v.Z)
	smoothAccel = smoothAccel:Lerp((flat - lastFlatVel) / dt, 1 - math.exp(-8 * dt))
	lastFlatVel = flat
	local _, yaw = root.CFrame:ToOrientation()
	local yawRate = if lastYaw then ((yaw - lastYaw + math.pi) % (2 * math.pi) - math.pi) / dt else 0
	lastYaw = yaw

	local localV = root.CFrame:VectorToObjectSpace(flat)
	local localA = root.CFrame:VectorToObjectSpace(smoothAccel)
	local speed = flat.Magnitude
	local forward = -localV.Z
	local sprint = math.clamp((speed - MovementConfig.WalkSpeed) / (MovementConfig.SprintSpeed - MovementConfig.WalkSpeed), 0, 1)

	local pitch = -(forward * LEAN.PerSpeed + (if forward > 1 then sprint * LEAN.SprintExtra else 0)
		+ math.clamp(-localA.Z * LEAN.PerAccel, -LEAN.AccelMax, LEAN.AccelMax))
	local roll = -(localV.X * LEAN.PerSpeed + math.clamp(localA.X * LEAN.PerAccel, -LEAN.AccelMax, LEAN.AccelMax))
		+ math.clamp(yawRate * speed * LEAN.TurnBank, -LEAN.TurnMax, LEAN.TurnMax)

	local state = humanoid:GetState()
	local mover = root:FindFirstChild("DodgeVelocity")
	local scale = 1
	if (mover and mover.Enabled) or humanoid.Health <= 0 then
		scale = 0 -- dodge clips carry their own tilt
	elseif AIRBORNE[state] then
		scale = 0.4
	elseif action and action.IsPlaying then
		scale = 0.5 -- attacks own the torso; keep a little momentum lean
	end
	local target = Vector3.new(
		math.clamp(pitch, -LEAN.MaxPitch, LEAN.MaxPitch) * scale,
		0,
		math.clamp(roll, -LEAN.MaxRoll, LEAN.MaxRoll) * scale
	)
	lean = lean:Lerp(target, 1 - math.exp(-LEAN.Response * dt))
	local rootLean = lean * LEAN.RootShare
	leanFor.Root = rootLean
	leanFor.Waist = lean * (1 - LEAN.RootShare)
	leanFor.LeftHip = -rootLean * LEAN.HipCounter
	leanFor.RightHip = -rootLean * LEAN.HipCounter
end

local function step(dt: number)
	if not root then return end
	updateLocomotion()
	updateDodge()
	updateLean(dt or 1 / 60)
	if playing and not playing.Charge and not playing.Hold and os.clock() - playing.StartedAt >= playing.Move.Windup + playing.Move.Active + playing.Move.Recovery then
		playing = nil
	end
	local set = style()
	for name, entry in joints do
		local transform = entry.Joint.Transform
		if not (entry.Written and transform:FuzzyEq(entry.Written, 1e-3)) then
			entry.Source = transform
		end
		local p = poseAt(set, name) + (leanFor[name] or Vector3.zero)
		if p.Magnitude < 1e-3 then
			-- Nothing to layer: leave the joint to the Animator / IKControl (re-writing would feed IK back in).
			entry.Written = nil
			continue
		end
		entry.Written = CFrame.Angles(math.rad(p.X), math.rad(p.Y), math.rad(p.Z)) * entry.Source
		if name == "Root" then
			for _, offset in rootOffsets do
				entry.Written = offset * entry.Written
			end
		end
		entry.Joint.Transform = entry.Written
	end
end

-- Plays a clip from the equipped weapon's folder. Returns false when that clip has no AnimationId yet.
function AnimationController.Play(name: string, fadeTime: number?): boolean
	local chain = CHAIN[name]
	if chain and tracks[chain.Clip] and action and action == tracks[chain.After] and action.IsPlaying
		and action.TimePosition < action.Length * chain.Before then
		name = chain.Clip
	end
	local track = tracks[name]
	if not track then return false end
	local fade = fadeTime or if action and action.IsPlaying then FADE_COMBO else FADE_FROM_IDLE
	if action and action ~= track then action:Stop(fade) end
	track:Play(fade)
	action = track
	playing = nil
	return true
end

function AnimationController.Stop(fadeTime: number?)
	playing = nil
	if action then
		action:Stop(fadeTime or FADE_OUT)
		action = nil
	end
end

function AnimationController.HasClip(name: string): boolean
	return tracks[name] ~= nil
end

-- Extra offset on the local character's Root joint (e.g. reaction lean); this controller is its only writer. nil removes it.
function AnimationController.SetRootOffset(key: string, offset: CFrame?)
	rootOffsets[key] = offset
end

-- listener(clipName, markerName, param) for Contact/TrailOn/TrailOff/Footstep/Impact markers (VFX, sound).
function AnimationController.OnMarker(listener)
	table.insert(markerListeners, listener)
end

-- Plays intro then loops: intro clip (if any) chains into the loop clip; returns false if neither exists.
local function playChain(intro: string, loop: string): boolean
	if AnimationController.Play(intro) then
		local started = action
		if tracks[loop] then
			started.Stopped:Once(function()
				if action == started then AnimationController.Play(loop, FADE_COMBO) end
			end)
		end
		return true
	end
	return AnimationController.Play(loop)
end

function AnimationController.PlayPlaceholder(name: string, move)
	if AnimationController.Play(name) then return end
	playing = { Name = name, Move = move, StartedAt = os.clock() }
end

function AnimationController.PlayPlaceholderCharge()
	if playChain("ChargeStart", "ChargeHold") then return end
	playing = { Name = "Charged", StartedAt = os.clock(), Charge = true }
end

-- Ease into a style's Hold pose and keep it until stopped (block).
function AnimationController.PlayPlaceholderHold(name: string)
	local clips = HOLD_CLIPS[name]
	if clips and playChain(clips[1], clips[2]) then return end
	playing = { Name = name, StartedAt = os.clock(), Hold = true }
end

function AnimationController.StopPlaceholder()
	AnimationController.Stop()
end

-- Defender-side block/parry clips. After a one-shot reaction, return to BlockHold while still Blocking.
local function playReaction(name: string)
	if not AnimationController.Play(name, 0.05) then return end
	local reaction = action
	reaction.Stopped:Once(function()
		if action == reaction and character:GetAttribute("CombatState") == "Blocking" then
			AnimationController.Play("BlockHold", FADE_COMBO)
		end
	end)
end

local ParryRecoil = require(script.ParryRecoil)
local EnemyAnimator = require(script.EnemyAnimator)

-- Attacker side of a parry: the weapon's Recoil clip, played outside the action slot so the Staggered state's cancel
-- (CombatController -> StopPlaceholder) doesn't cut it. Other players' recoils replicate from their own client.
local function playRecoil(): boolean
	local track = tracks.Recoil
	if not track then return false end
	if action and action ~= track then action:Stop(0.05) end
	action = nil
	playing = nil
	track:Play(0.05)
	return true
end

local function onCombatEvent(event: string, attacker: Model?, target: Model?, info)
	-- Attacker side of a parry, for every character this client sees. The procedural ParryRecoil is the fallback
	-- for a rig with no Recoil clip (off while BlockConfig.Recoil.Enabled is false).
	if event == "Parry" and attacker and type(info) == "table" then
		local played = if attacker == character then playRecoil()
			elseif attacker:GetAttribute("AI") then EnemyAnimator.PlayRecoil(attacker)
			else attacker:FindFirstChildOfClass("Humanoid") ~= nil -- another player: their client plays it
		if not played then ParryRecoil.Play(attacker, info.Perfect == true) end
	end
	if not character or target ~= character or type(info) ~= "table" then return end
	if event == "Parry" then
		playReaction("Parry")
	elseif event == "Hit" and info.GuardBroken then
		playReaction("GuardBreak")
	elseif event == "Hit" and info.Blocked then
		playReaction("BlockImpact")
	end
end

function AnimationController.Init(controllers) end

-- Two-handed weapons: clips are authored on a reference body, so on avatars with other proportions the left hand
-- would miss the grip. Every frame (after the Animator and the lean layer) a two-bone solve pins the left hand to the
-- handle below the right hand, keeping the clip's elbow direction. Works on any R15 rig (players and enemies).
local TWO_HAND_GAP = 0.85 -- studs between the hands along the handle (matches the clip authoring)
local CLIP_GRIP = CFrame.new(0, -0.55, 0) -- WeaponGrip transform the clips hold
local GRIP_CHAIN = {
	Root = "LowerTorso", Waist = "UpperTorso",
	RightShoulder = "RightUpperArm", RightElbow = "RightLowerArm", RightWrist = "RightHand",
	LeftShoulder = "LeftUpperArm", LeftElbow = "LeftLowerArm", LeftWrist = "LeftHand",
}
local gripRigs: { [Model]: { Joints: { [string]: any }, Grip: Motor6D, LeftFromHandle: CFrame, Humanoid: Humanoid } } = {}

local function jointFrames(j): (CFrame, CFrame)
	if j:IsA("Motor6D") then return j.C0, j.C1 end
	return j.Attachment0.CFrame, j.Attachment1.CFrame
end

local function childOf(parent: CFrame, j): CFrame
	local c0, c1 = jointFrames(j)
	return parent * c0 * j.Transform * c1:Inverse()
end

local function rotateAbout(point: Vector3, from: Vector3, to: Vector3, cf: CFrame): CFrame
	local axis = from:Cross(to)
	if axis.Magnitude < 1e-6 then return cf end
	local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
	return CFrame.new(point) * CFrame.fromAxisAngle(axis.Unit, angle) * CFrame.new(-point) * cf
end

local function solveArm(upper: CFrame, shoulder, elbowJ, wrist, goal: CFrame, weight: number)
	local s0, s1 = jointFrames(shoulder)
	local e0, e1 = jointFrames(elbowJ)
	local w0, w1 = jointFrames(wrist)
	local arm = childOf(upper, shoulder)
	local fore = childOf(arm, elbowJ)
	local S, E, W = (upper * s0).Position, (arm * e0).Position, (fore * w0).Position
	local T = (goal * w1).Position
	local l1, l2 = (E - S).Magnitude, (W - E).Magnitude
	local toT = T - S
	if toT.Magnitude < 1e-4 then return end
	local dir = toT.Unit
	local d = math.clamp(toT.Magnitude, math.abs(l1 - l2) + 1e-3, (l1 + l2) * 0.999)
	-- Bend in the plane the clip already bends in (its elbow direction), so the arm keeps the authored look.
	local pole = (E - S) - dir * (E - S):Dot(dir)
	if pole.Magnitude < 1e-3 then
		pole = -upper.UpVector - dir * (-upper.UpVector):Dot(dir)
	end
	pole = pole.Unit
	local a = (l1 * l1 + d * d - l2 * l2) / (2 * d)
	local elbow = S + dir * a + pole * math.sqrt(math.max(l1 * l1 - a * a, 0))
	local newArm = if l1 > 0.2 then rotateAbout(S, (E - S).Unit, (elbow - S).Unit, arm) else arm
	local foreTmp = childOf(newArm, elbowJ)
	local E2 = (newArm * e0).Position
	local wristTmp = (foreTmp * w0).Position
	if l1 <= 0.2 then
		-- Stubby upper arm (blocky avatars): the shoulder does all the aiming.
		newArm = rotateAbout(S, (wristTmp - S).Unit, dir, newArm)
		foreTmp = childOf(newArm, elbowJ)
	else
		foreTmp = rotateAbout(E2, (wristTmp - E2).Unit, (S + dir * d - E2).Unit, foreTmp)
	end
	shoulder.Transform = shoulder.Transform:Lerp(((upper * s0):Inverse() * newArm * s1).Rotation, weight)
	elbowJ.Transform = elbowJ.Transform:Lerp(((newArm * e0):Inverse() * foreTmp * e1).Rotation, weight)
	wrist.Transform = wrist.Transform:Lerp(((foreTmp * w0):Inverse() * goal * w1).Rotation, weight)
end

-- Clips where the left hand lets go of a two-handed weapon (the greatsword rests at the hip in one hand).
local GRIP_FREE = {
	Idle = true, IdleFidget1 = true, IdleFidget2 = true, Walk = true, Run = true,
	DodgeForward = true, DodgeBack = true, DodgeLeft = true, DodgeRight = true,
	-- Greatsword block (Christian, 2026-12-01): the left palm braces the flat of the blade instead of the grip.
	BlockStart = true, BlockHold = true, BlockImpact = true,
	Jump = true, Fall = true, Land = true, FlipFront = true, FlipBack = true, BackHandspring = true,
}

-- How much the left hand should be on the grip right now: walks the playing tracks from the highest priority down
-- (Core counts as lowest) and takes the share of visible weight that comes from clips that hold the grip.
local function gripWeight(animator: Animator?): number
	if not animator then return 1 end
	local levels = {}
	for _, t in animator:GetPlayingAnimationTracks() do
		local w = t.WeightCurrent
		if w > 1e-3 then
			local p = if t.Priority == Enum.AnimationPriority.Core then -1 else t.Priority.Value
			local l = levels[p] or { 0, 0 }
			l[1] += w
			if not GRIP_FREE[t.Name] then l[2] += w end
			levels[p] = l
		end
	end
	local order = {}
	for p in levels do table.insert(order, p) end
	table.sort(order, function(a, b) return a > b end)
	local remaining, grip = 1, 0
	for _, p in order do
		local total, held = levels[p][1], levels[p][2]
		local share = math.min(total, 1)
		grip += remaining * share * held / total
		remaining *= 1 - share
		if remaining < 1e-3 then break end
	end
	return grip + remaining
end

local function armReach(shoulder, elbowJ, wrist): number
	local _, s1 = jointFrames(shoulder)
	local e0, e1 = jointFrames(elbowJ)
	local w0 = jointFrames(wrist)
	return (e0.Position - s1.Position).Magnitude + (w0.Position - e1.Position).Magnitude
end

local MAX_POMMEL_SWING = math.rad(100) -- wide, short-armed avatars need a big swing on extended poses (Spin)

local GRIP_SMOOTH = 0.07 -- seconds: the out-of-reach correction eases in/out instead of jumping
local function solveGrip(rig, weight: number, dt: number)
	local J = rig.Joints
	local lower = childOf(CFrame.identity, J.Root) -- root-part space
	local upper = childOf(lower, J.Waist)
	local rightHand = childOf(childOf(childOf(upper, J.RightShoulder), J.RightElbow), J.RightWrist)
	local handInHandle = (select(1, jointFrames(rig.Grip)) * rig.Grip.Transform * select(2, jointFrames(rig.Grip)):Inverse()):Inverse()
	local handle = childOf(rightHand, rig.Grip)
	local animatedHandle = handle
	local leftFrom = rig.LeftFromHandle
	local SL = (upper * select(1, jointFrames(J.LeftShoulder))).Position
	local SR = (upper * select(1, jointFrames(J.RightShoulder))).Position
	local wL = select(2, jointFrames(J.LeftWrist))
	local wR = select(2, jointFrames(J.RightWrist))
	local reachL = armReach(J.LeftShoulder, J.LeftElbow, J.LeftWrist) * 0.97
	local reachR = armReach(J.RightShoulder, J.RightElbow, J.RightWrist) * 0.99
	local function leftWrist(h) return (h * leftFrom * wL).Position end
	local function rightWrist(h) return (h * handInHandle * wR).Position end
	if (leftWrist(handle) - SL).Magnitude > reachL then
		-- Out of reach on this body: first swing the pommel across toward the left shoulder (pivoting in the right
		-- hand), then slide the whole weapon over as far as the right arm allows.
		local pivot = rightWrist(handle)
		local from, to = leftWrist(handle) - pivot, SL - pivot
		local axis = from:Cross(to)
		if axis.Magnitude > 1e-6 then
			axis = axis.Unit
			local function swung(angle) return CFrame.new(pivot) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-pivot) * handle end
			local hi = math.min(math.acos(math.clamp(from.Unit:Dot(to.Unit), -1, 1)), MAX_POMMEL_SWING)
			if (leftWrist(swung(hi)) - SL).Magnitude <= reachL then
				local lo = 0
				for _ = 1, 10 do
					local mid = (lo + hi) / 2
					if (leftWrist(swung(mid)) - SL).Magnitude <= reachL then hi = mid else lo = mid end
				end
			end
			handle = swung(hi)
		end
		local short = (leftWrist(handle) - SL).Magnitude - reachL
		if short > 0 then
			local shift = (SL - leftWrist(handle)).Unit * short
			for _ = 1, 8 do
				if (rightWrist(handle + shift) - SR).Magnitude <= reachR then break end
				shift *= 0.7
			end
			handle += shift
		end
	end
	-- Ease the correction (expressed in the chest's frame) so it never pops between frames.
	local target = upper:Inverse() * handle * animatedHandle:Inverse() * upper
	rig.Delta = (rig.Delta or CFrame.identity):Lerp(target, 1 - math.exp(-dt / GRIP_SMOOTH))
	handle = upper * rig.Delta * upper:Inverse() * animatedHandle
	if not rig.Delta:FuzzyEq(CFrame.identity, 1e-3) then
		solveArm(upper, J.RightShoulder, J.RightElbow, J.RightWrist, handle * handInHandle, weight)
	end
	solveArm(upper, J.LeftShoulder, J.LeftElbow, J.LeftWrist, handle * leftFrom, weight)
end

local function updateGrips(dt: number)
	for model, rig in gripRigs do
		if not model.Parent or not rig.Grip.Parent or not rig.Grip.Part1 then
			gripRigs[model] = nil
		elseif rig.Humanoid.Health > 0 then
			local weight = gripWeight(rig.Humanoid:FindFirstChildOfClass("Animator"))
			if weight > 0.01 then solveGrip(rig, weight, dt) else rig.Delta = nil end
		end
	end
end

function AnimationController.UpdateGripIK(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	local old = humanoid:FindFirstChild("LeftGripIK")
	if old then old:Destroy() end -- the built-in IKControl threw the arm upward on upgraded avatar joints
	local weapon = WeaponConfig.Weapons[model:GetAttribute("Weapon") or ""]
	local rightHand = model:FindFirstChild("RightHand")
	local grip = rightHand and rightHand:FindFirstChild("WeaponGrip")
	local joints = {}
	for name, part in GRIP_CHAIN do
		local p = model:FindFirstChild(part)
		joints[name] = p and p:FindFirstChild(name)
		if not joints[name] then joints = nil break end
	end
	if not (weapon and weapon.Style == "TwoHanded" and grip and grip:IsA("Motor6D") and grip.Part1 and joints) then
		gripRigs[model] = nil
		return
	end
	gripRigs[model] = {
		Joints = joints,
		Grip = grip,
		Humanoid = humanoid,
		LeftFromHandle = CFrame.new(0, -TWO_HAND_GAP, 0) * (grip.C0 * CLIP_GRIP * grip.C1:Inverse()):Inverse(),
	}
end

-- Every character (own, other players) gets the grip IK refreshed when its weapon changes.
local function watchGrip(model: Model)
	local function refresh()
		AnimationController.UpdateGripIK(model)
		task.delay(0.5, AnimationController.UpdateGripIK, model) -- the grip motor can replicate just after the attribute
	end
	model:GetAttributeChangedSignal("Weapon"):Connect(refresh)
	model.DescendantAdded:Connect(function(d)
		if d.Name == "WeaponGrip" then task.defer(AnimationController.UpdateGripIK, model) end
	end)
	refresh()
end

function AnimationController.Start()
	local function onPlayer(p: Player)
		p.CharacterAdded:Connect(watchGrip)
		if p.Character then task.spawn(watchGrip, p.Character) end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do onPlayer(p) end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	RunService.PreSimulation:Connect(function(dt)
		step(dt)
		updateGrips(dt) -- after the lean layer, so the solve sees the final torso
	end)
	Net.Event.OnClientEvent:Connect(onCombatEvent)
	require(script.EnemyAnimator).Start(AnimationController)
end

return AnimationController
