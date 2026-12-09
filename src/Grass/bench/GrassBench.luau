-- Temporary benchmark (Edit mode): compares grass bending methods on the same field.
-- require(m)(mode, n) -> result string. Modes: clump, split3, blade, bones, livemesh.
local AS = game:GetService("AssetService")
local RS = game:GetService("RunService")
local Stats = game:GetService("Stats")

local UP = Vector3.yAxis
local ORIGIN = Vector3.new(5000, 500, 5000)
local BLADES, SEG = 10, 3

local function bladeGeo(rng, rootP)
	local a = rng:NextNumber(0, math.pi * 2)
	local outward = Vector3.new(math.cos(a), 0, math.sin(a))
	local h = rng:NextNumber(0.9, 1.6)
	local w = rng:NextNumber(0.13, 0.22)
	local face = rng:NextNumber(0, math.pi)
	local side = Vector3.new(math.cos(face), 0, math.sin(face))
	local pts = {}
	for s = 0, SEG do
		local t = s / SEG
		local c = rootP + UP * (h * t) + outward * (0.3 * t * t)
		local half = w * 0.5 * (1 - t) ^ 0.8
		pts[s] = { c - side * half, c + side * half, t }
	end
	return pts, h
end

-- adds one blade (both faces) to em; returns list of { vertexId, localPos, t } and the vertex ids
local function addBlade(em, pts, boneFn)
	local verts = {}
	for _, flip in { false, true } do
		local vl, vr = {}, {}
		for s = 0, SEG do
			vl[s] = em:AddVertex(pts[s][1])
			table.insert(verts, { vl[s], pts[s][1], pts[s][3] })
			if s == SEG then vr[s] = vl[s] else
				vr[s] = em:AddVertex(pts[s][2])
				table.insert(verts, { vr[s], pts[s][2], pts[s][3] })
			end
		end
		for s = 0, SEG - 1 do
			local function tri(a, b, c) if flip then em:AddTriangle(a, c, b) else em:AddTriangle(a, b, c) end end
			if s + 1 == SEG then tri(vl[s], vr[s], vl[s + 1]) else
				tri(vl[s], vr[s], vr[s + 1])
				tri(vl[s], vr[s + 1], vl[s + 1])
			end
		end
	end
	if boneFn then for _, v in verts do boneFn(v[1], v[3]) end end
	return verts
end

local function finish(p)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Color = Color3.fromHex("6f8a45")
	return p
end

local function bbox(list)
	local mn, mx = Vector3.one * 1e9, -Vector3.one * 1e9
	for _, v in list do mn, mx = mn:Min(v[2]), mx:Max(v[2]) end
	return (mn + mx) / 2
end

return function(mode, N)
	N = N or 4000
	local rng = Random.new(3)
	local model = Instance.new("Model")
	model.Name = "GrassBench"
	local base = Instance.new("Part")
	base.Anchored = true
	base.Size = Vector3.new(140, 1, 140)
	base.CFrame = CFrame.new(ORIGIN - UP * 0.5)
	base.Color = Color3.fromHex("54784D")
	base.Parent = model
	model.Parent = workspace

	local side = math.ceil(math.sqrt(N))
	local spacing = 1.35
	local positions = {}
	for i = 0, N - 1 do
		local x, z = i % side, i // side
		positions[i + 1] = ORIGIN + Vector3.new((x - side / 2) * spacing + rng:NextNumber(-0.5, 0.5), 0, (z - side / 2) * spacing + rng:NextNumber(-0.5, 0.5))
	end

	local mem0 = Stats:GetTotalMemoryUsageMb()
	local t0 = os.clock()
	-- units: each has Pos (pivot), and an apply method; items arrays for springs
	local unitPos, unitPart, unitOffset, unitYaw = {}, {}, {}, {}
	local unitBone, unitBoneRest = {}, {} -- bones
	local unitMesh, unitVerts, unitRoot = {}, {}, {} -- livemesh
	local count = 0
	local CELL = 4
	local cells = {}
	local function addUnit(pos)
		count += 1
		local ck = math.floor(pos.X / CELL) * 65536 + math.floor(pos.Z / CELL)
		cells[ck] = cells[ck] or {}
		table.insert(cells[ck], count)
		unitPos[count] = pos
		return count
	end

	local folder = Instance.new("Folder")
	folder.Parent = model
	local batch = 0
	local function tick() batch += 1 if batch % 300 == 0 then task.wait() end end

	if mode == "clump" or mode == "split3" or mode == "blade" then
		local per = if mode == "clump" then 1 elseif mode == "split3" then 3 else BLADES
		local bladesPer = BLADES // per
		local templates = {}
		for v = 1, 4 do
			local em = AS:CreateEditableMesh()
			local all = {}
			for _ = 1, bladesPer do
				local r = math.sqrt(rng:NextNumber()) * (if per == 1 then 0.5 elseif per == 3 then 0.25 else 0)
				local a = rng:NextNumber(0, math.pi * 2)
				local pts = bladeGeo(rng, Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
				for _, x in addBlade(em, pts) do table.insert(all, x) end
			end
			local p = finish(AS:CreateMeshPartAsync(Content.fromObject(em)))
			templates[v] = { p, bbox(all), em }
		end
		for _, pos in positions do
			for k = 1, per do
				local a = rng:NextNumber(0, math.pi * 2)
				local off = if per == 1 then Vector3.zero else Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(0.1, 0.5)
				local tpl = templates[rng:NextInteger(1, 4)]
				local p = tpl[1]:Clone()
				local i = addUnit(pos + off)
				unitPart[i] = p
				unitOffset[i] = CFrame.new(tpl[2])
				unitYaw[i] = CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
				p.CFrame = CFrame.new(unitPos[i]) * unitYaw[i] * unitOffset[i]
				p.Parent = folder
				tick()
			end
		end
	elseif mode == "bones" then
		local templates = {}
		for v = 1, 4 do
			local em = AS:CreateEditableMesh()
			local root = em:AddBone({ Name = "Root", CFrame = CFrame.new(), Virtual = false })
			local all, roots = {}, {}
			for b = 1, BLADES do
				local r = math.sqrt(rng:NextNumber()) * 0.5
				local a = rng:NextNumber(0, math.pi * 2)
				local rp = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				local bone = em:AddBone({ Name = "B" .. b, CFrame = CFrame.new(rp), Virtual = false })
				local pts = bladeGeo(rng, rp)
				for _, x in addBlade(em, pts, function(vid, t)
					em:SetVertexBones(vid, { root, bone })
					em:SetVertexBoneWeights(vid, { 1 - t, t })
				end) do table.insert(all, x) end
				roots[b] = rp
			end
			local p = finish(AS:CreateMeshPartAsync(Content.fromObject(em)))
			local center = bbox(all)
			for name, cf in { Root = CFrame.new(-center) } do
				local bn = Instance.new("Bone") bn.Name = name bn.CFrame = cf bn.Parent = p
			end
			for b = 1, BLADES do
				local bn = Instance.new("Bone") bn.Name = "B" .. b bn.CFrame = CFrame.new(roots[b] - center) bn.Parent = p
			end
			templates[v] = { p, center, em }
		end
		for _, pos in positions do
			local tpl = templates[rng:NextInteger(1, 4)]
			local p = tpl[1]:Clone()
			local yawCF = CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
			p.CFrame = CFrame.new(pos) * yawCF * CFrame.new(tpl[2])
			p.Parent = folder
			for b = 1, BLADES do
				local i = addUnit(pos + yawCF:VectorToWorldSpace(p["B" .. b].CFrame.Position + tpl[2]))
				unitBone[i] = p["B" .. b]
				unitYaw[i] = yawCF
			end
			tick()
		end
	elseif mode == "livemesh" then
		local CH = 16
		local groups = {}
		for _, pos in positions do
			local k = math.floor(pos.X / CH) * 65536 + math.floor(pos.Z / CH)
			groups[k] = groups[k] or {}
			table.insert(groups[k], pos)
		end
		for _, list in groups do
			local em = AS:CreateEditableMesh()
			local origin = list[1]
			for _, pos in list do
				for _ = 1, BLADES do
					local r = math.sqrt(rng:NextNumber()) * 0.5
					local a = rng:NextNumber(0, math.pi * 2)
					local rp = pos - origin + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
					local verts = addBlade(em, (bladeGeo(rng, rp)))
					local i = addUnit(origin + rp)
					unitMesh[i] = em
					unitVerts[i] = verts
					unitRoot[i] = rp
				end
			end
			local p = finish(AS:CreateMeshPartAsync(Content.fromObject(em)))
			-- mesh is recentred on its bounds; find that offset from the first blade's root vertex
			local mn, mx = Vector3.one * 1e9, -Vector3.one * 1e9
			for _, vid in em:GetVertices() do local q = em:GetPosition(vid) mn, mx = mn:Min(q), mx:Max(q) end
			p.CFrame = CFrame.new(origin + (mn + mx) / 2)
			p.Parent = folder
			task.wait()
		end
	end
	local buildS = os.clock() - t0
	task.wait(1)
	local mem1 = Stats:GetTotalMemoryUsageMb()

	-- camera overlooking the field
	local cam = workspace.CurrentCamera
	local oldCam = cam.CFrame
	cam.CFrame = CFrame.lookAt(ORIGIN + Vector3.new(0, 25, 60), ORIGIN)

	local bx, bz, vx, vz, active = {}, {}, {}, {}, {}
	for i = 1, count do bx[i], bz[i], vx[i], vz[i] = 0, 0, 0, 0 end
	local bodies = {}
	for b = 1, 6 do bodies[b] = { R = 6 + b * 4, W = 0.5 + b * 0.05, P = b } end
	local moving = false
	local t = 0
	local scriptMs, frames, renderMs, renderFrames, activeSum = 0, 0, 0, 0, 0
	local tx, tz, touched = {}, {}, {}
	local moveParts, moveCF = {}, {}

	local function update(dt)
		local c0 = os.clock()
		t += dt
		table.clear(touched)
		if moving then
			for _, b in bodies do
				local a = t * b.W + b.P
				local p = ORIGIN + Vector3.new(math.cos(a) * b.R, 0, math.sin(a) * b.R)
				local radius = 3.3
				for cx = math.floor((p.X - radius) / CELL), math.floor((p.X + radius) / CELL) do
					for cz = math.floor((p.Z - radius) / CELL), math.floor((p.Z + radius) / CELL) do
						local cell = cells[cx * 65536 + cz]
						if cell then
							for _, i in cell do
								local g = unitPos[i]
								local ox, oz = g.X - p.X, g.Z - p.Z
								local d = math.sqrt(ox * ox + oz * oz)
								if d < radius and d > 0.01 then
									local f = 1 - d / radius
									f = f * f * (3 - 2 * f) * 1.1
									if not touched[i] then touched[i] = true tx[i], tz[i] = 0, 0 end
									tx[i] += ox / d * f
									tz[i] += oz / d * f
									active[i] = true
								end
							end
						end
					end
				end
			end
		end
		local n = 0
		local dirty = {}
		for i in active do
			local gx, gz = 0, 0
			if touched[i] then
				local m = math.sqrt(tx[i] ^ 2 + tz[i] ^ 2)
				local c = 1.2 * (1 - math.exp(-m / 1.2)) / m
				gx, gz = tx[i] * c, tz[i] * c
			end
			local k = if gx * gx + gz * gz > bx[i] ^ 2 + bz[i] ^ 2 then 180 else 26
			local damp = 2 * math.sqrt(k) * 0.62
			vx[i] += ((gx - bx[i]) * k - vx[i] * damp) * dt
			vz[i] += ((gz - bz[i]) * k - vz[i] * damp) * dt
			bx[i] += vx[i] * dt
			bz[i] += vz[i] * dt
			local ang = math.sqrt(bx[i] ^ 2 + bz[i] ^ 2)
			if not touched[i] and ang < 0.01 and vx[i] ^ 2 + vz[i] ^ 2 < 1e-4 then
				bx[i], bz[i], vx[i], vz[i] = 0, 0, 0, 0
				active[i] = nil
				ang = 0
			end
			local rot = if ang > 1e-5 then CFrame.fromAxisAngle(Vector3.new(bz[i], 0, -bx[i]) / ang, ang) else CFrame.identity
			if unitPart[i] then
				n += 1
				moveParts[n] = unitPart[i]
				moveCF[n] = CFrame.new(unitPos[i]) * rot * unitYaw[i] * unitOffset[i]
			elseif unitBone[i] then
				-- bone space is the part's yawed space
				unitBone[i].Transform = unitYaw[i]:Inverse() * rot * unitYaw[i]
				n += 1
			elseif unitMesh[i] then
				local em, root = unitMesh[i], unitRoot[i]
				for _, v in unitVerts[i] do
					local lp = v[2] - root
					em:SetPosition(v[1], root + rot:VectorToWorldSpace(lp))
				end
				n += 1
			end
		end
		for k = n + 1, #moveParts do moveParts[k] = nil moveCF[k] = nil end
		if #moveParts > 0 then workspace:BulkMoveTo(moveParts, moveCF, Enum.BulkMoveMode.FireCFrameChanged) end
		local ms = (os.clock() - c0) * 1000
		return ms, n
	end

	local phase = "idle"
	local idleRender, idleFrames = 0, 0
	local conn = RS.Heartbeat:Connect(function(dt)
		local ms, n = update(1 / 60)
		if phase == "active" then
			scriptMs += ms
			frames += 1
			activeSum += n
		end
	end)
	local rconn = RS.PreRender:Connect(function()
		if phase == "idle" then idleRender += Stats.RenderCPUFrameTime * 1000 idleFrames += 1
		elseif phase == "active" then renderMs += Stats.RenderCPUFrameTime * 1000 renderFrames += 1 end
	end)
	task.wait(2.5)
	phase = "warm"
	moving = true
	task.wait(1.5)
	phase = "active"
	task.wait(4)
	conn:Disconnect()
	rconn:Disconnect()
	cam.CFrame = oldCam
	local instances = #model:GetDescendants()
	model:Destroy()
	return string.format("%s N=%d units=%d inst=%d build=%.1fs mem+%.0fMB | idle renderCPU=%.2fms | active: script=%.2fms/update (%.0f moving) renderCPU=%.2fms",
		mode, N, count, instances, buildS, mem1 - mem0, idleRender / math.max(idleFrames, 1), scriptMs / math.max(frames, 1), activeSum / math.max(frames, 1), renderMs / math.max(renderFrames, 1))
end
