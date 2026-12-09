-- ReplicatedStorage.Shared.Config.GrassConfig
-- Client-only interactive grass. Placement comes from parts tagged "GrassArea" (see GrassController).
local function rad(d) return math.rad(d) end

return {
	Enabled = true,
	LocalPlayerOnly = true, -- Christian 2026-12-09: each player only sees grass react to their own character
	Quality = "High", -- "High" | "Medium" | "Low" | "Auto" (Auto reads the player's graphics level)

	Tiers = {
		High = { UpdateHz = 60, RadiusScale = 1, DrawDistance = 220, InfluenceDistance = 140, MaxInfluencers = 12, DensityScale = 1 },
		Medium = { UpdateHz = 30, RadiusScale = 0.85, DrawDistance = 160, InfluenceDistance = 90, MaxInfluencers = 6, DensityScale = 0.75 },
		Low = { UpdateHz = 20, RadiusScale = 0.7, DrawDistance = 110, InfluenceDistance = 50, MaxInfluencers = 3, DensityScale = 0.5 },
	},

	-- Shared clump meshes, built once per client with EditableMesh (Game Settings > Security > Mesh/Image APIs).
	Clump = {
		Variants = 6,
		Blades = { 22, 30 },
		Height = { 1.9, 2.9 },
		Width = { 0.09, 0.15 },
		Spread = 0.85, -- blade root scatter radius
		Lean = 0.35, -- natural outward curve at the tip
		Segments = 2,
		BaseShade = 0.55, -- vertex ambient occlusion toward the root (colour comes from the texture)
		TipShade = 1.0,
		Scale = { 0.85, 1.15 },
		Sink = 0.3, -- studs pushed into the ground so slopes never show a floating base
	},

	Texture = { Size = 128 }, -- painted at load from the grass colour; 4 blade styles side by side

	Placement = {
		Density = 0.42, -- clumps per square stud (an area's "Density" attribute overrides)
		Materials = { Grass = true, LeafyGrass = true },
		MaxSlope = 38,
		ChunkSize = 32,
		CellSize = 4,
		BuildBudget = 400, -- clumps generated per frame while loading
	},

	-- How each movement mode pushes grass. Radius in studs, Strength in radians before the soft clamp,
	-- Forward = share of the push along the move direction, Trail = studs of wake behind the body per 10 speed.
	Modes = {
		Idle = { Radius = 2.3, Strength = rad(38), Forward = 0, Trail = 0 },
		Walk = { Radius = 2.7, Strength = rad(48), Forward = 0.3, Trail = 0.8 },
		Run = { Radius = 3.3, Strength = rad(62), Forward = 0.45, Trail = 1.4 },
		Dodge = { Radius = 4.2, Strength = rad(80), Forward = 0.6, Trail = 2 },
	},
	RunSpeed = 20, -- horizontal speed at or above this counts as running
	DodgeStates = { Dodging = true, Sliding = true },
	ModeBlend = 10, -- per second; smooths radius/strength between modes
	AirFade = 4, -- studs above the grass where a jumping body stops pushing

	Bend = {
		MaxAngle = rad(60),
		PushStiffness = 180,
		RecoverStiffness = 26,
		Damping = 0.62, -- below 1 gives a small organic overshoot on recovery
		Variation = 0.3, -- per-clump stiffness spread
		SleepAngle = 0.01,
	},

	Color = Color3.fromHex("7a9c3c"), -- default; ReplicatedStorage.WorldColors.GrassClumps overrides
}
