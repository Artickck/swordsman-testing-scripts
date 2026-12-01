local Config = require(script.Parent.Config.AttributeConfig)

-- Pure stat math, shared by server and client. Modifiers are { [name]: { Add: number?, Mult: number? } } keyed by
-- an attribute (Strength) or a derived value (MaxHealth); future equipment, buffs and armor plug in here.
local Stats = {}

local function applyModifiers(values: { [string]: number }, modifiers: { any }?)
	if not modifiers or #modifiers == 0 then return end
	local add, mult = {}, {}
	for _, modifier in modifiers do
		for name, m in modifier do
			add[name] = (add[name] or 0) + (m.Add or 0)
			mult[name] = (mult[name] or 1) * (m.Mult or 1)
		end
	end
	for name, value in values do
		values[name] = (value + (add[name] or 0)) * (mult[name] or 1)
	end
end

-- Returns derived resource maxima and the final (modified) attributes. Damage math is in Shared.Damage.
function Stats.Derive(base: { [string]: number }, modifiers: { any }?)
	local attributes = table.clone(base)
	for name, def in Config.Attributes do
		attributes[name] = attributes[name] or def.Default
	end
	applyModifiers(attributes, modifiers)

	local derived = {
		MaxHealth = Config.Health.Base + Config.Health.PerVitality * attributes.Vitality,
		MaxStamina = Config.Stamina.Base + Config.Stamina.PerEndurance * attributes.Endurance,
	}
	applyModifiers(derived, modifiers)
	derived.MaxHealth = math.max(math.floor(derived.MaxHealth), 1)
	derived.MaxStamina = math.max(math.floor(derived.MaxStamina), 1)
	return derived, attributes
end

return Stats
