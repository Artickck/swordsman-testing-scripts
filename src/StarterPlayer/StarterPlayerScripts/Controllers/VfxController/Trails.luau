-- Blade trails on a character's equipped Weapon model (Blade.BaseAttachment -> Blade.TipAttachment), toggled by clip markers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)

local Trails = {}
local tokens = setmetatable({}, { __mode = "k" })

local function attachment(blade: BasePart, name: string, y: number): Attachment
	local a = blade:FindFirstChild(name)
	if not a then
		a = Instance.new("Attachment")
		a.Name = name
		a.Position = Vector3.new(0, y, 0)
		a.Parent = blade
	end
	return a
end

local function trailFor(character: Model): Trail?
	local weapon = character:FindFirstChild("Weapon")
	local blade = weapon and weapon:FindFirstChild("Blade")
	if not blade then return nil end
	local trail = blade:FindFirstChild("VfxTrail")
	if trail then return trail end
	local def = Config.Trails[character:GetAttribute("Weapon")]
	if not def then return nil end
	trail = Instance.new("Trail")
	trail.Name = "VfxTrail"
	trail.Attachment0 = attachment(blade, "BaseAttachment", -blade.Size.Y * 0.4)
	trail.Attachment1 = attachment(blade, "TipAttachment", blade.Size.Y * 0.5)
	trail.Lifetime = def.Lifetime
	trail.Color = def.Color
	trail.Transparency = def.Transparency
	trail.WidthScale = def.WidthScale
	trail.LightEmission = def.LightEmission
	trail.MinLength = 0.05
	trail.Enabled = false
	trail.Parent = blade
	return trail
end

function Trails.Set(character: Model, on: boolean)
	if on and not Config.Enabled.Trails then return end
	local trail = trailFor(character)
	if not trail then return end
	trail.Enabled = on
	if on then
		local token = {}
		tokens[trail] = token
		task.delay(Config.Trails.MaxDuration, function()
			if tokens[trail] == token then trail.Enabled = false end
		end)
	end
end

return Trails
