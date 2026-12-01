local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config.CombatConfig).Enemy
local AIConfig = require(ReplicatedStorage.Shared.Config.EnemyConfig)
local Brain = require(script.Brain)

local EnemyService = {}
local StateService, WeaponService

function EnemyService.Init(services)
	StateService = services.StateService
	WeaponService = services.WeaponService
	Brain.Init(services)
end

-- Enemies with an AI attribute naming an EnemyConfig type get a weapon and a Brain; others stay passive dummies.
local function setup(enemy: Model)
	StateService.Register(enemy)
	local def = AIConfig.Types[enemy:GetAttribute("AI")]
	if def and enemy:IsDescendantOf(workspace) then
		if def.Weapon then WeaponService.Equip(enemy, def.Weapon) end
		Brain.new(enemy, def)
	end
end

local function onDeath(enemy: Model, respawn: () -> ())
	if not Config.RespawnDelay then return end
	(enemy:WaitForChild("Humanoid") :: Humanoid).Died:Once(function()
		task.wait(Config.RespawnDelay)
		enemy:Destroy()
		respawn()
	end)
end

local function respawnOnDeath(enemy: Model, template: Model, parent: Instance)
	onDeath(enemy, function()
		local clone = template:Clone()
		clone.Parent = parent
		respawnOnDeath(clone, template, parent)
	end)
end

-- Spawn point: part in Workspace.Arena.EnemySpawns with attribute Enemy = template name in ServerStorage.Enemies.
-- The enemy stands on the point, facing its LookVector; AI enemies go in Workspace.Enemies, others in Workspace.Dummies.
-- Clones ServerStorage.Enemies[templateName] standing on groundCFrame (feet at its position, facing its LookVector).
function EnemyService.Spawn(templateName: string, groundCFrame: CFrame, name: string?): Model?
	local template = ServerStorage.Enemies:FindFirstChild(templateName)
	if not template then return nil end
	local enemy = template:Clone() :: Model
	enemy.Name = name or templateName
	local box, size = enemy:GetBoundingBox()
	local pivotAboveFeet = enemy:GetPivot().Position.Y - (box.Position.Y - size.Y / 2)
	enemy:PivotTo(groundCFrame * CFrame.new(0, pivotAboveFeet, 0))
	enemy:AddTag("Enemy")
	enemy.Parent = workspace:FindFirstChild(enemy:GetAttribute("AI") and "Enemies" or "Dummies") or workspace
	return enemy
end

local function spawnAt(point: BasePart)
	local enemy = EnemyService.Spawn(point:GetAttribute("Enemy"), point.CFrame * CFrame.new(0, point.Size.Y / 2, 0), point.Name)
	if not enemy then
		warn("EnemySpawn", point:GetFullName(), "has no template", point:GetAttribute("Enemy"))
		return
	end
	onDeath(enemy, function() spawnAt(point) end)
end

function EnemyService.Start()
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(setup)
	for _, enemy in CollectionService:GetTagged("Enemy") do
		if Config.RespawnDelay and enemy:IsDescendantOf(workspace) then
			respawnOnDeath(enemy, enemy:Clone(), enemy.Parent)
		end
		task.spawn(setup, enemy)
	end
	local spawns = workspace:FindFirstChild("Arena") and workspace.Arena:FindFirstChild("EnemySpawns")
	if spawns then
		for _, point in spawns:GetChildren() do
			point.Transparency = 1
			spawnAt(point)
		end
	end
end

return EnemyService
