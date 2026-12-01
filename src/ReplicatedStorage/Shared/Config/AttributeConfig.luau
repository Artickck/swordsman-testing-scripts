-- Player attributes and the formulas that turn them into combat values (Shared.Stats, AttributeService).
-- All-default attributes reproduce the pre-attribute numbers: 100 HP, 100 stamina, 1x damage, 0% reduction.
-- Strength/Defense effects on damage live in DamageConfig + WeaponConfig scaling (Shared.Damage).
return {
	Order = { "Vitality", "Endurance", "Strength", "Defense" },
	Attributes = {
		Vitality = { Default = 10, Min = 1, Max = 99 },
		Endurance = { Default = 10, Min = 1, Max = 99 },
		Strength = { Default = 10, Min = 1, Max = 99 },
		Defense = { Default = 10, Min = 1, Max = 99 },
	},

	Health = { Base = 50, PerVitality = 5 }, -- MaxHealth = Base + PerVitality * Vitality
	Stamina = { Base = 50, PerEndurance = 5 }, -- MaxStamina = Base + PerEndurance * Endurance

	AdminStep = 5, -- +/- step in the F2 admin panel
}
