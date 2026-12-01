-- Hold to block; a block started within ParryWindow of an incoming hit parries it instead.
return {
	Keys = { Enum.KeyCode.F, Enum.KeyCode.ButtonL1 },

	ParryWindow = 0.22, -- seconds after block start (server time) that count as a parry
	ParryRearm = 0.5, -- a new block press only opens a parry window if the last one started this long ago
	ParryReaction = "Parried", -- ReactionConfig entry applied to the attacker
	PerfectWindow = 0.1, -- a parry this soon after the block press is "perfect" (info.Perfect): stronger feedback only

	-- Placeholder recoil on the parried attacker (client, AnimationController.ParryRecoil) until a real Recoil clip exists.
	-- Poses: Euler degrees per joint at the peak; Peak/Duration in seconds; PerfectScale multiplies the poses.
	Recoil = {
		Enabled = false, -- off: the Recoil clips (08) play instead
		Peak = 0.07,
		Duration = 0.55,
		PerfectScale = 1.35,
		Poses = {
			RightShoulder = Vector3.new(55, 0, 20), -- weapon arm thrown up and out
			Waist = Vector3.new(14, 0, 0), -- chest knocked back
			WeaponGrip = Vector3.new(-40, 0, 0), -- blade kicked back in the hand
		},
	},

	GuardAngle = 75, -- degrees either side of facing that the block covers
	DamageTaken = 0.15, -- fraction of damage that gets through a block
	StaminaPerDamage = 1.2, -- stamina drained per point of blocked damage; at 0 the guard breaks
	GuardBreakReaction = "Heavy",
	MoveSpeed = 0.5,

	ParryColor = Color3.fromRGB(255, 200, 60),
	BlockColor = Color3.fromRGB(235, 235, 225),
}
