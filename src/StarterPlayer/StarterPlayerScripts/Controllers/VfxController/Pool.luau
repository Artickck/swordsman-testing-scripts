local Pool = {}

Pool.Folder = Instance.new("Folder")
Pool.Folder.Name = "VfxPool"
Pool.Folder.Parent = workspace

-- Fixed-size round-robin pool: everything is built up front, and the oldest item is reused once all are taken.
function Pool.Ring(size: number, build: () -> any): () -> any
	local items, index = table.create(size), 0
	for i = 1, size do items[i] = build() end
	return function()
		index = index % size + 1
		return items[index]
	end
end

function Pool.Anchor(): BasePart
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.Parent = Pool.Folder
	return part
end

return Pool
