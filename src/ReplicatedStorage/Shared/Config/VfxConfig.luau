-- Client-only cosmetic tuning (VfxController). Nothing here affects damage, state or server timing.
-- Hit effect size = Weapons[info.Weapon].Scale * Reactions[info.Reaction].Scale * (KilledScale if killed).
-- Sound ids verified to load in Studio (Nov 2026). An empty Id leaves that slot silent.
return {
	Enabled = {
		HitImpact = true,
		ParryImpact = true,
		ParryScreenFlash = true,
		HitStop = true,
		CameraShake = true,
		GroundSlam = true,
		Debris = true,
		Shockwave = true,
		Trails = true,
		DodgeDust = true,
		LandingDust = true,
		Sounds = true,
		Footsteps = true,
	},

	Caps = {
		MaxDebris = 60, -- pooled debris parts; the oldest is recycled when all are in use
		EmittersPerKind = 6, -- pooled emitter anchors per particle kind
		MaxSounds = 12, -- pooled 3D sound voices
		CullDistance = 220, -- particle effects further than this from the camera are skipped
	},

	Weapons = {
		IronGreatsword = { Scale = 1.6, HitStopScale = 1.35, ShakeScale = 1.5, SlamScale = 1.7 },
		IronSword = { Scale = 0.8, HitStopScale = 0.75, ShakeScale = 0.6, SlamScale = 0.75 },
		Default = { Scale = 1, HitStopScale = 1, ShakeScale = 1, SlamScale = 1 },
	},

	Reactions = {
		Light = { Scale = 0.7, HitStop = 0.045 },
		Heavy = { Scale = 1, HitStop = 0.07 },
		Knockback = { Scale = 1.3, HitStop = 0.1 },
		Knockdown = { Scale = 1.6, HitStop = 0.13 },
		Default = { Scale = 1, HitStop = 0.06 },
	},
	KilledScale = 1.4,
	KilledHitStopBonus = 0.05,
	MoveScale = { Charged = 1.2, GroundSlam = 1.15, Slam = 1.15 }, -- extra hit-stop and shake multiplier by info.Attack

	HitStop = {
		Speed = 0.03, -- multiplier on each frozen AnimationTrack's current speed
		Max = 0.25,
		MinPriority = Enum.AnimationPriority.Action, -- Idle/Movement/Core tracks are left alone
		Blocked = 0.035, -- parry hit-stop lives in Parry below
	},

	-- Amplitude: degrees of rotational jitter at the source. Frequency: noise Hz. Decay: exponential, per second.
	-- Shakes the local player isn't part of fall off linearly to 0 at FalloffDistance, times BystanderScale.
	Shake = {
		FalloffDistance = 60,
		BystanderScale = 0.45,
		PositionShare = 0.08, -- studs of positional jitter per degree
		MaxAmplitude = 6,
		Hit = {
			Light = { Amplitude = 0.5, Frequency = 22, Decay = 14 },
			Heavy = { Amplitude = 0.9, Frequency = 20, Decay = 11 },
			Knockback = { Amplitude = 1.4, Frequency = 18, Decay = 9 },
			Knockdown = { Amplitude = 1.9, Frequency = 16, Decay = 8 },
			Default = { Amplitude = 0.8, Frequency = 20, Decay = 11 },
		},
		Blocked = { Amplitude = 0.4, Frequency = 25, Decay = 16 },
		Slam = { Amplitude = 2.2, Frequency = 14, Decay = 6 },
		GroundImpact = { Amplitude = 0.8, Frequency = 18, Decay = 10 },
	},

	HitImpact = {
		SparkCount = 14,
		SparkSpeed = 40,
		SparkSize = 0.3,
		SparkColor = Color3.fromRGB(255, 200, 120),
		KilledSparkCount = 16, -- extra sparks on a kill
		FlashBrightness = 3,
		FlashRange = 10,
		DustCount = 6,
		DustSize = 2.2,
		DustSpeed = 9,
		DustColor = Color3.fromRGB(150, 130, 110),
	},

	GroundSlam = {
		-- Per weapon: clip name -> size multiplier, fired by the clip's Impact marker. Clips not listed get nothing.
		-- The FullClip gets the full slam (debris, shockwave, dust cloud, Slam shake + boom/rubble); any other
		-- listed clip gets a small blade-hits-floor burst with the GroundImpact sound.
		Clips = {
			IronGreatsword = { GroundSlam = 1, Charged = 0.45 },
			IronSword = { GroundSlam = 1 },
		},
		FullClip = "GroundSlam",
		RayStart = 3, -- studs above the blade tip the ground ray starts
		RayDepth = 14,
		EdgeTolerance = 1.5, -- studs of height change that count as "off the edge" for the dust ring/shockwave
		DirtCount = 40,
		DirtSize = 1.4,
		DirtSpeed = 38,
		SmokeCount = 14,
		SmokeSize = 7,
		SmokeSpeed = 16,
		SmokeLifetime = 2.4,
		DustCloudCount = 8,
		DustCloudSize = 12,
		DustCloudLifetime = 4,
		TintDarken = 0.35, -- ground colour lerped toward black
		DebrisCount = 14,
		DebrisSize = { 0.5, 1.4 },
		DebrisSpeed = { 20, 40 }, -- outward, studs/s
		DebrisUp = { 24, 44 },
		DebrisGravity = 110,
		DebrisLifetime = 2.2, -- seconds resting before fading
		DebrisFade = 0.5,
		DebrisMaxFall = 60, -- chunks falling this far below the slam with nothing under them are recycled
		ShockwaveRadius = 13,
		ShockwaveTime = 0.35,
		ShockwaveColor = Color3.fromRGB(255, 235, 200),
		RingDustCount = 30,
		RingDustSpeed = 45,
	},

	-- Parry: everything fires once from the server-confirmed CombatEvent "Parry" (all clients, culled by distance).
	-- Perfect = info.Perfect (BlockConfig.PerfectWindow): bigger visuals (Visual.PerfectScale), its own sounds,
	-- shake and hit-stop, plus a screen flash for the two players involved.
	Parry = {
		HitStop = 0.09,
		PerfectHitStop = 0.16,
		Shake = { Amplitude = 1.3, Frequency = 32, Decay = 17 }, -- short and sharp
		PerfectShake = { Amplitude = 2.1, Frequency = 30, Decay = 13 },
		ScreenFlash = { Color = Color3.fromRGB(255, 238, 195), Opacity = 0.32, Time = 0.16 },

		Visual = {
			PerfectScale = 1.35, -- multiplies counts, sizes, speeds and light on a perfect parry
			Color = Color3.fromRGB(255, 186, 50), -- gold
			HotColor = Color3.fromRGB(255, 250, 228), -- white-gold core
			-- Core flash: neon ball that pops and fades, plus a point light.
			FlashSize = 3.2,
			FlashTime = 0.07,
			LightBrightness = 10,
			LightRange = 18,
			LightTime = 0.3,
			-- Radial burst: short bright sparks in every direction.
			RadialCount = 30,
			RadialSpeed = 65,
			RadialSize = 0.3,
			RadialLifetime = { 0.12, 0.32 },
			-- Streaks: long fast sparks thrown away from the clash, toward the attacker's side and up.
			StreakCount = 12,
			StreakSpeed = 105,
			StreakSize = 0.2,
			StreakSpread = 55, -- degrees
			StreakLift = 0.55, -- upward bias of the streak direction
			StreakLifetime = { 0.25, 0.55 },
			-- Embers: small slow sparks that drift and fall.
			EmberCount = 16,
			EmberSpeed = 14,
			EmberSize = 0.13,
			EmberLifetime = { 0.5, 1.4 },
			-- Shockwave: thin ring expanding across the clash, facing the attacker.
			Shockwave = true,
			ShockwaveDiameter = 8,
			ShockwaveTime = 0.2,
			ShockwaveColor = Color3.fromRGB(255, 225, 150),
			-- Secondary sparks off the attacker's blade tip as it is knocked back.
			RecoilSparks = true,
			RecoilSparkDelay = 0.06,
			RecoilSparkCount = 9,
			RecoilSparkSpeed = 35,
		},

		-- Layers, all played together at the clash point.
		Sounds = {
			{ Id = "rbxassetid://9116673678", Volume = 0.8, Pitch = { 0.95, 1.05 } }, -- heavy metal collision
			{ Id = "rbxassetid://9119747138", Volume = 0.75, Pitch = { 1.1, 1.2 } }, -- sharp high clang
			{ Id = "rbxassetid://1837830050", Volume = 0.6, Pitch = { 1.1, 1.2 } }, -- low thump
			{ Id = "rbxassetid://9125669267", Volume = 0.3, Pitch = { 1.05, 1.15 } }, -- short metal ring-off
		},
		PerfectSounds = {
			{ Id = "rbxassetid://9116673678", Volume = 1, Pitch = { 0.9, 0.95 } },
			{ Id = "rbxassetid://9113224751", Volume = 0.8, Pitch = { 1.15, 1.2 } }, -- giant clang
			{ Id = "rbxassetid://9119747138", Volume = 0.8, Pitch = { 1.25, 1.3 } },
			{ Id = "rbxassetid://9125484367", Volume = 0.8, Pitch = { 1, 1.05 } }, -- deep boom
			{ Id = "rbxassetid://9125670245", Volume = 0.45, Pitch = { 1.1, 1.15 } }, -- longer ring-off
		},
	},

	Trails = {
		MaxDuration = 0.8, -- safety auto-off if TrailOff never fires
		IronGreatsword = {
			Lifetime = 0.18,
			Color = ColorSequence.new(Color3.fromRGB(255, 240, 215), Color3.fromRGB(190, 170, 150)),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) }),
			WidthScale = NumberSequence.new(1, 0.4),
			LightEmission = 0.4,
		},
		IronSword = {
			Lifetime = 0.1,
			Color = ColorSequence.new(Color3.fromRGB(235, 245, 255), Color3.fromRGB(170, 190, 220)),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
			WidthScale = NumberSequence.new(1, 0.3),
			LightEmission = 0.5,
		},
	},

	-- Blood burst on a killing blow (CombatEvent Hit with info.Killed), sprayed along the hit direction.
	Blood = {
		Enabled = true,
		Color = Color3.fromRGB(120, 8, 8),
		DarkColor = Color3.fromRGB(55, 0, 0),
		DropletCount = 26,
		DropletSpeed = 30,
		DropletSize = 0.28,
		DropletLifetime = { 0.35, 0.8 },
		Spread = 45, -- degrees around the hit direction
		MistCount = 5,
		MistSize = 2.2,
		MistLifetime = { 0.3, 0.6 },
	},

	Dust = {
		Color = Color3.fromRGB(160, 145, 125),
		DodgeCount = 6,
		DodgeSize = 2.5,
		LandingCount = 10,
		LandingSize = 3.5,
		LandingMinFallSpeed = 45, -- studs/s downward before touchdown
	},

	-- Steps are timed by distance walked while grounded (the Walk/Run clips have no footstep markers).
	-- Materials: Enum.Material name -> sound ids; a material not listed uses Fallback's list (Fallback = nil: silent).
	Footsteps = {
		Stride = 5.5, -- studs between steps while walking
		SprintStride = 7.5,
		SprintAbove = 20, -- horizontal studs/s above which SprintStride applies
		MinSpeed = 2,
		Volume = 0.35,
		SprintVolume = 0.45,
		Pitch = { 0.92, 1.08 },
		MaxDistance = 90, -- characters further than this from the camera are skipped
		Voices = 8,
		Materials = {
			Concrete = { "rbxassetid://87061775498714" }, -- Christian's "Concrete Footstep" (from Project Ceto)
		},
		Fallback = "Concrete",
		SilenceDefaultRunning = true, -- mutes Roblox's RbxCharacterSounds "Running" sound on player characters
		SilenceDefaultJumping = true, -- same for "Jumping" (replaced by Sounds.Jump/JumpScuff)
	},

	-- Id: one id, or a list of variants (random pick, never the same twice in a row).
	-- Pitch: random PlaybackSpeed range. RollOff: studs (min, max) for 3D falloff.
	Sounds = {
		RollOff = { 10, 150 },
		Swing = {
			IronGreatsword = { Id = "rbxassetid://135315310485417", Volume = 0.7, Pitch = { 0.75, 0.85 } },
			IronSword = { Id = "rbxassetid://5789211405", Volume = 0.55, Pitch = { 0.95, 1.1 } },
		},
		-- Blade-on-flesh. Old (sounded like fists): Light 127713737439439, Heavy 138872524203470 (before that 92208526518943).
		HitFlesh = {
			Light = { -- short, crisp slice/stab
				Id = { "rbxassetid://105153600145468", "rbxassetid://78245754960401", "rbxassetid://76657986518123" },
				Volume = 0.8, Pitch = { 0.95, 1.1 },
			},
			Heavy = { -- deeper, meatier chop
				Id = { "rbxassetid://127404727626685", "rbxassetid://5754299808" },
				Volume = 0.9, Pitch = { 0.8, 0.92 },
			},
		},
		-- Metal-on-metal layer on every weapon hit (Christian: swords should sound like metal on metal). Not for Fists.
		HitMetal = {
			Light = {
				Id = { "rbxassetid://125538743065045", "rbxassetid://86633118836786", "rbxassetid://110561187671118", "rbxassetid://102462537156803" },
				Volume = 0.6, Pitch = { 1.05, 1.2 },
			},
			Heavy = { Id = { "rbxassetid://9116673771", "rbxassetid://9116673944" }, Volume = 0.75, Pitch = { 0.95, 1.05 } },
		},
		NoMetalWeapons = { Fists = true },
		BloodOnKillOnly = true, -- the wet HitBlood layer only plays on a killing blow
		-- Wet layer (see BloodOnKillOnly).
		HitBlood = {
			Light = { Id = { "rbxassetid://330595293", "rbxassetid://73721371926276" }, Volume = 0.35, Pitch = { 1, 1.15 } },
			Heavy = { Id = { "rbxassetid://98511159781126", "rbxassetid://8164951181" }, Volume = 0.55, Pitch = { 0.85, 1 } },
		},
		HeavyReactions = { Heavy = true, Knockback = true, Knockdown = true },
		Block = { Id = "rbxassetid://109675024264804", Volume = 0.6, Pitch = { 0.95, 1.1 } },
		BlockMetal = { Id = { "rbxassetid://9116673944", "rbxassetid://9116651255" }, Volume = 0.55, Pitch = { 1, 1.1 } }, -- clunk layer on blocks
		Slam = { Id = "rbxassetid://94552730819110", Volume = 1, Pitch = { 0.8, 0.9 } },
		SlamRubble = { Id = "rbxassetid://102757491685632", Volume = 0.6, Pitch = { 0.9, 1.05 } },
		GroundImpact = { Id = "rbxassetid://80148786505116", Volume = 0.6, Pitch = { 0.95, 1.1 } },
		Dodge = { Id = "rbxassetid://111254855668531", Volume = 0.55, Pitch = { 0.85, 1 } }, -- cloth/air whoosh
		DodgeScuff = { Id = "rbxassetid://9113312788", Volume = 0.35, Pitch = { 1.1, 1.25 } }, -- dirt slide layer
		Jump = { Id = "rbxassetid://89324614728402", Volume = 0.25, Pitch = { 1.05, 1.2 } }, -- cloth/gear rustle on takeoff
		JumpScuff = { -- boot push-off on dirt
			Id = { "rbxassetid://82357128779870", "rbxassetid://73077365148421", "rbxassetid://85098154840446" },
			Volume = 0.55, Pitch = { 0.8, 0.92 },
		},
		WeaponPitch = { IronGreatsword = 0.85, IronSword = 1.15 }, -- multiplies hit/slam pitch
	},
	-- Enemy weapon glow during unblockable windups (server attributes WeaponGlow = color, WeaponGlowTime = windup).
	-- Every value ramps from its start to its peak over the windup (eased in), then fades out in FadeOut.
	WeaponGlow = {
		FillTransparency = { 1, 0.45 },
		OutlineTransparency = { 0.9, 0 },
		LightBrightness = { 0.2, 1.5 },
		LightRange = { 2, 6 },
		EmberRate = { 5, 45 },
		Ease = 2, -- ramp exponent (>1 = slow start, sharp finish)
		FadeOut = 0.2,
	},
}
