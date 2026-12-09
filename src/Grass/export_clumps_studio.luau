-- Run in Studio (Edit, command bar or MCP execute_luau): dumps the clump meshes GrassController builds
-- (same generator, same Random.new(7)) as JSON for studio_json_to_glb.py. Keep in sync with buildVariant.
local Config = require(game.ReplicatedStorage.Shared.Config.GrassConfig)
local UP = Vector3.yAxis
local styles = 4
local function r4(x) return math.round(x * 10000) / 10000 end
local function buildVariant(rng)
	local c = Config.Clump
	local P, N, U, T = {}, {}, {}, {}
	local function vert(p, uv, n)
		table.insert(P, { r4(p.X), r4(p.Y), r4(p.Z) })
		table.insert(U, { r4(uv.X), r4(uv.Y) })
		table.insert(N, { r4(n.X), r4(n.Y), r4(n.Z) })
		return #P - 1
	end
	local minV, maxV = Vector3.one * math.huge, -Vector3.one * math.huge
	local blades = rng:NextInteger(c.Blades[1], c.Blades[2])
	for _ = 1, blades do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * c.Spread
		local rootP = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local outward = if r > 0.05 then Vector3.new(rootP.X, 0, rootP.Z).Unit else Vector3.new(math.cos(a), 0, math.sin(a))
		local h = rng:NextNumber(c.Height[1], c.Height[2])
		local w = rng:NextNumber(c.Width[1], c.Width[2])
		local lean = c.Lean * rng:NextNumber(0.4, 1.3)
		local la = rng:NextNumber(0, math.pi * 2)
		outward = (outward * 0.4 + Vector3.new(math.cos(la), 0, math.sin(la)) * 0.6).Unit
		local face = rng:NextNumber(0, math.pi)
		local side = Vector3.new(math.cos(face), 0, math.sin(face))
		local across = UP:Cross(side)
		local wave, wphase = c.Wave * h * rng:NextNumber(0.5, 1), rng:NextNumber(0, math.pi * 2)
		local col = rng:NextInteger(0, styles - 1)
		local u0, u1 = (col + 0.06) / styles, (col + 0.94) / styles
		local centers, left, right, bladeN = {}, {}, {}, {}
		for s = 0, c.Segments do
			local t = s / c.Segments
			centers[s] = rootP + UP * (h * t) + outward * (lean * t * t) + across * (wave * t * math.sin(t * math.pi * 1.5 + wphase))
		end
		for s = 0, c.Segments do
			local t = s / c.Segments
			local tangent = (centers[math.min(s + 1, c.Segments)] - centers[math.max(s - 1, 0)]).Unit
			local half = w * 0.5 * (1 - t) ^ 0.6
			left[s] = centers[s] - side * half
			right[s] = centers[s] + side * half
			bladeN[s] = side:Cross(tangent).Unit
			minV, maxV = minV:Min(left[s]):Min(right[s]), maxV:Max(left[s]):Max(right[s])
		end
		for _, flip in { false, true } do
			local vl, vr = {}, {}
			for s = 0, c.Segments do
				local t = s / c.Segments
				local n = (UP * c.NormalUp + bladeN[s] * ((if flip then -1 else 1) * (1 - c.NormalUp))).Unit
				vl[s] = vert(left[s], Vector2.new(if s == c.Segments then (u0 + u1) / 2 else u0, 1 - t), n)
				if s == c.Segments then vr[s] = vl[s] else vr[s] = vert(right[s], Vector2.new(u1, 1 - t), n) end
			end
			local function tri(a1, b1, c1)
				table.insert(T, if flip then { a1, c1, b1 } else { a1, b1, c1 })
			end
			for s = 0, c.Segments - 1 do
				if s + 1 == c.Segments then
					tri(vl[s], vr[s], vl[s + 1])
				else
					tri(vl[s], vr[s], vr[s + 1])
					tri(vl[s], vr[s + 1], vl[s + 1])
				end
			end
		end
	end
	local o = (minV + maxV) / 2
	return { P = P, N = N, U = U, T = T, Offset = { r4(o.X), r4(o.Y), r4(o.Z) } }
end
local rng = Random.new(7)
local out = {}
for v = 1, Config.Clump.Variants do out[v] = buildVariant(rng) end
return game:GetService("HttpService"):JSONEncode(out)
