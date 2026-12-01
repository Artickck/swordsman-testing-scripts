-- XP and leveling (ProgressionService). Enemy XP rewards live in EnemyConfig.Types.<type>.XP.
return {
	StartLevel = 1,
	MaxLevel = 50,
	-- XP needed to go from level L to L+1 = floor(XPBase * L ^ XPExponent)  (100, 282, 519, 800, ...)
	XPBase = 100,
	XPExponent = 1.5,
	PointsPerLevel = 3,
	DefaultEnemyXP = 10, -- Enemy-tagged models whose type sets no XP (passive dummies)
}
