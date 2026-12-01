-- Damage formula constants (Shared.Damage). Weapon base damage/scaling live in WeaponConfig, enemy stats in EnemyConfig.
return {
	Reference = 10, -- attribute value at which scaling and resistance are neutral (x1, 0%)
	MinScale = 0.5, -- attacker scaling never drops below this
	DefaultType = "Physical",
	-- Each damage type names the target attribute that resists it. Add new types here (e.g. Fire = { Resist = "FireResist" }).
	Types = {
		Physical = { Resist = "Defense", PerPoint = 0.02, Min = -0.5, Max = 0.75 },
	},
	-- Scaling for attackers without weapon scaling (enemies unless their EnemyConfig type sets Scaling).
	DefaultScaling = { Strength = 0.03 },
	-- Stats for Enemy-tagged models whose EnemyConfig type has no Attributes (passive dummies).
	EnemyAttributes = { Strength = 10, Defense = 10 },
}
