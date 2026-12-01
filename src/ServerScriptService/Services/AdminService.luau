local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.AdminConfig)

-- Handles CombatAction "Admin" requests ({Command, Value}). Fly/noclip are client-only (AdminController).
local AdminService = {}
local EnemyService, StaminaService, AttributeService
local flags: { [Player]: { [string]: boolean } } = {}
local spawnCount = 0

local FLAG_ATTRIBUTES = { God = "AdminGod", InfStamina = "AdminInfStamina" }

local function applyFlags(player: Player, character: Model)
	for flag, attribute in FLAG_ATTRIBUTES do
		character:SetAttribute(attribute, flags[player][flag] or nil)
	end
	if flags[player].God then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then humanoid.Health = humanoid.MaxHealth end
	end
	if flags[player].InfStamina then StaminaService.Refill(character) end
end

local function groundInFront(character: Model): CFrame?
	local root = character.PrimaryPart
	if not root then return nil end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	local origin = root.Position + look * Config.SpawnDistance
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, table.unpack(CollectionService:GetTagged("Enemy")) }
	local hit = workspace:Raycast(origin + Vector3.new(0, 10, 0), Vector3.new(0, -100, 0), params)
	local ground = if hit then hit.Position else origin - Vector3.new(0, 3, 0)
	return CFrame.lookAt(ground, ground - look)
end

local commands = {
	God = function(player, character, value)
		flags[player].God = value == true
		applyFlags(player, character)
	end,
	InfStamina = function(player, character, value)
		flags[player].InfStamina = value == true
		applyFlags(player, character)
	end,
	Spawn = function(_player, character, templateName)
		if not table.find(Config.Spawnable, templateName) then return end
		local at = groundInFront(character)
		if not at then return end
		spawnCount += 1
		local enemy = EnemyService.Spawn(templateName, at, templateName .. "_Admin" .. spawnCount)
		if enemy then enemy:SetAttribute("AdminSpawned", true) end
	end,
	Heal = function(_player, character)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then humanoid.Health = humanoid.MaxHealth end
		StaminaService.Refill(character)
	end,
	Attribute = function(player, _character, value)
		if typeof(value) ~= "table" or typeof(value.Name) ~= "string" or typeof(value.Delta) ~= "number" then return end
		local current = AttributeService.Get(player, value.Name)
		if current then AttributeService.Set(player, value.Name, current + value.Delta) end
	end,
	ResetAttributes = function(player)
		AttributeService.Reset(player)
	end,
	Debug = function(_player, _character, value)
		workspace:SetAttribute("DebugView", value == true)
	end,
	ClearSpawned = function()
		for _, enemy in CollectionService:GetTagged("Enemy") do
			if enemy:GetAttribute("AdminSpawned") then enemy:Destroy() end
		end
	end,
}

function AdminService.Init(services)
	EnemyService = services.EnemyService
	StaminaService = services.StaminaService
	AttributeService = services.AttributeService
end

function AdminService.Start()
	local function onPlayer(player: Player)
		flags[player] = {}
		player.CharacterAdded:Connect(function(character)
			task.defer(applyFlags, player, character)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do onPlayer(player) end
	Players.PlayerRemoving:Connect(function(player) flags[player] = nil end)
	workspace:SetAttribute("DebugView", Config.DebugViewDefault)

	Net.Action.OnServerEvent:Connect(function(player, actionName, payload)
		if actionName ~= "Admin" or typeof(payload) ~= "table" or not Config.IsAdmin(player) then return end
		local command = commands[payload.Command]
		local character = player.Character
		if command and character and flags[player] then
			command(player, character, payload.Value)
		end
	end)
end

return AdminService
