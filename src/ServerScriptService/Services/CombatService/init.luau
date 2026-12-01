local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local CombatService = {}
local actions: { [string]: (Player, Model, any) -> () } = {}
local StateService

function CombatService.Init(services)
	StateService = services.StateService
	for _, module in script.Actions:GetChildren() do
		local handler = require(module)
		if handler.Init then handler.Init(services) end
		actions[module.Name] = handler.Run
	end
end

function CombatService.Start()
	Net.Action.OnServerEvent:Connect(function(player, actionName, payload)
		local character = player.Character
		local run = typeof(actionName) == "string" and actions[actionName]
		if character and run and StateService.CanAct(character, actionName) then
			run(player, character, payload)
		end
	end)
end

return CombatService
