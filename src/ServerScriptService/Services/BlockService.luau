local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.BlockConfig)

-- Server-authoritative block/parry. Hooks HitService before damage is applied.
local BlockService = {}
local StateService, StaminaService, ReactionService
local parryUntil: { [Model]: number } = setmetatable({}, { __mode = "k" })
local lastPress: { [Model]: number } = setmetatable({}, { __mode = "k" })
local parryFrom: { [Model]: number } = setmetatable({}, { __mode = "k" }) -- backdated press time of the armed window
local GUARD_COS = math.cos(math.rad(Config.GuardAngle))
local MAX_BACKDATE = 0.1

function BlockService.SetBlocking(character: Model, down: boolean)
	local blocking = StateService.Get(character) == CombatStates.Blocking
	if down and not blocking then
		local now = os.clock()
		local armed = now - (lastPress[character] or -math.huge) >= Config.ParryRearm
		lastPress[character] = now
		-- Parry window starts when the client pressed (one-way latency ago), capped so lag can't stretch it.
		local player = Players:GetPlayerFromCharacter(character)
		local lag = if player then math.min(player:GetNetworkPing() / 2, MAX_BACKDATE) else 0
		parryUntil[character] = if armed then now - lag + Config.ParryWindow else 0
		parryFrom[character] = if armed then now - lag else nil
		StateService.Set(character, CombatStates.Blocking)
	elseif not down and blocking then
		StateService.Set(character, CombatStates.Idle)
	end
end

local function guard(attacker: Model, target: Model, info)
	if StateService.Get(target) ~= CombatStates.Blocking then return end
	local root = target:FindFirstChild("HumanoidRootPart")
	local attackerRoot = attacker:FindFirstChild("HumanoidRootPart")
	if not root or not attackerRoot then return end
	local toAttacker = (attackerRoot.Position - root.Position) * Vector3.new(1, 0, 1)
	if toAttacker.Magnitude < 0.01 or root.CFrame.LookVector:Dot(toAttacker.Unit) < GUARD_COS then return end

	if os.clock() <= (parryUntil[target] or 0) then
		info.Parried = true
		info.Perfect = os.clock() - (parryFrom[target] or -math.huge) <= Config.PerfectWindow
		ReactionService.Apply(attacker, { Reaction = Config.ParryReaction, Direction = toAttacker.Unit })
		return
	end
	if info.Unblockable then return end -- only a parry or a dodge stops it

	info.Blocked = true
	StaminaService.Spend(target, info.Damage * Config.StaminaPerDamage)
	info.Damage *= Config.DamageTaken
	if (StaminaService.Get(target) or 1) <= 0 then
		info.GuardBroken = true
		info.Reaction = Config.GuardBreakReaction
	else
		info.Reaction = nil
	end
end

function BlockService.Init(services)
	StateService = services.StateService
	StaminaService = services.StaminaService
	ReactionService = services.ReactionService
	services.HitService.OnBeforeHit(guard)
end

return BlockService
