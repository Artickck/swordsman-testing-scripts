local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Damage = require(ReplicatedStorage.Shared.Damage)
local Config = require(ReplicatedStorage.Shared.Config.DamageConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local EnemyConfig = require(ReplicatedStorage.Shared.Config.EnemyConfig)

-- Resolves every hit's final damage (players and enemies, melee and projectiles) with Shared.Damage.
-- Players: attributes from AttributeService, scaling from the attacking weapon. Enemies: EnemyConfig type Attributes/Scaling.
local DamageService = {}
local AttributeService

local function enemyDef(model: Model)
	return EnemyConfig.Types[model:GetAttribute("AI")]
end

local function attributesOf(model: Model)
	if Players:GetPlayerFromCharacter(model) then return AttributeService.GetAttributes(model) end
	local def = enemyDef(model)
	return def and def.Attributes or Config.EnemyAttributes
end

local function scalingOf(model: Model, info)
	if Players:GetPlayerFromCharacter(model) then
		local weapon = info.Weapon and WeaponConfig.Weapons[info.Weapon]
		return weapon and weapon.Scaling or Config.DefaultScaling
	end
	local def = enemyDef(model)
	return def and def.Scaling or Config.DefaultScaling
end

-- Called once per hit by HitService.ApplyDamage, before guards (block/parry/shield) adjust it.
-- info.Damage arrives as the pre-scaling base; info.BaseDamage keeps it so resolving twice can't stack.
function DamageService.Resolve(attacker: Model, target: Model, info)
	info.DamageType = info.DamageType or Config.DefaultType
	info.BaseDamage = info.BaseDamage or info.Damage
	info.Damage = Damage.Calculate(info.BaseDamage, info.DamageType, scalingOf(attacker, info), attributesOf(attacker), attributesOf(target))
end

function DamageService.Init(services)
	AttributeService = services.AttributeService
end

return DamageService
