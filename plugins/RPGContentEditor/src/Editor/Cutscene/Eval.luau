--[[ Deterministic scene state at a time t, for scrubbing and the viewport preview. Mirrors the runtime so what you scrub
	is what plays: camera keys as SceneController.shot (the key before t eased toward the next with TweenService:GetValue,
	default Sine InOut; a Cut key jumps), actors as NpcAnimator (MoveTo slides the root at Speed, default 6, keeping its home
	height; yaw approaches the walk/face direction at NPCConfig.TurnSpeed). Differences, by design: a Wait event finishes the
	actor's walk at once instead of holding the clock, and a Face toward "Player" is ignored (no player in Edit mode). ]]
local TweenService = game:GetService("TweenService")

local Eval = {}
local STEP = 1 / 30

local function ease(name: any): Enum.EasingStyle
	local ok, style = pcall(function() return Enum.EasingStyle[name] end)
	return if ok and style then style else Enum.EasingStyle.Sine
end

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function approach(current: number, goal: number, rate: number, dt: number): number
	return current + (goal - current) * (1 - math.exp(-rate * dt))
end

function Eval.keyCFrame(def, key, points): CFrame
	local origin = def.Origin or Vector3.zero
	local pos = origin + (key.Position or Vector3.zero)
	local look = (key.Target and points[key.Target]) or (typeof(key.LookAt) == "Vector3" and origin + key.LookAt)
	return if look and (look - pos).Magnitude > 0.01 then CFrame.lookAt(pos, look) else CFrame.new(pos)
end

function Eval.shot(def, t: number, points, defaultFov: number): (CFrame?, number?)
	local keys = def.Camera
	if type(keys) ~= "table" or #keys == 0 then return nil, nil end
	local i = 1
	while keys[i + 1] and keys[i + 1].T <= t do i += 1 end
	local a, b = keys[i], keys[i + 1]
	local cf, fov = Eval.keyCFrame(def, a, points), a.Fov or defaultFov
	if b and not b.Cut and t > a.T then
		local alpha = TweenService:GetValue(math.clamp((t - a.T) / math.max(b.T - a.T, 1e-3), 0, 1), ease(b.Ease), Enum.EasingDirection.InOut)
		cf = cf:Lerp(Eval.keyCFrame(def, b, points), alpha)
		fov += ((b.Fov or defaultFov) - fov) * alpha
	end
	return cf, fov
end

--[[ Simulates every actor from 0 to t. homes[name] = { Root = CFrame, Head = number (head height above root) }; actors
	without a home start at the scene Origin. Returns states[name] = { CFrame, Moving, Anim = { Name, Start, Loop }? } and,
	when arrivals is a table, fills arrivals[moveToEvent] = time the walk ends (for timeline bars). ]]
function Eval.actors(def, t: number, homes, turnSpeed: number, arrivals: { [any]: number }?)
	local origin = def.Origin or Vector3.zero
	local states = {}
	for name in def.Actors or {} do
		local home = homes[name] and homes[name].Root or CFrame.new(origin + Vector3.new(0, 3, 0))
		local yaw = yawOf(home)
		states[name] = { Pos = home.Position, Yaw = yaw, HomeYaw = yaw, Head = homes[name] and homes[name].Head or 1.5 }
	end
	local events = def.Events or {}
	local nextEvent = 1
	local clock = 0
	local function point(name)
		local s = states[name]
		return s and s.Pos + Vector3.new(0, s.Head, 0)
	end
	local function apply(e)
		local name = if e.Wait ~= nil then e.Wait else e.Actor
		local s = states[name]
		if not s then return end
		if e.Do == "MoveTo" and typeof(e.Position) == "Vector3" then
			if s.Move and arrivals then arrivals[s.Move.Event] = clock end
			local to = origin + e.Position
			s.Move = { To = Vector3.new(to.X, s.Pos.Y, to.Z), Speed = math.clamp(tonumber(e.Speed) or 6, 0.5, 40), Event = e }
		elseif e.Do == "Face" then
			if e.Target == "Player" then
				s.Face = nil
			elseif e.Target ~= nil then
				s.Face = point(e.Target)
			elseif typeof(e.Position) == "Vector3" then
				s.Face = origin + e.Position
			end
		elseif e.Do == "Play" and type(e.Animation) == "string" then
			s.Anim = { Name = e.Animation, Start = e.T, Loop = e.Loop == true }
		elseif e.Do == "Stop" then
			s.Anim = nil
		elseif e.Do == "Idle" then
			s.Anim, s.Face = nil, nil
			if s.Move and arrivals then arrivals[s.Move.Event] = clock end
			s.Move = nil
		elseif e.Wait ~= nil and s.Move then
			s.Pos = s.Move.To
			if arrivals then arrivals[s.Move.Event] = clock end
			s.Move = nil
			s.HomeYaw = s.Yaw
		end
	end
	local function step(dt)
		for _, s in states do
			local move = s.Move
			if move then
				local offset = move.To - s.Pos
				local stride = move.Speed * dt
				if offset.Magnitude <= stride then
					s.Pos = move.To
					s.Move = nil
					s.HomeYaw = s.Yaw
					if arrivals then arrivals[move.Event] = clock + dt * (offset.Magnitude / math.max(stride, 1e-6)) end
				else
					s.Pos += offset.Unit * stride
				end
			end
			local goal = s.HomeYaw
			local d = if s.Move then s.Move.To - s.Pos elseif s.Face then s.Face - s.Pos else nil
			if d and d.X * d.X + d.Z * d.Z > 0.25 then goal = math.atan2(-d.X, -d.Z) end
			local diff = (goal - s.Yaw + math.pi) % (2 * math.pi) - math.pi
			s.Yaw = approach(s.Yaw, s.Yaw + diff, turnSpeed, dt)
		end
	end
	while true do
		while events[nextEvent] and (tonumber(events[nextEvent].T) or 0) <= clock + 1e-6 do
			apply(events[nextEvent])
			nextEvent += 1
		end
		if clock >= t - 1e-6 then break end
		local dt = math.min(STEP, t - clock)
		step(dt)
		clock += dt
	end
	local out = {}
	for name, s in states do
		out[name] = { CFrame = CFrame.new(s.Pos) * CFrame.Angles(0, s.Yaw, 0), Moving = s.Move ~= nil, Anim = s.Anim, Head = s.Pos + Vector3.new(0, s.Head, 0) }
	end
	return out
end

-- When every MoveTo in the scene arrives (walks still going at the end count as arriving at Duration + their rest).
function Eval.arrivals(def, homes, turnSpeed: number): { [any]: number }
	local arrivals = {}
	local horizon = (tonumber(def.Duration) or 10) + 30
	Eval.actors(def, horizon, homes, turnSpeed, arrivals)
	return arrivals
end

-- Subtitle showing at t: speaker label and text, or nil.
function Eval.subtitle(def, t: number, speakerName: (string?) -> string): (string?, string?)
	local shown
	for _, e in def.Events or {} do
		if e.Text ~= nil and e.T <= t then
			local dur = tonumber(e.Duration) or (2 + #tostring(e.Text) * 0.04)
			shown = if t < e.T + dur then e else nil
		end
	end
	if not shown then return nil, nil end
	return speakerName(shown.Speaker), tostring(shown.Text)
end

-- Points cameras and Face can aim at (actor heads) from actor states.
function Eval.points(states)
	local out = {}
	for name, s in states do out[name] = s.Head end
	return out
end

return Eval
