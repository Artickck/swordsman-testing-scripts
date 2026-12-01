-- AI enemy types. A model opts in with attribute AI = <type name> (plus the Enemy tag).
-- Attack = ordered Hits; each hit: Windup (telegraphed) -> Active (hitbox open). Recovery after the last hit is the punish window.
-- PunishWeight (optional): Weight used while the player is recovering from or charging an attack.
-- Dash (optional): { Time, MaxDistance, Reach } moves the enemy forward during the last Time seconds of the windup so it
-- arrives Reach studs from the target as the swing lands (capped at MaxDistance).
-- Attributes: { Strength, Defense } used by Shared.Damage (independent of player attributes; missing = DamageConfig.Reference).
-- Scaling (optional): attack scaling, defaults to DamageConfig.DefaultScaling. Hit Damage is the pre-scaling base.
-- Lunge (optional): studs travelled forward during the hit's Active window. HitboxTime (optional): hitbox lifetime if shorter than Active. TrackTurnSpeed: rad/s the enemy can turn during the windup.
local EnemyConfig = {
	ThinkRate = 0.1,
	TelegraphDebug = true, -- placeholder Highlight on telegraphing enemies (client)

	-- Hybrid navigation: steer straight at the target when a body-width sweep is clear, otherwise follow a PathfindingService path.
	Navigation = {
		RadiusPadding = 0.5, -- added to the body radius for the clearance sweep and AgentRadius
		StepClearance = 1.2, -- sweep height above the feet; obstacles lower than this (steps) don't block direct steering
		MaxDirectHeight = 3, -- height difference to the target above which a path is always used
		RepathInterval = 0.4,
		RepathDistance = 3, -- target moved this far since the last path -> repath early
		WaypointSpacing = 4,
		WaypointReach = 2,
		StuckTime = 1, -- moved less than StuckDistance over StuckTime -> sidestep + forced path
		StuckDistance = 1,
		SidestepTime = 0.45,
		ForcePathTime = 2,
	},

	-- Brain level for every AI enemy. Override per enemy with a string attribute "Intelligence" on its model/template.
	Intelligence = "Normal", -- "Dumb" | "Normal" | "Smart"
	Levels = {
		-- TakeTurns: wait for a free turn and circle meanwhile. Punish: attack early (and favour Slam) while the player
		-- recovers from or charges an attack. WaitForDowned: don't swing at a knocked-down player. DodgeChance: per player swing in range.
		Dumb = { TakeTurns = false, Punish = false, WaitForDowned = false, DodgeChance = 0, AttackDelayScale = 1.4, TrackScale = 0.6 },
		Normal = { TakeTurns = true, Punish = true, WaitForDowned = true, DodgeChance = 0.15, AttackDelayScale = 1, TrackScale = 1 },
		Smart = { TakeTurns = true, Punish = true, WaitForDowned = true, DodgeChance = 0.3, AttackDelayScale = 0.75, TrackScale = 1.3 },
	},

	-- Group tactics: enemies on the same player take turns. Only the turn holder closes in and attacks;
	-- the rest circle at WaitRadius, spread apart, facing the player.
	Group = {
		MaxAttackers = 1, -- enemies allowed to attack the same player at once
		TurnGap = { 0.4, 0.9 }, -- pause after one turn ends before the next enemy may start
		TurnTimeout = 3, -- give the turn up if no attack has started by then
		WaitRadius = 13,
		RadiusJitter = 2, -- per-enemy random offset so the ring isn't perfectly even
		SeparationRadius = 7,
	},

	-- Enemy dodge: when the player starts a swing within Range (chance from the brain level).
	Dodge = { Range = 9, Time = 0.35, IFrames = 0.25, Distance = 8, Cooldown = 2.5 },

	Types = {
		Brute = {
			Weapon = "IronGreatsword", -- WeaponConfig.Weapons key (cosmetic + Hit info)
			Attributes = { Strength = 10, Defense = 14 },
			HitboxScale = 1, -- scales every attack hitbox's width/depth (and forward offset) for this type
			AggroRange = 60,
			LeashRange = 90,
			Spacing = { Min = 6, Max = 10 }, -- preferred distance band while waiting to attack
			ChaseSpeed = 14,
			StrafeSpeed = 6,
			BackoffSpeed = 8,
			TurnSpeed = 8,
			AttackDelay = { 1.0, 2.2 }, -- random pause between attacks
			StrafeSwitch = { 1.2, 2.5 },
			ReactionGrace = 0.5, -- pause after recovering from a stagger/knockdown

			Attacks = {
				Sweep = {
					Weight = 4, PunishWeight = 4, MinRange = 0, MaxRange = 8, Cooldown = 2.5, Recovery = 0.7,
					TelegraphColor = Color3.fromRGB(255, 170, 40),
					Hits = {
						{ Windup = 0.5, Active = 0.14, TrackTurnSpeed = 5, Damage = 5, Reaction = "Light",
							Dash = { Time = 0.2, MaxDistance = 4, Reach = 4.5 },
							HitboxSize = Vector3.new(8, 5, 6), HitboxOffset = CFrame.new(0, 0, -3.5) },
						{ Windup = 0.45, Active = 0.14, TrackTurnSpeed = 4, Damage = 6, Reaction = "Heavy",
							Dash = { Time = 0.2, MaxDistance = 3, Reach = 4.5 },
							HitboxSize = Vector3.new(8, 5, 6), HitboxOffset = CFrame.new(0, 0, -3.5) },
					},
				},
				Slam = {
					Weight = 3, PunishWeight = 9, MinRange = 0, MaxRange = 9, Cooldown = 4, Recovery = 1.2,
					HyperArmor = true,
					TelegraphColor = Color3.fromRGB(255, 40, 40),
					Hits = {
						{ Windup = 0.55, Active = 0.16, TrackTurnSpeed = 3, Damage = 13, Reaction = "Knockdown",
							Dash = { Time = 0.25, MaxDistance = 4, Reach = 5 },
							HitboxSize = Vector3.new(6, 7, 7), HitboxOffset = CFrame.new(0, -1, -3.75),
							Unblockable = true, -- holding block doesn't help: dodge it (i-frames) or parry it
							WeaponGlow = Color3.fromRGB(255, 30, 20) }, -- red glow on the weapon, ramping up over the windup
					},
				},
				Lunge = {
					Weight = 3, MinRange = 10, MaxRange = 20, Cooldown = 5, Recovery = 0.9,
					TelegraphColor = Color3.fromRGB(255, 230, 60),
					Hits = {
						{ Windup = 0.55, Active = 0.14, TrackTurnSpeed = 6, Damage = 9, Reaction = "Knockback",
							Dash = { Time = 0.3, MaxDistance = 16, Reach = 4 },
							HitboxSize = Vector3.new(5, 5, 5), HitboxOffset = CFrame.new(0, 0, -3) },
					},
				},
			},
		},
	},
}

-- Shieldbearer: guards frontal light hits with its shield (Guard), bashes a target that stays close (CloseAttack),
-- now and then drops the guard to slash. Heavy hits (any attack not in Guard.LightAttacks) break the guard.
EnemyConfig.Types.Shieldbearer = {
	Weapon = "IronSword",
	Attributes = { Strength = 10, Defense = 12 },
	HitboxScale = 1,
	AggroRange = 60,
	LeashRange = 90,
	Spacing = { Min = 4, Max = 7 },
	ChaseSpeed = 11,
	StrafeSpeed = 5,
	BackoffSpeed = 6,
	TurnSpeed = 6,
	AttackDelay = { 1.6, 2.8 },
	StrafeSwitch = { 1.5, 3 },
	ReactionGrace = 0.5,
	NoDodge = true,
	Guard = {
		Angle = 70, -- degrees either side of facing
		BlockedDamage = 0, -- damage multiplier on a blocked light hit
		LightAttacks = { Light1 = true, Light2 = true, Light3 = true, Light1Chain = true, RunAttack = true },
		BreakDamage = 0.5, -- damage multiplier when a heavy hit breaks the guard
		BreakReaction = "Heavy",
		BreakTime = 1.2, -- guard stays down this long (opening)
	},
	CloseAttack = { Range = 5, Time = 1.2, Attack = "ShieldBash" }, -- target within Range for Time -> forced attack
	Attacks = {
		ShieldBash = {
			Weight = 1, PunishWeight = 0, MinRange = 0, MaxRange = 6, Cooldown = 3, Recovery = 0.6,
			TelegraphColor = Color3.fromRGB(120, 170, 255),
			Hits = { {
				Clip = "ShieldBash", Windup = 0.45, Active = 0.15, TrackTurnSpeed = 6, Damage = 5, Reaction = "Knockback",
				Dash = { Time = 0.2, MaxDistance = 4, Reach = 3 },
				HitboxSize = Vector3.new(6, 5, 4), HitboxOffset = CFrame.new(0, 0, -2.5),
			} },
		},
		SwordSlash = {
			Weight = 3, PunishWeight = 0, MinRange = 0, MaxRange = 7, Cooldown = 2, Recovery = 0.7, -- PunishWeight 0: stays behind its shield instead of punishing
			TelegraphColor = Color3.fromRGB(255, 170, 40),
			Hits = { {
				Clip = "SwordSlash", Windup = 0.5, Active = 0.14, TrackTurnSpeed = 5, Damage = 6, Reaction = "Light",
				Dash = { Time = 0.2, MaxDistance = 3, Reach = 4 },
				HitboxSize = Vector3.new(7, 5, 5), HitboxOffset = CFrame.new(0, 0, -3),
			} },
		},
	},
}

-- Archer: keeps Spacing, retreats from a close target for at most Retreat.MaxTime (then holds for Retreat.Rest),
-- needs line of sight to shoot. Hits with Projectile fire an arrow at the end of the windup instead of a hitbox.
-- Projectile: Speed (studs/s), Gravity (studs/s^2), Spread (degrees), Lead (0..1 of target velocity), MaxRange, Radius.
EnemyConfig.Types.Archer = {
	Attributes = { Strength = 10, Defense = 6 },
	AggroRange = 70,
	LeashRange = 100,
	Ranged = true,
	Spacing = { Min = 12, Max = 24 },
	Retreat = { MaxTime = 1.5, Rest = 2.5 },
	ChaseSpeed = 12,
	StrafeSpeed = 6,
	BackoffSpeed = 9,
	TurnSpeed = 8,
	AttackDelay = { 1.2, 2.2 },
	StrafeSwitch = { 1.2, 2.5 },
	ReactionGrace = 0.5,
	Attacks = {
		Shot = {
			Weight = 4, MinRange = 0, MaxRange = 40, Cooldown = 1.2, Recovery = 0.5,
			TelegraphColor = Color3.fromRGB(120, 200, 255),
			Hits = { {
				Clip = "Shot", Windup = 0.8, Active = 0.1, TrackTurnSpeed = 6, Damage = 6, Reaction = "Light",
				Projectile = { Speed = 95, Gravity = 15, Spread = 2.5, Lead = 0, MaxRange = 90, Radius = 0.35 },
			} },
		},
		AimedShot = {
			Weight = 2, MinRange = 12, MaxRange = 50, Cooldown = 6, Recovery = 0.7,
			TelegraphColor = Color3.fromRGB(255, 60, 200),
			Hits = { {
				Clip = "AimedShot", Windup = 1.6, Active = 0.1, TrackTurnSpeed = 8, Damage = 12, Reaction = "Heavy",
				Projectile = { Speed = 160, Gravity = 8, Spread = 0, Lead = 0.8, MaxRange = 110, Radius = 0.35 },
			} },
		},
	},
}

-- Dummy: same behaviour as the Brute, wielding the one-handed sword.
local dummy = table.clone(EnemyConfig.Types.Brute)
dummy.Weapon = "IronSword"
dummy.HitboxScale = 0.85 -- shorter blade
dummy.Attributes = { Strength = 10, Defense = 10 }
-- The unblockable, glowing slam is the Brute's alone.
dummy.Attacks = table.clone(dummy.Attacks)
dummy.Attacks.Slam = table.clone(dummy.Attacks.Slam)
local slamHit = table.clone(dummy.Attacks.Slam.Hits[1])
slamHit.Unblockable, slamHit.WeaponGlow = nil, nil
dummy.Attacks.Slam.Hits = { slamHit }
EnemyConfig.Types.Dummy = dummy

return EnemyConfig
