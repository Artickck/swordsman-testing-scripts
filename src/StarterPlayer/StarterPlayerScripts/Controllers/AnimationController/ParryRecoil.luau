-- Placeholder recoil for a parried attacker (any character or enemy this client sees): the weapon arm and blade are
-- thrown back and the chest knocked back, then everything settles. Layered on top of the Animator / grip IK output
-- (local only, like the other placeholders). Runs only while a recoil is playing. Tuning: BlockConfig.Recoil.
-- Replace with a real "Recoil" clip when 08 authors one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.BlockConfig).Recoil

local PARENTS = { RightShoulder = "RightUpperArm", Waist = "UpperTorso", WeaponGrip = "RightHand" }

local ParryRecoil = {}
local active = {} -- [Model] = { Start, Scale, Joints = { { Joint, Pose, Source, Written } } }
local connection: RBXScriptConnection?

-- 0 -> 1 fast (ease out) by Peak, then eases back to 0 by Duration.
local function envelope(t: number): number
	if t < Config.Peak then
		local a = t / Config.Peak
		return 1 - (1 - a) ^ 3
	end
	local a = math.clamp((t - Config.Peak) / (Config.Duration - Config.Peak), 0, 1)
	return 1 - a * a * (3 - 2 * a)
end

local function step()
	local now = os.clock()
	for model, r in active do
		local t = now - r.Start
		if t >= Config.Duration or not model.Parent then
			active[model] = nil
			continue
		end
		local e = envelope(t) * r.Scale
		for _, j in r.Joints do
			if j.Joint.Parent then
				local transform = j.Joint.Transform
				-- Something else (Animator, other layers) wrote this frame: that is the new base.
				if not (j.Written and transform:FuzzyEq(j.Written, 1e-3)) then j.Source = transform end
				local p = j.Pose * e
				j.Written = CFrame.Angles(math.rad(p.X), math.rad(p.Y), math.rad(p.Z)) * j.Source -- same convention as the placeholder poses
				j.Joint.Transform = j.Written
			end
		end
	end
	if not next(active) and connection then
		connection:Disconnect()
		connection = nil
	end
end

function ParryRecoil.Play(model: Model, perfect: boolean)
	if not Config.Enabled then return end
	local joints = {}
	for name, pose in Config.Poses do
		local part = model:FindFirstChild(PARENTS[name] or "")
		local joint = part and part:FindFirstChild(name)
		if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			table.insert(joints, { Joint = joint, Pose = pose, Source = joint.Transform })
		end
	end
	if #joints == 0 then return end
	active[model] = { Start = os.clock(), Scale = if perfect then Config.PerfectScale else 1, Joints = joints }
	-- Connected after AnimationController's own PreSimulation step, so this layers on its final pose.
	connection = connection or RunService.PreSimulation:Connect(step)
end

return ParryRecoil
