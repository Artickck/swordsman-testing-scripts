-- StarterPlayerScripts.Controllers.GrassController
-- Client-only interactive grass. Clumps are generated locally from "GrassArea" tagged parts (nothing replicates),
-- share a few EditableMesh clump meshes, and only clumps near a body are touched: each is tilted about its base
-- by a per-clump spring and moved in one BulkMoveTo per update.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.GrassConfig)

local GrassController = {}

local AREA_TAG = "GrassArea"
local INFLUENCER_TAG = "GrassInfluencer"
local UP = Vector3.yAxis

local tier
local root -- Workspace.GrassClient, local only
local variants = {} -- { Part, Offset, Mesh }
local clumpColor = Config.Color

-- clump data, parallel arrays
local count = 0
local part, groundPos, yaw, offset, stiff, bx, bz, vx, vz, chunkOf = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local cells = {} -- cellKey -> { clump indices }
local chunks = {} -- chunkKey -> { Folder, Center, Visible, Ids }
local active = {} -- clump index -> true
local tx, tz = {}, {}
local touched = {}

local influencerState = {} -- body -> { Radius, Strength, Forward, Trail }
local stats = { StepMs = 0, Active = 0, Moved = 0 }

local function lerp(a, b, t) return a + (b - a) * t end

local function pickTier()
	local name = Config.Quality
	if name == "Auto" then
		local level = UserSettings().GameSettings.SavedQualityLevel.Value
		name = if level == 0 or level >= 7 then "High" elseif level >= 4 then "Medium" else "Low"
	end
	return Config.Tiers[name] or Config.Tiers.High, name
end

-- Mesh -------------------------------------------------------------------------------------------

local texture -- shared EditableImage, 4 blade styles side by side, repainted when the grass colour changes
local STRAW = Color3.fromHex("b9a66b")
-- hue shift, saturation, value, how far the tip dries toward straw
local STYLES = { { 0, 1, 1, 0 }, { -0.02, 0.92, 1.1, 0.2 }, { 0.02, 1.05, 0.9, 0 }, { -0.035, 0.85, 1.06, 0.3 } }

local function paintTexture()
	local size = Config.Texture.Size
	local buf = buffer.create(size * size * 4)
	local h0, s0, v0 = clumpColor:ToHSV()
	local rng = Random.new(5)
	local colW = size // #STYLES
	local streak = {}
	for x = 0, size - 1 do streak[x] = rng:NextNumber(-1, 1) end
	for y = 0, size - 1 do
		local t = 1 - y / (size - 1) -- 0 at the root (bottom row), 1 at the tip
		for x = 0, size - 1 do
			local col = math.min(x // colW, #STYLES - 1)
			local st = STYLES[col + 1]
			local u = (x - col * colW + 0.5) / colW
			local mid = 1 - math.abs(u - 0.5) * 2 -- 1 on the midrib, 0 at the edges
			local h = (h0 + st[1] - 0.03 * t) % 1
			local s = math.clamp(s0 * st[2] * (1 - 0.15 * t), 0, 1)
			local v = math.clamp(v0 * st[3] * (0.95 + 0.3 * t) * (0.9 + 0.12 * mid) * (1 + 0.07 * streak[x]) * (1 + rng:NextNumber(-0.03, 0.03)), 0, 1)
			local c = Color3.fromHSV(h, s, v)
			if st[4] > 0 then c = c:Lerp(STRAW, st[4] * math.clamp((t - 0.55) / 0.45, 0, 1)) end
			local o = (y * size + x) * 4
			buffer.writeu8(buf, o, math.floor(c.R * 255 + 0.5))
			buffer.writeu8(buf, o + 1, math.floor(c.G * 255 + 0.5))
			buffer.writeu8(buf, o + 2, math.floor(c.B * 255 + 0.5))
			buffer.writeu8(buf, o + 3, 255)
		end
	end
	texture:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), buf)
end

local function buildVariant(rng)
	local c = Config.Clump
	local em = AssetService:CreateEditableMesh()
	local minV, maxV = Vector3.one * math.huge, -Vector3.one * math.huge
	local blades = rng:NextInteger(c.Blades[1], c.Blades[2])
	local styles = #STYLES
	for _ = 1, blades do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * c.Spread
		local rootP = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local outward = if r > 0.05 then Vector3.new(rootP.X, 0, rootP.Z).Unit else Vector3.new(math.cos(a), 0, math.sin(a))
		local h = rng:NextNumber(c.Height[1], c.Height[2])
		local w = rng:NextNumber(c.Width[1], c.Width[2])
		local lean = c.Lean * rng:NextNumber(0.4, 1.3)
		local la = rng:NextNumber(0, math.pi * 2)
		outward = (outward * 0.4 + Vector3.new(math.cos(la), 0, math.sin(la)) * 0.6).Unit -- mostly random lean so clumps don't read as tufts
		local face = rng:NextNumber(0, math.pi)
		local side = Vector3.new(math.cos(face), 0, math.sin(face))
		local col = rng:NextInteger(0, styles - 1)
		local u0, u1 = (col + 0.06) / styles, (col + 0.94) / styles

		local left, right, shades = {}, {}, {}
		for s = 0, c.Segments do
			local t = s / c.Segments
			local center = rootP + UP * (h * t) + outward * (lean * t * t)
			local half = w * 0.5 * (1 - t) ^ 0.8
			left[s] = center - side * half
			right[s] = center + side * half
			shades[s] = math.clamp(lerp(c.BaseShade, c.TipShade, t), 0, 1)
			minV, maxV = minV:Min(left[s]):Min(right[s]), maxV:Max(left[s]):Max(right[s])
		end

		-- both faces get their own vertices so each side keeps a clean normal
		for _, flip in { false, true } do
			local vl, vr, cid, ul, ur = {}, {}, {}, {}, {}
			for s = 0, c.Segments do
				local t = s / c.Segments
				vl[s] = em:AddVertex(left[s])
				ul[s] = em:AddUV(Vector2.new(if s == c.Segments then (u0 + u1) / 2 else u0, 1 - t))
				if s == c.Segments then
					vr[s], ur[s] = vl[s], ul[s]
				else
					vr[s] = em:AddVertex(right[s])
					ur[s] = em:AddUV(Vector2.new(u1, 1 - t))
				end
				cid[s] = em:AddColor(Color3.new(shades[s], shades[s], shades[s]), 1)
			end
			local n = em:AddNormal((UP * 0.8 + outward * (if flip then -0.35 else 0.35)).Unit)
			local function tri(a1, b1, c1, ua, ub, uc, ca, cb, cc)
				local f = if flip then em:AddTriangle(a1, c1, b1) else em:AddTriangle(a1, b1, c1)
				em:SetFaceNormals(f, { n, n, n })
				em:SetFaceUVs(f, if flip then { ua, uc, ub } else { ua, ub, uc })
				em:SetFaceColors(f, if flip then { ca, cc, cb } else { ca, cb, cc })
			end
			for s = 0, c.Segments - 1 do
				if s + 1 == c.Segments then
					tri(vl[s], vr[s], vl[s + 1], ul[s], ur[s], ul[s + 1], cid[s], cid[s], cid[s + 1])
				else
					tri(vl[s], vr[s], vr[s + 1], ul[s], ur[s], ur[s + 1], cid[s], cid[s], cid[s + 1])
					tri(vl[s], vr[s + 1], vl[s + 1], ul[s], ur[s + 1], ul[s + 1], cid[s], cid[s + 1], cid[s + 1])
				end
			end
		end
	end

	local p = AssetService:CreateMeshPartAsync(Content.fromObject(em))
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.new(1, 1, 1)
	p.TextureContent = Content.fromObject(texture)
	p.Name = "GrassClump"
	return { Part = p, Offset = (minV + maxV) / 2, Mesh = em }
end

local function recolor()
	local stored = ReplicatedStorage:FindFirstChild("WorldColors")
	local v = stored and stored:GetAttribute("GrassClumps")
	clumpColor = if typeof(v) == "Color3" then v else Config.Color
	paintTexture()
end

-- Placement --------------------------------------------------------------------------------------

local function key(x, z) return x * 65536 + z end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function refreshRayFilter()
	local list = { root }
	for _, plr in Players:GetPlayers() do
		if plr.Character then table.insert(list, plr.Character) end
	end
	for _, a in CollectionService:GetTagged(AREA_TAG) do table.insert(list, a) end
	rayParams.FilterDescendantsInstances = list
end

local function chunkFor(pos)
	local size = Config.Placement.ChunkSize
	local cx, cz = math.floor(pos.X / size), math.floor(pos.Z / size)
	local k = key(cx, cz)
	local ch = chunks[k]
	if not ch then
		local f = Instance.new("Folder")
		f.Name = "Chunk"
		ch = { Folder = f, Center = Vector3.new((cx + 0.5) * size, pos.Y, (cz + 0.5) * size), Visible = false, Ids = {} }
		chunks[k] = ch
	end
	return ch
end

-- Areas are cut into ChunkSize tiles that are generated lazily when the camera gets close. With streaming on,
-- a tile whose rays hit nothing (terrain not streamed in yet) is retried on a later pass.
local tiles = {}

local function addArea(area)
	if not area:IsA("BasePart") then return end
	local size = Config.Placement.ChunkSize
	local half = area.Size / 2
	local n = 0
	for lx = -half.X, half.X - 0.01, size do
		for lz = -half.Z, half.Z - 0.01, size do
			n += 1
			table.insert(tiles, {
				Area = area, Seed = (area:GetAttribute("Seed") or 1) * 7919 + n,
				X0 = lx, Z0 = lz, X1 = math.min(lx + size, half.X), Z1 = math.min(lz + size, half.Z),
				Center = area.CFrame:PointToWorldSpace(Vector3.new(lx + size / 2, 0, lz + size / 2)),
			})
		end
	end
end

local budget = 0
local function generateTile(tile)
	local P = Config.Placement
	local area = tile.Area
	local density = area:GetAttribute("Density") or P.Density
	local spacing = 1 / math.sqrt(density)
	local rng = Random.new(tile.Seed)
	local cf, size = area.CFrame, area.Size
	local minNormalY = math.cos(math.rad(P.MaxSlope))
	local heightScale = area:GetAttribute("HeightScale") or 1
	local cellSize = P.CellSize
	local anyHit = false
	for lx = tile.X0, tile.X1 - 0.01, spacing do
		for lz = tile.Z0, tile.Z1 - 0.01, spacing do
			local top = cf:PointToWorldSpace(Vector3.new(lx + rng:NextNumber(0.05, 0.95) * spacing, size.Y / 2, lz + rng:NextNumber(0.05, 0.95) * spacing))
			local hit = workspace:Raycast(top, -UP * size.Y, rayParams)
			anyHit = anyHit or hit ~= nil
			if hit and hit.Instance == workspace.Terrain and P.Materials[hit.Material.Name] and hit.Normal.Y >= minNormalY then
				count += 1
				local i = count
				local variant = variants[rng:NextInteger(1, #variants)]
				local s = rng:NextNumber(Config.Clump.Scale[1], Config.Clump.Scale[2]) * heightScale
				local p = variant.Part:Clone()
				p.Size = variant.Part.Size * Vector3.new(s, s * rng:NextNumber(0.85, 1.15), s)
				local scale = p.Size / variant.Part.Size
				part[i] = p
				groundPos[i] = hit.Position - UP * Config.Clump.Sink
				yaw[i] = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
				offset[i] = CFrame.new(variant.Offset * scale)
				stiff[i] = 1 + rng:NextNumber(-Config.Bend.Variation, Config.Bend.Variation)
				bx[i], bz[i], vx[i], vz[i] = 0, 0, 0, 0
				p.CFrame = CFrame.new(groundPos[i]) * yaw[i] * offset[i]
				local ch = chunkFor(groundPos[i])
				chunkOf[i] = ch
				if rng:NextNumber() <= tier.DensityScale then
					p.Parent = ch.Folder
					table.insert(ch.Ids, i)
				end
				local ck = key(math.floor(groundPos[i].X / cellSize), math.floor(groundPos[i].Z / cellSize))
				local cell = cells[ck]
				if not cell then cell = {} cells[ck] = cell end
				table.insert(cell, i)
				budget += 1
				if budget >= P.BuildBudget then
					budget = 0
					task.wait()
				end
			end
		end
	end
	return anyHit
end

local function generateNearby(camPos)
	local range = tier.DrawDistance + Config.Placement.ChunkSize
	local filtered = false
	for idx = #tiles, 1, -1 do
		local tile = tiles[idx]
		if not tile.Area.Parent then
			table.remove(tiles, idx)
		elseif Vector2.new(tile.Center.X - camPos.X, tile.Center.Z - camPos.Z).Magnitude <= range then
			if not filtered then
				refreshRayFilter()
				filtered = true
			end
			tile.Tries = (tile.Tries or 0) + 1
			if generateTile(tile) or tile.Tries >= 6 then table.remove(tiles, idx) end
		end
	end
end

-- Displacement -----------------------------------------------------------------------------------

local function gatherInfluencers(camPos)
	local list = {}
	local maxD = tier.InfluenceDistance
	local function consider(body, rootPart, state)
		if rootPart and (rootPart.Position - camPos).Magnitude <= maxD then
			table.insert(list, { Body = body, Root = rootPart, State = state })
		end
	end
	for _, plr in if Config.LocalPlayerOnly then { Players.LocalPlayer } else Players:GetPlayers() do
		local char = plr.Character
		if char then consider(char, char:FindFirstChild("HumanoidRootPart"), char:GetAttribute("CombatState")) end
	end
	for _, inst in CollectionService:GetTagged(INFLUENCER_TAG) do
		if inst:IsA("BasePart") then consider(inst, inst, inst:GetAttribute("CombatState"))
		elseif inst:IsA("Model") then consider(inst, inst.PrimaryPart or inst:FindFirstChild("HumanoidRootPart"), inst:GetAttribute("CombatState")) end
	end
	if #list > tier.MaxInfluencers then
		table.sort(list, function(a, b) return (a.Root.Position - camPos).Magnitude < (b.Root.Position - camPos).Magnitude end)
		for k = #list, tier.MaxInfluencers + 1, -1 do list[k] = nil end
	end
	return list
end

local function influence(inf, dt)
	local rootPart = inf.Root
	local vel = rootPart.AssemblyLinearVelocity
	if inf.Body:GetAttribute("GrassVelocity") then vel = inf.Body:GetAttribute("GrassVelocity") end
	local hv = Vector3.new(vel.X, 0, vel.Z)
	local speed = hv.Magnitude
	local mode = if Config.DodgeStates[inf.State] then Config.Modes.Dodge
		elseif speed >= Config.RunSpeed then Config.Modes.Run
		elseif speed > 2 then Config.Modes.Walk
		else Config.Modes.Idle
	local st = influencerState[inf.Body]
	if not st then
		st = { Radius = mode.Radius, Strength = mode.Strength, Forward = mode.Forward, Trail = mode.Trail }
		influencerState[inf.Body] = st
	end
	local a = math.min(1, Config.ModeBlend * dt)
	st.Radius = lerp(st.Radius, mode.Radius, a)
	st.Strength = lerp(st.Strength, mode.Strength, a)
	st.Forward = lerp(st.Forward, mode.Forward, a)
	st.Trail = lerp(st.Trail, mode.Trail, a)
	st.Seen = true

	local radius = st.Radius * tier.RadiusScale
	local dir = if speed > 0.5 then hv / speed else Vector3.zero
	local trail = st.Trail * speed / 10
	local p0 = rootPart.Position
	local hipY = p0.Y - (if inf.Body:IsA("Model") then 3 else rootPart.Size.Y / 2)
	local reach = radius + trail
	local cellSize = Config.Placement.CellSize
	local c0x, c1x = math.floor((p0.X - reach) / cellSize), math.floor((p0.X + reach) / cellSize)
	local c0z, c1z = math.floor((p0.Z - reach) / cellSize), math.floor((p0.Z + reach) / cellSize)
	for cx = c0x, c1x do
		for cz = c0z, c1z do
			local cell = cells[key(cx, cz)]
			if cell then
				for _, i in cell do
					local ch = chunkOf[i]
					if ch.Visible and part[i].Parent then
						local g = groundPos[i]
						local air = hipY - g.Y
						if air < Config.AirFade and air > -6 then
							-- distance to the body's wake segment (root back along the move direction)
							local ox, oz = g.X - p0.X, g.Z - p0.Z
							local along = math.clamp(-(ox * dir.X + oz * dir.Z), 0, trail)
							local qx, qz = ox + dir.X * along, oz + dir.Z * along
							local d = math.sqrt(qx * qx + qz * qz)
							if d < radius then
								local f = 1 - d / radius
								f = f * f * (3 - 2 * f) * (1 - math.max(air, 0) / Config.AirFade)
								f *= 1 - 0.5 * along / math.max(trail, 0.001) -- the wake fades behind the body
								local nx, nz = if d > 0.05 then qx / d else dir.X, if d > 0.05 then qz / d else dir.Z
								local px = nx * (1 - st.Forward) + dir.X * st.Forward
								local pz = nz * (1 - st.Forward) + dir.Z * st.Forward
								local m = math.sqrt(px * px + pz * pz)
								if m > 0.001 then
									local k = st.Strength * f / m
									if not touched[i] then
										touched[i] = true
										tx[i], tz[i] = 0, 0
									end
									tx[i] += px * k
									tz[i] += pz * k
									active[i] = true
								end
							end
						end
					end
				end
			end
		end
	end
end

local moveParts, moveCFrames = {}, {}

local function step(dt)
	local t0 = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = cam.CFrame.Position
	for body, st in influencerState do
		if not st.Seen or not body.Parent then influencerState[body] = nil else st.Seen = false end
	end
	table.clear(touched)
	for _, inf in gatherInfluencers(camPos) do influence(inf, dt) end

	local B = Config.Bend
	local maxA = B.MaxAngle
	local n = 0
	local sub = math.clamp(math.ceil(dt / (1 / 60)), 1, 2)
	local h = dt / sub
	for i in active do
		local targetX, targetZ = 0, 0
		if touched[i] then
			-- soft clamp so several bodies never push past MaxAngle or fight each other
			local m = math.sqrt(tx[i] * tx[i] + tz[i] * tz[i])
			if m > 0 then
				local c = maxA * (1 - math.exp(-m / maxA)) / m
				targetX, targetZ = tx[i] * c, tz[i] * c
			end
		end
		local pushing = targetX * targetX + targetZ * targetZ > bx[i] * bx[i] + bz[i] * bz[i]
		local k = (if pushing then B.PushStiffness else B.RecoverStiffness) * stiff[i]
		local damp = 2 * math.sqrt(k) * B.Damping
		for _ = 1, sub do
			vx[i] += ((targetX - bx[i]) * k - vx[i] * damp) * h
			vz[i] += ((targetZ - bz[i]) * k - vz[i] * damp) * h
			bx[i] += vx[i] * h
			bz[i] += vz[i] * h
		end
		local ang = math.sqrt(bx[i] * bx[i] + bz[i] * bz[i])
		local cf
		if not touched[i] and ang < B.SleepAngle and vx[i] * vx[i] + vz[i] * vz[i] < 1e-4 then
			bx[i], bz[i], vx[i], vz[i] = 0, 0, 0, 0
			active[i] = nil
			cf = CFrame.new(groundPos[i]) * yaw[i] * offset[i]
		elseif ang > 1e-5 then
			if ang > maxA then
				bx[i], bz[i] = bx[i] * maxA / ang, bz[i] * maxA / ang
				ang = maxA
			end
			cf = CFrame.new(groundPos[i]) * CFrame.fromAxisAngle(Vector3.new(bz[i], 0, -bx[i]) / ang, ang) * yaw[i] * offset[i]
		else
			cf = CFrame.new(groundPos[i]) * yaw[i] * offset[i]
		end
		n += 1
		moveParts[n] = part[i]
		moveCFrames[n] = cf
	end
	for k = n + 1, #moveParts do
		moveParts[k] = nil
		moveCFrames[k] = nil
	end
	if n > 0 then workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged) end
	stats.Active = n
	stats.StepMs = lerp(stats.StepMs, (os.clock() - t0) * 1000, 0.1)
end

local function updateVisibility()
	local camPos = workspace.CurrentCamera.CFrame.Position
	local draw = tier.DrawDistance + Config.Placement.ChunkSize * 0.7
	local visible = 0
	for _, ch in chunks do
		local d = Vector2.new(ch.Center.X - camPos.X, ch.Center.Z - camPos.Z).Magnitude
		local want = d <= draw
		if want ~= ch.Visible then
			ch.Visible = want
			ch.Folder.Parent = if want then root else nil
		end
		if want then visible += #ch.Ids end
	end
	root:SetAttribute("Visible", visible)
	root:SetAttribute("Clumps", count)
	root:SetAttribute("Active", stats.Active)
	root:SetAttribute("StepMs", math.round(stats.StepMs * 1000) / 1000)
end

function GrassController.Start()
	if not Config.Enabled then return end
	local tierName
	tier, tierName = pickTier()
	root = Instance.new("Folder")
	root.Name = "GrassClient"
	root:SetAttribute("Quality", tierName)
	root.Parent = workspace

	local ok, err = pcall(function()
		texture = AssetService:CreateEditableImage({ Size = Vector2.new(Config.Texture.Size, Config.Texture.Size) })
		local rng = Random.new(7)
		for v = 1, Config.Clump.Variants do variants[v] = buildVariant(rng) end
	end)
	if not ok then
		warn("[GrassController] clump mesh build failed (enable Mesh/Image APIs in Game Settings > Security): " .. tostring(err))
		return
	end
	recolor()
	local stored = ReplicatedStorage:FindFirstChild("WorldColors")
	if stored then stored:GetAttributeChangedSignal("GrassClumps"):Connect(recolor) end

	for _, area in CollectionService:GetTagged(AREA_TAG) do addArea(area) end
	CollectionService:GetInstanceAddedSignal(AREA_TAG):Connect(addArea)

	local acc = 0
	RunService.PreRender:Connect(function(dt)
		acc += dt
		local interval = 1 / tier.UpdateHz
		if acc >= interval then
			step(math.min(acc, 0.1))
			acc = 0
		end
	end)
	task.spawn(function()
		while true do
			generateNearby(workspace.CurrentCamera.CFrame.Position)
			updateVisibility()
			task.wait(0.5)
		end
	end)
end

return GrassController
