local RunService = game:GetService("RunService")

-- Debug/admin panel. The server re-checks IsAdmin on every request.
local AdminConfig = {
	ToggleKey = Enum.KeyCode.F2,
	AllowInStudio = true,
	AllowOwner = true,
	UserIds = {} :: { number },
	FlySpeed = 50,
	FlySprintMultiplier = 2.5,
	FlyUpKey = Enum.KeyCode.Space,
	FlyDownKey = Enum.KeyCode.Z, -- Q is lock-on, Ctrl/C dodge
	SpawnDistance = 12,
	SpeedSteps = { 1, 1.5, 2, 3 }, -- walk/sprint multipliers cycled by the Speed button
	DebugViewDefault = false, -- red hitboxes, blue i-frame and yellow enemy-attack highlights
	Spawnable = { "Dummy", "Brute", "Shieldbearer", "Archer" }, -- template names in ServerStorage.Enemies
}

function AdminConfig.IsAdmin(player: Player): boolean
	return (AdminConfig.AllowInStudio and RunService:IsStudio())
		or (AdminConfig.AllowOwner and game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
		or table.find(AdminConfig.UserIds, player.UserId) ~= nil
end

return AdminConfig
