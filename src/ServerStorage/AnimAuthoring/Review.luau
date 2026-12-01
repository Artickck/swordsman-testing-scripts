-- Edit-time QA for baked clips: builds clips, installs them in their slots, and reports per clip:
-- blade-tip speed curve (peak should sit at Contact), joints moving faster than limit deg/frame (pops),
-- planted-foot slide, and the greatsword left-hand grip error.
local Review = {}

function Review.run(folder, libName, rig, weaponKey, clips, bladeLen, install)
	local B = require(folder.Builder)
	local lib = require(folder[libName])
	local info = B.rigInfo(rig)
	local out = {}
	for _, name in clips do
		local clip = lib.Clips[name]
		clip.Name = name
		for k, v in lib.Shared or {} do if clip[k] == nil then clip[k] = v end end
		local t0 = os.clock()
		local ks, frames = B.build(info, clip)
		local dt = os.clock() - t0
		local contact
		for _, key in clip.Keys do if key.markers and table.find(key.markers, "Contact") then contact = key.t end end
		if frames and frames[1] and frames[1].tr then
			local prevTip, peakV, peakT, gripErr, footSlide, slideT, slideSide = nil, 0, 0, 0, 0, 0, ""
			local swingMax, swingT = 0, 0
			local speeds, worst, prevW = {}, {}, nil
			for i, f in frames do
				local world = B.fk(info, f.tr)
				-- clip.Striker (unarmed clips): the speed reported is that part's (the punching fist or kicking foot).
				local tip = if clip.Striker and world[clip.Striker] then world[clip.Striker].Position
					else world.Handle and (world.Handle * CFrame.new(0, bladeLen, 0)).Position or Vector3.zero
				if prevTip then
					local fdt = f.t - frames[i - 1].t
					local v = (tip - prevTip).Magnitude / fdt
					if v > peakV then peakV, peakT = v, f.t end
					if i % 3 == 0 then table.insert(speeds, ("%.2f:%d"):format(f.t, v)) end
					for jn, cf in f.tr do
						local p = frames[i - 1].tr[jn]
						if p then
							local _, ang = (p:Inverse() * cf):ToAxisAngle()
							ang = math.deg(ang) / (fdt * 60)
							if ang > (worst[jn] and worst[jn][1] or 0) then worst[jn] = { ang, f.t } end
						end
					end
					for _, side in { "LeftFoot", "RightFoot" } do
						local a, b = prevW[side].Position, world[side].Position
						local restY = (info.Root * info.RestLocal[side]).Position.Y
						if b.Y - restY < 0.03 and a.Y - restY < 0.03 then
							local sl = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude / fdt
							if sl > footSlide then footSlide, slideT, slideSide = sl, f.t, side end
						end
					end
				end
				prevTip, prevW = tip, world
				if f.tr.RightWrist then
					local sw = math.deg(math.acos(math.clamp(f.tr.RightWrist.YVector.Y, -1, 1)))
					if sw > swingMax then swingMax, swingT = sw, f.t end
				end
				if clip.LeftGrip then
					gripErr = math.max(gripErr, (world.LeftHand.Position - (world.Handle * clip.LeftGrip).Position).Magnitude)
				end
			end
			local list = {}
			for jn, w in worst do if w[1] > 15 then table.insert(list, ("%s %.0f@%.2f"):format(jn, w[1], w[2])) end end
			table.sort(list)
			table.insert(out, ("%s.%s: %d fr, %.2fs, contact %.3f, tip peak %.0f at %.3f, grip %.3f, slide %.1f (%s@%.2f), wrist max %.0f@%.2f"):format(libName, name, #frames, dt, contact or -1, peakV, peakT, gripErr, footSlide, slideSide, slideT, swingMax, swingT))
			table.insert(out, "   speed " .. table.concat(speeds, " "))
			if #list > 0 then table.insert(out, "   pops " .. table.concat(list, ", ")) end
		else
			table.insert(out, libName .. "." .. name .. ": not baked")
		end
		if install then
			local slot = game:GetService("ReplicatedStorage").Assets.Animations[weaponKey]:FindFirstChild(name)
			for _, old in slot:GetChildren() do if old:IsA("KeyframeSequence") then old:Destroy() end end
			-- Walk/Run with UpperFromIdle: legs and hips only; the chest and arms come from the installed Idle.
			if clip.UpperFromIdle ~= nil then
				local idleSlot = slot.Parent:FindFirstChild("Idle")
				local idleKs = idleSlot and idleSlot:FindFirstChildOfClass("KeyframeSequence")
				assert(idleKs, name .. ": build Idle first (UpperFromIdle)")
				B.lockUpper(info, ks, idleKs, clip.UpperFromIdle)
			end
			ks.Parent = slot
		else
			ks:Destroy()
		end
	end
	return table.concat(out, "\n")
end

return Review
