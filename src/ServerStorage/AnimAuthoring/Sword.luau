-- IronSword clip library (one-handed, hand-keyed). Built by AnimAuthoring.Builder.buildAll onto AnimRig_Sword.
-- w = Handle placement in root space (x right, y up, -z forward): {x, y, z, bladeDir(3), edgeDir(3)}.
-- Left arm is free: keyed directly for balance and counter-swing. Contact keys match WeaponConfig Windup.

local function merge(a, b)
	local t = table.clone(a)
	for k, v in b do
		if type(v) == "table" and type(t[k]) == "table" and k == "j" then
			t[k] = merge(t[k], v)
		else
			t[k] = v
		end
	end
	return t
end
local function key(t, pose, extra) return merge(merge(pose, { t = t }), extra or {}) end

local LEFT_GUARD = { LeftShoulder = { 15, 0, -15 }, LeftElbow = { 30, 0, 0 } }

-- Idle: bladed stance, right foot leading, sword low and forward, tip slightly raised.
local IDLE = {
	j = merge({ Root = { 0, 25, 0, 0, -0.25, 0 }, Waist = { 0, -15, 0 } }, LEFT_GUARD),
	-- Same edge as the walk/run carry and no auto roll, so idle <-> walk <-> run blends don't twist the forearm.
	-- Handle low and out in front with reach so the sword arm hangs relaxed; a handle tucked against the chest
	-- made the elbow flare up beside the head (Christian, 2026-12-01).
	w = { 0.9, -0.05, -1.25, 0.15, 0.35, -0.92, 0.1, -0.85, -0.5 }, noRoll = true, reach = 0.6,
	feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, -0.45, 15 } },
}
local L1_SETTLE = {
	j = { Root = { 0, 38, 0, 0, -0.38, -0.15 }, Waist = { -3, 30, 0 }, LeftShoulder = { -20, 0, -30 }, LeftElbow = { 25, 0, 0 } },
	w = { -0.8, 0.8, -0.9, -0.85, 0.15, -0.5, -0.4, -0.2, 0.9 },
	feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, -0.9, 10 } },
}
local L2_SETTLE = {
	j = { Root = { 0, -12, 0, 0, -0.25, -0.15 }, Waist = { 10, -32, 0 }, LeftShoulder = { 10, 0, -40 }, LeftElbow = { 30, 0, 0 } },
	w = { 1.1, 2.0, -0.2, 0.45, 0.85, 0.3, -0.3, -0.1, -0.95 },
	feet = { L = { -0.3, 0, -0.5, 20 }, R = { 0.3, 0, 0.2, 10 } },
}
-- Charge: side-on, sword drawn back at the hip pointing at the target, left hand extended to aim. The feet stay
-- where the guard left them (weight sinks onto the back leg); noRoll keeps the blade roll fixed so the arm holds
-- one solution instead of flipping between wrist solutions (that read as the arm waving).
local CHARGE = {
	j = { Root = { 0, -40, 0, 0, -0.55, 0.25 }, Waist = { 5, -10, 0 }, LeftShoulder = { 80, 0, 10 }, LeftElbow = { 10, 0, 0 } },
	w = { 0.8, 0.6, 0.9, 0.05, 0.1, -0.99, 0.2, -0.95, 0 },
	feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -0.45, 15 } },
	noRoll = true,
}
local BLOCK = {
	j = { Root = { 0, 10, 0, 0, -0.4, 0.1 }, Waist = { 5, 0, 0 }, LeftShoulder = { 60, 0, 30 }, LeftElbow = { 70, 0, 0 } },
	w = { 0.5, 1.3, -1.1, -0.35, 0.93, 0, 0.93, 0.35, 0 },
	feet = { L = { -0.35, 0, 0.4, 25 }, R = { 0.35, 0, -0.5, 15 } },
}
local RUN_LOW = { 1.0, 0.3, 0.5, 0.3, -0.25, 0.92, 0.2, 0.95, 0 }

local runCycle = require(script.Parent.Builder).runCycle
local ARM_SWING = { 1, 0.7, 0, -0.6 } -- per run phase: +1 = left arm forward, sword arm back

-- Dodge: tilt into the direction, low and compact, free arm out for balance.
local function dodge(lean, arm, feetPush, feetAir, feetPlant)
	local function body(root)
		return { j = { Root = root, Waist = lean.waist, LeftShoulder = arm[1], LeftElbow = arm[2] } }
	end
	return {
		Follow = true,
		Keys = {
			key(0, IDLE, { ease = "Out" }),
			key(0.06, IDLE, merge(body(lean.push), { feet = feetPush, ease = "Out" })),
			key(0.18, IDLE, merge(body(lean.air), { feet = feetAir, ease = "InOut" })),
			key(0.32, IDLE, merge(body(lean.plant), { feet = feetPlant, ease = "InOut", markers = { "Footstep" } })),
			key(0.5, IDLE),
		},
	}
end

local lib = {
	Shared = { Grip = { 0, 0, 0, 0, -0.25, 0 } },
	Clips = {
		Idle = {
			Loop = true, Priority = Enum.AnimationPriority.Idle,
			Keys = {
				key(0, IDLE),
				key(1.1, IDLE, { j = { Root = { 0, 24, 0, 0, -0.29, 0 }, Waist = { 3, -15, 0 }, LeftShoulder = { 17, 0, -16 } }, w = { 0.9, -0.08, -1.27, 0.15, 0.35, -0.92, 0.1, -0.85, -0.5 } }),
				key(2.2, IDLE),
			},
		},

		-- Finisher: coil high right, long lunging diagonal cut down through the target, held follow-through.
		Light3 = {
			Keys = {
				key(0, L2_SETTLE, { ease = "Out" }),
				key(0.1, {
					j = { Root = { 0, -25, 0, 0, -0.2, 0.1 }, Waist = { 12, -30, 0 }, LeftShoulder = { 50, 0, -20 }, LeftElbow = { 30, 0, 0 } },
					w = { 1.0, 2.5, 0.3, 0.4, 0.5, 0.75, -0.3, 0.3, -0.9 },
					feet = { L = { -0.3, 0, -0.3, 20 }, R = { 0.3, 0.25, 0.1, 10 } },
					ease = "In", markers = { "TrailOn" },
				}),
				key(0.2, {
					j = { Root = { 0, 20, 0, 0, -0.65, -0.45 }, Waist = { -25, 20, 0 }, LeftShoulder = { -35, 0, -35 }, LeftElbow = { 15, 0, 0 } },
					w = { 0.0, 1.0, -2.0, -0.3, -0.25, -0.92, -0.5, -0.85, 0 },
					feet = { L = { -0.35, 0, 0.7, 30 }, R = { 0.3, 0, -1.4, 10 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				key(0.3, {
					j = { Root = { 0, 30, 0, 0, -0.75, -0.5 }, Waist = { -30, 30, 0 }, LeftShoulder = { -40, 0, -40 }, LeftElbow = { 15, 0, 0 } },
					w = { -0.9, 0.2, -1.3, -0.6, -0.6, -0.5, -0.4, -0.3, 0.85 },
					feet = { L = { -0.35, 0, 0.7, 30 }, R = { 0.3, 0, -1.4, 10 } },
					ease = "Out", markers = { "TrailOff" },
				}),
				key(0.45, {
					j = { Root = { 0, 28, 0, 0, -0.7, -0.45 }, Waist = { -26, 28, 0 }, LeftShoulder = { -35, 0, -38 }, LeftElbow = { 20, 0, 0 } },
					w = { -0.85, 0.3, -1.3, -0.6, -0.55, -0.55, -0.4, -0.3, 0.85 },
					feet = { L = { -0.35, 0, 0.7, 30 }, R = { 0.3, 0, -1.4, 10 } },
				}),
				key(0.72, IDLE),
			},
		},

		-- Heavy: starts from the early draw, hauls the sword high behind the head, committed diagonal cut.
		Heavy = {
			Keys = {
				key(0, CHARGE, { j = { Root = { 0, -15, 0, 0, -0.4, 0.1 } }, w = { 0.85, 0.5, 0.4, 0.1, 0.2, -0.97, 0.2, -0.95, 0 }, ease = "Out" }),
				key(0.18, {
					j = { Root = { 0, -35, 0, 0, -0.3, 0.15 }, Waist = { 15, -30, 0 }, LeftShoulder = { 60, 0, -20 }, LeftElbow = { 30, 0, 0 } },
					w = { 0.9, 2.3, 0.4, 0.35, 0.45, 0.82, -0.3, 0.4, -0.85 },
					feet = CHARGE.feet, ease = "In", markers = { "TrailOn" },
				}),
				key(0.26, {
					j = { Root = { 0, -10, 0, 0, -0.45, -0.1 }, Waist = { 0, -5, 0 }, LeftShoulder = { 20, 0, -30 }, LeftElbow = { 25, 0, 0 } },
					w = { 0.7, 2.2, -1.0, 0.3, 0.8, -0.5, -0.4, -0.5, -0.75 },
					feet = { L = { -0.35, 0, -0.2, 30 }, R = { 0.4, 0.35, -0.3, 30 } },
					ease = "Linear",
				}),
				key(0.3, {
					j = { Root = { 0, 20, 0, 0, -0.7, -0.45 }, Waist = { -25, 25, 0 }, LeftShoulder = { -35, 0, -35 }, LeftElbow = { 15, 0, 0 } },
					w = { 0.0, 0.9, -2.0, -0.35, -0.3, -0.88, -0.5, -0.85, 0 },
					feet = { L = { -0.35, 0, 0.7, 30 }, R = { 0.3, 0, -1.3, 10 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				key(0.42, {
					j = { Root = { 0, 35, 0, 0, -0.8, -0.5 }, Waist = { -30, 35, 0 }, LeftShoulder = { -40, 0, -40 }, LeftElbow = { 15, 0, 0 } },
					w = { -1.0, 0.15, -1.1, -0.65, -0.6, -0.45, -0.4, -0.3, 0.85 },
					feet = { L = { -0.35, 0, 0.7, 30 }, R = { 0.3, 0, -1.3, 10 } },
					ease = "Out", markers = { "TrailOff" },
				}),
				key(0.6, {
					j = { Root = { 0, 32, 0, 0, -0.75, -0.45 }, Waist = { -26, 32, 0 }, LeftShoulder = { -35, 0, -38 }, LeftElbow = { 20, 0, 0 } },
					w = { -0.95, 0.25, -1.1, -0.65, -0.55, -0.5, -0.4, -0.3, 0.85 },
					feet = { L = { -0.35, 0, 0.7, 30 }, R = { 0.3, 0, -1.3, 10 } },
				}),
				key(0.84, IDLE),
			},
		},

		-- One straight draw: the hand slides back past the hip with the point kept on the target, hips turn side-on.
		ChargeStart = {
			Keys = {
				key(0, IDLE),
				key(0.14, IDLE, {
					j = { Root = { 0, -15, 0, 0, -0.45, 0.1 }, Waist = { 3, -12, 0 }, LeftShoulder = { 50, 0, -5 }, LeftElbow = { 25, 0, 0 } },
					w = { 0.85, 0.4, 0.05, 0.08, 0.15, -0.98, 0.2, -0.95, 0 }, noRoll = true,
				}),
				key(0.35, CHARGE, { stop = true }),
			},
		},
		-- Held draw: the sword stays put; only a slow breath in the body.
		ChargeHold = {
			Loop = true,
			Keys = {
				key(0, CHARGE),
				key(0.8, CHARGE, { j = merge(CHARGE.j, { Root = { 0, -40, 0, 0, -0.58, 0.25 }, Waist = { 6, -10, 0 } }) }),
				key(1.6, CHARGE),
			},
		},
		-- Release: explosive lunging thrust, arm fully extended, left arm thrown back.
		Charged = {
			Keys = {
				key(0, CHARGE, { ease = "In", markers = { "TrailOn" } }),
				key(0.18, {
					j = { Root = { 0, -10, 0, 0, -0.8, -0.6 }, Waist = { -15, -15, 0 }, LeftShoulder = { -40, 0, -40 }, LeftElbow = { 10, 0, 0 } },
					w = { 0.3, 1.1, -2.5, 0, 0.05, -1, 0, -1, 0 },
					feet = { L = { -0.35, 0, 1.0, 40 }, R = { 0.3, 0, -1.6, 10 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				key(0.32, {
					j = { Root = { 0, -10, 0, 0, -0.85, -0.65 }, Waist = { -17, -15, 0 }, LeftShoulder = { -42, 0, -42 }, LeftElbow = { 10, 0, 0 } },
					w = { 0.3, 1.05, -2.6, 0, 0.03, -1, 0, -1, 0 },
					feet = { L = { -0.35, 0, 1.0, 40 }, R = { 0.3, 0, -1.6, 10 } },
					markers = { "TrailOff" },
				}),
				key(0.5, {
					j = { Root = { 0, 5, 0, 0, -0.6, -0.4 }, Waist = { -8, -10, 0 }, LeftShoulder = { -10, 0, -25 }, LeftElbow = { 25, 0, 0 } },
					w = { 0.6, 0.8, -1.8, 0.05, 0.2, -0.98, 0.2, -0.95, 0 },
					feet = { L = { -0.35, 0, 1.0, 40 }, R = { 0.3, 0, -1.6, 10 } },
				}),
				key(0.82, IDLE),
			},
		},

		-- Locomotion, authored at WalkSpeed 16 (0.7 s cycle) and SprintSpeed 25 (0.56 s cycle).
		-- Walk: same front carry as the run (and close to the guard), so blending idle/walk/run while turning or
		-- changing speed never swings the sword arm between distant poses. Only the free arm swings.
		Walk = {
			Loop = true, Priority = Enum.AnimationPriority.Movement, UpperFromIdle = 0, -- legs only in game
			Keys = {
				key(0, { j = { Root = { -5, 5, 0, 0, -0.32, 0 }, Waist = { 2, -8, 0 }, LeftShoulder = { -25, 0, -8 }, LeftElbow = { 20, 0, 0 } }, w = { 0.78, 0.32, -0.95, 0.08, 0.42, -0.9, 0.1, -0.85, -0.5 }, noRoll = true, feet = { L = { -0.2, 0, -0.85, 0 }, R = { 0.25, 0.15, 0.75, 0, -20 } } }),
				key(0.175, { j = { Root = { -5, 0, 0, 0, -0.12, 0 }, Waist = { 2, 0, 0 }, LeftShoulder = { 0, 0, -8 }, LeftElbow = { 25, 0, 0 } }, w = { 0.78, 0.38, -0.95, 0.08, 0.42, -0.9, 0.1, -0.85, -0.5 }, noRoll = true, feet = { L = { -0.2, 0, 0.05, 0 }, R = { 0.25, 0.5, -0.15, 0 } } }),
				key(0.35, { j = { Root = { -5, -5, 0, 0, -0.32, 0 }, Waist = { 2, 8, 0 }, LeftShoulder = { 30, 0, -8 }, LeftElbow = { 35, 0, 0 } }, w = { 0.78, 0.32, -0.95, 0.08, 0.42, -0.9, 0.1, -0.85, -0.5 }, noRoll = true, feet = { L = { -0.2, 0.15, 0.75, 0, -20 }, R = { 0.25, 0, -0.85, 0 } } }),
				key(0.525, { j = { Root = { -5, 0, 0, 0, -0.12, 0 }, Waist = { 2, 0, 0 }, LeftShoulder = { 0, 0, -8 }, LeftElbow = { 25, 0, 0 } }, w = { 0.78, 0.38, -0.95, 0.08, 0.42, -0.9, 0.1, -0.85, -0.5 }, noRoll = true, feet = { L = { -0.2, 0.5, -0.15, 0 }, R = { 0.25, 0, 0.05, 0 } } }),
				key(0.7, { j = { Root = { -5, 5, 0, 0, -0.32, 0 }, Waist = { 2, -8, 0 }, LeftShoulder = { -25, 0, -8 }, LeftElbow = { 20, 0, 0 } }, w = { 0.78, 0.32, -0.95, 0.08, 0.42, -0.9, 0.1, -0.85, -0.5 }, noRoll = true, feet = { L = { -0.2, 0, -0.85, 0 }, R = { 0.25, 0.15, 0.75, 0, -20 } } }),
			},
		},
		-- Agile run: strong forward lean, free arm pumping opposite the legs, sword trailing low behind and
		-- swinging with the right arm; pelvis twists with each stride, chest counters.
		Run = {
			-- Sword carried out in front at chest height, point forward and up, sword arm steady (only a small
			-- bob with each footfall and a little sway with the hips); the free arm pumps hard.
			Loop = true, Priority = Enum.AnimationPriority.Movement, Follow = true, UpperFromIdle = 0.6,
			Keys = runCycle(0.12, -0.12, function(side, phase, p)
				local s = ARM_SWING[phase] * (if side == "R" then 1 else -1)
				local twist = if side == "R" then 8 else -8
				local bob = ({ -0.06, -0.1, 0.02, 0.06 })[phase]
				return {
					j = {
						Root = { -16, twist, 0, 0, p.y, 0 },
						Waist = { 2, -twist * 1.2, 0 },
						LeftShoulder = { 10 + 55 * s, 0, -10 },
						LeftElbow = { 80 - 12 * s, 0, 0 },
					},
					-- Authored for the pitched pelvis (Follow): lands on the idle guard's hold, a touch lower and further out.
					w = { 0.9 - 0.03 * s, 0.5 + bob, -0.95, 0.1, 0.6, -0.8, 0.1, -0.85, -0.5 }, noRoll = true, reach = 0.6,
				}
			end),
		},
		-- Dodges (DodgeConfig: 0.32 s dash + 0.18 s recovery). Forward/back pitch, left/right roll.
		DodgeForward = dodge(
			{ push = { -28, 0, 0, 0, -0.75, -0.3 }, air = { -34, 0, 0, 0, -0.85, -0.4 }, plant = { -14, 0, 0, 0, -0.6, -0.2 }, waist = { -12, 0, 0 } },
			{ { -30, 0, -20 }, { 40, 0, 0 } },
			{ L = { -0.3, 0, 0.6, 30 }, R = { 0.3, 0.15, -0.5, 15 } },
			{ L = { -0.3, 0.55, 0.4, 30 }, R = { 0.3, 0.35, -0.9, 15 } },
			{ L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -0.9, 15 } }
		),
		DodgeBack = dodge(
			{ push = { 18, 0, 0, 0, -0.65, 0.25 }, air = { 24, 0, 0, 0, -0.7, 0.35 }, plant = { 10, 0, 0, 0, -0.6, 0.2 }, waist = { 8, 0, 0 } },
			{ { 50, 0, -25 }, { 30, 0, 0 } },
			{ L = { -0.3, 0, 0.8, 30 }, R = { 0.3, 0.15, -0.8, 15 } },
			{ L = { -0.3, 0.3, 0.9, 30 }, R = { 0.3, 0.5, -0.4, 15 } },
			{ L = { -0.3, 0, 0.9, 30 }, R = { 0.3, 0, -0.4, 15 } }
		),
		DodgeLeft = dodge(
			{ push = { 0, 5, 22, -0.25, -0.65, 0 }, air = { 0, 8, 30, -0.35, -0.75, 0 }, plant = { 0, 4, 14, -0.2, -0.6, 0 }, waist = { 0, 0, 8 } },
			{ { 20, 0, -60 }, { 30, 0, 0 } },
			{ L = { -0.6, 0.2, 0.4, 30 }, R = { 0.5, 0, -0.4, 15 } },
			{ L = { -1.0, 0.35, 0.4, 30 }, R = { 0.2, 0.5, -0.4, 15 } },
			{ L = { -0.9, 0, 0.4, 30 }, R = { 0.1, 0, -0.4, 15 } }
		),
		DodgeRight = dodge(
			{ push = { 0, -5, -22, 0.25, -0.65, 0 }, air = { 0, -8, -30, 0.35, -0.75, 0 }, plant = { 0, -4, -14, 0.2, -0.6, 0 }, waist = { 0, 0, -8 } },
			{ { 30, 0, -10 }, { 50, 0, 0 } },
			{ L = { -0.5, 0, 0.4, 30 }, R = { 0.7, 0.2, -0.4, 15 } },
			{ L = { -0.1, 0.5, 0.4, 30 }, R = { 1.1, 0.35, -0.4, 15 } },
			{ L = { 0.0, 0, 0.4, 30 }, R = { 1.0, 0, -0.4, 15 } }
		),

		-- Ground Slam (WeaponConfig: Windup 0.2, Active 0.12, Recovery 0.5): hop-up overhead, one-handed chop
		-- driven into the floor, free hand braced on the ground.
		GroundSlam = {
			Keys = {
				key(0, IDLE, { ease = "Out" }),
				key(0.12, {
					j = { Root = { 6, 0, 0, 0, -0.05, 0.15 }, Waist = { 15, -10, 0 }, LeftShoulder = { 120, 0, -20 }, LeftElbow = { 20, 0, 0 } },
					w = { 0.6, 2.7, 0.2, 0.15, 0.4, 0.9, 0, 1, 0 },
					feet = { L = { -0.3, 0.3, 0.3, 30 }, R = { 0.3, 0.3, -0.6, 15 } },
					ease = "In", markers = { "TrailOn" },
				}),
				key(0.2, {
					j = { Root = { 0, 5, 0, 0, -1.1, -0.4 }, Waist = { -40, 5, 0 }, LeftShoulder = { 70, 0, -30 }, LeftElbow = { 10, 0, 0 } },
					w = { 0.35, 0.3, -2.0, 0, -0.7, -0.7, 0, -0.7, 0.7 },
					feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.0, 15 } },
					ease = "Out", markers = { "Contact", "Impact", "TrailOff" },
				}),
				key(0.45, {
					j = { Root = { 0, 5, 0, 0, -1.05, -0.38 }, Waist = { -37, 5, 0 }, LeftShoulder = { 68, 0, -30 }, LeftElbow = { 12, 0, 0 } },
					w = { 0.35, 0.35, -1.95, 0, -0.68, -0.73, 0, -0.73, 0.68 },
					feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.0, 15 } },
				}),
				key(0.82, IDLE),
			},
		},

		BlockStart = { Keys = { key(0, IDLE, { ease = "Out" }), key(0.1, BLOCK) } },
		BlockHold = {
			Loop = true,
			Keys = {
				key(0, BLOCK),
				key(0.6, BLOCK, { j = { Root = { 0, 10, 0, 0, -0.44, 0.1 }, Waist = { 7, 0, 0 } }, w = { 0.5, 1.27, -1.1, -0.35, 0.93, 0, 0.93, 0.35, 0 } }),
				key(1.2, BLOCK),
			},
		},
		BlockImpact = {
			Keys = {
				key(0, BLOCK, { ease = "Out" }),
				key(0.05, BLOCK, { j = { Root = { 6, 8, 0, 0, -0.5, 0.4 }, Waist = { 14, 4, 0 } }, w = { 0.55, 1.35, -0.75, -0.3, 0.94, 0.15, 0.93, 0.3, 0 }, feet = { L = { -0.35, 0, 0.6, 25 }, R = { 0.35, 0, -0.3, 15 } }, ease = "InOut" }),
				key(0.3, BLOCK),
			},
		},
		GuardBreak = {
			Keys = {
				key(0, BLOCK, { ease = "Out" }),
				key(0.1, {
					j = { Root = { 14, 15, 0, 0, -0.3, 0.6 }, Waist = { 20, -15, 0 }, LeftShoulder = { 30, 0, -70 }, LeftElbow = { 20, 0, 0 } },
					w = { 1.4, 1.8, 0.3, 0.7, 0.6, 0.4, 0.6, -0.8, 0 },
					feet = { L = { -0.35, 0, 0.9, 25 }, R = { 0.35, 0, -0.1, 15 } },
					look = { 10, 0 },
				}),
				key(0.5, {
					j = { Root = { 10, 12, 0, 0, -0.45, 0.55 }, Waist = { 14, -12, 0 }, LeftShoulder = { 20, 0, -50 }, LeftElbow = { 30, 0, 0 } },
					w = { 1.2, 1.2, 0.1, 0.6, 0.5, 0.6, 0.6, -0.8, 0 },
					feet = { L = { -0.35, 0, 0.9, 25 }, R = { 0.35, 0, -0.1, 15 } },
				}),
				key(0.85, IDLE),
			},
		},
		Parry = {
			Keys = {
				key(0, BLOCK, { ease = "In" }),
				key(0.06, {
					j = { Root = { 0, -10, 0, 0, -0.45, -0.1 }, Waist = { 0, -25, 0 }, LeftShoulder = { 30, 0, -20 }, LeftElbow = { 40, 0, 0 } },
					w = { 1.1, 1.6, -1.3, 0.75, 0.6, -0.25, 0.6, -0.8, 0 },
					feet = { L = { -0.35, 0, 0.4, 25 }, R = { 0.35, 0, -0.7, 15 } },
					ease = "Out", markers = { "Contact" },
				}),
				key(0.18, {
					j = { Root = { 0, -12, 0, 0, -0.45, -0.1 }, Waist = { 2, -27, 0 }, LeftShoulder = { 30, 0, -22 }, LeftElbow = { 40, 0, 0 } },
					w = { 1.15, 1.65, -1.2, 0.75, 0.62, -0.2, 0.6, -0.8, 0 },
					feet = { L = { -0.35, 0, 0.4, 25 }, R = { 0.35, 0, -0.7, 15 } },
				}),
				key(0.4, BLOCK),
			},
		},
	},
}

-- ===== Polished clips (baked: spline timing, hips-lead overlap, springs on wrist, free arm and head) =====
local SW_BAKE = {
	Lead = { Root = 0.035, Waist = 0.018, Neck = -0.01, Weapon = 0.009 },
	Springs = { LeftShoulder = { 4.5, 0.45 }, LeftElbow = { 5, 0.4 }, Neck = { 5, 0.6 } },
	WeaponSpring = { 16, 0.45 }, -- lighter blade: quicker, snappier drag and overshoot
}

-- Light1: weight rocks back onto the left foot as the sword is drawn back past the right hip and the free arm
-- reaches forward; then the hips snap round, the right foot lunges in, and the blade sweeps flat right to left,
-- carrying on round past the left shoulder before rebounding into the handoff pose.
lib.Clips.Light1 = {
	Bake = SW_BAKE,
	Keys = {
		key(0, IDLE),
		key(0.065, {
			j = { Root = { 0, 2, 0, 0.08, -0.38, 0.1 }, Waist = { 2, -38, 0 }, LeftShoulder = { 55, 0, -20 }, LeftElbow = { 35, 0, 0 } },
			w = { 1.25, 0.95, -0.35, 0.95, 0.15, 0.25, 0.25, 0, -0.97 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.05, -0.45, 15 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.11, {
			j = { Root = { 0, 22, 0, 0, -0.42, -0.05 }, Waist = { 0, -12, 0 }, LeftShoulder = { 20, 0, -28 }, LeftElbow = { 30, 0, 0 } },
			w = { 1.15, 0.95, -0.9, 0.85, 0.1, -0.5, -0.5, 0, -0.85 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.25, -0.75, 12 } },
		}),
		key(0.14, {
			j = { Root = { 0, 32, 0, 0, -0.45, -0.22 }, Waist = { -6, 22, 0 }, LeftShoulder = { -25, 0, -30 }, LeftElbow = { 20, 0, 0 } },
			w = { 0.25, 0.95, -1.55, -0.2, 0.05, -0.98, -0.98, 0, 0.2 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, -0.9, 10 } },
			markers = { "Contact", "Footstep" },
		}),
		key(0.21, {
			j = { Root = { 0, 44, 0, -0.05, -0.45, -0.25 }, Waist = { -6, 40, 0 }, LeftShoulder = { -38, 0, -38 }, LeftElbow = { 18, 0, 0 } },
			w = { -1.0, 0.8, -0.75, -0.92, 0.05, 0.35, 0.35, 0, 0.93 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, -0.9, 10 } },
			markers = { "TrailOff" },
		}),
		key(0.3, L1_SETTLE, { stop = true }),
		key(0.52, IDLE),
	},
}

-- Light2: from the handoff the sword drops low-left and the legs load; the body unwinds upward, the left foot
-- steps through, and the blade rises in a backhand diagonal that finishes high over the right shoulder with the
-- torso extended. Tall, rising silhouette against Light1's low flat sweep.
lib.Clips.Light2 = {
	Bake = SW_BAKE,
	Keys = {
		key(0, L1_SETTLE),
		key(0.05, {
			j = { Root = { 0, 48, 0, -0.05, -0.55, -0.05 }, Waist = { 4, 38, 0 }, LeftShoulder = { -5, 0, -25 }, LeftElbow = { 35, 0, 0 } },
			w = { -1.0, 0.1, -0.45, -0.7, -0.5, -0.5, -0.3, -0.6, 0.75 },
			feet = { L = { -0.3, 0.1, 0.2, 25 }, R = { 0.3, 0, -0.9, 10 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.09, {
			j = { Root = { 0, 22, 0, 0, -0.4, -0.2 }, Waist = { 2, 5, 0 }, LeftShoulder = { -15, 0, -45 }, LeftElbow = { 22, 0, 0 } },
			w = { -0.25, 0.45, -1.5, -0.45, 0.05, -0.89, -0.75, -0.65, 0.35 },
			feet = { L = { -0.3, 0.3, -0.2, 22 }, R = { 0.3, 0, -0.9, 10 } },
		}),
		key(0.12, {
			j = { Root = { 0, 6, 0, 0, -0.32, -0.25 }, Waist = { 6, -18, 0 }, LeftShoulder = { -8, 0, -55 }, LeftElbow = { 18, 0, 0 } },
			w = { 0.6, 1.3, -1.45, 0.45, 0.4, -0.8, -0.55, -0.6, -0.6 },
			feet = { L = { -0.3, 0, -0.5, 20 }, R = { 0.3, 0, -0.9, 10 } },
			markers = { "Contact", "Footstep" },
		}),
		key(0.2, {
			j = { Root = { 0, -14, 0, 0, -0.2, -0.18 }, Waist = { 12, -34, 0 }, LeftShoulder = { 10, 0, -50 }, LeftElbow = { 28, 0, 0 } },
			w = { 1.15, 2.1, -0.35, 0.5, 0.8, 0.3, 0.1, 0.25, -0.96 },
			feet = { L = { -0.3, 0, -0.5, 20 }, R = { 0.3, 0.15, -0.3, 10 } },
			markers = { "TrailOff" },
		}),
		key(0.27, L2_SETTLE, { stop = true }),
		key(0.52, IDLE),
	},
}

-- WideSlash (04: W0.2 A0.14 R0.4, small lunge). Deep coil to the right with the free arm reaching forward, then
-- a long lunge on the right foot while the blade sweeps flat about 180 degrees, right to left, carries on round
-- behind the left shoulder, and rebounds before the recovery step back.
lib.Clips.WideSlash = {
	Bake = SW_BAKE,
	Keys = {
		key(0, IDLE),
		key(0.06, {
			j = { Root = { 0, 5, 0, 0.05, -0.38, 0.08 }, Waist = { 2, -30, 0 }, LeftShoulder = { 45, 0, -18 }, LeftElbow = { 25, 0, 0 } },
			w = { 1.15, 0.55, -0.3, 0.75, 0.25, -0.6, -0.6, 0, -0.75 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.05, -0.42, 15 } },
		}),
		key(0.12, {
			j = { Root = { 0, -10, 0, 0.1, -0.45, 0.15 }, Waist = { 4, -45, 0 }, LeftShoulder = { 70, 0, -15 }, LeftElbow = { 20, 0, 0 } },
			w = { 1.3, 0.85, 0.35, 0.9, 0.1, 0.4, 0.4, 0, -0.9 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.1, -0.4, 15 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.17, {
			j = { Root = { 0, 15, 0, 0, -0.5, 0 }, Waist = { 0, -25, 0 }, LeftShoulder = { 40, 0, -30 }, LeftElbow = { 25, 0, 0 } },
			w = { 1.4, 0.9, -0.4, 0.98, 0.05, -0.15, -0.15, 0, -0.98 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.35, -1.0, 10 } },
		}),
		key(0.2, {
			j = { Root = { 0, 25, 0, 0, -0.6, -0.2 }, Waist = { -4, -10, 0 }, LeftShoulder = { 20, 0, -40 }, LeftElbow = { 20, 0, 0 } },
			w = { 1.2, 0.9, -1.3, 0.75, 0, -0.65, -0.65, 0, -0.75 },
			feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.4, 10 } },
			markers = { "Contact", "Footstep" },
		}),
		key(0.27, {
			j = { Root = { 0, 38, 0, 0, -0.65, -0.3 }, Waist = { -6, 12, 0 }, LeftShoulder = { -20, 0, -40 }, LeftElbow = { 18, 0, 0 } },
			w = { 0.2, 0.9, -1.8, 0, 0, -1, -1, 0, 0 },
			feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.4, 10 } },
		}),
		key(0.34, {
			j = { Root = { 0, 48, 0, 0, -0.65, -0.3 }, Waist = { -6, 35, 0 }, LeftShoulder = { -40, 0, -40 }, LeftElbow = { 18, 0, 0 } },
			w = { -1.2, 0.9, -1.1, -0.9, 0, -0.4, -0.4, 0, 0.9 },
			feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.4, 10 } },
		}),
		key(0.42, {
			j = { Root = { 0, 52, 0, -0.05, -0.6, -0.28 }, Waist = { -4, 42, 0 }, LeftShoulder = { -45, 0, -42 }, LeftElbow = { 20, 0, 0 } },
			w = { -1.2, 0.8, -0.2, -0.75, -0.1, 0.65, 0.65, 0, 0.75 },
			feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.4, 10 } },
			markers = { "TrailOff" },
		}),
		key(0.52, {
			j = { Root = { 0, 45, 0, 0, -0.55, -0.25 }, Waist = { -3, 35, 0 }, LeftShoulder = { -35, 0, -38 }, LeftElbow = { 22, 0, 0 } },
			w = { -1.0, 0.75, -0.6, -0.85, 0.05, -0.5, -0.5, 0, 0.85 },
			feet = { L = { -0.3, 0, 0.5, 30 }, R = { 0.3, 0, -1.4, 10 } },
			stop = true,
		}),
		key(0.63, {
			j = { Root = { 0, 32, 0, 0, -0.4, -0.1 }, Waist = { -1, 5, 0 }, LeftShoulder = { 0, 0, -25 }, LeftElbow = { 25, 0, 0 } },
			w = { 0.2, 0.5, -1.1, 0, 0.3, -0.95, 0.2, -0.95, 0 },
			feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.3, -0.9, 12 } },
		}),
		key(0.74, IDLE),
	},
}

-- AirSlash (04: W0.16 A0.12 R0.38; the player is pulled down at 30 studs/s). Legs tuck as the sword is thrown up
-- behind the head with the back arched, the whole body folds into a vertical chop, the legs reach for the
-- ground, and the landing compresses before standing back into guard.
lib.Clips.AirSlash = {
	Bake = SW_BAKE,
	Keys = {
		key(0, IDLE, { feet = { L = { -0.3, 0.45, 0.3, 30 }, R = { 0.3, 0.35, -0.3, 15 } } }),
		key(0.05, {
			j = { Root = { 4, 0, 0, 0, -0.1, 0 }, Waist = { 6, -8, 0 }, LeftShoulder = { 60, 0, -25 }, LeftElbow = { 25, 0, 0 } },
			w = { 0.6, 1.6, -0.6, 0.1, 0.95, -0.3, 0, -0.3, -0.95 },
			feet = { L = { -0.3, 0.6, 0.3, 25 }, R = { 0.3, 0.45, -0.25, 12 } },
		}),
		key(0.1, {
			j = { Root = { 10, 0, 0, 0, 0, 0 }, Waist = { 15, -5, 0 }, LeftShoulder = { 100, 0, -30 }, LeftElbow = { 20, 0, 0 } },
			w = { 0.4, 2.4, 0.6, 0.1, 0.2, 0.97, 0, 1, -0.2 },
			feet = { L = { -0.3, 0.75, 0.35, 20 }, R = { 0.3, 0.6, -0.2, 10 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.135, {
			j = { Root = { 0, 0, 0, 0, -0.05, 0 }, Waist = { -5, 0, 0 }, LeftShoulder = { 30, 0, -30 }, LeftElbow = { 25, 0, 0 } },
			w = { 0.35, 2.3, -0.8, 0.05, 0.95, -0.3, 0, 0.3, -0.95 },
			feet = { L = { -0.3, 0.6, 0.25, 20 }, R = { 0.3, 0.45, -0.3, 10 } },
		}),
		key(0.16, {
			j = { Root = { -15, 0, 0, 0, -0.1, 0 }, Waist = { -25, 5, 0 }, LeftShoulder = { -30, 0, -30 }, LeftElbow = { 25, 0, 0 } },
			w = { 0.25, 1.2, -1.7, 0, 0.2, -0.98, 0, -1, -0.2 },
			feet = { L = { -0.3, 0.35, 0.15, 20 }, R = { 0.3, 0.3, -0.4, 10 } },
			markers = { "Contact" },
		}),
		key(0.22, {
			j = { Root = { -25, 0, 0, 0, -0.5, -0.2 }, Waist = { -35, 0, 0 }, LeftShoulder = { -40, 0, -35 }, LeftElbow = { 20, 0, 0 } },
			w = { 0.2, 0.2, -1.4, 0, -0.85, -0.5, 0, -0.5, 0.85 },
			feet = { L = { -0.3, 0, 0.3, 25 }, R = { 0.3, 0, -0.5, 10 } },
			markers = { "Footstep" },
		}),
		key(0.29, {
			j = { Root = { -20, 0, 0, 0, -0.85, -0.2 }, Waist = { -30, 0, 0 }, LeftShoulder = { -35, 0, -45 }, LeftElbow = { 25, 0, 0 } },
			w = { 0.2, 0.1, -1.3, 0, -0.75, -0.65, 0, -0.65, 0.75 },
			feet = { L = { -0.3, 0, 0.3, 25 }, R = { 0.3, 0, -0.5, 10 } },
			stop = true, markers = { "TrailOff" },
		}),
		key(0.45, {
			j = { Root = { -8, 10, 0, 0, -0.55, -0.1 }, Waist = { -10, -5, 0 }, LeftShoulder = { 0, 0, -25 }, LeftElbow = { 25, 0, 0 } },
			w = { 0.6, 0.3, -1.1, 0.1, 0.2, -0.97, 0.25, -0.95, 0 },
			feet = { L = { -0.3, 0, 0.4, 28 }, R = { 0.3, 0, -0.5, 12 } },
		}),
		key(0.66, IDLE),
	},
}

-- ===== Variation =====
-- Light1Chain: Light1 when a new combo starts out of Light3's low-left follow-through (input lands around Light3's
-- ComboAt). Instead of hauling the sword back to the right hip, the wrist winds a little further left and the
-- blade comes back as a flat backhand, left to right: a figure-8 with Light3's diagonal, and a mirrored
-- silhouette of Light1. Same Contact time and hitbox; the lunge stance is kept, the hips drive it.
do
	local follow = lib.Clips.Light3.Keys[5] -- the held low-left follow-through
	local feet = follow.feet
	lib.Clips.Light1Chain = {
		Bake = SW_BAKE,
		Keys = {
			key(0, follow),
			key(0.07, {
				j = { Root = { 0, 34, 0, 0, -0.7, -0.4 }, Waist = { -18, 40, 0 }, LeftShoulder = { -30, 0, -35 }, LeftElbow = { 25, 0, 0 } },
				w = { -0.95, 0.5, -0.85, -0.95, -0.1, 0.25, 0.5, -0.3, 0.8 },
				feet = feet, stop = true, markers = { "TrailOn" },
			}),
			key(0.11, {
				j = { Root = { 0, 18, 0, 0, -0.66, -0.35 }, Waist = { -14, 15, 0 }, LeftShoulder = { -25, 0, -40 }, LeftElbow = { 22, 0, 0 } },
				w = { -0.6, 0.8, -1.3, -0.8, 0.05, -0.6, 0.6, 0, -0.8 },
				feet = feet,
			}),
			key(0.14, {
				j = { Root = { 0, 4, 0, 0, -0.63, -0.3 }, Waist = { -12, -10, 0 }, LeftShoulder = { -20, 0, -45 }, LeftElbow = { 20, 0, 0 } },
				w = { 0.3, 0.95, -1.5, 0.45, 0.05, -0.89, 0.89, 0, 0.45 },
				feet = feet, markers = { "Contact", "Footstep" },
			}),
			key(0.21, {
				j = { Root = { 0, -18, 0, 0, -0.58, -0.22 }, Waist = { -6, -35, 0 }, LeftShoulder = { -25, 0, -55 }, LeftElbow = { 18, 0, 0 } },
				w = { 1.1, 0.85, -1.0, 0.95, 0.05, -0.1, -0.1, 0, -0.99 },
				feet = feet, markers = { "TrailOff" },
			}),
			key(0.3, {
				j = { Root = { 0, -14, 0, 0, -0.52, -0.15 }, Waist = { -3, -30, 0 }, LeftShoulder = { -15, 0, -45 }, LeftElbow = { 25, 0, 0 } },
				w = { 1.05, 0.75, -0.75, 0.88, 0, 0.45, 0.45, 0, -0.88 },
				feet = feet, stop = true,
			}),
			key(0.52, IDLE),
		},
	}
end

-- Idle fidget 1, wrist twirl: cock the wrist, then the blade wheels once beside the right leg (tip down first,
-- round the back and over the top) and snaps back to guard with a small overshoot.
local function twirl(a, x)
	local r = math.rad(a)
	local e = math.rad(a - 90)
	return { 0.9 + (x or 0), 0.25, -0.8, 0.15, math.cos(r), math.sin(r), 0, math.cos(e), math.sin(e) }
end
lib.Clips.IdleFidget1 = {
	Bake = SW_BAKE, Priority = Enum.AnimationPriority.Movement,
	Keys = {
		key(0, IDLE),
		key(0.25, IDLE, { w = { 0.9, 0.3, -0.8, 0.15, 0.64, -0.77, 0, -0.77, -0.64 }, look = { -10, -20 }, stop = true }),
		key(0.36, IDLE, { w = twirl(-135, 0.05), look = { -12, -22 } }),
		key(0.45, IDLE, { w = twirl(-215, 0.1), look = { -12, -22 } }),
		key(0.54, IDLE, { w = twirl(-300, 0.1), look = { -10, -18 } }),
		key(0.64, IDLE, { w = twirl(-380, 0.05) }),
		key(0.76, IDLE, { w = { 0.85, 0.12, -0.92, 0.15, 0.3, -0.94, 0.25, -0.9, 0 }, stop = true }),
		key(0.9, IDLE, { w = { 0.85, 0.17, -0.9, 0.15, 0.38, -0.91, 0.25, -0.9, 0 } }),
		key(1.5, IDLE),
	},
}

-- Idle fidget 2, blade flick: lift the sword up to the right, then snap it down and out to flick the blade
-- clean; hold the extended pose a beat, then return to guard.
lib.Clips.IdleFidget2 = {
	Bake = SW_BAKE, Priority = Enum.AnimationPriority.Movement,
	Keys = {
		key(0, IDLE),
		key(0.3, IDLE, {
			j = merge(IDLE.j, { Root = { 0, 22, 0, 0, -0.22, 0 }, Waist = { 2, -20, 0 } }),
			w = { 1.0, 0.8, -0.6, 0.35, 0.7, -0.6, 0.4, -0.5, -0.75 }, look = { -5, -20 }, stop = true,
		}),
		key(0.4, IDLE, {
			j = merge(IDLE.j, { Root = { 0, 26, 0, 0, -0.3, 0.05 }, Waist = { -4, -15, 0 } }),
			w = { 1.2, 0.1, -0.7, 0.55, -0.6, -0.55, 0.3, -0.7, 0.6 }, look = { -15, -25 }, stop = true,
		}),
		key(0.5, IDLE, {
			j = merge(IDLE.j, { Root = { 0, 25, 0, 0, -0.29, 0.03 }, Waist = { -2, -15, 0 } }),
			w = { 1.17, 0.17, -0.72, 0.52, -0.5, -0.68, 0.3, -0.7, 0.6 }, look = { -12, -22 },
		}),
		key(0.9, IDLE, {
			j = merge(IDLE.j, { Root = { 0, 25, 0, 0, -0.28, 0.03 }, Waist = { 0, -15, 0 } }),
			w = { 1.15, 0.18, -0.74, 0.5, -0.48, -0.7, 0.3, -0.7, 0.6 }, look = { -5, -10 },
		}),
		key(1.5, IDLE),
	},
}
-- RunAttack (04: W0.14 A0.12 R0.36, 9-stud lunge off a sprint). Out of the run carry the sword snaps back high
-- right as the left foot plants, then the whole running body whips a flat diagonal cut right to left; the blade
-- keeps going, wrapping round past the left hip and behind as the body spins after it and the back foot skids
-- to a stop, then a rebound and a recovery step back into guard. The follow-through is the payoff: it finishes.
lib.Clips.RunAttack = {
	Bake = SW_BAKE,
	Keys = {
		key(0, {
			j = { Root = { -16, 0, 0, 0, -0.35, 0 }, Waist = { 2, 0, 0 }, LeftShoulder = { 40, 0, -10 }, LeftElbow = { 70, 0, 0 } },
			w = { 0.78, 0.22, -1.18, -0.01, 0.35, -0.94, 0.03, -0.94, -0.35 }, noRoll = true, -- the run's carry, so run -> run attack doesn't jump
			feet = { L = { -0.2, 0.3, 0.4, 0 }, R = { 0.3, 0, -0.7, 5 } },
		}),
		key(0.07, {
			j = { Root = { -20, -25, 0, 0.1, -0.45, 0.1 }, Waist = { -4, -35, 0 }, LeftShoulder = { 70, 0, -20 }, LeftElbow = { 25, 0, 0 } },
			w = { 1.15, 1.1, -0.55, 0.85, 0.45, -0.25, -0.2, 0, -0.98 },
			feet = { L = { -0.25, 0.15, -0.6, 10 }, R = { 0.3, 0, 0.3, 10 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.11, {
			j = { Root = { -16, 5, 0, 0, -0.55, -0.1 }, Waist = { -8, -10, 0 }, LeftShoulder = { 20, 0, -35 }, LeftElbow = { 20, 0, 0 } },
			w = { 1.0, 1.0, -1.2, 0.75, 0.05, -0.65, -0.65, 0, -0.75 },
			feet = { L = { -0.25, 0, -0.9, 10 }, R = { 0.3, 0.2, 0.2, 10 } },
		}),
		key(0.14, {
			j = { Root = { -12, 25, 0, 0, -0.65, -0.3 }, Waist = { -10, 25, 0 }, LeftShoulder = { -30, 0, -35 }, LeftElbow = { 15, 0, 0 } },
			w = { 0.0, 0.9, -1.9, -0.2, 0, -0.98, -0.98, 0, 0.2 },
			feet = { L = { -0.3, 0, -1.3, 0 }, R = { 0.35, 0.1, 0.4, 20 } },
			markers = { "Contact", "Footstep" },
		}),
		key(0.2, {
			j = { Root = { -8, 45, 0, 0, -0.7, -0.4 }, Waist = { -8, 40, 0 }, LeftShoulder = { -40, 0, -45 }, LeftElbow = { 15, 0, 0 } },
			w = { -1.2, 0.8, -0.9, -0.9, 0, -0.35, -0.35, 0, 0.93 },
			feet = { L = { -0.3, 0, -1.3, 0 }, R = { 0.35, 0, 0.7, 30 } },
		}),
		key(0.28, {
			j = { Root = { -4, 58, 0, 0, -0.74, -0.45 }, Waist = { -6, 48, 0 }, LeftShoulder = { -35, 0, -55 }, LeftElbow = { 20, 0, 0 } },
			w = { -1.1, 0.7, 0.15, -0.75, -0.05, 0.65, 0.65, 0, 0.75 },
			feet = { L = { -0.3, 0, -1.3, 0 }, R = { 0.35, 0, 0.75, 30 } },
			markers = { "TrailOff" },
		}),
		key(0.36, {
			j = { Root = { -2, 55, 0, 0, -0.72, -0.42 }, Waist = { -5, 46, 0 }, LeftShoulder = { -30, 0, -50 }, LeftElbow = { 22, 0, 0 } },
			w = { -1.05, 0.68, 0.05, -0.8, -0.05, 0.58, 0.58, 0, 0.8 },
			feet = { L = { -0.3, 0, -1.3, 0 }, R = { 0.35, 0, 0.75, 30 } },
			stop = true,
		}),
		key(0.5, {
			j = { Root = { 0, 35, 0, 0, -0.5, -0.2 }, Waist = { -3, 28, 0 }, LeftShoulder = { -20, 0, -30 }, LeftElbow = { 25, 0, 0 } },
			w = { -0.8, 0.8, -0.9, -0.85, 0.15, -0.5, -0.4, -0.2, 0.9 },
			feet = { L = { -0.3, 0, -1.1, 0 }, R = { 0.35, 0, 0.6, 30 } },
		}),
		key(0.64, IDLE, { feet = { L = { -0.3, 0.2, -0.2, 20 }, R = { 0.3, 0, -0.1, 15 } } }),
		key(0.8, IDLE),
	},
}
-- ===== Air (Christian, 2026-12-01: jump animations for the weapons) =====
-- Jump: legs snap straight off the ground (toes pointed), then the lead (right) knee tucks; it ends on Fall's first
-- pose. Fall: loose tuck, legs drifting, free arm out. Land: knees absorb the drop (hips and legs only, UpperFromIdle).
do
	local AIR_J = { Root = { -6, 25, 0, 0, 0.05, 0 }, LeftShoulder = { 35, 0, -45 }, LeftElbow = { 25, 0, 0 } }
	local function air(t, j, feet, extra)
		return key(t, IDLE, merge({ j = merge(AIR_J, j or {}), feet = feet }, extra or {}))
	end
	local FALL_A = { L = { -0.3, 0.45, 0.4, 30, -20 }, R = { 0.3, 0.85, -0.45, 15, 5 } }
	local FALL_B = { L = { -0.3, 0.55, 0.3, 30, -15 }, R = { 0.3, 0.7, -0.35, 15, 0 } }
	lib.Clips.Jump = {
		Priority = Enum.AnimationPriority.Movement,
		Keys = {
			air(0, { Root = { -8, 25, 0, 0, 0.1, 0 }, LeftShoulder = { 50, 0, -35 } }, { L = { -0.3, 0.05, 0.35, 30, -40 }, R = { 0.3, 0, -0.15, 15, -35 } }, { ease = "Out" }),
			air(0.14, { Root = { -5, 25, 0, 0, 0.08, 0 } }, { L = { -0.3, 0.3, 0.45, 30, -30 }, R = { 0.3, 0.7, -0.55, 15, 10 } }),
			air(0.35, { Root = { -3, 25, 0, 0, 0.05, 0 } }, FALL_A),
		},
	}
	lib.Clips.Fall = {
		Loop = true, Priority = Enum.AnimationPriority.Movement,
		Keys = {
			air(0, { Root = { -3, 25, 0, 0, 0.05, 0 } }, FALL_A),
			air(0.45, { Root = { -5, 25, 0, 0, 0.0, 0 }, LeftShoulder = { 30, 0, -55 } }, FALL_B),
			air(0.9, { Root = { -3, 25, 0, 0, 0.05, 0 } }, FALL_A),
		},
	}
	lib.Clips.Land = {
		Priority = Enum.AnimationPriority.Action, UpperFromIdle = 0,
		Keys = {
			key(0, IDLE, { j = { Root = { -12, 25, 0, 0, -0.75, -0.1 }, Waist = { 8, -15, 0 } }, ease = "Out" }),
			key(0.08, IDLE, { j = { Root = { -15, 25, 0, 0, -0.9, -0.12 }, Waist = { 10, -15, 0 } }, ease = "InOut" }),
			key(0.35, IDLE),
		},
	}
end

-- ===== Double-jump flips + back handspring (Christian, 2026-12-01) =====
-- key.spin (Builder bake): whole-body somersault about the hips, + = backward. See the Greatsword library notes.
do
	local FALL_A = { L = { -0.3, 0.45, 0.4, 30, -20 }, R = { 0.3, 0.85, -0.45, 15, 5 } }
	local TUCK = { L = { -0.3, 1.25, -0.55, 30, 20 }, R = { 0.3, 1.35, -0.75, 15, 20 } }
	local function k(t, spin, root, waist, ls, le, feet, extra)
		return key(t, IDLE, merge({ j = { Root = root, Waist = waist, LeftShoulder = ls, LeftElbow = le }, feet = feet, spin = spin }, extra or {}))
	end
	local function flip(s)
		return {
			Priority = Enum.AnimationPriority.Action2,
			Keys = {
				k(0, 0, { 6 * s, 25, 0, 0, 0.1, 0 }, { 6 * s, -15, 0 }, { 150, 0, -20 }, { 15, 0, 0 }, { L = { -0.3, 0.05, 0.35, 30, -40 }, R = { 0.3, 0, -0.1, 15, -35 } }, { ease = "Out" }),
				k(0.08, 45 * s, { -10, 25, 0, 0, 0.1, 0 }, { -8, -15, 0 }, { 70, 0, -25 }, { 60, 0, 0 }, { L = { -0.3, 0.75, -0.4, 30, 0 }, R = { 0.3, 0.9, -0.55, 15, 10 } }),
				k(0.2, 180 * s, { -16, 25, 0, 0, 0.1, 0 }, { -14, -15, 0 }, { 60, 0, -20 }, { 75, 0, 0 }, TUCK),
				k(0.32, 300 * s, { -14, 25, 0, 0, 0.1, 0 }, { -12, -15, 0 }, { 60, 0, -20 }, { 75, 0, 0 }, TUCK),
				k(0.42, 360 * s, { -5, 25, 0, 0, 0.05, 0 }, { 2, -15, 0 }, { 35, 0, -45 }, { 25, 0, 0 }, { L = { -0.3, 0.4, 0.3, 30, -15 }, R = { 0.3, 0.6, -0.3, 15, 0 } }),
				k(0.55, 360 * s, { -3, 25, 0, 0, 0.05, 0 }, { 4, -15, 0 }, { 30, 0, -50 }, { 25, 0, 0 }, FALL_A),
			},
		}
	end
	lib.Clips.FlipBack = flip(1)
	lib.Clips.FlipFront = flip(-1)
	lib.Clips.BackHandspring = {
		Priority = Enum.AnimationPriority.Action3,
		Keys = {
			k(0, 0, { 8, 25, 0, 0, -0.55, 0.35 }, { 6, -15, 0 }, { 120, 0, -15 }, { 20, 0, 0 }, { L = { -0.2, 0, 0, 0 }, R = { 0.2, 0, 0, 0 } }, { ease = "Out" }),
			k(0.07, 60, { 14, 25, 0, 0, 0.6, 0 }, { 22, -15, 0 }, { 172, 0, -8 }, { 5, 0, 0 }, { L = { -0.2, 0.7, 0.1, 0, -30 }, R = { 0.2, 0.7, 0.1, 0, -30 } }),
			k(0.16, 180, { 10, 25, 0, 0, 3.0, 0 }, { 24, -15, 0 }, { 178, 0, -6 }, { 0, 0, 0 }, { L = { -0.2, 3.1, 0.1, 0, -30 }, R = { 0.2, 3.1, 0.1, 0, -30 } }),
			k(0.24, 285, { -6, 25, 0, 0, 1.6, 0 }, { -14, -15, 0 }, { 150, 0, -15 }, { 15, 0, 0 }, { L = { -0.2, 2.0, -0.55, 0, 0 }, R = { 0.2, 2.0, -0.55, 0, 0 } }),
			k(0.32, 360, { -14, 25, 0, 0, -0.7, -0.1 }, { 10, -15, 0 }, { 60, 0, -30 }, { 40, 0, 0 }, IDLE.feet, { markers = { "Footstep" } }),
			key(0.5, IDLE, { spin = 360 }),
		},
	}
end

-- ===== Parry recoil (04, 2026-12-01): plays on the attacker whose swing was parried (Staggered 1.1 s) =====
-- From an extended cut, the sword arm and blade are thrown up and back over the right shoulder off the clash (peak
-- 0.07, held a beat), chest and head knocked back, free arm flung out; the lead (right) foot staggers back a step,
-- then the body gathers and settles into the idle carry by about 1.1 s.
lib.Clips.Recoil = {
	Priority = Enum.AnimationPriority.Action3,
	Keys = {
		key(0, IDLE, { j = { Root = { 0, 40, 0, 0, -0.35, -0.1 }, Waist = { -3, 25, 0 }, LeftShoulder = { -20, 0, -35 } }, w = { 0.0, 0.9, -1.9, -0.2, 0, -0.98, -0.98, 0, 0.2 }, noRoll = false, reach = 0, feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, -0.9, 10 } }, ease = "Out" }),
		key(0.07, IDLE, { j = { Root = { 14, 15, 0, 0, -0.3, 0.45 }, Waist = { 20, -15, 0 }, LeftShoulder = { 40, 0, -60 }, LeftElbow = { 20, 0, 0 } }, w = { 1.4, 1.9, 0.35, 0.6, 0.65, 0.45, 0.6, -0.8, 0 }, noRoll = false, reach = 0, feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, -0.9, 10 } }, look = { 14, 0 }, stop = true }),
		key(0.2, IDLE, { j = { Root = { 15, 15, 0, 0, -0.35, 0.55 }, Waist = { 18, -14, 0 }, LeftShoulder = { 45, 0, -65 }, LeftElbow = { 20, 0, 0 } }, w = { 1.35, 1.8, 0.4, 0.62, 0.62, 0.48, 0.6, -0.8, 0 }, noRoll = false, reach = 0, feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.4, -0.3, 15 } }, look = { 10, 0 } }),
		key(0.36, IDLE, { j = { Root = { 10, 18, 0, 0, -0.45, 0.45 }, Waist = { 14, -12, 0 }, LeftShoulder = { 30, 0, -45 }, LeftElbow = { 25, 0, 0 } }, w = { 1.2, 1.4, 0.2, 0.5, 0.7, 0.5, 0.6, -0.8, 0 }, noRoll = false, reach = 0, feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0, 0.15, 15 } }, markers = { "Footstep" } }),
		key(0.6, IDLE, { j = { Root = { 4, 22, 0, 0, -0.35, 0.2 }, Waist = { 5, -14, 0 } }, w = { 1.0, 0.5, -0.7, 0.2, 0.5, -0.85, 0.1, -0.85, -0.5 }, feet = { L = { -0.3, 0, 0.45, 30 }, R = { 0.3, 0.2, -0.2, 15 } } }),
		key(0.85, IDLE),
		key(1.1, IDLE),
	},
}

-- ===== Arm extension (Christian, 2026-11-30: "some attacks don't swing the arms out enough, they look like a bash") =====
-- Swing keys (TrailOn..TrailOff) push the hands out to near full reach (Builder key.reach), contact fully; the
-- windup extreme just before the swing opens up half way so the arc is wide from the start.
local function throwArms(names)
	for _, name in names do
		local keys = lib.Clips[name].Keys
		local swinging = false
		for i, k in keys do
			local m = if k.markers then table.concat(k.markers, " ") else ""
			if m:find("TrailOn") then
				swinging = true
				local prev = keys[i - 1]
				if prev and prev.w and prev.stop and prev.reach == nil and i > 2 then prev.reach = 0.5 end
			end
			if swinging and k.w and k.reach == nil then
				k.reach = if m:find("Contact") then 1 else 0.8
			end
			if m:find("TrailOff") then swinging = false end
		end
	end
end
throwArms({ "Light1", "Light2", "Light3", "Heavy", "Charged", "RunAttack", "Light1Chain", "WideSlash", "AirSlash" })

return lib
