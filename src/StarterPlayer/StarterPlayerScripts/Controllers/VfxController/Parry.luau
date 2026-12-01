-- Parry presentation: fired once per server-confirmed CombatEvent "Parry" (every client gets it; effects are culled
-- by distance, shake falls off for bystanders, the screen flash is only for the two players involved).
-- Tuning: VfxConfig.Parry. Perfect parries (info.Perfect) use the Perfect* values.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config.VfxConfig)
local Effects = require(script.Parent.Effects)
local Audio = require(script.Parent.Audio)
local CameraShake = require(script.Parent.CameraShake)
local HitStop = require(script.Parent.HitStop)

local player = Players.LocalPlayer
local Parry = {}
local flashFrame: Frame?

local function screenFlash(c)
	if not flashFrame then
		local gui = Instance.new("ScreenGui")
		gui.Name = "ParryFlash"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 50
		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromScale(1, 1)
		frame.BorderSizePixel = 0
		frame.BackgroundTransparency = 1
		frame.Active = false
		frame.Parent = gui
		gui.Parent = player:FindFirstChildOfClass("PlayerGui")
		flashFrame = frame
	end
	flashFrame.BackgroundColor3 = c.Color
	flashFrame.BackgroundTransparency = 1 - c.Opacity
	TweenService:Create(flashFrame, TweenInfo.new(c.Time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

local function bladeTip(model: Model): Vector3?
	local blade = model:FindFirstChild("Weapon") and model.Weapon:FindFirstChild("Blade")
	local tip = blade and blade:FindFirstChild("TipAttachment")
	return if tip then tip.WorldPosition elseif blade then blade.Position else nil
end

-- point: the clash point (VfxController's blade contact point).
function Parry.Play(attacker: Model, defender: Model, info, point: Vector3)
	local c = Config.Parry
	local perfect = info.Perfect == true
	local mine = attacker == player.Character or defender == player.Character

	local away = Vector3.zAxis
	local aRoot, dRoot = attacker:FindFirstChild("HumanoidRootPart"), defender:FindFirstChild("HumanoidRootPart")
	if aRoot and dRoot then
		local flat = (aRoot.Position - dRoot.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.01 then away = flat.Unit end
	end

	if Config.Enabled.ParryImpact then Effects.ParryBurst(point, away, c.Visual, perfect) end
	for _, def in (if perfect then c.PerfectSounds else c.Sounds) do
		Audio.Play(def, point)
	end
	HitStop.Apply({ attacker, defender }, if perfect then c.PerfectHitStop else c.HitStop)
	CameraShake.AddAt(if perfect then c.PerfectShake else c.Shake, 1, point, mine)
	if perfect and mine and Config.Enabled.ParryScreenFlash then screenFlash(c.ScreenFlash) end

	-- Secondary sparks off the attacker's blade as it is knocked back.
	local v = c.Visual
	if v.RecoilSparks and Config.Enabled.ParryImpact then
		task.delay(v.RecoilSparkDelay, function()
			local tip = bladeTip(attacker)
			if tip then
				Effects.Spark(tip, v.Color, v.RecoilSparkCount * (if perfect then v.PerfectScale else 1), v.RecoilSparkSpeed, 0, away + Vector3.yAxis, 0.22)
			end
		end)
	end
end

return Parry
