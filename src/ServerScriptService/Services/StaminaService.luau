local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.StaminaConfig)

-- Authoritative stamina; replicated to clients as character attributes "Stamina" / "MaxStamina".
-- Max comes from Endurance: AttributeService calls SetMax on spawn (which starts tracking) and on attribute changes.
local StaminaService = {}
local tracked: { [Model]: { Value: number, Max: number, RegenAt: number } } = {}
local NO_REGEN = { [CombatStates.Charging] = true, [CombatStates.Blocking] = true }

function StaminaService.SetMax(character: Model, max: number, refill: boolean?)
	local stamina = tracked[character]
	if not stamina then
		stamina = { Value = max, Max = max, RegenAt = 0 }
		tracked[character] = stamina
		character.Destroying:Connect(function()
			tracked[character] = nil
		end)
	end
	stamina.Max = max
	stamina.Value = if refill then max else math.min(stamina.Value, max)
	character:SetAttribute("MaxStamina", max)
	character:SetAttribute("Stamina", stamina.Value)
end

-- Untracked models (enemies) never run out.
function StaminaService.CanSpend(character: Model, amount: number?): boolean
	local stamina = tracked[character]
	return stamina == nil or (stamina.Value > 0 and stamina.Value >= (amount or 0))
end

function StaminaService.Get(character: Model): number?
	local stamina = tracked[character]
	return stamina and stamina.Value
end

function StaminaService.Spend(character: Model, amount: number?)
	local stamina = tracked[character]
	if not stamina or not amount or amount <= 0 or character:GetAttribute("AdminInfStamina") then return end
	stamina.Value = math.max(stamina.Value - amount, 0)
	stamina.RegenAt = os.clock() + (if stamina.Value == 0 then Config.ExhaustedRegenDelay else Config.RegenDelay)
	character:SetAttribute("Stamina", stamina.Value)
end

function StaminaService.Refill(character: Model)
	local stamina = tracked[character]
	if not stamina then return end
	stamina.Value = stamina.Max
	character:SetAttribute("Stamina", stamina.Value)
end

function StaminaService.Start()
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for character, stamina in tracked do
			if stamina.Value < stamina.Max and now >= stamina.RegenAt
				and not NO_REGEN[character:GetAttribute("CombatState")] then
				stamina.Value = math.min(stamina.Value + Config.RegenPerSecond * dt, stamina.Max)
				character:SetAttribute("Stamina", stamina.Value)
			end
		end
	end)
end

return StaminaService
