local Block = {}
local BlockService

function Block.Init(services)
	BlockService = services.BlockService
end

function Block.Run(_player: Player, character: Model, down: any)
	if typeof(down) == "boolean" then
		BlockService.SetBlocking(character, down)
	end
end

return Block
