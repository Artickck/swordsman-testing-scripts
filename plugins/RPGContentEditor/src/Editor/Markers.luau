--[[ Editor-only viewport markers. Everything lives in CoreGui (never saved with the place, never published) as
	handle adornments and billboards attached to the real content parts, so nothing is added to the map. ]]
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local World = require(script.Parent.World)
local Store = require(script.Parent.Store)

local Markers = {}
Markers.Visible = { Spawns = true, Encounters = true, Zones = false, NPCs = true, Checkpoints = false }
Markers.Colors = {
	Spawns = Color3.fromRGB(230, 70, 60),
	Encounters = Color3.fromRGB(255, 140, 60),
	Zones = Color3.fromRGB(80, 170, 255),
	NPCs = Color3.fromRGB(255, 200, 60),
	Checkpoints = Color3.fromRGB(120, 220, 140),
	Selected = Color3.fromRGB(255, 255, 255),
}

local root: Folder? = nil
local selected: Instance? = nil
local highlight: Highlight? = nil
local loop: RBXScriptConnection? = nil
local rings = {}

local function folder(): Folder
	if root and root.Parent then return root end
	local f = Instance.new("Folder")
	f.Name = "RPGContentEditorMarkers"
	f.Archivable = false
	f.Parent = CoreGui
	root = f
	return f
end

local function label(parent, adornee, text, color, offset)
	local b = Instance.new("BillboardGui")
	b.Adornee = adornee
	b.Size = UDim2.fromOffset(200, 20)
	b.StudsOffsetWorldSpace = offset or Vector3.new(0, 4, 0)
	b.AlwaysOnTop = true
	b.MaxDistance = 260
	b.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 13
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.4
	t.Text = text
	t.Parent = b
	b.Parent = parent
	return b
end

local function adorn(class, parent, adornee, props)
	local a = Instance.new(class)
	a.Adornee = adornee
	a.ZIndex = 1
	for k, v in props do a[k] = v end
	a.Parent = parent
	return a
end

local function isSel(inst) return selected ~= nil and (inst == selected or inst:IsDescendantOf(selected)) end

function Markers.refresh()
	local f = folder()
	f:ClearAllChildren()
	table.clear(rings)
	local enc = Store.get("EncounterConfig")
	local defaults = (enc and enc.Defaults) or {}
	if Markers.Visible.Spawns then
		for _, p in World.allPoints() do
			local sel = isSel(p)
			local off = p:GetAttribute("Enabled") == false
			local color = if sel then Markers.Colors.Selected elseif off then Color3.fromRGB(120, 120, 120) else Markers.Colors.Spawns
			adorn("SphereHandleAdornment", f, p, { Radius = if sel then 2.2 else 1.6, Color3 = color, Transparency = 0.25, AlwaysOnTop = sel, CFrame = CFrame.new(0, 2, 0) })
			adorn("ConeHandleAdornment", f, p, { Radius = 0.8, Height = 2.5, Color3 = color, Transparency = 0.3, CFrame = CFrame.new(0, 2, -1.5) * CFrame.Angles(0, math.pi, 0) })
			local text = tostring(p:GetAttribute("Enemy")) .. " L" .. tostring(p:GetAttribute("Level") or 1) .. (if p:GetAttribute("Elite") then " Elite" else "") .. (if off then " (off)" else "")
			label(f, p, text, color, Vector3.new(0, 5, 0))
		end
	end
	if Markers.Visible.Encounters then
		for _, e in World.encounters() do
			local center = World.center(e)
			if center then
				local sel = isSel(e)
				local color = if sel then Markers.Colors.Selected elseif e:GetAttribute("Enabled") == false then Color3.fromRGB(120, 120, 120) else Markers.Colors.Encounters
				local r = e:GetAttribute("ActivationRadius") or defaults.ActivationRadius or 85
				local d = e:GetAttribute("DeactivationRadius") or defaults.DeactivationRadius or 150
				local cf = CFrame.new(center) * CFrame.Angles(math.rad(90), 0, 0)
				local a = adorn("CylinderHandleAdornment", f, workspace.Terrain, { Radius = r, InnerRadius = r - 0.8, Height = 0.3, CFrame = cf, Color3 = color, Transparency = 0.2 })
				local b = adorn("CylinderHandleAdornment", f, workspace.Terrain, { Radius = d, InnerRadius = d - 0.5, Height = 0.2, CFrame = cf, Color3 = color, Transparency = 0.65 })
				table.insert(rings, { folder = e, a = a, b = b })
				local anchor = adorn("SphereHandleAdornment", f, workspace.Terrain, { Radius = 0.6, CFrame = CFrame.new(center + Vector3.new(0, 8, 0)), Color3 = color, Transparency = 0.2 })
				local bb = label(f, workspace.Terrain, e.Name, color, center + Vector3.new(0, 10, 0))
				bb.MaxDistance = 600
				rings[#rings].anchor, rings[#rings].label = anchor, bb
			end
		end
	end
	if Markers.Visible.Zones then
		for _, z in World.zones() do
			local sel = isSel(z)
			local color = if sel then Markers.Colors.Selected else Markers.Colors.Zones
			adorn("BoxHandleAdornment", f, z, { Size = z.Size, Color3 = color, Transparency = if sel then 0.8 else 0.92 })
			local bb = label(f, z, World.zoneId(z) .. "  " .. tostring(z:GetAttribute("Levels") or ""), color, Vector3.new(0, 0, 0))
			bb.MaxDistance = 1200
		end
	end
	if Markers.Visible.NPCs then
		for _, m in World.npcMarkers() do
			local sel = isSel(m)
			local off = m:GetAttribute("Enabled") == false
			local color = if sel then Markers.Colors.Selected elseif off then Color3.fromRGB(120, 120, 120) else Markers.Colors.NPCs
			adorn("CylinderHandleAdornment", f, m, { Radius = 1.2, Height = 5, CFrame = CFrame.new(0, 2.6, 0) * CFrame.Angles(math.rad(90), 0, 0), Color3 = color, Transparency = 0.35, AlwaysOnTop = sel })
			adorn("ConeHandleAdornment", f, m, { Radius = 0.6, Height = 2, Color3 = color, Transparency = 0.3, CFrame = CFrame.new(0, 4, -1.2) * CFrame.Angles(0, math.pi, 0) })
			label(f, m, tostring(m:GetAttribute("NpcId")) .. (if off then " (off)" else ""), color, Vector3.new(0, 6.5, 0))
		end
	end
	if Markers.Visible.Checkpoints then
		for _, c in World.checkpoints() do
			local sel = isSel(c)
			local color = if sel then Markers.Colors.Selected else Markers.Colors.Checkpoints
			adorn("SphereHandleAdornment", f, c, { Radius = 2, CFrame = CFrame.new(0, 3, 0), Color3 = color, Transparency = 0.3 })
			label(f, c, "Checkpoint " .. tostring(c:GetAttribute("CheckpointId")), color, Vector3.new(0, 7, 0))
		end
	end
	if highlight then highlight:Destroy() highlight = nil end
	if selected and selected.Parent then
		local h = Instance.new("Highlight")
		h.Adornee = selected
		h.FillTransparency = 0.6
		h.FillColor = Markers.Colors.Selected
		h.OutlineColor = Color3.fromRGB(255, 230, 120)
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Parent = f
		highlight = h
	end
end

function Markers.select(inst: Instance?)
	selected = inst
	Markers.refresh()
end

function Markers.start()
	if loop then return end
	local acc = 0
	loop = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then return end
		acc = 0
		for _, r in rings do
			local c = r.folder.Parent and World.center(r.folder)
			if c then
				local cf = CFrame.new(c) * CFrame.Angles(math.rad(90), 0, 0)
				r.a.CFrame, r.b.CFrame = cf, cf
				r.anchor.CFrame = CFrame.new(c + Vector3.new(0, 8, 0))
				r.label.StudsOffsetWorldSpace = c + Vector3.new(0, 10, 0)
			end
		end
	end)
	Markers.refresh()
end

function Markers.stop()
	if loop then loop:Disconnect() loop = nil end
	if root then root:Destroy() root = nil end
	highlight = nil
end

return Markers
