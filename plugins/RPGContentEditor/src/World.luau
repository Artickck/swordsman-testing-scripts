--[[ World content the runtime reads from Workspace instances (no config module behind them):
	- encounters: Folders tagged "Encounter"; child parts with attribute Enemy are spawn points (EnemyService.Encounters)
	- zones: parts in WorldConfig.Zones.Folders and parts tagged WorldConfig.Zones.Tag (ZoneService)
	- NPC spawn markers: parts tagged NPCConfig.SpawnTag with attribute NpcId (NPCService)
	- checkpoints: parts tagged "Checkpoint" (CheckpointService)
	Only instances inside Workspace count, matching the services. Edits go through World.commit (one undo step,
	backup first). Backups strip CollectionService tags (kept in attribute EditorTags) so services never pick them up. ]]
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local U = require(script.Parent.Util)
local Store = require(script.Parent.Store)

local World = {}

local function live(list)
	local out = {}
	for _, inst in list do
		if inst:IsDescendantOf(workspace) then table.insert(out, inst) end
	end
	table.sort(out, function(a, b) return a:GetFullName() < b:GetFullName() end)
	return out
end

function World.encounters(): { Folder }
	return live(CollectionService:GetTagged("Encounter"))
end

function World.points(folder: Instance): { BasePart }
	local out = {}
	for _, p in folder:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("Enemy") ~= nil then table.insert(out, p) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

function World.allPoints(): { BasePart }
	local out = {}
	for _, f in World.encounters() do
		for _, p in World.points(f) do table.insert(out, p) end
	end
	local arena = workspace:FindFirstChild("Arena")
	local spawns = arena and arena:FindFirstChild("EnemySpawns")
	if spawns then
		for _, p in spawns:GetChildren() do
			if p:IsA("BasePart") then table.insert(out, p) end
		end
	end
	return out
end

function World.center(folder: Instance): Vector3?
	local points = World.points(folder)
	if #points == 0 then return nil end
	local sum = Vector3.zero
	for _, p in points do sum += p.Position end
	return sum / #points
end

function World.zoneFolders(): { Instance }
	local cfg = Store.get("WorldConfig")
	local out = {}
	for _, path in (cfg and cfg.Zones and cfg.Zones.Folders) or {} do
		local node: Instance? = workspace
		for _, name in path do node = node and node:FindFirstChild(name) end
		if node then table.insert(out, node) end
	end
	return out
end

function World.zones(): { BasePart }
	local cfg = Store.get("WorldConfig")
	local seen, out = {}, {}
	for _, f in World.zoneFolders() do
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") and not seen[p] then seen[p] = true table.insert(out, p) end
		end
	end
	for _, p in CollectionService:GetTagged((cfg and cfg.Zones and cfg.Zones.Tag) or "Zone") do
		if p:IsA("BasePart") and p:IsDescendantOf(workspace) and not seen[p] then seen[p] = true table.insert(out, p) end
	end
	table.sort(out, function(a, b) return World.zoneId(a) < World.zoneId(b) end)
	return out
end

function World.zoneId(part: BasePart): string
	return part:GetAttribute("ZoneId") or part:GetAttribute("Area") or part.Name
end

function World.inside(part: BasePart, position: Vector3): boolean
	local rel = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z
end

-- Zone id at a position (highest Order wins), as ZoneService decides it.
function World.zoneAt(position: Vector3): BasePart?
	local best, order = nil, -math.huge
	for _, z in World.zones() do
		if World.inside(z, position) then
			local o = z:GetAttribute("Order") or 0
			if o > order then best, order = z, o end
		end
	end
	return best
end

function World.npcMarkers(): { BasePart }
	local cfg = Store.get("NPCConfig")
	return live(CollectionService:GetTagged((cfg and cfg.SpawnTag) or "NPCSpawn"))
end

function World.checkpoints(): { BasePart }
	return live(CollectionService:GetTagged("Checkpoint"))
end

function World.interactables(): { Instance }
	return live(CollectionService:GetTagged("Interactable"))
end

function World.templates(): { string }
	local out = {}
	local f = ServerStorage:FindFirstChild("Enemies")
	for _, m in (f and f:GetChildren()) or {} do table.insert(out, m.Name) end
	table.sort(out)
	return out
end

-- AI type of an enemy template (EnemyConfig.Types key), from its AI attribute.
function World.templateType(name: string): string?
	local f = ServerStorage:FindFirstChild("Enemies")
	local m = f and f:FindFirstChild(name)
	return m and m:GetAttribute("AI")
end

function World.npcTemplates(): { string }
	local out = {}
	local f = ServerStorage:FindFirstChild("NPCs")
	for _, m in (f and f:GetChildren()) or {} do table.insert(out, m.Name) end
	table.sort(out)
	return out
end

-- Where the camera looks: first solid hit straight ahead (ignores invisible parts), else 40 studs ahead.
function World.cameraTarget(): CFrame
	local cam = workspace.CurrentCamera
	local origin, dir = cam.CFrame.Position, cam.CFrame.LookVector * 2000
	local params = RaycastParams.new()
	local ignore = {}
	local result
	for _ = 1, 8 do
		params.FilterDescendantsInstances = ignore
		params.FilterType = Enum.RaycastFilterType.Exclude
		result = workspace:Raycast(origin, dir, params)
		if not result or not result.Instance:IsA("BasePart") or (result.Instance.Transparency < 0.95 and result.Instance.CanCollide) or result.Instance == workspace.Terrain then break end
		table.insert(ignore, result.Instance)
		result = nil
	end
	local pos = if result then result.Position else origin + cam.CFrame.LookVector * 40
	local flat = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
	return CFrame.lookAt(pos, pos - flat.Unit)
end

function World.backup(inst: Instance, label: string?): Instance
	local _, time = U.stamp()
	local copy = inst:Clone()
	for _, d in { copy, table.unpack(copy:GetDescendants()) } do
		local tags = d:GetTags()
		if #tags > 0 then
			d:SetAttribute("EditorTags", table.concat(tags, ","))
			for _, t in tags do d:RemoveTag(t) end
		end
	end
	copy.Name = (label or inst.Name) .. "_" .. time
	copy:SetAttribute("BackupOf", inst:GetFullName())
	copy.Parent = Store.backupFolder()
	return copy
end

-- Runs fn as one undoable change. Returns (ok, err).
function World.commit(label: string, fn: () -> ()): (boolean, string?)
	local recording = ChangeHistoryService:TryBeginRecording("ContentEditor: " .. label)
	local ok, err = pcall(fn)
	if recording then
		ChangeHistoryService:FinishRecording(recording, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	return ok, if ok then nil else tostring(err)
end

-- Ghost marker part matching the builder's style (runtime services hide these when the game runs).
function World.markerPart(name: string, cf: CFrame, size: Vector3, color: Color3, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Transparency = transparency or 0.4
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return p
end

function World.select(inst: Instance?)
	game:GetService("Selection"):Set(if inst then { inst } else {})
end

function World.focus(inst: Instance)
	local cam = workspace.CurrentCamera
	local pos
	if inst:IsA("BasePart") then
		pos = inst.Position
	elseif inst:IsA("Model") then
		pos = inst:GetPivot().Position
	else
		pos = World.center(inst)
	end
	if not pos then return end
	cam.CFrame = CFrame.lookAt(pos + Vector3.new(0, 45, 60), pos)
end

return World
