-- Per-move costs live in WeaponConfig (Moves.<name>.Stamina). Max stamina comes from Endurance (AttributeConfig).
return {
	RegenPerSecond = 35,
	RegenDelay = 0.9, -- after spending
	ExhaustedRegenDelay = 1.6, -- after hitting 0

	Hud = {
		Width = 260,
		Height = 8,
		Position = UDim2.new(0.5, 0, 1, -40),
		HideDelay = 1.5, -- seconds at full before the bar fades out
		Color = Color3.fromRGB(196, 214, 92),
		ExhaustedColor = Color3.fromRGB(214, 70, 60),
		TrailColor = Color3.fromRGB(235, 225, 200),
	},
}
