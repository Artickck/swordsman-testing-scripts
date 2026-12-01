-- Edit-time authoring helper for weapon clips (08 Animations). Not used at runtime.
-- A clip spec is a list of hand-placed key poses; this builds the KeyframeSequence, solves the
-- left hand onto the greatsword handle and plants feet (IK), and makes jointless preview statues.
-- Joint values: {rx, ry, rz [, px, py, pz]} in degrees/studs, applied as CFrame.new(p) * CFrame.Angles(r).

local Builder = {}
Builder.Comfort = 0.06 -- arm IK: how strongly to keep wrists natural (trades a little weapon placement)
Builder.AutoRoll = true -- see resolve: blade roll picked for natural wrists
Builder.MaxWristSwing = nil -- degrees; optional clamp (off: clamping makes the blade angle jump; fix the pose instead)

local function toCF(v)
	if v == nil then return CFrame.identity end
	if typeof(v) == "CFrame" then return v end
	return CFrame.new(v[4] or 0, v[5] or 0, v[6] or 0) * CFrame.Angles(math.rad(v[1] or 0), math.rad(v[2] or 0), math.rad(v[3] or 0))
end
Builder.toCF = toCF

function Builder.rigInfo(rig: Model)
	local joints, byName = {}, {}
	for _, d in rig:GetDescendants() do
		local j
		if d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1 then
			j = { Name = d.Name, Part0 = d.Attachment0.Parent.Name, Part1 = d.Attachment1.Parent.Name, C0 = d.Attachment0.CFrame, C1 = d.Attachment1.CFrame }
		elseif d:IsA("Motor6D") and d.Part0 and d.Part1 then
			j = { Name = d.Name, Part0 = d.Part0.Name, Part1 = d.Part1.Name, C0 = d.C0, C1 = d.C1 }
		end
		if j then
			joints[j.Part1] = j
			byName[j.Name] = j
		end
	end
	local function depth(p) local j = joints[p] return if j then 1 + depth(j.Part0) else 0 end
	local order = {}
	for p in joints do table.insert(order, p) end
	table.sort(order, function(a, b) return depth(a) < depth(b) end)
	local info = { Rig = rig, Joints = joints, ByName = byName, Order = order, Root = rig.HumanoidRootPart.CFrame }
	local rest = Builder.fk(info, {})
	info.RestLocal = {}
	for p, cf in rest do info.RestLocal[p] = info.Root:ToObjectSpace(cf) end
	return info
end

-- World CFrames of every part for a map jointName -> Transform CFrame.
function Builder.fk(info, transforms)
	local world = { HumanoidRootPart = info.Root }
	for _, p in info.Order do
		local j = info.Joints[p]
		world[p] = world[j.Part0] * j.C0 * (transforms[j.Name] or CFrame.identity) * j.C1:Inverse()
	end
	return world
end

-- Transform that puts joint's Part1 at a world CFrame, given current world of Part0.
local function transformFor(j, part0World, part1World)
	return (part0World * j.C0):Inverse() * part1World * j.C1
end

-- Two-bone limb IK: adjusts the upper joint (3 axes, as a rotation relative to its seed, so there is no gimbal
-- lock) and the middle joint (1 axis, X) so the end part reaches the target position, then sets the end joint
-- so it matches the target orientation exactly. wristWeight (optional) biases the redundant swivel toward a
-- neutral end joint; startStep (degrees, default 20) is small when tracking a previous frame's solution.
-- pole (optional, world direction) picks the swivel instead: the elbow/knee points that way off the limb axis.
function Builder.solveLimb(info, transforms, upperName, midName, endName, target: CFrame, bendSign: number, wristWeight: number?, startStep: number?, pole: Vector3?)
	local upper, mid, endJ = info.ByName[upperName], info.ByName[midName], info.ByName[endName]
	local endPart = endJ.Part1
	local base = transforms[upperName] or CFrame.identity
	local midSeed = select(1, (transforms[midName] or CFrame.identity):ToEulerAnglesXYZ())
	local params = { 0, 0, 0, midSeed }
	local pivotTarget = (target * endJ.C1).Position
	local function apply(pr)
		transforms[upperName] = base * CFrame.Angles(pr[1], pr[2], pr[3])
		transforms[midName] = CFrame.Angles(pr[4], 0, 0)
	end
	local function cost(pr)
		apply(pr)
		local world = Builder.fk(info, transforms)
		local reg = pr[1] ^ 2 + pr[2] ^ 2 + pr[3] ^ 2 + 0.25 * (pr[4] - midSeed) ^ 2
		-- Reach is measured at the end joint's pivot (wrist/ankle), not the end part's centre: matching the
		-- centre leaves the limb length free (the hand/foot can swing about the pivot), so solutions jump.
		local c = ((world[endJ.Part0] * endJ.C0).Position - pivotTarget).Magnitude + reg * 0.004
		if wristWeight and wristWeight > 0 then
			-- Swing only: twist about the forearm axis reads as forearm roll, which R15 has no joint for.
			local y = transformFor(endJ, world[endJ.Part0], target).YVector.Y
			local ang = math.acos(math.clamp(y, -1, 1))
			c += wristWeight * ang * ang
		end
		if pole then
			local sh = (world[upper.Part0] * upper.C0).Position
			local el = (world[mid.Part0] * mid.C0).Position
			local axis = (world[endJ.Part0] * endJ.C0).Position - sh
			if axis.Magnitude > 1e-3 then
				axis = axis.Unit
				local off = el - sh
				off -= axis * off:Dot(axis)
				local pp = pole - axis * pole:Dot(axis)
				if off.Magnitude > 1e-3 and pp.Magnitude > 1e-3 then c += (Builder.PoleWeight or 0.25) * (1 - off.Unit:Dot(pp.Unit)) end
			end
		end
		return c
	end
	local best = cost(params)
	local step = math.rad(startStep or 20)
	while step > math.rad(0.05) do
		local improved = false
		for i = 1, 4 do
			for _, dir in { 1, -1 } do
				local trial = table.clone(params)
				trial[i] += step * dir
				if i == 4 then trial[4] = math.clamp(trial[4] * bendSign, 0, math.rad(155)) * bendSign end
				local c = cost(trial)
				if c < best then best, params, improved = c, trial, true end
			end
		end
		if not improved then step /= 2 end
	end
	apply(params)
	local world = Builder.fk(info, transforms)
	-- The end joint only rotates (a translation here would detach the hand/foot from the limb when the target
	-- is out of reach; the weapon then sits where the hand really is). Arms clamp the wrist's swing so it never
	-- breaks; twist about the forearm is kept.
	local rot = transformFor(endJ, world[endJ.Part0], target).Rotation
	local maxSwing = if wristWeight then Builder.MaxWristSwing else nil
	if maxSwing then
		local y = rot.YVector
		local swingAngle = math.acos(math.clamp(y.Y, -1, 1))
		if swingAngle > math.rad(maxSwing) then
			local axis = Vector3.yAxis:Cross(y)
			if axis.Magnitude > 1e-6 then
				axis = axis.Unit
				local swing = CFrame.fromAxisAngle(axis, swingAngle)
				local twist = swing:Inverse() * rot
				rot = CFrame.fromAxisAngle(axis, math.rad(maxSwing)) * twist
			end
		end
	end
	transforms[endName] = rot
	return best
end

-- Reach limits. A target the limb cannot reach makes IK straighten the limb and flail between solutions, so
-- targets are pulled toward the limb root until they sit within `ratio` of full extension.
local function chainInfo(info, upperName, midName, endName)
	local j = info.ByName
	local upper, mid, endJ = j[upperName], j[midName], j[endName]
	local len = (mid.C0.Position - upper.C1.Position).Magnitude + (endJ.C0.Position - mid.C1.Position).Magnitude
	return upper, endJ, len
end
function Builder.pullIntoReach(info, world, upperName, midName, endName, target: CFrame, ratio: number): CFrame
	local upper, endJ, len = chainInfo(info, upperName, midName, endName)
	local root = (world[upper.Part0] * upper.C0).Position
	local pivot = (target * endJ.C1).Position
	local d = pivot - root
	local maxD = len * ratio
	if d.Magnitude > maxD then
		return target - d.Unit * (d.Magnitude - maxD)
	end
	return target
end
-- Weapon placement that both hands can hold: shifts the handle so the right wrist (and, two-handed, the left
-- wrist on the grip) are within reach. Orientation is kept.
function Builder.reachableHandle(info, world, handle: CFrame, handFromHandle: CFrame, leftGrip: CFrame?): CFrame
	local rs, rEnd, rLen = chainInfo(info, "RightShoulder", "RightElbow", "RightWrist")
	local ls, lEnd, lLen = chainInfo(info, "LeftShoulder", "LeftElbow", "LeftWrist")
	local rRoot = (world[rs.Part0] * rs.C0).Position
	local lRoot = (world[ls.Part0] * ls.C0).Position
	for _ = 1, 4 do
		local shift = Vector3.zero
		local d = ((handle * handFromHandle) * rEnd.C1).Position - rRoot
		if d.Magnitude > rLen * 0.94 then shift -= d.Unit * (d.Magnitude - rLen * 0.94) end
		if leftGrip then
			local dl = ((handle * leftGrip) * lEnd.C1).Position - lRoot
			if dl.Magnitude > lLen * 0.94 then shift -= dl.Unit * (dl.Magnitude - lLen * 0.94) end
		end
		if shift.Magnitude < 1e-3 then break end
		handle += shift
	end
	return handle
end

-- Throw the arms out (key.reach, 0..1): slide the handle (orientation kept) so the right arm opens up toward full
-- extension, radially from its shoulder, while a left hand on the grip stays within its reach. Alternating the two
-- projections settles on the reachable placement nearest the authored one.
function Builder.extendArms(info, world, handle: CFrame, handFromHandle: CFrame, leftGrip: CFrame?, amount: number): CFrame
	local rs, rEnd, rLen = chainInfo(info, "RightShoulder", "RightElbow", "RightWrist")
	local ls, lEnd, lLen = chainInfo(info, "LeftShoulder", "LeftElbow", "LeftWrist")
	local rRoot = (world[rs.Part0] * rs.C0).Position
	local lRoot = (world[ls.Part0] * ls.C0).Position
	local d0 = (((handle * handFromHandle) * rEnd.C1).Position - rRoot).Magnitude
	-- Stop short of a locked-straight arm (its elbow swivel is undefined there and the IK would flip it), and keep
	-- the left arm a little more bent still.
	local maxD = rLen * 0.92
	local want = if d0 >= maxD then maxD else d0 + (maxD - d0) * math.clamp(amount, 0, 1)
	for _ = 1, 16 do
		local d = ((handle * handFromHandle) * rEnd.C1).Position - rRoot
		handle += d.Unit * (want - d.Magnitude)
		if leftGrip then
			local dl = ((handle * leftGrip) * lEnd.C1).Position - lRoot
			if dl.Magnitude > lLen * 0.86 then handle -= dl.Unit * (dl.Magnitude - lLen * 0.86) end
		end
	end
	return handle
end

-- Resolve a key: joint values + optional LeftGrip (CFrame of LeftHand relative to Handle) + planted feet.
-- feet: { L = {x, y, z, yaw}, R = {...} } offsets from rest foot position, in root space (studs, degrees).
-- Fist arm solve: tracks from the seed already in transforms, but if that gets stuck short of the target (a local
-- minimum, usually when the arm comes out of a full extension) it re-solves from a few fresh seeds and keeps the best.
function Builder.solveFist(info, transforms, arm: string, target: CFrame, pole: Vector3, startStep: number?)
	local S, E, W = arm .. "Shoulder", arm .. "Elbow", arm .. "Wrist"
	local s0, e0 = transforms[S], transforms[E]
	local best = Builder.solveLimb(info, transforms, S, E, W, target, 1, 0, startStep, pole)
	if best < 0.08 then return best end
	local keep = { transforms[S], transforms[E], transforms[W] }
	for _, seed in { { CFrame.identity, 60 }, { CFrame.Angles(math.rad(90), 0, 0), 30 }, { CFrame.Angles(math.rad(60), 0, 0), 100 } } do
		transforms[S], transforms[E] = seed[1], CFrame.Angles(math.rad(seed[2]), 0, 0)
		local c = Builder.solveLimb(info, transforms, S, E, W, target, 1, 0, 20, pole)
		if c < best - 0.02 then
			best, keep = c, { transforms[S], transforms[E], transforms[W] }
		end
	end
	transforms[S], transforms[E], transforms[W] = keep[1], keep[2], keep[3]
	return best
end

function Builder.fistPole(side: string, h): Vector3
	if h[7] then return Vector3.new(h[7], h[8], h[9]) end
	return Vector3.new(if side == "L" then -0.4 else 0.4, -1, 0.2)
end

function Builder.resolve(info, key, clip)
	local transforms = {}
	for name, v in clip.Base or {} do transforms[name] = toCF(v) end
	for name, v in key.j or {} do transforms[name] = toCF(v) end
	-- Head stabilisation: unless keyed, the neck counters most of the root + waist yaw and some pitch.
	if not (key.j and key.j.Neck) then
		local rx, ry = (transforms.Root or CFrame.identity):ToEulerAnglesXYZ()
		local wx, wy = (transforms.Waist or CFrame.identity):ToEulerAnglesXYZ()
		local nx = (key.look and math.rad(key.look[1])) or 0
		local ny = (key.look and math.rad(key.look[2])) or 0
		transforms.Neck = CFrame.Angles(-(rx + wx) * 0.6 + nx, -(ry + wy) * 0.8 + ny, 0)
	end
	local world = Builder.fk(info, transforms)
	for side, hip in { L = "Left", R = "Right" } do
		local f = (key.feet and key.feet[side]) or (clip.Feet and clip.Feet[side])
		if f ~= false then
			f = f or {}
			local footPart = hip .. "Foot"
			local rest = info.RestLocal[footPart]
			local target = info.Root * CFrame.new(f[1] or 0, f[2] or 0, f[3] or 0) * rest * CFrame.Angles(math.rad(f[5] or 0), math.rad(f[4] or 0), 0)
			target = Builder.pullIntoReach(info, world, hip .. "Hip", hip .. "Knee", hip .. "Ankle", target, 0.985)
			local kneeSeed = transforms[hip .. "Knee"] or CFrame.Angles(math.rad(-10), 0, 0)
			transforms[hip .. "Knee"] = kneeSeed
			Builder.solveLimb(info, transforms, hip .. "Hip", hip .. "Knee", hip .. "Ankle", target, -1)
		end
	end
	-- Unarmed keys: hands = { L = {x, y, z, rx, ry, rz}, R = {...} } places each fist (hand part centre) in root
	-- space. Identity = knuckles forward (fingers to -Z), palm facing in (a vertical fist); rz rolls about the punch
	-- (R +90 / L -90 = palm down), ry turns it, rx pitches it (+90 = knuckles up, an uppercut). The arm solves onto
	-- it; the baker then re-solves both arms every frame along smooth fist paths (see Builder.bake).
	if key.hands then
		world = Builder.fk(info, transforms)
		-- h[7..9] (optional): which way the elbow points, root space. Default: down, a little out and back.
		-- key.handsFrom (a pose with j.Root / j.Waist): the fists ride the chest instead of the root. The numbers are
		-- read as root space with the chest in that reference pose, then carried by how far the chest has moved from
		-- it, so a guard authored once stays a guard through bounces, leans and dodges.
		local frame = info.Root
		if key.handsFrom then
			local ref = {}
			for jn, v in key.handsFrom.j or {} do
				if jn == "Root" or jn == "Waist" then ref[jn] = toCF(v) end
			end
			frame = world.UpperTorso * Builder.fk(info, ref).UpperTorso:Inverse() * info.Root
		end
		for side, arm in { L = "Left", R = "Right" } do
			local h = key.hands[side]
			if h then
				local target = frame * CFrame.new(h[1], h[2], h[3])
					* CFrame.Angles(math.rad(h[4] or 0), math.rad(h[5] or 0), math.rad(h[6] or 0)) * CFrame.Angles(math.rad(90), 0, 0)
				if key.extend == side then
					-- A straight punch: the fist goes all the way out along the line from the shoulder toward the
					-- keyed point, however far the body has carried the shoulder, so the arm always locks out.
					local upper, endJ, len = chainInfo(info, arm .. "Shoulder", arm .. "Elbow", arm .. "Wrist")
					local sh = (world[upper.Part0] * upper.C0).Position
					local rot = target.Rotation
					local pivotOffset = (rot * endJ.C1).Position
					local dir = (target.Position + pivotOffset - sh).Unit
					target = CFrame.new(sh + dir * len * 0.96 - pivotOffset) * rot
				end
				target = Builder.pullIntoReach(info, world, arm .. "Shoulder", arm .. "Elbow", arm .. "Wrist", target, 0.97)
				transforms[arm .. "Elbow"] = transforms[arm .. "Elbow"] or CFrame.Angles(math.rad(60), 0, 0)
				Builder.solveFist(info, transforms, arm, target, frame:VectorToWorldSpace(Builder.fistPole(side, h)))
			end
		end
	end
	-- Weapon-driven keys: w = {x, y, z, rx, ry, rz} places the Handle in root space (identity = blade up, edge
	-- forward); the right arm solves onto it through the clip's fixed grip.
	if key.w then
		local gripJ = info.ByName.WeaponGrip
		local gripT = toCF(clip.Grip)
		transforms.WeaponGrip = gripT
		local w = key.w
		local handle
		if #w == 9 then
			-- {x, y, z, blade direction, edge direction} in root space (edge is orthogonalised to the blade).
			local up = Vector3.new(w[4], w[5], w[6]).Unit
			-- edge = the CUTTING edge (leading side of a swing). With a hammer grip that edge faces away from the
			-- forearm, i.e. the handle's -Z, so the wrist stays natural (Builder.EdgeSign = 1 restores the old reading).
			local edge = Vector3.new(w[7], w[8], w[9]) * (Builder.EdgeSign or -1)
			edge = (edge - up * edge:Dot(up)).Unit
			handle = info.Root * CFrame.fromMatrix(Vector3.new(w[1], w[2], w[3]), up:Cross(edge), up, edge)
		else
			handle = info.Root * CFrame.new(w[1], w[2], w[3])
				* CFrame.Angles(math.rad(w[4] or 0), math.rad(w[5] or 0), math.rad(w[6] or 0)) * CFrame.Angles(0, math.pi, 0)
		end
		-- follow: placement is authored for an upright body and rides along with the pelvis (tilts, dips).
		if key.follow or clip.Follow then
			handle = world.LowerTorso * (info.Root * info.RestLocal.LowerTorso):Inverse() * handle
		end
		if clip.TwoHand and not clip.LeftGrip then
			clip.LeftGrip = CFrame.new(0, -clip.TwoHand, 0) * (gripJ.C0 * gripT * gripJ.C1:Inverse()):Inverse()
		end
		local handFromHandle = (gripJ.C0 * gripT * gripJ.C1:Inverse()):Inverse()
		local leftGrip = if key.grip ~= false then clip.LeftGrip else nil
		-- Auto roll: the blade's roll about its own axis is chosen so both wrists stay natural (a hammer grip
		-- holds the blade square to the forearm), staying near the authored edge where that is comfortable.
		if Builder.AutoRoll and not key.noRoll then
			local function trial(theta)
				local h = handle * CFrame.Angles(0, theta, 0)
				h = Builder.reachableHandle(info, world, h, handFromHandle, leftGrip)
				local tr = table.clone(transforms)
				tr.RightElbow = tr.RightElbow or CFrame.Angles(math.rad(60), 0, 0)
				Builder.solveLimb(info, tr, "RightShoulder", "RightElbow", "RightWrist", h * handFromHandle, 1)
				local swing = math.acos(math.clamp(tr.RightWrist.YVector.Y, -1, 1))
				local c = swing * swing
				if leftGrip then
					local w2 = Builder.fk(info, tr)
					tr.LeftElbow = tr.LeftElbow or CFrame.Angles(math.rad(40), 0, 0)
					Builder.solveLimb(info, tr, "LeftShoulder", "LeftElbow", "LeftWrist", w2.Handle * leftGrip, 1)
					local ls = math.acos(math.clamp(tr.LeftWrist.YVector.Y, -1, 1))
					c += ls * ls
				end
				local off = math.atan2(math.sin(theta), math.cos(theta))
				return c + (Builder.RollStick or 0.35) * off * off
			end
			local bestT, bestC = 0, trial(0)
			for i = 1, 11 do
				local th = i * math.pi / 6
				local c = trial(th)
				if c < bestC then bestT, bestC = th, c end
			end
			for _, stepSize in { math.pi / 12, math.pi / 24 } do
				for _, d in { -stepSize, stepSize } do
					local c = trial(bestT + d)
					if c < bestC then bestT, bestC = bestT + d, c end
				end
			end
			handle = handle * CFrame.Angles(0, bestT, 0)
		end
		-- key.reach (0..1): throw the arms out. The handle is pushed away from the chest along its authored direction
		-- until the arms are that share of the way to full extension, so swings travel on long arms instead of shoving
		-- from the chest (Christian, 2026-11-30: attacks read as bashes). Done after the roll is chosen, because the
		-- roll moves the wrist around the handle axis.
		if key.reach and key.reach > 0 then
			handle = Builder.extendArms(info, world, handle, handFromHandle, if clip.FreeHand then nil else leftGrip, key.reach)
		end
		handle = Builder.reachableHandle(info, world, handle, handFromHandle, leftGrip)
		local handTarget = handle * handFromHandle
		transforms.RightElbow = transforms.RightElbow or CFrame.Angles(math.rad(60), 0, 0)
		Builder.solveLimb(info, transforms, "RightShoulder", "RightElbow", "RightWrist", handTarget, 1, Builder.Comfort)
	end
	if clip.TwoHand and not clip.LeftGrip then
		local gripJ = info.ByName.WeaponGrip
		clip.LeftGrip = CFrame.new(0, -clip.TwoHand, 0) * (gripJ.C0 * toCF(clip.Grip) * gripJ.C1:Inverse()):Inverse()
	end
	-- key.leftBlade (studs from the handle centre along the blade; use with grip = false): the left palm braces the
	-- flat of the blade from the body side, fingers along it (greatsword block, Christian 2026-12-01).
	if key.leftBlade and key.w then
		world = Builder.fk(info, transforms)
		transforms.LeftElbow = transforms.LeftElbow or CFrame.Angles(math.rad(60), 0, 0)
		Builder.solveFist(info, transforms, "Left", Builder.bladeBrace(info, world, key.leftBlade), info.Root:VectorToWorldSpace(Builder.fistPole("L", {})))
	end
	if clip.LeftGrip and key.grip ~= false then
		world = Builder.fk(info, transforms)
		local target = world.Handle * clip.LeftGrip
		transforms.LeftElbow = transforms.LeftElbow or CFrame.Angles(math.rad(40), 0, 0)
		Builder.solveLimb(info, transforms, "LeftShoulder", "LeftElbow", "LeftWrist", target, 1, Builder.Comfort)
	end
	return transforms
end

-- ===== Baked clips =====
-- A clip with Bake = {...} is not played pose-to-pose. Its keys are extremes and breakdowns; the baker:
--  * splines the body joints with monotone cubics through the keys, so motion keeps its velocity through
--    breakdowns and eases only at extremes (or keys marked stop = true); loops are periodic;
--  * splines the WEAPON (handle position, blade and edge directions in root space) the same way, so the blade
--    travels a smooth arc through the keyed positions, optionally through a spring (Bake.WeaponSpring =
--    { freq Hz, damping }) for drag, overshoot and settle;
--  * re-solves the sword arm onto the weapon every frame, seeded from the previous frame and biased to keep the
--    wrist near neutral, so the arm moves continuously instead of jumping between per-key IK solutions;
--  * offsets joints in time (Bake.Lead, seconds; hips lead, torso follows, weapon arrives last) and runs springs
--    on chosen joints (Bake.Springs = { Joint = { freq, damping } }) for overlapping action;
--  * re-solves feet and the greatsword's left hand each frame so feet stay planted and the hand stays on the
--    grip, then writes dense Linear keyframes (Bake.Fps, default 60).
local function toVec(cf: CFrame)
	local axis, angle = cf:ToAxisAngle()
	return cf.Position, axis * angle
end
local function fromVec(p: Vector3, r: Vector3)
	local a = r.Magnitude
	if a < 1e-7 then return CFrame.new(p) end
	return CFrame.new(p) * CFrame.fromAxisAngle(r / a, a)
end

-- Fritsch-Butland monotone tangents (non-uniform times); zero at stops and local extremes.
local function tangents(ts, vs, stops, loop)
	local n = #ts
	local m = table.create(n, 0)
	local function slopeTangent(h0, h1, d0, d1)
		if d0 * d1 <= 0 then return 0 end
		return 3 * (h0 + h1) / ((2 * h1 + h0) / d0 + (h1 + 2 * h0) / d1)
	end
	for k = 2, n - 1 do
		if not stops[k] then
			local h0, h1 = ts[k] - ts[k - 1], ts[k + 1] - ts[k]
			m[k] = slopeTangent(h0, h1, (vs[k] - vs[k - 1]) / h0, (vs[k + 1] - vs[k]) / h1)
		end
	end
	if loop and n >= 3 then
		local h0, h1 = ts[n] - ts[n - 1], ts[2] - ts[1]
		local t = slopeTangent(h0, h1, (vs[n] - vs[n - 1]) / h0, (vs[2] - vs[1]) / h1)
		m[1], m[n] = t, t
	end
	return m
end

local function curve(ts, vecs, stops, loop)
	local comps, tans = { {}, {}, {} }, {}
	for i, v in vecs do
		comps[1][i], comps[2][i], comps[3][i] = v.X, v.Y, v.Z
	end
	for c = 1, 3 do tans[c] = tangents(ts, comps[c], stops, loop) end
	local n = #ts
	return function(t: number): Vector3
		t = math.clamp(t, ts[1], ts[n])
		local k = 1
		while k < n - 1 and t > ts[k + 1] do k += 1 end
		local h = ts[k + 1] - ts[k]
		local s = if h > 0 then (t - ts[k]) / h else 0
		local s2, s3 = s * s, s * s * s
		local h00, h10, h01, h11 = 2 * s3 - 3 * s2 + 1, s3 - 2 * s2 + s, -2 * s3 + 3 * s2, s3 - s2
		local x = h00 * comps[1][k] + h10 * h * tans[1][k] + h01 * comps[1][k + 1] + h11 * h * tans[1][k + 1]
		local y = h00 * comps[2][k] + h10 * h * tans[2][k] + h01 * comps[2][k + 1] + h11 * h * tans[2][k + 1]
		local z = h00 * comps[3][k] + h10 * h * tans[3][k] + h01 * comps[3][k + 1] + h11 * h * tans[3][k + 1]
		return Vector3.new(x, y, z)
	end
end
Builder.curve = curve

local function spring(state, target: Vector3, dt: number, freq: number, damping: number)
	local w = 2 * math.pi * freq
	state.v += (w * w * (target - state.x) - 2 * damping * w * state.v) * dt
	state.x += state.v * dt
	return state.x
end

local LEG = { "Left", "Right" }
function Builder.bladeBrace(info, world, along: number): CFrame
	local h = world.Handle
	local up = h.UpVector
	local p = h.Position + up * along
	local n = h.RightVector
	if (world.UpperTorso.Position - p):Dot(n) < 0 then n = -n end
	local target = CFrame.fromMatrix(p + n * (Builder.PalmOffset or 0.28), -n, -up)
	return Builder.pullIntoReach(info, world, "LeftShoulder", "LeftElbow", "LeftWrist", target, 0.97)
end

function Builder.bake(info, clip)
	local bake = clip.Bake
	local fps = bake.Fps or 60
	local lead = bake.Lead or {}
	local springs = bake.Springs or {}
	local loop = clip.Loop == true
	local keys = clip.Keys
	local n = #keys
	local ts, stops, resolved, worlds = {}, {}, {}, {}
	for i, key in keys do
		ts[i] = key.t
		stops[i] = key.stop == true or (not loop and (i == 1 or i == n))
		resolved[i] = Builder.resolve(info, key, clip)
		worlds[i] = Builder.fk(info, resolved[i])
	end
	local duration = ts[n]
	local armed = keys[1].w ~= nil

	local solved = { LeftHip = true, LeftKnee = true, LeftAnkle = true, RightHip = true, RightKnee = true, RightAnkle = true }
	if armed then solved.RightShoulder, solved.RightElbow, solved.RightWrist = true, true, true end
	if clip.LeftGrip then solved.LeftShoulder, solved.LeftElbow, solved.LeftWrist = true, true, true end
	-- Unarmed (hands keys): each fist travels a smooth path in root space (position plus knuckle and back-of-hand
	-- directions) and the arm re-solves onto it every frame, seeded from the last frame, so punches run straight
	-- down their lines and the elbow never flips between per-key solutions.
	local fists = {}
	if not armed and keys[1].hands then
		for side, arm in { L = "Left", R = "Right" } do
			local ps, fs, us, es = {}, {}, {}, {}
			for i, world in worlds do
				local hc = info.Root:ToObjectSpace(world[arm .. "Hand"])
				ps[i], fs[i], us[i] = hc.Position, hc.LookVector, hc.UpVector
				local h = keys[i].hands and keys[i].hands[side]
				es[i] = if h then Builder.fistPole(side, h).Unit else (es[i - 1] or Builder.fistPole(side, {}).Unit)
			end
			fists[side] = { arm = arm, p = curve(ts, ps, stops, loop), f = curve(ts, fs, stops, loop), u = curve(ts, us, stops, loop), e = curve(ts, es, stops, loop) }
			solved[arm .. "Shoulder"], solved[arm .. "Elbow"], solved[arm .. "Wrist"] = true, true, true
		end
	end

	local curves = {}
	for name in info.ByName do
		if not solved[name] then
			local ps, rs = {}, {}
			for i, tr in resolved do ps[i], rs[i] = toVec(tr[name] or CFrame.identity) end
			curves[name] = { p = curve(ts, ps, stops, loop), r = curve(ts, rs, stops, loop) }
		end
	end
	-- Weapon path in root space.
	local weapon
	if armed then
		local wts, wstops, ps, us, es = {}, {}, {}, {}, {}
		local swinging = false
		for i, world in worlds do
			local m = if keys[i].markers then table.concat(keys[i].markers, " ") else ""
			local h = info.Root:ToObjectSpace(world.Handle)
			-- A blade that turns past ~125 degrees between two keys would be interpolated straight through the
			-- middle (the direction collapses and snaps in a frame). Insert a breakdown where the blade has turned
			-- half way: edge first inside a swing (a cut travels toward its edge), spine first outside one (windups
			-- and recoveries draw the blade back).
			local n = #us
			if n > 0 and us[n]:Dot(h.YVector) < -0.6 then
				local u0, e0 = us[n], es[n]
				local cut = e0 * (Builder.EdgeSign or -1) * (if swinging then 1 else -1)
				local axis = u0:Cross(cut)
				if axis.Magnitude > 1e-3 then
					local rot = CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(u0:Dot(h.YVector), -1, 1)) / 2)
					table.insert(wts, (wts[n] + ts[i]) / 2)
					table.insert(wstops, false)
					table.insert(ps, (ps[n] + h.Position) / 2)
					table.insert(us, rot:VectorToWorldSpace(u0))
					table.insert(es, rot:VectorToWorldSpace(e0))
				end
			end
			if m:find("TrailOn") then swinging = true end
			if m:find("TrailOff") then swinging = false end
			table.insert(wts, ts[i])
			table.insert(wstops, stops[i])
			table.insert(ps, h.Position)
			table.insert(us, h.YVector)
			table.insert(es, h.ZVector)
		end
		weapon = { p = curve(wts, ps, wstops, loop), u = curve(wts, us, wstops, loop), e = curve(wts, es, wstops, loop) }
	end
	-- Feet in root space; a foot that travels between two keys lifts along an arc.
	local feet = {}
	for _, side in LEG do
		local ps, rs = {}, {}
		for i, world in worlds do ps[i], rs[i] = toVec(info.Root:ToObjectSpace(world[side .. "Foot"])) end
		feet[side] = { p = curve(ts, ps, stops, loop), r = curve(ts, rs, stops, loop), ps = ps }
	end
	local function segment(t)
		local k = 1
		while k < n - 1 and t > ts[k + 1] do k += 1 end
		return k, (t - ts[k]) / math.max(ts[k + 1] - ts[k], 1e-3)
	end
	local function footLift(side, t)
		if not bake.Lift then return 0 end -- keys already carry their own lifted breakdowns unless asked
		local k, s = segment(math.clamp(t, 0, duration))
		local a, b = feet[side].ps[k], feet[side].ps[k + 1]
		local travel = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		if travel < 0.3 then return 0 end
		return math.min(travel, 1.4) * 0.28 * math.sin(math.pi * math.clamp(s, 0, 1))
	end

	-- Overlap time warp: joint j is sampled at t + lead_j * ramp(t); for one-shots the ramp is 0 at both ends so
	-- the clip starts and ends exactly on its first and last key. Loops wrap instead.
	local function ramp(t)
		if loop then return 1 end
		local a = math.clamp(t / 0.1, 0, 1)
		local b = math.clamp((duration - t) / 0.25, 0, 1)
		return (a * a * (3 - 2 * a)) * (b * b * (3 - 2 * b))
	end
	local function warp(name, t)
		local tt = t + (lead[name] or 0) * ramp(t)
		if loop then return tt % duration end
		return math.clamp(tt, 0, duration)
	end

	local times = {}
	for i = 0, math.floor(duration * fps + 1e-6) do table.insert(times, i / fps) end
	for _, t in ts do table.insert(times, t) end
	table.sort(times)
	local uniq = {}
	for _, t in times do
		if #uniq == 0 or t - uniq[#uniq] > 1e-4 then table.insert(uniq, t) end
	end
	times = uniq
	local markersAt = {}
	for i, key in keys do
		if key.markers then markersAt[ts[i]] = key.markers end
	end

	local springState = {}
	for name in springs do
		local _, r = toVec(resolved[1][name] or CFrame.identity)
		springState[name] = { x = r, v = Vector3.zero }
	end
	local ws = bake.WeaponSpring
	local lastEdge: Vector3? = nil
	local wsU, wsE
	if ws and weapon then
		wsU, wsE = { x = weapon.u(0), v = Vector3.zero }, { x = weapon.e(0), v = Vector3.zero }
	end
	local gripJ = info.ByName.WeaponGrip
	local handFromHandle = if gripJ then (gripJ.C0 * toCF(clip.Grip) * gripJ.C1:Inverse()):Inverse() else nil
	local wristWeight = bake.WristWeight or Builder.Comfort
	-- clip.FreeHand: the left hand lets go of a two-handed weapon for the whole clip (its arm follows the keyed joints).
	local leftGrip = if clip.FreeHand then nil else clip.LeftGrip
	-- key.leftBlade between neighbouring keys: returns (studs along the blade, share 0..1 of the way from the grip
	-- to the brace), so the hand slides between grip and blade instead of jumping. nil = on the grip as usual.
	local function bladeAt(t)
		local ia, ib = 1, n
		for i, k in keys do
			if k.t <= t then ia = i end
		end
		for i, k in keys do
			if k.t > t then ib = i break end
		end
		local a, b = keys[ia], keys[ib]
		if not (a.leftBlade or b.leftBlade) then return nil end
		local f = if b.t > a.t then math.clamp((t - a.t) / (b.t - a.t), 0, 1) else 1
		f = f * f * (3 - 2 * f)
		return true, ia, ib, f
	end

	-- key.spin (degrees, cumulative, + = backward like Root rx): a whole-body somersault about Builder.SpinPivot
	-- (offset from the hips, root space), splined as a plain number so it can pass 180/360 without wrapping.
	-- Applied last each frame, so legs, arms and weapon are solved upright and then carried round rigidly.
	local spinVs, hasSpin = {}, false
	for i, k in keys do
		spinVs[i] = k.spin or 0
		if k.spin then hasSpin = true end
	end
	local spinM = if hasSpin then tangents(ts, spinVs, stops, loop) else nil
	local function spinAt(t)
		if t <= ts[1] then return spinVs[1] end
		for i = 1, n - 1 do
			local t0, t1 = ts[i], ts[i + 1]
			if t <= t1 then
				local h = t1 - t0
				if h <= 0 then return spinVs[i + 1] end
				local s = (t - t0) / h
				local s2, s3 = s * s, s * s * s
				return (2 * s3 - 3 * s2 + 1) * spinVs[i] + (s3 - 2 * s2 + s) * h * spinM[i]
					+ (-2 * s3 + 3 * s2) * spinVs[i + 1] + (s3 - s2) * h * spinM[i + 1]
			end
		end
		return spinVs[n]
	end
	local rootJ = info.ByName.Root
	local rootC0 = rootJ and rootJ.C0

	-- Loops: run the springs through one cycle first so the seam matches.
	local passes = if loop and (next(springs) or ws) then 2 else 1
	local frames
	local prev = table.clone(resolved[1])
	for pass = 1, passes do
		frames = {}
		local lastT = 0
		for _, t in times do
			local span = t - lastT
			if span < 0 then span = 0 end
			local steps = math.max(1, math.ceil(span * 480))
			local tr = {}
			for name, c in curves do
				local tt = warp(name, t)
				local sp = springs[name]
				if sp then
					local st = springState[name]
					for sIdx = 1, steps do
						spring(st, c.r(warp(name, lastT + span * sIdx / steps)), span / steps, sp[1], sp[2])
					end
					tr[name] = fromVec(c.p(tt), st.x)
				else
					tr[name] = fromVec(c.p(tt), c.r(tt))
				end
			end
			-- Legs (hips' timing).
			local legT = warp("Root", t)
			local bodyWorld = Builder.fk(info, tr)
			for _, side in LEG do
				local f = feet[side]
				local target = info.Root * fromVec(f.p(legT) + Vector3.new(0, footLift(side, legT), 0), f.r(legT))
				target = Builder.pullIntoReach(info, bodyWorld, side .. "Hip", side .. "Knee", side .. "Ankle", target, 0.985)
				tr[side .. "Hip"], tr[side .. "Knee"] = prev[side .. "Hip"], prev[side .. "Knee"] or CFrame.Angles(math.rad(-10), 0, 0)
				Builder.solveLimb(info, tr, side .. "Hip", side .. "Knee", side .. "Ankle", target, -1, nil, 6)
			end
			local comfort = wristWeight * ramp(t)
			for _, fc in fists do
				local ht = warp("Hands", t)
				local f = fc.f(ht).Unit
				local u = fc.u(ht)
				u = (u - f * u:Dot(f)).Unit
				local a = fc.arm
				local target = info.Root * CFrame.fromMatrix(fc.p(ht), u:Cross(-f), u, -f)
				target = Builder.pullIntoReach(info, bodyWorld, a .. "Shoulder", a .. "Elbow", a .. "Wrist", target, 0.97)
				tr[a .. "Shoulder"], tr[a .. "Elbow"] = prev[a .. "Shoulder"], prev[a .. "Elbow"] or CFrame.Angles(math.rad(60), 0, 0)
				Builder.solveFist(info, tr, a, target, info.Root:VectorToWorldSpace(fc.e(ht)), 6)
			end
			if weapon then
				local wt = warp("Weapon", t)
				local u, e = weapon.u(wt), weapon.e(wt)
				if wsU then
					for sIdx = 1, steps do
						local st = warp("Weapon", lastT + span * sIdx / steps)
						spring(wsU, weapon.u(st), span / steps, ws[1], ws[2])
						spring(wsE, weapon.e(st), span / steps, ws[1], ws[2])
					end
					u, e = wsU.x, wsE.x
				end
				u = u.Unit
				-- Roll continuity: when the keyed edges point near-opposite ways (or nearly along the blade), the
				-- interpolated edge collapses and the blade used to flip 180 degrees in one frame. Carry the last
				-- frame's edge instead and cap the roll rate, so any big roll is spread over a few frames.
				local ePerp = e - u * e:Dot(u)
				if lastEdge then
					local pe = lastEdge - u * lastEdge:Dot(u)
					if pe.Magnitude > 1e-3 then
						pe = pe.Unit
						ePerp = if ePerp.Magnitude < 0.05 then pe else ePerp.Unit
						local ang = math.acos(math.clamp(pe:Dot(ePerp), -1, 1))
						local maxStep = math.rad(Builder.MaxRollRate or 600) * math.max(span, 1 / 240)
						if ang > maxStep then
							local sign = if pe:Cross(ePerp):Dot(u) >= 0 then 1 else -1
							ePerp = CFrame.fromAxisAngle(u, sign * maxStep):VectorToWorldSpace(pe)
						end
					end
				end
				e = ePerp.Unit
				lastEdge = e
				local handle = info.Root * CFrame.fromMatrix(weapon.p(wt), u:Cross(e), u, e)
				handle = Builder.reachableHandle(info, bodyWorld, handle, handFromHandle, if bladeAt(t) then nil else leftGrip)
				tr.RightShoulder, tr.RightElbow = prev.RightShoulder, prev.RightElbow
				Builder.solveLimb(info, tr, "RightShoulder", "RightElbow", "RightWrist", handle * handFromHandle, 1, comfort, 6)
			end
			local braceOn, bia, bib, bf = nil, nil, nil, 0
			if weapon then braceOn, bia, bib, bf = bladeAt(t) end
			if braceOn then
				-- key.leftBlade: the left arm blends between the keys' own resolved arms (FK), so it moves in one motion
				-- and lands exactly on the keys (re-solving every frame settled on other elbow swivels and popped).
				local ra, rb = resolved[bia], resolved[bib]
				for _, jn in { "LeftShoulder", "LeftElbow", "LeftWrist" } do
					tr[jn] = (ra[jn] or CFrame.identity):Lerp(rb[jn] or CFrame.identity, bf)
				end
			elseif leftGrip then
				local world = Builder.fk(info, tr)
				tr.LeftShoulder, tr.LeftElbow = prev.LeftShoulder, prev.LeftElbow or CFrame.Angles(math.rad(40), 0, 0)
				Builder.solveLimb(info, tr, "LeftShoulder", "LeftElbow", "LeftWrist", world.Handle * leftGrip, 1, comfort, 6)
			end
			if hasSpin and rootC0 then
				local deg = spinAt(warp("Root", t))
				if math.abs(deg) > 1e-4 then
					-- pivot rides the body: Root's own offset plus Builder.SpinPivot
					local base = tr.Root or CFrame.identity
					local c = base.Position + rootC0:VectorToObjectSpace(Builder.SpinPivot or Vector3.new(0, -0.4, 0))
					tr = table.clone(tr)
					tr.Root = CFrame.new(c) * CFrame.Angles(math.rad(deg), 0, 0) * CFrame.new(-c) * base
				end
			end
			prev = tr
			lastT = t
			table.insert(frames, { t = t, tr = tr })
		end
	end
	local ks = Instance.new("KeyframeSequence")
	ks.Name = clip.Name
	ks.Loop = loop
	ks.Priority = clip.Priority or Enum.AnimationPriority.Action
	for _, f in frames do
		local kf = Instance.new("Keyframe")
		kf.Time = f.t
		local poses = {}
		local rootPose = Instance.new("Pose")
		rootPose.Name = "HumanoidRootPart"
		poses.HumanoidRootPart = rootPose
		for _, p in info.Order do
			local j = info.Joints[p]
			local pose = Instance.new("Pose")
			pose.Name = p
			pose.CFrame = f.tr[j.Name] or CFrame.identity
			pose.Weight = 1
			pose.EasingStyle = Enum.PoseEasingStyle.Linear
			pose.EasingDirection = Enum.PoseEasingDirection.In
			pose.Parent = poses[j.Part0]
			poses[p] = pose
		end
		rootPose.Parent = kf
		kf.Parent = ks
		for _, mName in markersAt[f.t] or {} do
			local marker = Instance.new("KeyframeMarker")
			marker.Name = mName
			kf:AddMarker(marker)
		end
	end
	return ks, frames
end

local STYLE = { Linear = "Linear", Constant = "Constant" }
-- Every clip is baked; clips without their own Bake get this light default (hips lead a touch, the blade
-- drags slightly), which mainly buys continuous per-frame arm/foot IK.
Builder.DefaultBake = { Lead = { Root = 0.03, Waist = 0.015, Weapon = 0.011 }, WeaponSpring = { 14, 0.55 } }
function Builder.build(info, clip)
	if clip.Bake == nil and Builder.DefaultBake then clip.Bake = Builder.DefaultBake end
	if clip.Bake then return Builder.bake(info, clip) end
	local ks = Instance.new("KeyframeSequence")
	ks.Name = clip.Name
	ks.Loop = clip.Loop == true
	ks.Priority = clip.Priority or Enum.AnimationPriority.Action
	local resolved = {}
	for _, key in clip.Keys do
		local transforms = Builder.resolve(info, key, clip)
		table.insert(resolved, transforms)
		local kf = Instance.new("Keyframe")
		kf.Time = key.t
		local poses = {}
		local rootPose = Instance.new("Pose")
		rootPose.Name = "HumanoidRootPart"
		poses.HumanoidRootPart = rootPose
		local style = STYLE[key.ease or ""] and Enum.PoseEasingStyle[STYLE[key.ease]] or Enum.PoseEasingStyle.CubicV2
		local dir = Enum.PoseEasingDirection[if STYLE[key.ease or ""] then "In" else (key.ease or "InOut")]
		for _, p in info.Order do
			local j = info.Joints[p]
			local pose = Instance.new("Pose")
			pose.Name = p
			pose.CFrame = transforms[j.Name] or CFrame.identity
			pose.Weight = 1
			local e = key.jointEase and key.jointEase[j.Name]
			pose.EasingStyle = if e then Enum.PoseEasingStyle.CubicV2 else style
			pose.EasingDirection = if e then Enum.PoseEasingDirection[e] else dir
			pose.Parent = poses[j.Part0]
			poses[p] = pose
		end
		rootPose.Parent = kf
		kf.Parent = ks
		for _, m in key.markers or {} do
			local marker = Instance.new("KeyframeMarker")
			marker.Name = m
			kf:AddMarker(marker)
		end
	end
	return ks, resolved
end

-- Jointless anchored statue of the rig in a pose, placed at `at` (CFrame for the root).
function Builder.statue(info, transforms, at: CFrame, parent: Instance, name: string)
	local saveRoot = info.Root
	info.Root = at
	local world = Builder.fk(info, transforms)
	info.Root = saveRoot
	local model = Instance.new("Model")
	model.Name = name
	for partName, cf in world do
		local src = info.Rig:FindFirstChild(partName, true)
		if partName == "Handle" then
			local weapon = info.Rig.Weapon:Clone()
			for _, d in weapon:GetDescendants() do if d:IsA("BasePart") then d.Anchored = true end end
			weapon:PivotTo(cf * weapon.PrimaryPart.PivotOffset)
			weapon.Parent = model
		elseif src and src:IsA("BasePart") and partName ~= "HumanoidRootPart" then
			local part = src:Clone()
			for _, d in part:GetChildren() do if not d:IsA("DataModelMesh") and not d:IsA("SurfaceAppearance") and not d:IsA("Decal") then d:Destroy() end end
			part.Anchored = true
			part.CanCollide = false
			part.CFrame = cf
			part.Parent = model
		end
	end
	model.Parent = parent
	return model
end

-- Run cycle at SprintSpeed 25: 0.6 s, two 0.3 s steps (contact, mid-stance low, toe-off, flight high).
-- The stance foot sweeps 2.4 studs in 0.12 s so it roughly tracks the ground. upper(side, phase, p) returns body
-- keys (j, w) for that moment; p.y is the pelvis height for the phase. xL/xR: lateral foot offsets.
local RUN_PHASES = {
	{ dt = 0, y = -0.3, ease = "Linear", lead = { 0, -1.2 }, trail = { 0.7, 0.9 } },
	{ dt = 0.06, y = -0.45, ease = "Linear", lead = { 0, 0 }, trail = { 0.95, 0 } },
	{ dt = 0.12, y = -0.2, ease = "InOut", lead = { 0.1, 1.2 }, trail = { 0.6, -0.9 } },
	{ dt = 0.21, y = -0.1, ease = "InOut", lead = { 0.75, 1.0 }, trail = { 0.25, -1.3 } },
}
-- Locomotion that leaves the upper body alone (Christian, 2026-12-01: walking/running must not twist the arms or
-- the weapon). Strips the head and arm poses from a Walk/Run KeyframeSequence, so in game those joints come from
-- the Idle track playing underneath, and re-solves the waist every frame so the chest keeps Idle's orientation
-- (plus keepPitch x the clip's average forward lean relative to Idle) however the hips bob and twist.
function Builder.lockUpper(info, ks: KeyframeSequence, idleKs: KeyframeSequence, keepPitch: number?)
	local J = info.ByName
	local function poses(kf)
		local hrp = kf:FindFirstChild("HumanoidRootPart")
		local lt = hrp and hrp:FindFirstChild("LowerTorso")
		return lt, lt and lt:FindFirstChild("UpperTorso")
	end
	local idleKf = idleKs:GetKeyframes()[1]
	local iLt, iUt = poses(idleKf)
	local function chest(tr, tw)
		return J.Root.C0 * tr * J.Root.C1:Inverse() * J.Waist.C0 * tw * J.Waist.C1:Inverse()
	end
	local idleChest = chest(iLt.CFrame, iUt.CFrame).Rotation
	local frames = ks:GetKeyframes()
	local sum = 0
	for _, kf in frames do
		local lt = poses(kf)
		sum += select(1, lt.CFrame:ToEulerAnglesXYZ())
	end
	local extra = (keepPitch or 0) * (sum / math.max(#frames, 1) - select(1, iLt.CFrame:ToEulerAnglesXYZ()))
	local want = CFrame.Angles(extra, 0, 0) * idleChest
	for _, kf in frames do
		local lt, ut = poses(kf)
		local a = J.Root.C0 * lt.CFrame * J.Root.C1:Inverse() * J.Waist.C0
		ut.CFrame = CFrame.new(ut.CFrame.Position) * (a.Rotation:Inverse() * want * J.Waist.C1.Rotation)
		for _, child in ut:GetChildren() do
			if child:IsA("Pose") then child:Destroy() end
		end
	end
	return extra
end

function Builder.runCycle(xL: number, xR: number, upper)
	local keys = {}
	for stepIndex, side in { "R", "L" } do
		for phaseIndex, p in RUN_PHASES do
			local lead = { if side == "R" then xR else xL, p.lead[1], p.lead[2], 0 }
			local trail = { if side == "R" then xL else xR, p.trail[1], p.trail[2], 0 }
			local k = upper(side, phaseIndex, p)
			k.t = (stepIndex - 1) * 0.3 + p.dt
			k.ease = p.ease
			k.feet = if side == "R" then { R = lead, L = trail } else { L = lead, R = trail }
			table.insert(keys, k)
		end
	end
	local first = table.clone(keys[1])
	first.t = 0.6
	table.insert(keys, first)
	return keys
end

-- Lays out statues of the given key indices of a clip in a row (x = 200 + 13 * i, facing -Z) for review.
-- Front camera: (200 + 13 * mid, 6, -30) looking +Z; side: from +X.
function Builder.lineup(library, rig: Model, clipName: string, indices: { number }?)
	local info = Builder.rigInfo(rig)
	local clip = library.Clips[clipName]
	for k, v in library.Shared or {} do if clip[k] == nil then clip[k] = v end end
	local folder = workspace:FindFirstChild("AnimPreview") or Instance.new("Folder")
	folder.Name = "AnimPreview"
	folder:ClearAllChildren()
	folder.Parent = workspace
	indices = indices or {}
	if #indices == 0 then for i = 1, #clip.Keys do table.insert(indices, i) end end
	for n, i in indices do
		local key = clip.Keys[i]
		Builder.statue(info, Builder.resolve(info, key, clip), CFrame.new(200 + 13 * (n - 1), 3.5, 0) * CFrame.Angles(0, math.pi, 0), folder, clipName .. "_" .. key.t)
	end
	return #indices
end

-- Builds every clip in a library onto its rig and parents each KeyframeSequence under the matching
-- Animation slot in ReplicatedStorage.Assets.Animations.<weaponKey> (Studio preview until published).
function Builder.buildAll(library, rig: Model, weaponKey: string, only: { string }?)
	local info = Builder.rigInfo(rig)
	local folder = game:GetService("ReplicatedStorage").Assets.Animations[weaponKey]
	local built = {}
	for name, clip in library.Clips do
		if not only or table.find(only, name) then
			clip.Name = name
			for k, v in library.Shared or {} do if clip[k] == nil then clip[k] = v end end
			local ks = Builder.build(info, clip)
			local slot = folder:FindFirstChild(name)
			for _, old in slot:GetChildren() do if old:IsA("KeyframeSequence") then old:Destroy() end end
			ks.Parent = slot
			table.insert(built, name)
		end
	end
	return built
end

return Builder
