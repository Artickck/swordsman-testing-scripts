-- Move timings are seconds from move start: Windup -> Active -> Recovery.
-- ComboAt: earliest time the next attack may start. Dodge cancel opens when Recovery starts.
-- MoveSpeed/RecoverySpeed: WalkSpeed multipliers. Lunge: studs travelled during the strike.
-- Stamina: cost, spent when the swing starts (needs the full cost to start).
-- Damage (Shared.Damage): weapon BaseDamage * move Motion (* charge) = base hit, then scaled by the wielder's attributes
-- via Scaling ({ [attribute] = bonus per point above DamageConfig.Reference }) and reduced by the target's resistance to DamageType.
-- Style picks the placeholder pose set in AnimationController.
local GRIP = CFrame.new(0, -0.2, -0.1) * CFrame.Angles(-math.pi / 2, 0, 0)

return {
	Default = "IronGreatsword",
	-- No weapon equipped: pressing the equipped weapon's key again (or cycling past the last) switches to this.
	Unarmed = "Fists",
	Loadout = { "IronGreatsword", "IronSword" },
	LoadoutKeys = { Enum.KeyCode.One, Enum.KeyCode.Two },
	CycleKeys = { Enum.KeyCode.ButtonY },
	LightKeys = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR1 },
	HeavyKeys = { Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonR2 },
	BufferWindow = 0.3,
	ComboResetTime = 0.5,
	LatencySlack = 0.1,
	-- RunAttack: light while sprinting. GroundSlam: heavy while airborne (Plunge = downward studs/s during windup).
	RunAttackMinSpeed = 20, -- server check on horizontal root speed
	GroundSlamMinHeight = 0.75, -- server check: studs above standing height
	-- AirHeavy: the move a heavy pressed while airborne becomes. Special: the move on SpecialKeys. SpinTurns = full root turns over Active.
	SpecialKeys = { Enum.KeyCode.R, Enum.KeyCode.ButtonX },
	-- Lunge mover (same approach as DodgeConfig): finite force, and the part driving into a wall is removed so the
	-- character slides along it instead of being popped into the air.
	LungeMaxAcceleration = 20000, -- studs/s^2 * mass; math.huge force against a wall launched players
	LungeWallCheckRadius = 1.2,
	LungeWallCheckPadding = 1,

	Weapons = {
		IronGreatsword = {
			Model = "IronGreatsword",
			DisplayName = "Iron Greatsword",
			Style = "TwoHanded",
			Grip = GRIP,
			LightChain = { "Light1", "Light2", "Light3" },
			AirHeavy = "GroundSlam",
			Special = "Spin",
			ChargeMin = 0.5,
			ChargeMax = 1.35,
			ChargeMaxHold = 2.5,
			ChargeMoveSpeed = 0.25,
			ChargedDamageScale = 1.5,
			BaseDamage = 20,
			DamageType = "Physical",
			Scaling = { Strength = 0.04 }, -- heavy weapon: best Strength scaling

			Moves = {
				Light1 = {
					Windup = 0.23, Active = 0.12, Recovery = 0.46, ComboAt = 0.44,
					MoveSpeed = 0.2, RecoverySpeed = 0.55, Lunge = 5,
					Motion = 0.65, Stamina = 14, Reaction = "Light",
					HitboxSize = Vector3.new(9, 5, 8), HitboxOffset = CFrame.new(0, 0, -4.5),
				},
				Light2 = {
					Windup = 0.21, Active = 0.12, Recovery = 0.48, ComboAt = 0.42,
					MoveSpeed = 0.2, RecoverySpeed = 0.55, Lunge = 5,
					Motion = 0.75, Stamina = 14, Reaction = "Light",
					HitboxSize = Vector3.new(9, 5, 8), HitboxOffset = CFrame.new(0, 0, -4.5),
				},
				Light3 = {
					Windup = 0.37, Active = 0.14, Recovery = 0.63, ComboAt = 0.64,
					MoveSpeed = 0.12, RecoverySpeed = 0.45, Lunge = 7,
					Motion = 1.2, Stamina = 20, Reaction = "Heavy",
					HitboxSize = Vector3.new(6, 6, 10), HitboxOffset = CFrame.new(0, 0, -5),
				},
				Heavy = {
					Windup = 0.52, Active = 0.16, Recovery = 0.69, ComboAt = 1.02,
					MoveSpeed = 0.08, RecoverySpeed = 0.4, Lunge = 4,
					Motion = 1.65, Stamina = 31, Reaction = "Knockback",
					HitboxSize = Vector3.new(6, 6, 10), HitboxOffset = CFrame.new(0, 0, -5),
				},
				Charged = {
					Windup = 0.29, Active = 0.18, Recovery = 0.8, ComboAt = 1.07,
					MoveSpeed = 0, RecoverySpeed = 0.35, Lunge = 3,
					Motion = 2.2, Stamina = 38, Reaction = "Knockdown",
					HitboxSize = Vector3.new(12, 6, 12), HitboxOffset = CFrame.new(0, 0, -5),
				},
				RunAttack = {
					Windup = 0.22, Active = 0.14, Recovery = 0.55, ComboAt = 0.6,
					MoveSpeed = 0.6, RecoverySpeed = 0.5, Lunge = 10,
					Motion = 1, Stamina = 18, Reaction = "Knockback",
					HitboxSize = Vector3.new(8, 5, 9), HitboxOffset = CFrame.new(0, 0, -4.5),
				},
				Spin = {
					Windup = 0.3, Active = 0.3, Recovery = 0.6, ComboAt = 0.85,
					MoveSpeed = 0.3, RecoverySpeed = 0.45, Lunge = 2, SpinTurns = 1,
					Motion = 1.1, Stamina = 24, Reaction = "Knockback",
					HitboxSize = Vector3.new(16, 6, 16), HitboxOffset = CFrame.new(),
				},
				GroundSlam = {
					Windup = 0.28, Active = 0.16, Recovery = 0.8, ComboAt = 0.95,
					MoveSpeed = 0, RecoverySpeed = 0.35, Lunge = 2, Plunge = 70,
					Motion = 1.7, Stamina = 30, Reaction = "Knockdown",
					HitboxSize = Vector3.new(14, 6, 14), HitboxOffset = CFrame.new(0, -1.5, -3),
				},
			},
		},

		IronSword = {
			Model = "IronSword",
			DisplayName = "Iron Sword",
			Style = "OneHanded",
			Grip = GRIP,
			LightChain = { "Light1", "Light2", "Light3" },
			AirHeavy = "AirSlash",
			Special = "WideSlash",
			ChargeMin = 0.35,
			ChargeMax = 0.9,
			ChargeMaxHold = 2,
			ChargeMoveSpeed = 0.45,
			ChargedDamageScale = 1.4,
			BaseDamage = 10,
			DamageType = "Physical",
			Scaling = { Strength = 0.025 },

			Moves = {
				Light1 = {
					Windup = 0.14, Active = 0.1, Recovery = 0.28, ComboAt = 0.28,
					MoveSpeed = 0.45, RecoverySpeed = 0.8, Lunge = 4,
					Motion = 0.8, Stamina = 8, Reaction = "Light",
					HitboxSize = Vector3.new(7, 5, 6), HitboxOffset = CFrame.new(0, 0, -3.5),
				},
				Light2 = {
					Windup = 0.12, Active = 0.1, Recovery = 0.3, ComboAt = 0.27,
					MoveSpeed = 0.45, RecoverySpeed = 0.8, Lunge = 4,
					Motion = 0.9, Stamina = 8, Reaction = "Light",
					HitboxSize = Vector3.new(7, 5, 6), HitboxOffset = CFrame.new(0, 0, -3.5),
				},
				Light3 = {
					Windup = 0.2, Active = 0.12, Recovery = 0.4, ComboAt = 0.4,
					MoveSpeed = 0.3, RecoverySpeed = 0.7, Lunge = 6,
					Motion = 1.4, Stamina = 12, Reaction = "Heavy",
					HitboxSize = Vector3.new(5, 5, 7.5), HitboxOffset = CFrame.new(0, 0, -4),
				},
				Heavy = {
					Windup = 0.3, Active = 0.12, Recovery = 0.42, ComboAt = 0.62,
					MoveSpeed = 0.2, RecoverySpeed = 0.6, Lunge = 5,
					Motion = 2, Stamina = 19, Reaction = "Knockback",
					HitboxSize = Vector3.new(5, 6, 8), HitboxOffset = CFrame.new(0, 0, -4),
				},
				Charged = {
					Windup = 0.18, Active = 0.14, Recovery = 0.5, ComboAt = 0.68,
					MoveSpeed = 0, RecoverySpeed = 0.5, Lunge = 9,
					Motion = 2.8, Stamina = 24, Reaction = "Knockdown",
					HitboxSize = Vector3.new(5, 5, 10), HitboxOffset = CFrame.new(0, 0, -5),
				},
				RunAttack = {
					Windup = 0.14, Active = 0.12, Recovery = 0.36, ComboAt = 0.4,
					MoveSpeed = 0.7, RecoverySpeed = 0.7, Lunge = 9,
					Motion = 1.2, Stamina = 10, Reaction = "Heavy",
					HitboxSize = Vector3.new(6, 5, 8), HitboxOffset = CFrame.new(0, 0, -4),
				},
				WideSlash = {
					Windup = 0.2, Active = 0.14, Recovery = 0.4, ComboAt = 0.55,
					MoveSpeed = 0.35, RecoverySpeed = 0.65, Lunge = 4,
					Motion = 1.4, Stamina = 14, Reaction = "Heavy",
					HitboxSize = Vector3.new(14, 5, 7), HitboxOffset = CFrame.new(0, 0, -3.5),
				},
				AirSlash = {
					Windup = 0.16, Active = 0.12, Recovery = 0.38, ComboAt = 0.45,
					MoveSpeed = 0.3, RecoverySpeed = 0.7, Lunge = 3, Plunge = 30,
					Motion = 1.6, Stamina = 14, Reaction = "Heavy",
					HitboxSize = Vector3.new(5, 7, 7), HitboxOffset = CFrame.new(0, -1, -3.5),
				},
			},
		},

		-- Unarmed (no Model). Light chain: left jab, right cross, left hook. Special (R): front kick that staggers.
		Fists = {
			DisplayName = "Fists",
			Style = "Unarmed",
			LightChain = { "Light1", "Light2", "Light3" },
			Special = "FrontKick",
			ChargeMin = 0.3,
			ChargeMax = 0.8,
			ChargeMaxHold = 1.8,
			ChargeMoveSpeed = 0.5,
			ChargedDamageScale = 1.4,
			BaseDamage = 5,
			DamageType = "Physical",
			Scaling = { Strength = 0.02 },

			Moves = {
				Light1 = {
					Windup = 0.1, Active = 0.08, Recovery = 0.22, ComboAt = 0.22,
					MoveSpeed = 0.55, RecoverySpeed = 0.85, Lunge = 2,
					Motion = 1, Stamina = 5, Reaction = "Light",
					HitboxSize = Vector3.new(4, 5, 5), HitboxOffset = CFrame.new(0, 0, -2.5),
				},
				Light2 = {
					Windup = 0.1, Active = 0.08, Recovery = 0.24, ComboAt = 0.22,
					MoveSpeed = 0.55, RecoverySpeed = 0.85, Lunge = 2.5,
					Motion = 1.2, Stamina = 5, Reaction = "Light",
					HitboxSize = Vector3.new(4, 5, 5), HitboxOffset = CFrame.new(0, 0, -2.5),
				},
				Light3 = {
					Windup = 0.16, Active = 0.1, Recovery = 0.34, ComboAt = 0.34,
					MoveSpeed = 0.4, RecoverySpeed = 0.75, Lunge = 3,
					Motion = 1.8, Stamina = 8, Reaction = "Heavy",
					HitboxSize = Vector3.new(6, 5, 5), HitboxOffset = CFrame.new(0, 0, -2.5),
				},
				Heavy = {
					Windup = 0.26, Active = 0.1, Recovery = 0.38, ComboAt = 0.5,
					MoveSpeed = 0.3, RecoverySpeed = 0.7, Lunge = 3,
					Motion = 2.6, Stamina = 14, Reaction = "Heavy",
					HitboxSize = Vector3.new(4, 6, 5), HitboxOffset = CFrame.new(0, 0, -2.5),
				},
				Charged = {
					Windup = 0.16, Active = 0.12, Recovery = 0.45, ComboAt = 0.55,
					MoveSpeed = 0, RecoverySpeed = 0.6, Lunge = 6,
					Motion = 3.6, Stamina = 18, Reaction = "Knockback",
					HitboxSize = Vector3.new(4, 5, 6), HitboxOffset = CFrame.new(0, 0, -3),
				},
				RunAttack = {
					Windup = 0.12, Active = 0.1, Recovery = 0.32, ComboAt = 0.36,
					MoveSpeed = 0.7, RecoverySpeed = 0.75, Lunge = 8,
					Motion = 1.6, Stamina = 8, Reaction = "Heavy",
					HitboxSize = Vector3.new(5, 5, 6), HitboxOffset = CFrame.new(0, 0, -3),
				},
				FrontKick = {
					Windup = 0.2, Active = 0.12, Recovery = 0.4, ComboAt = 0.5,
					MoveSpeed = 0.2, RecoverySpeed = 0.7, Lunge = 3,
					Motion = 2, Stamina = 12, Reaction = "Heavy", -- Heavy = Staggered
					HitboxSize = Vector3.new(4, 5, 6), HitboxOffset = CFrame.new(0, -0.5, -3),
				},
			},
		},
	},
}
