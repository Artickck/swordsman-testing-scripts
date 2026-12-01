-- Footsteps by distance walked while grounded (no clip markers needed); the floor material comes from a raycast.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)
local Audio = require(script.Parent.Audio)

local Footsteps = {}
local Steps = Config.Footsteps
local camera = workspace.CurrentCamera
local play = Audio.Channel(Steps.Voices)
local tracked: { [Model]: { Root: BasePart, Humanoid: Humanoid, Walked: number, Last: Vector3? } } = {}
local lastPick = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function pick(material: Enum.Material): string?
	local list = Steps.Materials[material.Name] or (Steps.Fallback and Steps.Materials[Steps.Fallback])
	if not list or #list == 0 then return nil end
	local i = math.random(#list)
	if #list > 1 and i == lastPick[list] then i = i % #list + 1 end
	lastPick[list] = i
	return list[i]
end

local function plant(model: Model, root: BasePart, humanoid: Humanoid, sprint: boolean)
	rayParams.FilterDescendantsInstances = { model }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(root.Size.Y / 2 + humanoid.HipHeight + 1.5), 0), rayParams)
	local id = hit and pick(hit.Material)
	if id then
		play({ Id = id, Volume = if sprint then Steps.SprintVolume else Steps.Volume, Pitch = Steps.Pitch }, hit.Position)
	end
end

RunService.Heartbeat:Connect(function()
	if not Config.Enabled.Footsteps then return end
	local cameraPosition = camera.CFrame.Position
	for model, t in tracked do
		if not model.Parent then
			tracked[model] = nil
			continue
		end
		local root = t.Root
		local v = root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local dodge = root:FindFirstChild("DodgeVelocity")
		if speed < Steps.MinSpeed or math.abs(v.Y) > 12 or t.Humanoid.Health <= 0 or (dodge and dodge.Enabled)
			or (cameraPosition - root.Position).Magnitude > Steps.MaxDistance then
			t.Last = nil
			t.Walked = Steps.Stride * 0.5 -- first step lands half a stride after setting off
		else
			local flat = root.Position * Vector3.new(1, 0, 1)
			if t.Last then t.Walked += (flat - t.Last).Magnitude end
			t.Last = flat
			local sprint = speed > Steps.SprintAbove
			if t.Walked >= (if sprint then Steps.SprintStride else Steps.Stride) then
				t.Walked = 0
				plant(model, root, t.Humanoid, sprint)
			end
		end
	end
end)

-- isPlayer: also mutes Roblox's default "Running"/"Jumping" sounds (RbxCharacterSounds) so they don't double up.
function Footsteps.Watch(model: Model, humanoid: Humanoid, isPlayer: boolean)
	local root = model:WaitForChild("HumanoidRootPart", 10)
	if not root then return end
	tracked[model] = { Root = root, Humanoid = humanoid, Walked = 0 }
	if isPlayer then
		local silence = { Running = Steps.SilenceDefaultRunning, Jumping = Steps.SilenceDefaultJumping }
		local function mute(child)
			if silence[child.Name] and child:IsA("Sound") then child.Volume = 0 end
		end
		for _, child in root:GetChildren() do mute(child) end
		root.ChildAdded:Connect(mute)
	end
end

return Footsteps
