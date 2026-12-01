local Config = require(script.Parent.Config.DamageConfig)

--[[ The damage formula (pure; DamageService resolves every hit with it, the client can preview it):
	final      = Base * Scale * (1 - Resistance)
	Scale      = max(1 + sum(Scaling[attr] * (attacker[attr] - Reference)), MinScale)
	Resistance = clamp(Type.PerPoint * (target[Type.Resist] - Reference), Type.Min, Type.Max)
	Missing attributes count as Reference. ]]
local Damage = {}

function Damage.Scale(scaling: { [string]: number }?, attributes: { [string]: number }?): number
	local scale = 1
	for attribute, coefficient in scaling or {} do
		scale += coefficient * ((attributes and attributes[attribute] or Config.Reference) - Config.Reference)
	end
	return math.max(scale, Config.MinScale)
end

function Damage.Resistance(damageType: string, attributes: { [string]: number }?): number
	local def = Config.Types[damageType]
	if not def then return 0 end
	local value = attributes and attributes[def.Resist] or Config.Reference
	return math.clamp(def.PerPoint * (value - Config.Reference), def.Min, def.Max)
end

function Damage.Calculate(base: number, damageType: string, scaling, attackerAttributes, targetAttributes): (number, number, number)
	local scale = Damage.Scale(scaling, attackerAttributes)
	local resistance = Damage.Resistance(damageType, targetAttributes)
	return base * scale * (1 - resistance), scale, resistance
end

-- Pre-scaling damage of a weapon move: weapon BaseDamage * move Motion, raised by charge (0..1).
function Damage.MoveBase(weapon, move, charge: number?): number
	return weapon.BaseDamage * move.Motion * (1 + ((weapon.ChargedDamageScale or 1) - 1) * (charge or 0))
end

return Damage
