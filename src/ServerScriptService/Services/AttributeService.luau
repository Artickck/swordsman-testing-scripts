local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.AttributeConfig)
local Stats = require(ReplicatedStorage.Shared.Stats)
local Damage = require(ReplicatedStorage.Shared.Damage)

--[[ Player stat pipeline (server-authoritative):
	base attributes   Player attributes "Vitality", "Endurance", "Strength", "Defense" (persist across respawns)
	+ modifiers       AddModifier/RemoveModifier (unused yet: equipment, buffs)
	-> derived        Stats.Derive, written to the character: Humanoid.MaxHealth, "MaxStamina",
	                  "PhysicalDamageReduction" (readout only; DamageService uses GetAttributes)
	Current resources stay separate: Humanoid.Health and StaminaService ("Stamina"). ]]
local AttributeService = {}
local StaminaService
local modifiers: { [Player]: { [string]: any } } = {}
local derived: { [Model]: any } = setmetatable({}, { __mode = "k" })
local finals: { [Model]: { [string]: number } } = setmetatable({}, { __mode = "k" })

local function apply(player: Player, fresh: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not modifiers[player] then return end

	local base, list = {}, {}
	for name in Config.Attributes do base[name] = player:GetAttribute(name) end
	for _, modifier in modifiers[player] do table.insert(list, modifier) end
	local values, attributes = Stats.Derive(base, list)
	derived[character] = values
	finals[character] = attributes

	humanoid.MaxHealth = values.MaxHealth
	humanoid.Health = if fresh then values.MaxHealth else math.min(humanoid.Health, values.MaxHealth)
	StaminaService.SetMax(character, values.MaxStamina, fresh)
	character:SetAttribute("PhysicalDamageReduction", Damage.Resistance("Physical", attributes))
end

function AttributeService.Get(player: Player, name: string): number?
	return player:GetAttribute(name)
end

-- Clamped to the attribute's Min/Max; derived values update through AttributeChanged.
function AttributeService.Set(player: Player, name: string, value: number)
	local def = Config.Attributes[name]
	if not def or typeof(value) ~= "number" then return end
	player:SetAttribute(name, math.clamp(math.round(value), def.Min, def.Max))
end

function AttributeService.Reset(player: Player)
	for name, def in Config.Attributes do player:SetAttribute(name, def.Default) end
end

function AttributeService.AddModifier(player: Player, id: string, modifier)
	if not modifiers[player] then return end
	modifiers[player][id] = modifier
	apply(player, false)
end

function AttributeService.RemoveModifier(player: Player, id: string)
	if not modifiers[player] then return end
	modifiers[player][id] = nil
	apply(player, false)
end

function AttributeService.GetDerived(character: Model)
	return derived[character]
end

-- Final attributes (base + modifiers) of a player character; used by DamageService.
function AttributeService.GetAttributes(character: Model): { [string]: number }?
	return finals[character]
end

function AttributeService.Init(services)
	StaminaService = services.StaminaService
end

function AttributeService.Start()
	local function onCharacter(player: Player, character: Model)
		character:WaitForChild("Humanoid")
		if player.Character == character then apply(player, true) end
	end
	local function onPlayer(player: Player)
		modifiers[player] = {}
		for name, def in Config.Attributes do
			if player:GetAttribute(name) == nil then player:SetAttribute(name, def.Default) end
		end
		player.AttributeChanged:Connect(function(name)
			if Config.Attributes[name] then apply(player, false) end
		end)
		player.CharacterAdded:Connect(function(character) onCharacter(player, character) end)
		if player.Character then task.spawn(onCharacter, player, player.Character) end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do onPlayer(player) end
	Players.PlayerRemoving:Connect(function(player) modifiers[player] = nil end)
end

return AttributeService
