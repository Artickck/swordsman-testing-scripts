local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Stats = require(ReplicatedStorage.Shared.Stats)
local Config = require(ReplicatedStorage.Shared.Config.ProgressionConfig)
local AttributeConfig = require(ReplicatedStorage.Shared.Config.AttributeConfig)
local EnemyConfig = require(ReplicatedStorage.Shared.Config.EnemyConfig)

--[[ XP and leveling (server-authoritative). Stored as Player attributes so they survive respawns:
	"Level", "XP" (progress into the current level), "TotalXP", "AttributePoints".
	Attributes themselves stay in AttributeService; spending a point raises one attribute by 1.
	Client spends with CombatAction "SpendPoint" (attribute name). ]]
local ProgressionService = {}
local AttributeService

local function enemyXP(enemy: Model): number
	local def = EnemyConfig.Types[enemy:GetAttribute("AI")]
	return def and def.XP or Config.DefaultEnemyXP
end

-- Adds XP, carrying excess over and applying as many level-ups as it covers. Returns levels gained.
function ProgressionService.AddXP(player: Player, amount: number): number
	if typeof(amount) ~= "number" or amount ~= amount or amount <= 0 then return 0 end
	amount = math.floor(amount)
	local start = player:GetAttribute("Level")
	local level, xp, points = start, player:GetAttribute("XP") + amount, player:GetAttribute("AttributePoints")
	while level < Config.MaxLevel and xp >= Stats.XPToNext(level) do
		xp -= Stats.XPToNext(level)
		level += 1
		points += Config.PointsPerLevel
	end
	if level >= Config.MaxLevel then xp = 0 end
	player:SetAttribute("TotalXP", player:GetAttribute("TotalXP") + amount)
	player:SetAttribute("XP", xp)
	player:SetAttribute("AttributePoints", points)
	player:SetAttribute("Level", level)
	return level - start
end

function ProgressionService.SpendPoint(player: Player, attribute: string): boolean
	local def = AttributeConfig.Attributes[attribute]
	local points = player:GetAttribute("AttributePoints") or 0
	local current = def and AttributeService.Get(player, attribute)
	if not current or points < 1 or current >= def.Max then return false end
	player:SetAttribute("AttributePoints", points - 1)
	AttributeService.Set(player, attribute, current + 1)
	return true
end

-- Back to a fresh character: start level, no XP or points, default attributes.
function ProgressionService.Reset(player: Player)
	player:SetAttribute("Level", Config.StartLevel)
	player:SetAttribute("XP", 0)
	player:SetAttribute("TotalXP", 0)
	player:SetAttribute("AttributePoints", 0)
	AttributeService.Reset(player)
end

-- Killing blow on an Enemy by a player awards that enemy's XP once (XPAwarded marks the corpse).
local function onHit(attacker: Model, target: Model, info)
	if not info.Killed or target:GetAttribute("XPAwarded") or not CollectionService:HasTag(target, "Enemy") then return end
	local player = Players:GetPlayerFromCharacter(attacker)
	if not player then return end
	target:SetAttribute("XPAwarded", true)
	info.XP = enemyXP(target)
	ProgressionService.AddXP(player, info.XP)
end

function ProgressionService.Init(services)
	AttributeService = services.AttributeService
	services.HitService.OnHit(onHit)
end

function ProgressionService.Start()
	local function onPlayer(player: Player)
		if player:GetAttribute("Level") == nil then
			player:SetAttribute("Level", Config.StartLevel)
			player:SetAttribute("XP", 0)
			player:SetAttribute("TotalXP", 0)
			player:SetAttribute("AttributePoints", 0)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do onPlayer(player) end

	Net.Action.OnServerEvent:Connect(function(player, actionName, attribute)
		if actionName == "SpendPoint" and typeof(attribute) == "string" then
			ProgressionService.SpendPoint(player, attribute)
		end
	end)
end

return ProgressionService
