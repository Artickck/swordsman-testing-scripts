local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.WeaponConfig)
local Damage = require(ReplicatedStorage.Shared.Damage)

local AttackService = {}
local StateService, HitService, StaminaService

type Attack = {
	Id: number,
	Weapon: string,
	Name: string,
	Move: any,
	StartedAt: number,
	EndsAt: number,
	Charge: number,
	Hitbox: any,
}

local current: { [Model]: Attack } = {}
local charging: { [Model]: { Since: number, Id: number } } = {}
local nextId = 0

local function weaponOf(character: Model)
	return Config.Weapons[character:GetAttribute("Weapon")]
end

local function closeHitbox(attack: Attack)
	if attack.Hitbox then
		attack.Hitbox:Close()
		attack.Hitbox = nil
	end
end

local function cleanup(character: Model)
	local attack = current[character]
	if attack then closeHitbox(attack) end
	current[character] = nil
	charging[character] = nil
end

local function begin(character: Model, weaponName: string, name: string, charge: number)
	local weapon = Config.Weapons[weaponName]
	local move = weapon.Moves[name]
	local now = os.clock()
	local previous = current[character]
	if previous then closeHitbox(previous) end
	charging[character] = nil

	nextId += 1
	local attack: Attack = {
		Id = nextId,
		Weapon = weaponName,
		Name = name,
		Move = move,
		StartedAt = now,
		EndsAt = now + move.Windup + move.Active + move.Recovery,
		Charge = charge,
	}
	current[character] = attack
	StaminaService.Spend(character, move.Stamina)
	StateService.Set(character, CombatStates.Attacking)

	task.delay(move.Windup, function()
		if current[character] ~= attack or StateService.Get(character) ~= CombatStates.Attacking then return end
		attack.Hitbox = HitService.OpenHitbox(character, {
			Damage = Damage.MoveBase(weapon, move, charge),
			DamageType = weapon.DamageType,
			Duration = move.Active,
			Size = move.HitboxSize,
			Offset = move.HitboxOffset,
			Reaction = move.Reaction,
			Attack = name,
			Weapon = weaponName,
		})
		task.delay(move.Active, function()
			closeHitbox(attack)
			if current[character] == attack and StateService.Get(character) == CombatStates.Attacking then
				StateService.Set(character, CombatStates.Recovering, move.Recovery)
			end
		end)
	end)
end

local function release(character: Model)
	local charge = charging[character]
	local weapon = weaponOf(character)
	if not charge or not weapon or StateService.Get(character) ~= CombatStates.Charging then return end
	local held = os.clock() - charge.Since
	if held >= weapon.ChargeMin and StaminaService.CanSpend(character, weapon.Moves.Charged.Stamina) then
		local alpha = math.clamp((held - weapon.ChargeMin) / (weapon.ChargeMax - weapon.ChargeMin), 0, 1)
		begin(character, character:GetAttribute("Weapon"), "Charged", alpha)
	else
		begin(character, character:GetAttribute("Weapon"), "Heavy", 0)
	end
end

local function canChain(character: Model, now: number): boolean
	local attack = current[character]
	return not attack
		or now >= attack.EndsAt
		or now - attack.StartedAt >= attack.Move.ComboAt - Config.LatencySlack
end

local AIRBORNE = { [Enum.HumanoidStateType.Freefall] = true, [Enum.HumanoidStateType.Jumping] = true }
-- Server thresholds are looser than the client's so replication lag doesn't turn a predicted special into a miss.
local SPECIAL_SLACK = 0.8

local function isAirborne(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then return false end
	if AIRBORNE[humanoid:GetState()] then return true end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local standing = humanoid.HipHeight + root.Size.Y / 2
	return workspace:Raycast(root.Position, Vector3.new(0, -(standing + Config.GroundSlamMinHeight * SPECIAL_SLACK), 0), params) == nil
end

local function isRunning(character: Model): boolean
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude >= Config.RunAttackMinSpeed * SPECIAL_SLACK
end

-- kind: "Light" | "ChargeStart" | "ChargeRelease" | "RunAttack" | "AirHeavy" | "Special"
function AttackService.Request(character: Model, kind: string)
	local weapon = weaponOf(character)
	if not weapon then return end
	local state = StateService.Get(character)

	if kind == "ChargeRelease" then
		release(character)
		return
	end
	if state == CombatStates.Charging or not canChain(character, os.clock()) then return end

	-- A special that fails its check falls back to the normal Light/Heavy instead of being dropped.
	local name
	if kind == "Special" then
		name = weapon.Special
	elseif kind == "RunAttack" and weapon.Moves.RunAttack and isRunning(character) then
		name = "RunAttack"
	elseif kind == "AirHeavy" then
		name = if weapon.AirHeavy and isAirborne(character) then weapon.AirHeavy else "Heavy"
	elseif kind == "Light" or kind == "RunAttack" then
		local attack = current[character]
		local index = 1
		if attack and os.clock() <= attack.EndsAt + Config.ComboResetTime then
			local previous = table.find(weapon.LightChain, attack.Name)
			if previous then index = previous % #weapon.LightChain + 1 end
		end
		name = weapon.LightChain[index]
	end
	if name then
		if StaminaService.CanSpend(character, weapon.Moves[name].Stamina) then
			begin(character, character:GetAttribute("Weapon"), name, 0)
		end
	elseif kind == "ChargeStart" and StaminaService.CanSpend(character, weapon.Moves.Heavy.Stamina) then
		local previous = current[character]
		if previous then closeHitbox(previous) end
		nextId += 1
		local id = nextId
		charging[character] = { Since = os.clock(), Id = id }
		StateService.Set(character, CombatStates.Charging)
		task.delay(weapon.ChargeMaxHold, function()
			if charging[character] and charging[character].Id == id then
				release(character)
			end
		end)
	end
end

function AttackService.GetCurrent(character: Model): Attack?
	return current[character]
end

function AttackService.Init(services)
	StateService = services.StateService
	HitService = services.HitService
	StaminaService = services.StaminaService
end

function AttackService.Watch(character: Model)
	character.Destroying:Connect(function()
		cleanup(character)
	end)
	character:GetAttributeChangedSignal("CombatState"):Connect(function()
		local state = StateService.Get(character)
		if state ~= CombatStates.Charging then charging[character] = nil end
		local attack = current[character]
		if attack and state ~= CombatStates.Attacking then closeHitbox(attack) end
	end)
end

return AttackService
