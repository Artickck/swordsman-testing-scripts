local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatStates = require(ReplicatedStorage.Shared.CombatStates)
local Config = require(ReplicatedStorage.Shared.Config.DodgeConfig)

local LATENCY_SLACK = 0.1

local Dodge = {}
local StateService
local lastDodge: { [Model]: number } = setmetatable({}, { __mode = "k" })

function Dodge.Init(services)
	StateService = services.StateService
end

function Dodge.Run(player: Player, character: Model, direction: any)
	if typeof(direction) ~= "Vector3" then return end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.5 or flat.Magnitude ~= flat.Magnitude then return end

	local now = os.clock()
	if now - (lastDodge[character] or 0) < Config.Cooldown - LATENCY_SLACK then return end
	lastDodge[character] = now

	StateService.Set(character, CombatStates.Dodging)
	-- The client dodged one-way latency ago; capped so lag can't stretch the window.
	StateService.GrantIFrames(character, Config.IFrames - math.min(player:GetNetworkPing() / 2, LATENCY_SLACK))

	task.delay(Config.Duration, function()
		if lastDodge[character] == now and StateService.Get(character) == CombatStates.Dodging then
			StateService.Set(character, CombatStates.Recovering, Config.Recovery)
		end
	end)
end

return Dodge
