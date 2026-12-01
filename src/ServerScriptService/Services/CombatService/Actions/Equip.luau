local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.WeaponConfig)

local Equip = {}
local WeaponService

function Equip.Init(services)
	WeaponService = services.WeaponService
end

function Equip.Run(_player: Player, character: Model, weaponName: any)
	if (table.find(Config.Loadout, weaponName) or weaponName == Config.Unarmed) and character:GetAttribute("Weapon") ~= weaponName then
		WeaponService.Equip(character, weaponName)
	end
end

return Equip
