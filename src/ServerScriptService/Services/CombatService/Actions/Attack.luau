local Attack = {}
local AttackService

local KINDS = { Light = true, ChargeStart = true, ChargeRelease = true, RunAttack = true, AirHeavy = true, Special = true }

function Attack.Init(services)
	AttackService = services.AttackService
end

function Attack.Run(_player: Player, character: Model, kind: any)
	if KINDS[kind] then
		AttackService.Request(character, kind)
	end
end

return Attack
