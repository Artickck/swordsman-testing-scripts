-- Additive shake layered on top of CameraController: bound one render step after it, so its absolute CFrame
-- write each frame clears last frame's offset.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)

local CameraShake = {}
local camera = workspace.CurrentCamera
local shakes = {}

function CameraShake.Add(def, scale: number)
	if not Config.Enabled.CameraShake or not def then return end
	local amplitude = math.min(def.Amplitude * scale, Config.Shake.MaxAmplitude)
	if amplitude < 0.02 then return end
	table.insert(shakes, { Amplitude = amplitude, Frequency = def.Frequency, Decay = def.Decay, Start = os.clock(), Seed = math.random() * 100 })
end

-- involved: the local player is the attacker/target/source; otherwise distance falloff applies.
function CameraShake.AddAt(def, scale: number, position: Vector3, involved: boolean)
	if not involved then
		local falloff = 1 - (camera.CFrame.Position - position).Magnitude / Config.Shake.FalloffDistance
		if falloff <= 0 then return end
		scale *= falloff * Config.Shake.BystanderScale
	end
	CameraShake.Add(def, scale)
end

local function step()
	if #shakes == 0 then return end
	local now = os.clock()
	local x, y, z = 0, 0, 0
	for i = #shakes, 1, -1 do
		local s = shakes[i]
		local t = now - s.Start
		local a = s.Amplitude * math.exp(-s.Decay * t) * 2
		if a < 0.01 then
			table.remove(shakes, i)
		else
			local n = t * s.Frequency
			x += math.noise(n, s.Seed, 0) * a
			y += math.noise(s.Seed, n, 0) * a
			z += math.noise(0, s.Seed, n) * a * 0.5
		end
	end
	local share = Config.Shake.PositionShare
	camera.CFrame *= CFrame.new(y * share, x * share, 0) * CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

RunService:BindToRenderStep("VfxCameraShake", Enum.RenderPriority.Camera.Value + 2, step)

return CameraShake
