local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.WeaponConfig)

local WeaponService = {}
local AttackService

function WeaponService.Equip(character: Model, weaponName: string)
	local weapon = Config.Weapons[weaponName]
	local hand = character:WaitForChild("RightHand") :: BasePart
	for _, old in { character:FindFirstChild("Weapon"), hand:FindFirstChild("WeaponGrip") } do
		old:Destroy()
	end

	if not weapon.Model then -- unarmed (fists)
		character:SetAttribute("Weapon", weaponName)
		return
	end
	local model = ReplicatedStorage.Assets.Weapons[weapon.Model]:Clone()
	model.Name = "Weapon"
	local grip = Instance.new("Motor6D")
	grip.Name = "WeaponGrip"
	grip.Part0 = hand
	grip.Part1 = model.PrimaryPart
	grip.C0 = weapon.Grip
	grip.Parent = hand
	model.Parent = character
	character:SetAttribute("Weapon", weaponName)
end

function WeaponService.Init(services)
	AttackService = services.AttackService
end

function WeaponService.Start()
	local function onCharacter(character: Model)
		AttackService.Watch(character)
		WeaponService.Equip(character, Config.Default)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then task.spawn(onCharacter, player.Character) end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do onPlayer(player) end
end

return WeaponService
