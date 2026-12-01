-- Floating damage numbers from CombatEvent "Hit": damage the local player deals (white/gold) and takes (red).
-- A fixed pool of BillboardGuis on Terrain attachments is reused; the oldest live number is recycled when all are busy.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)

local DamageNumbers = {
	Pool = 20,
	Lifetime = 0.8,
	Rise = 2.5, -- studs
	StartHeight = 1,
	Spread = 1, -- random horizontal offset, studs
	StackOffset = 0.9, -- extra height per number already live on the same target
	PopFrom = 0.6, -- scale at spawn
	PopTime = 0.07, -- seconds to reach the pop scale; settles back over twice that
	Pop = 1.35,
	KillPop = 1.8,
	Size = 26,
	HeavySize = 34,
	KillSize = 44,
	BlockedSize = 18,
	Dealt = Color3.fromRGB(255, 255, 255),
	Heavy = Color3.fromRGB(255, 200, 60),
	Blocked = Color3.fromRGB(150, 150, 150),
	Taken = Color3.fromRGB(255, 60, 60),
}

local HEAVY = { Heavy = true, Knockback = true, Knockdown = true }

local player = Players.LocalPlayer
local pool = {}
local live = {}

local function build()
	local attachment = Instance.new("Attachment")
	attachment.Name = "DamageNumber"
	attachment.Parent = workspace.Terrain

	local gui = Instance.new("BillboardGui")
	gui.Name = "DamageNumber"
	gui.Adornee = attachment
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Size = UDim2.fromOffset(160, 64)
	gui.Enabled = false
	local scale = Instance.new("UIScale")
	scale.Parent = gui

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	return { Attachment = attachment, Gui = gui, Label = label, Scale = scale, StartedAt = 0, Pop = 1, Base = Vector3.zero, Target = nil }
end

local function acquire()
	local oldest
	for _, entry in pool do
		if not live[entry] then return entry end
		if not oldest or entry.StartedAt < oldest.StartedAt then oldest = entry end
	end
	return oldest
end

local function show(target: Instance, position: Vector3, damage: number, color: Color3, size: number, pop: number)
	local stacked = 0
	for entry in live do
		if entry.Target == target then stacked += 1 end
	end
	local entry = acquire()
	local spread = DamageNumbers.Spread
	entry.Base = position + Vector3.new((math.random() * 2 - 1) * spread, DamageNumbers.StartHeight + stacked * DamageNumbers.StackOffset, (math.random() * 2 - 1) * spread)
	entry.Label.Text = tostring(math.max(math.floor(damage + 0.5), 1))
	entry.Label.TextColor3 = color
	entry.Label.TextSize = size
	entry.Pop, entry.StartedAt, entry.Target = pop, os.clock(), target
	entry.Gui.Enabled = true
	live[entry] = true
end

local function step()
	local now = os.clock()
	for entry in live do
		local age = now - entry.StartedAt
		local t = age / DamageNumbers.Lifetime
		if t >= 1 then
			live[entry] = nil
			entry.Gui.Enabled = false
			entry.Target = nil
			continue
		end
		entry.Attachment.WorldPosition = entry.Base + Vector3.new(0, DamageNumbers.Rise * (1 - (1 - t) ^ 3), 0)
		local p = age / DamageNumbers.PopTime
		entry.Scale.Scale = if p < 1 then DamageNumbers.PopFrom + (entry.Pop - DamageNumbers.PopFrom) * p
			elseif p < 3 then entry.Pop + (1 - entry.Pop) * (p - 1) / 2
			else 1
		local fade = math.clamp(t * 2 - 1, 0, 1)
		entry.Label.TextTransparency = fade
		entry.Label.TextStrokeTransparency = fade
	end
end

local function onCombatEvent(name: string, attacker: Model?, target: Model?, info)
	local me = player.Character
	if name ~= "Hit" or type(info) ~= "table" or not info.Damage or not me or not target or (attacker ~= me and target ~= me) then return end
	local head = target:FindFirstChild("Head")
	local position = info.Position or (head and head.Position) or target:GetPivot().Position
	local D = DamageNumbers
	if target == me then
		show(target, position, info.Damage, D.Taken, if info.Blocked then D.BlockedSize else D.Size, D.Pop)
	elseif info.Blocked then
		show(target, position, info.Damage, D.Blocked, D.BlockedSize, 1)
	elseif info.Killed then
		show(target, position, info.Damage, D.Heavy, D.KillSize, D.KillPop)
	elseif HEAVY[info.Reaction] then
		show(target, position, info.Damage, D.Heavy, D.HeavySize, D.Pop)
	else
		show(target, position, info.Damage, D.Dealt, D.Size, D.Pop)
	end
end

function DamageNumbers.Start()
	for i = 1, DamageNumbers.Pool do
		pool[i] = build()
	end
	Net.Event.OnClientEvent:Connect(onCombatEvent)
	-- Heartbeat rather than RenderStepped so numbers still expire while Studio is unfocused.
	RunService.Heartbeat:Connect(step)
end

return DamageNumbers
