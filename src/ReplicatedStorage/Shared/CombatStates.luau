local CombatStates = {
	Idle = "Idle",
	Charging = "Charging",
	Blocking = "Blocking",
	Attacking = "Attacking",
	Recovering = "Recovering",
	Dodging = "Dodging",
	Staggered = "Staggered",
	KnockedDown = "KnockedDown",
	Dead = "Dead",
}

local allowed = {
	Idle = { Attack = true, Dodge = true, Equip = true, Block = true },
	Blocking = { Attack = true, Dodge = true, Block = true },
	Charging = { Attack = true, Dodge = true },
	Attacking = { Attack = true },
	Recovering = { Attack = true, Dodge = true, Block = true },
	Dodging = {},
	Staggered = {},
	KnockedDown = {},
	Dead = {},
}

function CombatStates.CanAct(state: string, action: string): boolean
	local rules = allowed[state]
	return rules ~= nil and rules[action] == true
end

return CombatStates
