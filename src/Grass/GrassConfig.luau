-- ReplicatedStorage.Shared.Config.GrassConfig
-- Client-only interactive grass. Placement comes from parts tagged "GrassArea" (see GrassController).
local function rad(d) return math.rad(d) end

return {
	Enabled = true,
	LocalPlayerOnly = true, -- Christian 2026-12-09: each player only sees grass react to their own character
	Quality = "High", -- "High" | "Medium" | "Low" | "Auto" (Auto reads the player's graphics level)

	Tiers = {
		High = { UpdateHz = 60, RadiusScale = 1, DrawDistance = 180, InfluenceDistance = 140, MaxInfluencers = 12, DensityScale = 1, WindRadius = 36 },
		Medium = { UpdateHz = 30, RadiusScale = 0.85, DrawDistance = 130, InfluenceDistance = 90, MaxInfluencers = 6, DensityScale = 0.75, WindRadius = 26 },
		Low = { UpdateHz = 20, RadiusScale = 0.7, DrawDistance = 90, InfluenceDistance = 50, MaxInfluencers = 3, DensityScale = 0.5, WindRadius = 0 },
	},

	-- Shared clump meshes and the painted texture (EditableImage needs Game Settings > Security > Mesh/Image APIs).
	Clump = {
		-- uploaded clump meshes (assets GrassClumpV2_1..6, exported from the values below with Random.new(7));
		-- nil = build them on the client instead. Re-export and re-upload after changing the shape values.
		Meshes = {
			{ Id = 121984653007546, Offset = Vector3.new(-0.1088, 1.115, -0.1095) },
			{ Id = 136928292968361, Offset = Vector3.new(0.148, 1.1192, -0.3235) },
			{ Id = 109435090059028, Offset = Vector3.new(0.0881, 1.0918, 0.0393) },
			{ Id = 109015579230436, Offset = Vector3.new(0.1575, 1.0777, 0.0381) },
			{ Id = 133904173067278, Offset = Vector3.new(0.0343, 1.1485, 0.0994) },
			{ Id = 104315173149849, Offset = Vector3.new(-0.0274, 1.1038, 0.067) },
		},
		Variants = 6,
		Blades = { 9, 13 },
		Height = { 1.5, 2.3 },
		Width = { 0.22, 0.34 },
		Spread = 0.7, -- blade root scatter radius
		Lean = 0.55, -- natural outward arc toward the tip
		Wave = 0.12, -- S-curve along each blade, as a share of its height
		NormalUp = 0.5, -- how far blade normals point up; higher = softer, more even shading
		Segments = 3,
		BaseShade = 0.65, -- root darkening, baked into the painted texture
		TipShade = 1.0,
		Scale = { 0.85, 1.15 },
		Sink = 0.3, -- studs pushed into the ground so slopes never show a floating base
	},

	Texture = { Size = 128 }, -- painted at load from the grass colour; 4 blade styles side by side

	Placement = {
		Density = 0.28, -- clumps per square stud (an area's "Density" attribute overrides)
		PatchScale = 16, -- studs across a typical grass patch
		PatchFill = 0.5, -- higher = more ground covered
		PatchContrast = 1.8, -- higher = sharper patch edges and more bare ground
		UnloadMargin = 48, -- studs past the draw distance before a tile's grass is destroyed
		Materials = { Grass = true, LeafyGrass = true },
		MaxSlope = 38,
		EdgeFade = 8, -- studs over which grass thins and shortens toward an area's edge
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

	-- Rolling wind waves on clumps near the camera (tier WindRadius). Angles add to the push bend.
	Wind = {
		Dir = Vector3.new(1, 0, 0.4), -- blowing toward
		Strength = rad(10), -- lean at the crest of a gust
		Calm = 0.3, -- share of Strength kept between gusts
		WaveLength = 28, -- studs between gust crests
		Speed = 1.7, -- radians per second the waves travel
		Flutter = rad(3), -- small per-clump wobble
		FlutterSpeed = 3.2,
	},

	Bend = {
		MaxAngle = rad(60),
		PushStiffness = 180,
		RecoverStiffness = 26,
		Damping = 0.62, -- below 1 gives a small organic overshoot on recovery
		Variation = 0.3, -- per-clump stiffness spread
		SleepAngle = 0.01,
	},

	Color = Color3.fromHex("6a9a4a"), -- default; ReplicatedStorage.WorldColors.GrassClumps overrides
}
