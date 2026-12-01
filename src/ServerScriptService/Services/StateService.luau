local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)

local StateService = {}
local timers: { [Model]: thread } = {}

local function clearTimer(model: Model)
	local thread = timers[model]
	if thread then
		timers[model] = nil
		task.cancel(thread)
	end
end

function StateService.Get(model: Model): string
	return model:GetAttribute("CombatState") or CombatStates.Idle
end

function StateService.Set(model: Model, state: string, duration: number?, nextState: string?)
	if StateService.Get(model) == CombatStates.Dead then return end
	clearTimer(model)
	model:SetAttribute("CombatState", state)
	if duration then
		timers[model] = task.delay(duration, function()
			timers[model] = nil
			model:SetAttribute("CombatState", nextState or CombatStates.Idle)
		end)
	end
end

function StateService.CanAct(model: Model, action: string): boolean
	return CombatStates.CanAct(StateService.Get(model), action)
end

function StateService.GrantIFrames(model: Model, duration: number)
	model:SetAttribute("IFramesUntil", workspace:GetServerTimeNow() + duration)
end

function StateService.IsInvulnerable(model: Model): boolean
	return (model:GetAttribute("IFramesUntil") or 0) > workspace:GetServerTimeNow()
end

function StateService.Register(model: Model)
	local humanoid = model:WaitForChild("Humanoid") :: Humanoid
	model:SetAttribute("CombatState", CombatStates.Idle)
	humanoid.Died:Connect(function()
		clearTimer(model)
		model:SetAttribute("CombatState", CombatStates.Dead)
	end)
	model.Destroying:Connect(function()
		clearTimer(model)
	end)
end

function StateService.Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(StateService.Register)
		if player.Character then StateService.Register(player.Character) end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do onPlayer(player) end
end

return StateService
