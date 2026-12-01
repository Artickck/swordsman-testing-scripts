-- Hit reactions, keyed by the Reaction a move passes to HitService.
-- State/Duration: server CombatState applied to the target. Knockback: horizontal studs/s at hit, decays over KnockbackTime.
-- Priority: a hit only interrupts a reaction of equal or lower priority (no flinch-resetting a knockdown).
-- Tilt/Peak: client placeholder lean (degrees, seconds to peak). Knockdown: Fall/GetUp seconds of the down pose.
return {
	HyperArmorIgnores = { Light = true, Heavy = true },
	GetUpIFrames = 0.35,

	Reactions = {
		Light = { State = "Staggered", Duration = 0.3, Priority = 1, Knockback = 8, KnockbackTime = 0.15, Tilt = 12, Peak = 0.05 },
		Heavy = { State = "Staggered", Duration = 0.65, Priority = 2, Knockback = 16, KnockbackTime = 0.25, Tilt = 28, Peak = 0.08 },
		Knockback = { State = "Staggered", Duration = 0.8, Priority = 3, Knockback = 55, KnockbackTime = 0.4, Tilt = 38, Peak = 0.1 },
		Parried = { State = "Staggered", Duration = 1.1, Priority = 3, Knockback = 14, KnockbackTime = 0.2, Tilt = 30, Peak = 0.08 },
		Knockdown = { State = "KnockedDown", Duration = 1.7, Priority = 4, Knockback = 35, KnockbackTime = 0.35, Fall = 0.3, GetUp = 0.5, Drop = 2.4 },
		Death = { State = "Dead", Priority = 5, Knockback = 40, KnockbackTime = 0.35 },
	},
}
