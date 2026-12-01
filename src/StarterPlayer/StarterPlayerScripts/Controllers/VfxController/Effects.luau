-- Pooled particle bursts, debris and shockwaves. Every emitter has Rate 0 and only fires through Emit().
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)
local Pool = require(script.Parent.Pool)

local Effects = {}
local camera = workspace.CurrentCamera
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FLASH = TweenInfo.new(0.25)
local Slam = Config.GroundSlam

local function kp(t, v) return NumberSequenceKeypoint.new(t, v) end
local function grow(size: number) return NumberSequence.new({ kp(0, size * 0.4), kp(1, size) }) end
local function rand(range) return range[1] + math.random() * (range[2] - range[1]) end

local function emitterRing(setup: (ParticleEmitter) -> (), light: boolean?)
	return Pool.Ring(Config.Caps.EmittersPerKind, function()
		local part = Pool.Anchor()
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Emitter"
		emitter.Rate = 0
		setup(emitter)
		emitter.Parent = part
		if light then
			local flash = Instance.new("PointLight")
			flash.Brightness = 0
			flash.Parent = part
		end
		return part
	end)
end

local function smoky(e: ParticleEmitter)
	e.Texture = SMOKE
	e.LightInfluence = 1
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-60, 60)
end

local sparks = emitterRing(function(e)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 3
	e.Transparency = NumberSequence.new(0, 1)
	e.Lifetime = NumberRange.new(0.15, 0.4)
	e.Drag = 6
	e.Acceleration = Vector3.new(0, -30, 0)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Squash = NumberSequence.new(-1.5)
	e.EmissionDirection = Enum.NormalId.Front
end, true)

local dust = emitterRing(function(e)
	smoky(e)
	e.Transparency = NumberSequence.new({ kp(0, 0.45), kp(1, 1) })
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Drag = 5
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 3, 0)
end)

local dirt = emitterRing(function(e)
	smoky(e)
	e.Transparency = NumberSequence.new({ kp(0, 0), kp(0.7, 0.2), kp(1, 1) })
	e.Lifetime = NumberRange.new(0.6, 1.1)
	e.Drag = 1
	e.SpreadAngle = Vector2.new(40, 40)
	e.Acceleration = Vector3.new(0, -90, 0)
	e.EmissionDirection = Enum.NormalId.Top
end)

local smoke = emitterRing(function(e)
	smoky(e)
	e.Transparency = NumberSequence.new({ kp(0, 0.3), kp(1, 1) })
	e.Drag = 3
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
end)

-- Radial ring: thin cylinder shape emitting outward from its side.
local function ringShape(e: ParticleEmitter)
	smoky(e)
	e.Shape = Enum.ParticleEmitterShape.Cylinder
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
end

local ringDust = emitterRing(function(e)
	ringShape(e)
	e.Transparency = NumberSequence.new({ kp(0, 0.35), kp(1, 1) })
	e.Lifetime = NumberRange.new(0.5, 0.8)
	e.Drag = 4
end)

local cloud = emitterRing(function(e)
	ringShape(e)
	e.Transparency = NumberSequence.new({ kp(0, 1), kp(0.15, 0.55), kp(1, 1) })
	e.Speed = NumberRange.new(2, 5)
	e.Drag = 1
	e.Acceleration = Vector3.new(0, 0.6, 0)
end)

local shockwaves = Pool.Ring(3, function()
	local part = Pool.Anchor()
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.ForceField
	part.Color = Slam.ShockwaveColor
	return part
end)

-- Parry layers: own emitter kinds so their per-burst settings never leak into hit/block sparks.
local function glowing(e: ParticleEmitter)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.EmissionDirection = Enum.NormalId.Front
end

local parrySparks = emitterRing(function(e)
	glowing(e)
	e.Brightness = 4
	e.Transparency = NumberSequence.new({ kp(0, 0), kp(0.6, 0.1), kp(1, 1) })
	e.Drag = 7
	e.Acceleration = Vector3.new(0, -25, 0)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Squash = NumberSequence.new(-1.8)
	e.SpreadAngle = Vector2.new(180, 180)
end)

local streaks = emitterRing(function(e)
	glowing(e)
	e.Brightness = 5
	e.Transparency = NumberSequence.new({ kp(0, 0), kp(0.75, 0.15), kp(1, 1) })
	e.Drag = 2.5
	e.Acceleration = Vector3.new(0, -45, 0)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Squash = NumberSequence.new(-4)
end)

local embers = emitterRing(function(e)
	glowing(e)
	e.Brightness = 3
	e.Transparency = NumberSequence.new({ kp(0, 0), kp(0.5, 0.1), kp(0.8, 0.5), kp(1, 1) })
	e.Drag = 2
	e.Acceleration = Vector3.new(0, -10, 0)
	e.SpreadAngle = Vector2.new(180, 180)
end)

local bloodDrops = emitterRing(function(e)
	e.LightInfluence = 1
	e.Transparency = NumberSequence.new({ kp(0, 0), kp(0.8, 0.1), kp(1, 1) })
	e.Drag = 1.5
	e.Acceleration = Vector3.new(0, -70, 0)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Squash = NumberSequence.new(-1)
	e.EmissionDirection = Enum.NormalId.Front
end)

local bloodMist = emitterRing(function(e)
	smoky(e)
	e.Transparency = NumberSequence.new({ kp(0, 0.35), kp(1, 1) })
	e.Drag = 6
	e.Speed = NumberRange.new(2, 6)
	e.SpreadAngle = Vector2.new(60, 60)
	e.EmissionDirection = Enum.NormalId.Front
end)

local parryFlashes = Pool.Ring(3, function()
	local part = Pool.Anchor()
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Brightness = 0
	light.Parent = part
	return part
end)

local parryRings = Pool.Ring(3, function()
	local part = Pool.Anchor()
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.ForceField
	return part
end)

local debrisParts = Pool.Ring(Config.Caps.MaxDebris, function()
	local part = Pool.Anchor()
	part.Material = Enum.Material.Slate
	part.CastShadow = true
	return part
end)
local flying: { [BasePart]: any } = {}

local function emit(ring, cframe: CFrame, props, count: number, size: Vector3?): BasePart
	local part = ring()
	part.CFrame = cframe
	if size then part.Size = size end
	local emitter = part.Emitter
	for k, v in props do emitter[k] = v end
	emitter:Emit(math.max(1, math.round(count)))
	return part
end

function Effects.Visible(position: Vector3): boolean
	return (camera.CFrame.Position - position).Magnitude <= Config.Caps.CullDistance
end

-- Directional when given a direction, otherwise a full sphere (block/parry).
function Effects.Spark(position: Vector3, color: Color3, count: number, speed: number, light: number, direction: Vector3?, size: number?)
	if not Effects.Visible(position) then return end
	local s = size or 0.35
	local part = emit(sparks, if direction then CFrame.lookAt(position, position + direction) else CFrame.new(position), {
		Color = ColorSequence.new(Color3.new(1, 1, 0.9), color),
		Size = NumberSequence.new({ kp(0, s), kp(1, 0) }),
		Speed = NumberRange.new(speed * 0.5, speed),
		SpreadAngle = if direction then Vector2.new(40, 40) else Vector2.new(180, 180),
	}, count)
	local flash = part.PointLight
	flash.Color, flash.Range, flash.Brightness = color, Config.HitImpact.FlashRange, light
	TweenService:Create(flash, FLASH, { Brightness = 0 }):Play()
end

-- Layered parry impact at the clash point. away: flat direction from the defender toward the attacker.
-- c = VfxConfig.Parry.Visual. Everything is pooled and fired with Emit/tweens: no per-frame work.
function Effects.ParryBurst(point: Vector3, away: Vector3, c, perfect: boolean)
	if not Effects.Visible(point) then return end
	local k = if perfect then c.PerfectScale else 1
	local colors = ColorSequence.new({ ColorSequenceKeypoint.new(0, c.HotColor), ColorSequenceKeypoint.new(0.25, c.Color), ColorSequenceKeypoint.new(1, c.Color) })

	-- 1. Core flash: pops to full size almost instantly and fades.
	local flash = parryFlashes()
	flash.Color = c.HotColor
	flash.CFrame = CFrame.new(point)
	flash.Size = Vector3.one * c.FlashSize * k * 0.35
	flash.Transparency = 0
	TweenService:Create(flash, TweenInfo.new(c.FlashTime * k, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * c.FlashSize * k, Transparency = 1 }):Play()
	local light = flash.PointLight
	light.Color, light.Range, light.Brightness = c.Color, c.LightRange * k, c.LightBrightness * k
	TweenService:Create(light, TweenInfo.new(c.LightTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()

	-- 2. Radial burst.
	emit(parrySparks, CFrame.new(point), {
		Color = colors,
		Size = NumberSequence.new({ kp(0, c.RadialSize * math.sqrt(k)), kp(1, 0) }),
		Speed = NumberRange.new(c.RadialSpeed * k * 0.4, c.RadialSpeed * k),
		Lifetime = NumberRange.new(c.RadialLifetime[1], c.RadialLifetime[2]),
	}, c.RadialCount * k)

	-- 3. Long streaks thrown away from the clash, toward the attacker's side and upward.
	local throw = (away + Vector3.yAxis * c.StreakLift).Unit
	emit(streaks, CFrame.lookAt(point, point + throw), {
		Color = colors,
		Size = NumberSequence.new({ kp(0, c.StreakSize * math.sqrt(k)), kp(1, 0) }),
		Speed = NumberRange.new(c.StreakSpeed * k * 0.55, c.StreakSpeed * k),
		SpreadAngle = Vector2.new(c.StreakSpread, c.StreakSpread),
		Lifetime = NumberRange.new(c.StreakLifetime[1], c.StreakLifetime[2]),
	}, c.StreakCount * k)

	-- 4. Embers that drift and fall, with varied lifetimes.
	emit(embers, CFrame.new(point), {
		Color = ColorSequence.new(c.Color, Color3.fromRGB(255, 110, 30)),
		Size = NumberSequence.new({ kp(0, c.EmberSize), kp(0.7, c.EmberSize * 0.8), kp(1, 0) }),
		Speed = NumberRange.new(c.EmberSpeed * 0.3, c.EmberSpeed * k),
		Lifetime = NumberRange.new(c.EmberLifetime[1], c.EmberLifetime[2]),
	}, c.EmberCount * k)

	-- 5. Thin ring expanding across the clash, facing the attacker (cylinder axis X -> away).
	if c.Shockwave then
		local ring = parryRings()
		local d = c.ShockwaveDiameter * k
		ring.Color = c.ShockwaveColor
		ring.CFrame = CFrame.lookAt(point, point + away) * CFrame.Angles(0, math.pi / 2, 0)
		ring.Size = Vector3.new(0.2, 0.6, 0.6)
		ring.Transparency = 0
		TweenService:Create(ring, TweenInfo.new(c.ShockwaveTime * k, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.2, d, d), Transparency = 1 }):Play()
	end
end

function Effects.Hit(position: Vector3, direction: Vector3?, scale: number, killed: boolean)
	if not Config.Enabled.HitImpact or not Effects.Visible(position) then return end
	local c = Config.HitImpact
	Effects.Spark(position, c.SparkColor, c.SparkCount * scale + (if killed then c.KilledSparkCount else 0),
		c.SparkSpeed * math.sqrt(scale), c.FlashBrightness * scale, direction, c.SparkSize * math.sqrt(scale))
	emit(dust, CFrame.new(position), {
		Color = ColorSequence.new(c.DustColor),
		Size = grow(c.DustSize * scale),
		Speed = NumberRange.new(c.DustSpeed * scale * 0.4, c.DustSpeed * scale),
	}, c.DustCount * scale)
end

-- Killing blow: droplets sprayed along the hit direction plus a short dark mist.
function Effects.Blood(position: Vector3, direction: Vector3?, scale: number)
	local c = Config.Blood
	if not c.Enabled or not Effects.Visible(position) then return end
	local dir = ((direction or Vector3.zAxis) + Vector3.yAxis * 0.35).Unit
	local frame = CFrame.lookAt(position, position + dir)
	local k = math.sqrt(scale)
	emit(bloodDrops, frame, {
		Color = ColorSequence.new(c.Color, c.DarkColor),
		Size = NumberSequence.new({ kp(0, c.DropletSize * k), kp(1, c.DropletSize * k * 0.5) }),
		Speed = NumberRange.new(c.DropletSpeed * 0.35 * k, c.DropletSpeed * k),
		SpreadAngle = Vector2.new(c.Spread, c.Spread),
		Lifetime = NumberRange.new(c.DropletLifetime[1], c.DropletLifetime[2]),
	}, c.DropletCount * scale)
	emit(bloodMist, frame, {
		Color = ColorSequence.new(c.DarkColor),
		Size = grow(c.MistSize * k),
		Lifetime = NumberRange.new(c.MistLifetime[1], c.MistLifetime[2]),
	}, c.MistCount * k)
end

function Effects.Dust(position: Vector3, count: number, size: number)
	if not Effects.Visible(position) then return end
	emit(dust, CFrame.new(position), {
		Color = ColorSequence.new(Config.Dust.Color),
		Size = grow(size),
		Speed = NumberRange.new(3, 8),
	}, count)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function shockwave(surface: CFrame, diameter: number, scale: number)
	local part = shockwaves()
	local d = diameter
	part.Size = Vector3.new(0.3, 1, 1)
	part.CFrame = surface * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2)
	part.Transparency = 0
	TweenService:Create(part, TweenInfo.new(Slam.ShockwaveTime * math.sqrt(scale), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.3, d, d), Transparency = 1 }):Play()
end

local function debris(position: Vector3, color: Color3, scale: number)
	local k = math.sqrt(scale)
	for _ = 1, math.round(Slam.DebrisCount * scale) do
		local part = debrisParts()
		local size = rand(Slam.DebrisSize) * k
		part.Size = Vector3.new(size, size * rand({ 0.5, 1 }), size * rand({ 0.6, 1 }))
		part.Color = color
		part.Transparency = 0
		local angle = math.random() * 2 * math.pi
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		part.CFrame = CFrame.new(position + out * 1.5 + Vector3.new(0, 0.5, 0)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		flying[part] = {
			Velocity = out * rand(Slam.DebrisSpeed) * k + Vector3.new(0, rand(Slam.DebrisUp) * k, 0),
			Spin = Vector3.new(rand({ -12, 12 }), rand({ -12, 12 }), rand({ -12, 12 })),
			KillY = position.Y - Slam.DebrisMaxFall,
			Rest = 0,
		}
	end
end

local moveParts, moveCFrames = {}, {}
RunService.Heartbeat:Connect(function(dt)
	if not next(flying) then return end
	table.clear(moveParts)
	table.clear(moveCFrames)
	for part, d in flying do
		if d.Landed then
			d.Rest += dt
			local fade = (d.Rest - Slam.DebrisLifetime) / Slam.DebrisFade
			if fade >= 1 then
				part.Transparency = 1
				flying[part] = nil
			elseif fade > 0 then
				part.Transparency = fade
			end
		else
			d.Velocity -= Vector3.new(0, Slam.DebrisGravity * dt, 0)
			local cf = part.CFrame
			local move = d.Velocity * dt
			local pos = cf.Position + move
			if d.Velocity.Y < 0 then
				-- Lands on whatever is really below its path (a lower floor past a ledge), never at the slam height.
				local half = part.Size.Y / 2
				local hit = workspace:Raycast(cf.Position, move - Vector3.new(0, half, 0), rayParams)
				if hit then
					pos = hit.Position + Vector3.new(0, half, 0)
					d.Landed = true
				elseif pos.Y < d.KillY then
					part.Transparency = 1
					flying[part] = nil
					continue
				end
			end
			local spin = d.Spin * dt
			table.insert(moveParts, part)
			table.insert(moveCFrames, CFrame.new(pos) * cf.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z))
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

-- How far level ground reaches around the impact (8 directions, a few steps each), so floor-hugging effects
-- stop at a platform's edge instead of spreading into the air.
local EDGE_STEPS = { 0.35, 0.7, 1 }
local function footprint(position: Vector3, radius: number): number
	local reach = radius
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local supported = 0.15
		for _, f in EDGE_STEPS do
			local hit = workspace:Raycast(position + dir * radius * f + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0), rayParams)
			if not hit or math.abs(hit.Position.Y - position.Y) > Slam.EdgeTolerance then break end
			supported = f
		end
		reach = math.min(reach, radius * supported)
	end
	return reach
end

-- Raycasts down from origin; bursts dirt tinted by the ground there. full adds cloud, ring, shockwave and debris.
-- Returns the ground point, or nil when there is no ground within RayDepth.
function Effects.GroundSlam(origin: Vector3, scale: number, full: boolean): Vector3?
	local exclude = CollectionService:GetTagged("Enemy")
	table.insert(exclude, Pool.Folder)
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(exclude, p.Character) end
	end
	rayParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(origin + Vector3.new(0, Slam.RayStart, 0), Vector3.new(0, -(Slam.RayStart + Slam.RayDepth), 0), rayParams)
	if not hit then return nil end
	local position = hit.Position
	if not Effects.Visible(position) then return position end

	local ground = if hit.Instance == workspace.Terrain then workspace.Terrain:GetMaterialColor(hit.Material) else hit.Instance.Color
	local tint = ground:Lerp(Color3.new(), Slam.TintDarken)
	local tintSeq = ColorSequence.new(tint)
	local smokeSeq = ColorSequence.new(tint:Lerp(Color3.new(1, 1, 1), 0.25))
	local flat = CFrame.new(position) * CFrame.fromRotationBetweenVectors(Vector3.yAxis, hit.Normal)

	emit(dirt, flat, {
		Color = tintSeq,
		Size = NumberSequence.new({ kp(0, Slam.DirtSize * scale), kp(1, Slam.DirtSize * scale * 0.5) }),
		Speed = NumberRange.new(Slam.DirtSpeed * scale * 0.5, Slam.DirtSpeed * scale),
	}, Slam.DirtCount * scale)
	emit(smoke, flat, {
		Color = smokeSeq,
		Size = grow(Slam.SmokeSize * scale),
		Speed = NumberRange.new(Slam.SmokeSpeed * scale * 0.3, Slam.SmokeSpeed * scale),
		Lifetime = NumberRange.new(Slam.SmokeLifetime * 0.5, Slam.SmokeLifetime),
	}, Slam.SmokeCount * scale)

	if full then
		local radius = Slam.ShockwaveRadius * scale
		local fit = footprint(position, radius) / radius -- 1 on open ground, smaller near an edge
		local ring = Vector3.new(2 * scale, 0.2, 2 * scale) * math.max(fit, 0.3)
		emit(ringDust, flat, {
			Color = smokeSeq,
			Size = grow(3 * scale * math.max(fit, 0.5)),
			Speed = NumberRange.new(Slam.RingDustSpeed * scale * fit * 0.6, Slam.RingDustSpeed * scale * fit),
		}, Slam.RingDustCount * scale * math.max(fit, 0.3), ring)
		emit(cloud, flat, {
			Color = smokeSeq,
			Size = grow(Slam.DustCloudSize * scale * math.max(fit, 0.4)),
			Lifetime = NumberRange.new(Slam.DustCloudLifetime * 0.6, Slam.DustCloudLifetime),
		}, Slam.DustCloudCount * scale * math.max(fit, 0.4), ring)
		if Config.Enabled.Shockwave then shockwave(flat, 2 * radius * fit, scale) end
		if Config.Enabled.Debris then debris(position, tint, scale) end
	end
	return position
end

return Effects
