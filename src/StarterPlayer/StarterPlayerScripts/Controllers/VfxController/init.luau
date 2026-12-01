local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local DodgeConfig = require(ReplicatedStorage.Shared.Config.DodgeConfig)
local EnemyConfig = require(ReplicatedStorage.Shared.Config.EnemyConfig)
local BlockConfig = require(ReplicatedStorage.Shared.Config.BlockConfig)
local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)
local Net = require(ReplicatedStorage.Shared.Net)

local Effects = require(script.Effects)
local HitStop = require(script.HitStop)
local CameraShake = require(script.CameraShake)
local Trails = require(script.Trails)
local Audio = require(script.Audio)
local Footsteps = require(script.Footsteps)
local Parry = require(script.Parry)

local player = Players.LocalPlayer

local VfxController = {}

-- Debug highlights (i-frames, enemy telegraphs) only show while the admin panel's Debug view is on.
local DEBUG_TELEGRAPH_COLOR = Color3.fromRGB(255, 230, 60)

local function debugView(): boolean
	return workspace:GetAttribute("DebugView") == true
end

local function trackIFrames(character: Model)
	local highlight = Instance.new("Highlight")
	highlight.Name = "IFrameHighlight"
	highlight.FillColor = DodgeConfig.IFrameHighlightColor
	highlight.OutlineColor = DodgeConfig.IFrameHighlightColor
	highlight.FillTransparency = 0.75
	highlight.OutlineTransparency = 0.2
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = character

	local connection
	connection = RunService.Heartbeat:Connect(function()
		if not highlight.Parent then
			connection:Disconnect()
			return
		end
		highlight.Enabled = debugView() and (character:GetAttribute("IFramesUntil") or 0) > workspace:GetServerTimeNow()
	end)
end

-- Placeholder enemy telegraph: flashes a Highlight in the attack's TelegraphColor while the server's "Telegraph" attribute is set.
local telegraphTween = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function trackTelegraph(enemy: Model)
	local def = EnemyConfig.Types[enemy:GetAttribute("AI")]
	if not def then return end
	local highlight = Instance.new("Highlight")
	highlight.Name = "TelegraphHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.OutlineTransparency = 0
	highlight.Enabled = false
	highlight.Parent = enemy

	enemy:GetAttributeChangedSignal("Telegraph"):Connect(function()
		local attack = def.Attacks[enemy:GetAttribute("Telegraph")]
		highlight.Enabled = attack ~= nil and debugView()
		if attack then
			highlight.FillColor = DEBUG_TELEGRAPH_COLOR
			highlight.OutlineColor = DEBUG_TELEGRAPH_COLOR
			highlight.FillTransparency = 0.9
			TweenService:Create(highlight, telegraphTween, { FillTransparency = 0.35 }):Play()
		end
	end)
end

-- Unblockable windup: red highlight, light and embers on the enemy's weapon, ramping up until the swing.
local function trackWeaponGlow(enemy: Model)
	local glow = Config.WeaponGlow
	local running = 0
	local function lerp(range, t) return range[1] + (range[2] - range[1]) * t end
	enemy:GetAttributeChangedSignal("WeaponGlow"):Connect(function()
		local color = enemy:GetAttribute("WeaponGlow")
		local weapon = enemy:FindFirstChild("Weapon")
		local blade = weapon and weapon:FindFirstChild("Blade")
		if not color or not blade then return end
		running += 1
		local id = running
		local duration = math.max(enemy:GetAttribute("WeaponGlowTime") or 0.5, 0.05)
		local highlight = Instance.new("Highlight")
		highlight.FillColor, highlight.OutlineColor = color, color
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = weapon
		highlight.Parent = weapon
		local light = Instance.new("PointLight")
		light.Color, light.Shadows = color, false
		light.Parent = blade
		local embers = Instance.new("ParticleEmitter")
		embers.Color = ColorSequence.new(color, Color3.new(1, 0.6, 0.3))
		embers.LightEmission = 1
		embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
		embers.Transparency = NumberSequence.new(0.1, 1)
		embers.Lifetime = NumberRange.new(0.3, 0.6)
		embers.Speed = NumberRange.new(1, 3)
		embers.SpreadAngle = Vector2.new(180, 180)
		embers.Acceleration = Vector3.new(0, 4, 0)
		embers.Parent = blade
		local start = os.clock()
		local connection
		connection = RunService.Heartbeat:Connect(function()
			local on = id == running and enemy:GetAttribute("WeaponGlow") ~= nil and enemy.Parent ~= nil
			if on then
				local t = math.clamp((os.clock() - start) / duration, 0, 1) ^ glow.Ease
				highlight.FillTransparency = lerp(glow.FillTransparency, t)
				highlight.OutlineTransparency = lerp(glow.OutlineTransparency, t)
				light.Brightness, light.Range = lerp(glow.LightBrightness, t), lerp(glow.LightRange, t)
				embers.Rate = lerp(glow.EmberRate, t)
				return
			end
			connection:Disconnect()
			embers.Enabled = false
			local fade = TweenInfo.new(glow.FadeOut)
			TweenService:Create(highlight, fade, { FillTransparency = 1, OutlineTransparency = 1 }):Play()
			TweenService:Create(light, fade, { Brightness = 0 }):Play()
			task.delay(glow.FadeOut + 0.6, function()
				highlight:Destroy()
				light:Destroy()
				embers:Destroy()
			end)
		end)
	end)
end

-- Block/parry sparks at the blade contact point: the defender's blade point nearest the attacker's weapon
-- (a shield-bearer's shield board instead of its blade).
local function contactPoint(attacker: Model, defender: Model, fallback: Vector3?): Vector3?
	local blade = defender:FindFirstChild("Shield") and defender.Shield:FindFirstChild("Board")
		or defender:FindFirstChild("Weapon") and defender.Weapon:FindFirstChild("Blade")
	local source = attacker:FindFirstChild("Weapon") and attacker.Weapon:FindFirstChild("Blade") or attacker:FindFirstChild("HumanoidRootPart")
	if not blade or not source then return fallback end
	local rel = blade.CFrame:PointToObjectSpace(source.Position)
	local half = blade.Size / 2
	return blade.CFrame:PointToWorldSpace(Vector3.new(
		math.clamp(rel.X, -half.X, half.X),
		math.clamp(rel.Y, -half.Y, half.Y),
		math.clamp(rel.Z, -half.Z, half.Z)
	))
end

local function clash(attacker: Model, target: Model, info, color: Color3, count: number, speed: number, light: number, sound, shake, stop: number)
	local point = contactPoint(attacker, target, info.Position)
	if point then
		Effects.Spark(point, color, count, speed, light)
		Audio.Play(sound, point)
		CameraShake.AddAt(shake, 1, point, attacker == player.Character or target == player.Character)
	end
	HitStop.Apply({ attacker, target }, stop)
end

local function onHit(attacker: Model?, target: Model?, info)
	local weapon = Config.Weapons[info.Weapon] or Config.Weapons.Default
	local reaction = Config.Reactions[info.Reaction] or Config.Reactions.Default
	local move = Config.MoveScale[info.Attack] or 1
	local killed = info.Killed == true
	local killScale = if killed then Config.KilledScale else 1
	local heavy = Config.Sounds.HeavyReactions[info.Reaction]

	Effects.Hit(info.Position, info.Direction, weapon.Scale * reaction.Scale * killScale, killed)
	local weight = if heavy then "Heavy" else "Light"
	Audio.Play(Config.Sounds.HitFlesh[weight], info.Position, Config.Sounds.WeaponPitch[info.Weapon])
	if not Config.Sounds.NoMetalWeapons[info.Weapon] then
		Audio.Play(Config.Sounds.HitMetal[weight], info.Position, Config.Sounds.WeaponPitch[info.Weapon])
	end
	if killed or not Config.Sounds.BloodOnKillOnly then
		Audio.Play(Config.Sounds.HitBlood[if killed then "Heavy" else weight], info.Position)
	end
	if killed then Effects.Blood(info.Position, info.Direction, weapon.Scale) end
	HitStop.Apply({ attacker, target }, (reaction.HitStop + (if killed then Config.KilledHitStopBonus else 0)) * weapon.HitStopScale * move)
	CameraShake.AddAt(Config.Shake.Hit[info.Reaction] or Config.Shake.Hit.Default, weapon.ShakeScale * move * killScale,
		info.Position, attacker == player.Character or target == player.Character)
end

local function onCombatEvent(name: string, attacker: Model, target: Model, info)
	if type(info) ~= "table" then return end
	if name == "Parry" then
		local point = contactPoint(attacker, target, info.Position)
		if point then Parry.Play(attacker, target, info, point) end
	elseif name == "Hit" and info.Blocked then
		clash(attacker, target, info, BlockConfig.BlockColor, 12, 25, 2, Config.Sounds.Block, Config.Shake.Blocked, Config.HitStop.Blocked)
		local point = contactPoint(attacker, target, info.Position)
		if point then Audio.Play(Config.Sounds.BlockMetal, point) end
	elseif name == "Hit" and info.Position then
		onHit(attacker, target, info)
	end
end

-- Clip markers (any character this client animates or sees animated): trails, swing whoosh, ground impacts, dodge dust.
local DODGES = { DodgeLeft = true, DodgeRight = true, DodgeForward = true, DodgeBack = true }
local hooked = setmetatable({}, { __mode = "k" })
local trailOwner = setmetatable({}, { __mode = "k" })

local function feet(model: Model): Vector3?
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return root and humanoid and root.Position - Vector3.new(0, root.Size.Y / 2 + humanoid.HipHeight, 0)
end

local function onImpact(model: Model, clip: string)
	local key = model:GetAttribute("Weapon")
	local clips = Config.GroundSlam.Clips[key]
	local clipScale = clips and clips[clip]
	if not clipScale or not Config.Enabled.GroundSlam then return end
	local blade = model:FindFirstChild("Weapon") and model.Weapon:FindFirstChild("Blade")
	local tip = blade and blade:FindFirstChild("TipAttachment")
	local root = model:FindFirstChild("HumanoidRootPart")
	local origin = if tip then tip.WorldPosition elseif root then root.Position + root.CFrame.LookVector * 3 else nil
	if not origin then return end
	local weapon = Config.Weapons[key] or Config.Weapons.Default
	local full = clip == Config.GroundSlam.FullClip
	local position = Effects.GroundSlam(origin, clipScale * weapon.SlamScale, full)
	if not position then return end
	local mine = model == player.Character
	local pitch = Config.Sounds.WeaponPitch[key]
	if full then
		CameraShake.AddAt(Config.Shake.Slam, weapon.ShakeScale, position, mine)
		Audio.Play(Config.Sounds.Slam, position, pitch)
		Audio.Play(Config.Sounds.SlamRubble, position)
	else
		CameraShake.AddAt(Config.Shake.GroundImpact, weapon.ShakeScale * clipScale, position, mine)
		Audio.Play(Config.Sounds.GroundImpact, position, pitch)
	end
end

local function onTrack(model: Model, track: AnimationTrack)
	local clip = track.Animation and track.Animation.Name
	if DODGES[clip] then
		local position = feet(model)
		if position then
			if Config.Enabled.DodgeDust then Effects.Dust(position, Config.Dust.DodgeCount, Config.Dust.DodgeSize) end
			Audio.Play(Config.Sounds.Dodge, position)
			Audio.Play(Config.Sounds.DodgeScuff, position)
		end
	end
	if hooked[track] or track.Looped then return end
	hooked[track] = true
	local function trailOff()
		if trailOwner[model] == track then
			trailOwner[model] = nil
			Trails.Set(model, false)
		end
	end
	track:GetMarkerReachedSignal("TrailOn"):Connect(function()
		trailOwner[model] = track
		Trails.Set(model, true)
		local root = model:FindFirstChild("HumanoidRootPart")
		if root then Audio.Play(Config.Sounds.Swing[model:GetAttribute("Weapon")], root.Position) end
	end)
	track:GetMarkerReachedSignal("TrailOff"):Connect(trailOff)
	track.Stopped:Connect(trailOff)
	track:GetMarkerReachedSignal("Impact"):Connect(function() onImpact(model, clip) end)
end

local function watch(model: Model)
	local humanoid = model:WaitForChild("Humanoid", 10)
	local animator = humanoid and humanoid:WaitForChild("Animator", 10)
	if animator then
		animator.AnimationPlayed:Connect(function(track) onTrack(model, track) end)
	end
	if not humanoid then return end
	local isPlayer = Players:GetPlayerFromCharacter(model) ~= nil
	Footsteps.Watch(model, humanoid, isPlayer)
	if isPlayer then
		humanoid.StateChanged:Connect(function(_, new)
			if new ~= Enum.HumanoidStateType.Jumping then return end
			local position = feet(model)
			if position then
				Audio.Play(Config.Sounds.Jump, position)
				Audio.Play(Config.Sounds.JumpScuff, position)
			end
		end)
	end
end

-- Landing dust for the local character after a fast fall.
local fallRoot: BasePart?
local peakFall = 0

local function trackLanding(character: Model)
	local humanoid = character:WaitForChild("Humanoid")
	fallRoot = character:WaitForChild("HumanoidRootPart")
	peakFall = 0
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed then
			if peakFall >= Config.Dust.LandingMinFallSpeed and Config.Enabled.LandingDust then
				local position = feet(character)
				if position then Effects.Dust(position, Config.Dust.LandingCount, Config.Dust.LandingSize) end
			end
			peakFall = 0
		elseif new == Enum.HumanoidStateType.Jumping then
			peakFall = 0
		end
	end)
end

local function onCharacter(character: Model)
	task.spawn(watch, character)
	if character == player.Character then task.spawn(trackLanding, character) end
end

local function onPlayer(other: Player)
	other.CharacterAdded:Connect(onCharacter)
	if other.Character then onCharacter(other.Character) end
end

function VfxController.Init(controllers) end

function VfxController.Start()
	Net.Event.OnClientEvent:Connect(onCombatEvent)
	task.spawn(Audio.Preload)
	Players.PlayerAdded:Connect(onPlayer)
	for _, other in Players:GetPlayers() do onPlayer(other) end
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(function(enemy)
		task.spawn(watch, enemy)
		trackWeaponGlow(enemy)
	end)
	for _, enemy in CollectionService:GetTagged("Enemy") do
		task.spawn(watch, enemy)
		trackWeaponGlow(enemy)
	end
	RunService.Heartbeat:Connect(function()
		if fallRoot and fallRoot.Parent then
			peakFall = math.max(peakFall, -fallRoot.AssemblyLinearVelocity.Y)
		end
	end)
	if DodgeConfig.DebugIFrameHighlight then
		player.CharacterAdded:Connect(trackIFrames)
		if player.Character then trackIFrames(player.Character) end
	end
	if EnemyConfig.TelegraphDebug then
		CollectionService:GetInstanceAddedSignal("Enemy"):Connect(trackTelegraph)
		for _, enemy in CollectionService:GetTagged("Enemy") do trackTelegraph(enemy) end
	end
end

return VfxController
