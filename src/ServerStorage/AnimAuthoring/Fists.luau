-- Fists clip library (unarmed moveset from 04, 2026-12-01). Built by AnimAuthoring.Review / Builder like the weapons.
-- hands = { L = {x, y, z, rx, ry, rz [, elbow dir x, y, z]}, R = {...} }: fist placement in root space (see
-- Builder.resolve / Builder.fistPole); handsFrom = a pose whose chest the fists ride instead. Orthodox stance: left
-- side forward, left jab / right cross / left hook / right uppercut, right front kick.
-- Contact keys line up with WeaponConfig.Weapons.Fists Windup times; clip length = Windup + Active + Recovery.
-- Christian (2026-12-01): guard up in front of the face; punches reach all the way out with the body behind them;
-- the kick fully extends.

local function merge(a, b)
	local t = table.clone(a)
	for k, v in b do t[k] = v end
	return t
end
local function key(t, pose, extra)
	return merge(merge(pose, { t = t }), extra or {})
end
local runCycle = require(script.Parent.Builder).runCycle

-- Boxing guard: knees soft, turned a quarter to the right (left shoulder leads), chin tucked, both fists up in
-- front of the face on tucked elbows, the lead fist a little further out.
local GUARD_FEET = { L = { 0.1, 0, -0.55, 20 }, R = { -0.05, 0, 0.5, 40 } }
local GL = { -0.3, 1.25, -1.15, 70, 0, -15 }
local GR = { 0.32, 1.2, -0.95, 70, 0, 15 }
local GUARD_HANDS = { L = GL, R = GR }
local GUARD = {
	j = { Root = { -4, -25, 0, 0, -0.3, 0 }, Waist = { 4, 12, 0 } },
	hands = GUARD_HANDS,
	feet = GUARD_FEET,
	look = { -4, 12 },
}
local function guard(extra) return merge(GUARD, extra or {}) end
local function hands(L, R) return { L = L or GL, R = R or GR } end

-- Forearm block: both forearms upright in front of the face, fists at brow height, elbows tight, chin down.
local BLOCK = {
	j = { Root = { 6, -18, 0, 0, -0.4, 0.05 }, Waist = { 8, 10, 0 } },
	hands = { L = { -0.22, 1.45, -0.85, 85, 0, -5 }, R = { 0.22, 1.42, -0.8, 85, 0, 5 } },
	feet = { L = { 0.1, 0, -0.6, 20 }, R = { -0.05, 0, 0.55, 40 } },
	look = { -10, 10 },
}
-- Uppercut / power coil: sunk low, turned away, right fist dropped to the hip, palm up; lead hand stays up.
local COIL = {
	j = { Root = { 2, -40, 0, 0, -0.75, 0.15 }, Waist = { 10, 5, -4 } },
	hands = { L = GL, R = { 0.6, 0.2, -0.5, 0, 0, -90 } },
	feet = { L = { 0.1, 0, -0.65, 20 }, R = { -0.05, 0, 0.55, 45 } },
	look = { 0, 20 },
}

local BAKE = {
	Lead = { Root = 0.03, Waist = 0.015 }, -- hips lead the shoulders a touch
	Springs = { Neck = { 6, 0.65 } },
}

local DL, DR = { -0.3, 1.3, -1.05, 75, 0, -12 }, { 0.3, 1.25, -0.9, 75, 0, 12 }
local function dodge(lean, feetPush, feetAir, feetPlant)
	return {
		Bake = BAKE, Follow = true,
		Keys = {
			key(0, GUARD, { ease = "Out" }),
			key(0.06, GUARD, { j = { Root = lean.push, Waist = lean.waist }, feet = feetPush, hands = hands(DL, DR), ease = "Out" }),
			key(0.18, GUARD, { j = { Root = lean.air, Waist = lean.waist }, feet = feetAir, hands = hands(DL, DR), ease = "InOut" }),
			key(0.32, GUARD, { j = { Root = lean.plant, Waist = lean.waist }, feet = feetPlant, ease = "InOut", markers = { "Footstep" } }),
			key(0.5, GUARD),
		},
	}
end

local lib = {
	Shared = {},
	Poses = { Guard = GUARD, Block = BLOCK, Coil = COIL },
	Clips = {},
}
local C = lib.Clips

-- Fists that ride the chest (applied at the end of the file).
local function chestHands(clip, ref)
	for _, k in clip.Keys do k.handsFrom = ref end
end

-- ===== Locomotion =====
-- Walk/Run only drive the hips and legs in game (UpperFromIdle: the arms and chest come from Idle), so moving never
-- twists the guard. Their hand keys only matter for the authoring preview.
-- Idle: a light bounce on the balls of the feet, the fists breathing with it.
C.Idle = {
	Loop = true, Priority = Enum.AnimationPriority.Idle, Bake = BAKE,
	Keys = {
		key(0, GUARD),
		key(0.35, guard({ j = { Root = { -4, -26, 0, 0, -0.38, 0 }, Waist = { 5, 13, 0 } }, hands = hands({ -0.29, 1.22, -1.2, 70, 0, -16 }, { 0.32, 1.17, -0.97, 70, 0, 15 }) })),
		key(0.7, GUARD),
		key(1.05, guard({ j = { Root = { -4, -24, 0, 0, -0.36, 0 }, Waist = { 5, 11, 0 } }, hands = hands({ -0.31, 1.23, -1.12, 70, 0, -14 }, { 0.33, 1.18, -0.94, 70, 0, 17 }) })),
		key(1.4, GUARD),
	},
}
-- Walk: guard held, shuffling steps (the lead foot stays lead), small bob; authored at WalkSpeed 16 (0.7 s cycle).
C.Walk = {
	Loop = true, Priority = Enum.AnimationPriority.Movement, Bake = BAKE, UpperFromIdle = 0,
	Keys = (function()
		local function w(t, y, feet, sway)
			return guard({ t = t, j = { Root = { -6, -18 + sway, 0, 0, y, 0 }, Waist = { 4, 9 - sway, 0 } }, feet = feet })
		end
		return {
			w(0, -0.36, { L = { -0.15, 0, -0.85, 10 }, R = { 0.2, 0.15, 0.7, 25, -20 } }, -3),
			w(0.175, -0.2, { L = { -0.15, 0, 0.0, 10 }, R = { 0.2, 0.45, -0.15, 25 } }, 0),
			w(0.35, -0.36, { L = { -0.15, 0.15, 0.7, 10, -20 }, R = { 0.2, 0, -0.85, 25 } }, 3),
			w(0.525, -0.2, { L = { -0.15, 0.45, -0.15, 10 }, R = { 0.2, 0, 0.0, 25 } }, 0),
			w(0.7, -0.36, { L = { -0.15, 0, -0.85, 10 }, R = { 0.2, 0.15, 0.7, 25, -20 } }, -3),
		}
	end)(),
}
-- Run: leaning into the sprint; in game the chest keeps the idle guard, tipped forward with the run.
C.Run = {
	Loop = true, Priority = Enum.AnimationPriority.Movement, Follow = true, Bake = BAKE, UpperFromIdle = 0.6,
	Keys = runCycle(0.12, -0.12, function(side, phase, p)
		local twist = if side == "R" then 8 else -8
		return {
			j = { Root = { -18, twist, 0, 0, p.y, 0 }, Waist = { 4, -twist * 1.2, 0 } },
			hands = GUARD_HANDS,
			handsFrom = GUARD,
			look = { 10, 0 },
		}
	end),
}

-- ===== Dodges (same timing as the weapons: 0.32 s dash + 0.18 s recovery) =====
C.DodgeForward = dodge(
	{ push = { -26, -10, 0, 0, -0.75, -0.3 }, air = { -30, -10, 0, 0, -0.85, -0.4 }, plant = { -12, -18, 0, 0, -0.55, -0.2 }, waist = { -8, 8, 0 } },
	{ L = { 0.1, 0, -0.5, 20 }, R = { 0, 0.15, 0.9, 40 } }, { L = { 0.1, 0.35, -0.9, 20 }, R = { 0, 0.55, 0.5, 40 } }, { L = { 0.1, 0, -0.85, 20 }, R = { 0, 0, 0.55, 40 } })
C.DodgeBack = dodge(
	{ push = { 16, -20, 0, 0, -0.65, 0.25 }, air = { 22, -20, 0, 0, -0.7, 0.35 }, plant = { 8, -22, 0, 0, -0.55, 0.2 }, waist = { 8, 10, 0 } },
	{ L = { 0.1, 0.15, -0.9, 20 }, R = { 0, 0, 0.3, 40 } }, { L = { 0.1, 0.5, -0.4, 20 }, R = { 0, 0.3, 0.9, 40 } }, { L = { 0.1, 0, -0.45, 20 }, R = { 0, 0, 0.9, 40 } })
C.DodgeLeft = dodge(
	{ push = { 0, -20, 22, -0.25, -0.65, 0 }, air = { 0, -18, 30, -0.35, -0.75, 0 }, plant = { 0, -22, 14, -0.2, -0.55, 0 }, waist = { 0, 10, 8 } },
	{ L = { -0.4, 0.2, -0.5, 20 }, R = { 0.4, 0, 0.4, 40 } }, { L = { -0.8, 0.35, -0.5, 20 }, R = { 0.1, 0.5, 0.4, 40 } }, { L = { -0.7, 0, -0.55, 20 }, R = { 0.05, 0, 0.45, 40 } })
C.DodgeRight = dodge(
	{ push = { 0, -30, -22, 0.25, -0.65, 0 }, air = { 0, -32, -30, 0.35, -0.75, 0 }, plant = { 0, -28, -14, 0.2, -0.55, 0 }, waist = { 0, 10, -8 } },
	{ L = { -0.3, 0, -0.55, 20 }, R = { 0.5, 0.2, 0.4, 40 } }, { L = { 0.1, 0.5, -0.55, 20 }, R = { 0.9, 0.35, 0.4, 40 } }, { L = { 0.2, 0, -0.55, 20 }, R = { 0.8, 0, 0.45, 40 } })

-- ===== Lights =====
-- Light1, left jab (W0.1): the lead foot steps in, the hips drive forward and the left shoulder turns in behind the
-- punch so the arm locks out at full length, palm down at the end; snapped back on the same line to the face.
C.Light1 = {
	Bake = BAKE, Striker = "LeftHand",
	Keys = {
		key(0, GUARD),
		key(0.05, guard({ j = { Root = { -6, -35, 0, 0, -0.28, -0.15 }, Waist = { 0, 4, 0 } }, hands = hands({ -0.25, 1.1, -1.8, 20, 0, -60 }), feet = { L = { 0.1, 0.12, -0.8, 20 }, R = GUARD_FEET.R } })),
		key(0.1, guard({ j = { Root = { -8, -42, 0, 0, -0.18, -0.4 }, Waist = { -2, -2, 2 } }, hands = hands({ -0.05, 0.92, -2.8, 0, 0, -90 }, { 0.35, 1.22, -0.9, 70, 0, 15 }), extend = "L", feet = { L = { 0.1, 0, -1.0, 20 }, R = GUARD_FEET.R }, markers = { "Contact", "Footstep" } })),
		key(0.16, guard({ j = { Root = { -8, -41, 0, 0, -0.19, -0.39 }, Waist = { -2, -1, 2 } }, hands = hands({ -0.06, 0.92, -2.75, 0, 0, -90 }, { 0.35, 1.22, -0.9, 70, 0, 15 }), extend = "L", feet = { L = { 0.1, 0, -1.0, 20 }, R = GUARD_FEET.R } })),
		key(0.27, guard({ j = { Root = { -5, -28, 0, 0, -0.31, -0.1 }, Waist = { 3, 9, 0 } }, hands = hands({ -0.3, 1.25, -1.4, 55, 0, -30 }), feet = { L = { 0.1, 0, -0.75, 20 }, R = GUARD_FEET.R }, stop = true })),
		key(0.4, GUARD),
	},
}
-- Light2, right cross (W0.1): the right heel turns out and the hips whip round to the left as the weight drives
-- forward; the right fist shoots straight down the centre line to full length, palm down, the left fist stays at
-- the face.
C.Light2 = {
	Bake = BAKE, Striker = "RightHand",
	Keys = {
		key(0, GUARD),
		key(0.05, guard({ j = { Root = { -6, -5, 0, 0, -0.34, -0.12 }, Waist = { -2, 4, 0 } }, hands = hands({ -0.3, 1.27, -0.9, 70, 0, -15 }, { 0.25, 1.05, -1.6, 20, 0, 50 }), feet = { L = GUARD_FEET.L, R = { -0.05, 0.08, 0.5, 70 } } })),
		key(0.1, guard({ j = { Root = { -10, 28, 0, 0, -0.2, -0.42 }, Waist = { -4, 14, -3 } }, hands = hands({ -0.32, 1.28, -0.75, 75, 0, -15 }, { 0.0, 0.9, -2.85, 0, 0, 90 }), extend = "R", feet = { L = GUARD_FEET.L, R = { -0.05, 0.18, 0.42, 90 } }, markers = { "Contact" } })),
		key(0.16, guard({ j = { Root = { -10, 27, 0, 0, -0.21, -0.41 }, Waist = { -4, 13, -3 } }, hands = hands({ -0.32, 1.28, -0.75, 75, 0, -15 }, { 0.02, 0.9, -2.8, 0, 0, 90 }), extend = "R", feet = { L = GUARD_FEET.L, R = { -0.05, 0.18, 0.42, 90 } } })),
		key(0.27, guard({ j = { Root = { -5, -12, 0, 0, -0.32, -0.1 }, Waist = { 2, 10, 0 } }, hands = hands(nil, { 0.3, 1.2, -1.3, 40, 0, 45 }), feet = { L = GUARD_FEET.L, R = { -0.05, 0, 0.5, 50 } }, stop = true, markers = { "Footstep" } })),
		key(0.42, GUARD),
	},
}
-- Light3, left hook (W0.16, finisher): dip and load onto the lead leg turning right, then the hips snap round to
-- the left and the bent lead arm whips across at head height, elbow up, palm down, pivoting on the lead foot.
C.Light3 = {
	Bake = BAKE, Striker = "LeftHand",
	Keys = {
		key(0, GUARD),
		key(0.09, guard({ j = { Root = { -6, -45, 0, 0, -0.48, -0.1 }, Waist = { 2, -8, 6 } }, hands = hands({ -0.85, 1.15, -0.95, 0, -30, -80, -1, -0.3, 0.2 }), feet = { L = { 0.1, 0, -0.6, 20 }, R = GUARD_FEET.R }, stop = true })),
		key(0.13, guard({ j = { Root = { -6, -12, 0, 0, -0.45, -0.2 }, Waist = { -2, 2, -4 } }, hands = hands({ -0.8, 1.2, -1.25, 0, 45, -90, -1, 0.1, 0.2 }), feet = { L = { 0.1, 0, -0.6, 25 }, R = GUARD_FEET.R } })),
		key(0.16, guard({ j = { Root = { -8, 2, 0, 0, -0.42, -0.3 }, Waist = { -4, 8, -8 } }, hands = hands({ -0.1, 1.2, -1.2, 0, 85, -90, -1, 0.3, 0.1 }), feet = { L = { 0.1, 0.05, -0.6, 60 }, R = { -0.05, 0.12, 0.5, 70 } }, markers = { "Contact" } })),
		key(0.26, guard({ j = { Root = { -6, 15, 0, 0, -0.42, -0.25 }, Waist = { -4, 10, -8 } }, hands = hands({ 0.1, 1.12, -0.75, 0, 110, -90, -0.7, 0.2, 0.6 }), feet = { L = { 0.1, 0.05, -0.6, 70 }, R = { -0.05, 0.12, 0.5, 80 } } })),
		key(0.36, guard({ j = { Root = { -5, 10, 0, 0, -0.4, -0.15 }, Waist = { -2, 8, -6 } }, hands = hands({ -0.1, 1.15, -0.9, 0, 100, -90, -0.6, -0.4, 0.5 }), feet = { L = { 0.1, 0, -0.6, 70 }, R = { -0.05, 0, 0.5, 80 } }, stop = true, markers = { "Footstep" } })),
		key(0.6, GUARD),
	},
}

-- ===== Heavy: right uppercut, hold to charge =====
local DIP = { j = { Root = { -2, -32, 0, 0, -0.5, 0.05 }, Waist = { 6, 8, -2 } }, hands = hands(nil, { 0.5, 0.6, -0.7, 0, 0, -40 }) }
C.ChargeStart = {
	Bake = BAKE,
	Keys = {
		key(0, GUARD, { ease = "InOut" }),
		key(0.12, guard(DIP)),
		key(0.3, COIL),
	},
}
C.ChargeHold = {
	Loop = true, Bake = BAKE,
	Keys = {
		key(0, COIL),
		key(0.45, COIL, { j = { Root = { 2, -42, 0, 0, -0.8, 0.16 }, Waist = { 11, 5, -4 } }, hands = { L = { -0.3, 1.23, -1.12, 70, 0, -15 }, R = { 0.61, 0.17, -0.47, 0, 0, -90 } } }),
		key(0.9, COIL),
	},
}
-- Heavy (W0.26, released early from the draw): sink the rest of the way, then drive up off the back leg, the
-- hips turning left, and the right fist rips straight up the centre into the chin, knuckles up, palm to the face;
-- finishes up on the toes and drops back into the guard.
C.Heavy = {
	Bake = BAKE, Striker = "RightHand",
	Keys = {
		key(0, guard(DIP)),
		key(0.18, COIL, { stop = true }),
		key(0.23, merge(COIL, { j = { Root = { -4, -10, 0, 0, -0.5, -0.1 }, Waist = { 2, 8, 0 } }, hands = { L = { -0.28, 1.27, -0.95, 70, 0, -15 }, R = { 0.3, 0.75, -1.1, 50, 0, -90 } } })),
		key(0.26, merge(COIL, { j = { Root = { -8, 15, 0, 0, -0.15, -0.25 }, Waist = { -10, 10, 0 } }, hands = { L = { -0.28, 1.28, -0.85, 75, 0, -15 }, R = { 0.08, 1.7, -1.45, 75, 0, -90 } }, feet = { L = GUARD_FEET.L, R = { -0.05, 0.2, 0.45, 70 } }, markers = { "Contact" } })),
		key(0.36, merge(COIL, { j = { Root = { -6, 22, 0, 0, 0.05, -0.2 }, Waist = { -14, 10, 0 } }, hands = { L = { -0.28, 1.28, -0.85, 75, 0, -15 }, R = { 0.05, 2.15, -1.15, 85, 0, -90 } }, feet = { L = { 0.1, 0.1, -0.55, 20 }, R = { -0.05, 0.3, 0.45, 70 } }, stop = true })),
		key(0.52, guard({ j = { Root = { -4, -5, 0, 0, -0.32, 0 }, Waist = { 0, 10, 0 } }, hands = hands(nil, { 0.35, 1.35, -0.9, 70, 0, 0 }), markers = { "Footstep" } })),
		key(0.74, GUARD),
	},
}
-- Charged, power straight (W0.16, 6-stud step-in): from the coil the back leg drives, the lead foot plants a long
-- step, hips and shoulders turn fully through and the whole body lands behind the right fist at full extension,
-- palm down, chin behind the left shoulder; holds the extension a beat, then pulls back to the guard.
C.Charged = {
	Bake = BAKE, Striker = "RightHand",
	Keys = {
		key(0, COIL, { ease = "In" }),
		key(0.08, merge(COIL, { j = { Root = { -10, -10, 0, 0, -0.55, -0.35 }, Waist = { -4, 8, 0 } }, hands = { L = { -0.3, 1.27, -1.0, 70, 0, -15 }, R = { 0.45, 0.75, -1.2, 20, 0, 45 } }, feet = { L = { 0.1, 0.35, -1.3, 20 }, R = { -0.05, 0, 0.55, 60 } } })),
		key(0.16, merge(COIL, { j = { Root = { -12, 32, 0, 0, -0.38, -0.45 }, Waist = { -6, 14, -4 } }, hands = { L = { -0.32, 1.27, -0.8, 75, 0, -15 }, R = { 0.0, 0.85, -3.05, 0, 0, 90 } }, extend = "R", feet = { L = { 0.1, 0, -1.5, 20 }, R = { -0.05, 0.25, 0.3, 90 } }, markers = { "Contact", "Footstep" } })),
		key(0.3, merge(COIL, { j = { Root = { -12, 33, 0, 0, -0.39, -0.46 }, Waist = { -6, 14, -4 } }, hands = { L = { -0.32, 1.27, -0.8, 75, 0, -15 }, R = { 0.02, 0.84, -3.0, 0, 0, 90 } }, extend = "R", feet = { L = { 0.1, 0, -1.5, 20 }, R = { -0.05, 0.25, 0.3, 90 } }, stop = true })),
		key(0.5, guard({ j = { Root = { -8, -10, 0, 0, -0.42, -0.3 }, Waist = { 0, 10, 0 } }, hands = hands(nil, { 0.35, 1.2, -1.2, 40, 0, 45 }), feet = { L = { 0.1, 0, -0.9, 20 }, R = { -0.05, 0, 0.5, 50 } }, markers = { "Footstep" } })),
		key(0.73, GUARD),
	},
}

-- RunAttack, leaping running punch (W0.12, 8-stud lunge): out of the run, gather low with the right fist cocked,
-- spring off the left foot and fly in fist first, body stretched out behind it, then land on the lead foot.
C.RunAttack = {
	Bake = BAKE, Striker = "RightHand",
	Keys = {
		key(0, { j = { Root = { -18, 0, 0, 0, -0.35, 0 }, Waist = { 4, 0, 0 } }, hands = { L = { -0.5, 0.9, -0.9, 30, 0, -15 }, R = { 0.5, 0.8, -0.6, 30, 0, 15 } }, feet = { L = { -0.2, 0.3, 0.4, 0 }, R = { 0.3, 0, -0.7, 5 } }, look = { 10, 0 } }),
		key(0.06, { j = { Root = { -14, -25, 0, 0, -0.7, 0.1 }, Waist = { 2, 5, 0 } }, hands = { L = { -0.35, 1.2, -1.1, 70, 0, -15 }, R = { 0.6, 0.8, -0.2, 30, 0, 40, 0.3, -0.5, 1 } }, feet = { L = { 0.0, 0, -0.5, 10 }, R = { 0.1, 0.2, 0.6, 30 } }, stop = true, look = { 5, 10 } }),
		key(0.12, { j = { Root = { -22, 25, 0, 0, -0.1, -0.35 }, Waist = { -8, 12, 0 } }, hands = { L = { -0.55, 0.95, -0.4, 60, 0, -15 }, R = { 0.05, 0.8, -2.95, 0, 0, 90 } }, extend = "R", feet = { L = { 0.0, 0.7, -0.3, 10 }, R = { 0.1, 0.9, 0.9, 30, -40 } }, markers = { "Contact" }, look = { 15, 0 } }),
		key(0.22, { j = { Root = { -20, 22, 0, 0, -0.15, -0.32 }, Waist = { -6, 12, 0 } }, hands = { L = { -0.5, 1.0, -0.5, 60, 0, -15 }, R = { 0.05, 0.78, -2.9, 0, 0, 90 } }, extend = "R", feet = { L = { 0.05, 0.4, -0.9, 15 }, R = { 0.1, 0.8, 0.8, 30, -40 } } }),
		key(0.3, guard({ j = { Root = { -12, -10, 0, 0, -0.75, -0.3 }, Waist = { 2, 10, 0 } }, hands = hands(nil, { 0.38, 1.15, -1.1, 40, 0, 40 }), feet = { L = { 0.1, 0, -0.9, 20 }, R = { -0.05, 0.15, 0.6, 40 } }, markers = { "Footstep" }, stop = true })),
		key(0.54, GUARD),
	},
}

-- FrontKick (R, W0.2, staggers): weight shifts onto the lead leg, the right knee chambers high to the chest with
-- the guard tight, then the hips thrust through and the leg drives out dead straight at stomach height, sole first,
-- the torso leaning well back to balance; re-chambers and steps down back into the stance. Guard rides the chest.
C.FrontKick = {
	Bake = BAKE, Striker = "RightFoot",
	Keys = {
		key(0, GUARD),
		key(0.12, guard({ j = { Root = { 8, -12, 0, 0, -0.2, 0.15 }, Waist = { 4, 6, 0 } }, feet = { L = { 0.05, 0, -0.55, 10 }, R = { 0.0, 1.6, -0.55, 0, -20 } }, stop = true })),
		key(0.2, guard({ j = { Root = { 30, -8, 0, 0, -0.08, -0.2 }, Waist = { 10, 4, 0 } }, feet = { L = { 0.05, 0, -0.55, 10 }, R = { -0.05, 2.3, -1.95, 0, 80 } }, markers = { "Contact" } })),
		key(0.32, guard({ j = { Root = { 28, -8, 0, 0, -0.09, -0.18 }, Waist = { 10, 4, 0 } }, feet = { L = { 0.05, 0, -0.55, 10 }, R = { -0.05, 2.25, -1.9, 0, 80 } } })),
		key(0.44, guard({ j = { Root = { 8, -12, 0, 0, -0.22, 0.15 }, Waist = { 4, 6, 0 } }, feet = { L = { 0.05, 0, -0.55, 10 }, R = { 0.0, 1.4, -0.5, 0, -10 } } })),
		key(0.56, guard({ feet = { L = GUARD_FEET.L, R = { -0.05, 0, 0.45, 40 } }, markers = { "Footstep" }, stop = true })),
		key(0.72, GUARD),
	},
}

-- ===== Block / parry (logic in 04: BlockService) =====
C.BlockStart = { Bake = BAKE, Keys = { key(0, GUARD, { ease = "Out" }), key(0.1, BLOCK) } }
C.BlockHold = {
	Loop = true, Bake = BAKE,
	Keys = {
		key(0, BLOCK),
		key(0.6, BLOCK, { j = { Root = { 7, -19, 0, 0, -0.44, 0.05 }, Waist = { 9, 10, 0 } } }),
		key(1.2, BLOCK),
	},
}
-- Impact: the arms are driven back into the face, head snaps back, weight rocks onto the back foot.
C.BlockImpact = {
	Bake = BAKE,
	Keys = {
		key(0, BLOCK, { ease = "Out" }),
		key(0.06, BLOCK, { j = { Root = { 14, -22, 0, 0, -0.5, 0.35 }, Waist = { 12, 12, 0 } }, hands = { L = { -0.2, 1.5, -0.55, 90, 0, -5 }, R = { 0.2, 1.48, -0.5, 90, 0, 5 } }, feet = { L = { 0.1, 0, -0.3, 20 }, R = { -0.05, 0, 0.7, 40 } }, look = { 10, 10 } }),
		key(0.35, BLOCK),
	},
}
-- Parry: the lead forearm sweeps out and across to knock the strike past the head, a short slip to the right.
C.Parry = {
	Bake = BAKE, Striker = "LeftHand",
	Keys = {
		key(0, BLOCK, { ease = "In" }),
		key(0.06, BLOCK, { j = { Root = { 2, -40, 0, 0, -0.5, -0.05 }, Waist = { 0, 0, -6 } }, hands = { L = { 0.45, 1.45, -1.2, 0, 60, -40, -0.6, -1, 0 }, R = { 0.3, 1.2, -0.8, 70, 0, 15 } }, markers = { "Contact" } }),
		key(0.18, BLOCK, { j = { Root = { 2, -42, 0, 0, -0.5, -0.05 }, Waist = { 0, 0, -6 } }, hands = { L = { 0.55, 1.35, -1.1, 0, 70, -40, -0.6, -1, 0 }, R = { 0.3, 1.2, -0.8, 70, 0, 15 } } }),
		key(0.45, GUARD),
	},
}
-- Guard break: arms knocked apart and up, stumbling back a step, then gathering back into the guard.
C.GuardBreak = {
	Bake = BAKE,
	Keys = {
		key(0, BLOCK, { ease = "Out" }),
		key(0.12, { j = { Root = { 16, -10, 0, 0, -0.4, 0.6 }, Waist = { 20, 8, 0 } }, hands = { L = { -1.0, 1.6, -0.3, 55, 0, -20 }, R = { 1.0, 1.5, -0.2, 55, 0, 20 } }, feet = { L = { 0.05, 0, -0.1, 20 }, R = { 0.0, 0, 1.0, 40 } }, look = { 15, 0 } }),
		key(0.55, { j = { Root = { 10, -15, 0, 0, -0.45, 0.5 }, Waist = { 14, 8, 0 } }, hands = { L = { -0.6, 1.1, -0.7, 60, 0, -15 }, R = { 0.6, 1.05, -0.6, 60, 0, 15 } }, feet = { L = { 0.05, 0, -0.1, 20 }, R = { 0.0, 0, 1.0, 40 } } }),
		key(0.9, GUARD),
	},
}

-- ===== Air (Christian, 2026-12-01: jump animations for the weapons) =====
-- Jump: legs snap straight off the ground (toes pointed), then the lead (left) knee tucks; it ends on Fall's first
-- pose. Fall: loose tuck, guard held. Land: knees absorb the drop (hips and legs only, UpperFromIdle).
do
	local function air(t, root, feet, extra)
		return key(t, GUARD, merge({ j = { Root = root, Waist = { 4, 12, 0 } }, feet = feet, handsFrom = GUARD }, extra or {}))
	end
	local FALL_A = { L = { 0.1, 0.85, -0.6, 20, 5 }, R = { -0.05, 0.45, 0.45, 40, -20 } }
	local FALL_B = { L = { 0.1, 0.7, -0.5, 20, 0 }, R = { -0.05, 0.55, 0.35, 40, -15 } }
	C.Jump = {
		Priority = Enum.AnimationPriority.Movement, Bake = BAKE,
		Keys = {
			air(0, { -8, -25, 0, 0, 0.1, 0 }, { L = { 0.1, 0.05, -0.35, 20, -35 }, R = { -0.05, 0, 0.4, 40, -40 } }, { ease = "Out" }),
			air(0.14, { -5, -25, 0, 0, 0.08, 0 }, { L = { 0.1, 0.7, -0.7, 20, 10 }, R = { -0.05, 0.3, 0.5, 40, -30 } }),
			air(0.35, { -3, -25, 0, 0, 0.05, 0 }, FALL_A),
		},
	}
	C.Fall = {
		Loop = true, Priority = Enum.AnimationPriority.Movement, Bake = BAKE,
		Keys = {
			air(0, { -3, -25, 0, 0, 0.05, 0 }, FALL_A),
			air(0.45, { -5, -25, 0, 0, 0.0, 0 }, FALL_B),
			air(0.9, { -3, -25, 0, 0, 0.05, 0 }, FALL_A),
		},
	}
	C.Land = {
		Priority = Enum.AnimationPriority.Action, Bake = BAKE, UpperFromIdle = 0,
		Keys = {
			key(0, GUARD, { j = { Root = { -12, -25, 0, 0, -0.75, -0.1 }, Waist = { 8, 12, 0 } }, handsFrom = GUARD, ease = "Out" }),
			key(0.08, GUARD, { j = { Root = { -15, -25, 0, 0, -0.9, -0.12 }, Waist = { 10, 12, 0 } }, handsFrom = GUARD, ease = "InOut" }),
			key(0.35, GUARD, { handsFrom = GUARD }),
		},
	}
end

-- ===== Double-jump flips + back handspring (Christian, 2026-12-01) =====
-- key.spin (Builder bake): whole-body somersault about the hips, + = backward. See the Greatsword library notes.
-- Fists: the guard tucks to the shins in the flip; the handspring plants both hands overhead.
do
	local FALL_A = { L = { 0.1, 0.85, -0.6, 20, 5 }, R = { -0.05, 0.45, 0.45, 40, -20 } }
	local TUCK = { L = { 0.1, 1.2, -0.7, 20, 20 }, R = { -0.05, 1.15, -0.55, 40, 20 } }
	local TUCK_HANDS = { L = { -0.4, 0.55, -1.15, 20, 0, -40 }, R = { 0.4, 0.5, -1.1, 20, 0, 40 } }
	local UP_HANDS = { L = { -0.55, 2.35, -0.15, 90, 0, -90, -1, 0, 0.3 }, R = { 0.55, 2.35, -0.15, 90, 0, 90, 1, 0, 0.3 } }
	local function k(t, spin, root, waist, feet, extra)
		return key(t, GUARD, merge({ j = { Root = root, Waist = waist }, feet = feet, spin = spin }, extra or {}))
	end
	local function flip(s)
		return {
			Priority = Enum.AnimationPriority.Action2, Bake = BAKE,
			Keys = {
				k(0, 0, { 6 * s, -25, 0, 0, 0.1, 0 }, { 6 * s, 12, 0 }, { L = { 0.1, 0.05, -0.35, 20, -35 }, R = { -0.05, 0, 0.4, 40, -40 } }, { handsFrom = GUARD, ease = "Out" }),
				k(0.08, 45 * s, { -10, -25, 0, 0, 0.1, 0 }, { -8, 12, 0 }, { L = { 0.1, 0.9, -0.7, 20, 10 }, R = { -0.05, 0.75, -0.45, 40, 0 } }, { handsFrom = GUARD }),
				k(0.2, 180 * s, { -16, -25, 0, 0, 0.1, 0 }, { -14, 12, 0 }, TUCK, { handsFrom = GUARD }),
				k(0.32, 300 * s, { -14, -25, 0, 0, 0.1, 0 }, { -12, 12, 0 }, TUCK, { handsFrom = GUARD }),
				k(0.42, 360 * s, { -5, -25, 0, 0, 0.05, 0 }, { 2, 12, 0 }, { L = { 0.1, 0.6, -0.45, 20, 0 }, R = { -0.05, 0.4, 0.35, 40, -15 } }, { handsFrom = GUARD }),
				k(0.55, 360 * s, { -3, -25, 0, 0, 0.05, 0 }, { 4, 12, 0 }, FALL_A, { handsFrom = GUARD }),
			},
		}
	end
	C.FlipBack = flip(1)
	C.FlipFront = flip(-1)
	C.BackHandspring = {
		Priority = Enum.AnimationPriority.Action3, Bake = BAKE,
		Keys = {
			k(0, 0, { 8, -25, 0, 0, -0.55, 0.35 }, { 6, 12, 0 }, { L = { -0.2, 0, 0, 0 }, R = { 0.2, 0, 0, 0 } }, { hands = { L = { -0.5, 2.0, -0.6, 90, 0, -90 }, R = { 0.5, 2.0, -0.6, 90, 0, 90 } }, handsFrom = GUARD, ease = "Out" }),
			k(0.07, 60, { 14, -25, 0, 0, 0.6, 0 }, { 22, 12, 0 }, { L = { -0.2, 0.7, 0.1, 0, -30 }, R = { 0.2, 0.7, 0.1, 0, -30 } }, { hands = UP_HANDS, handsFrom = GUARD }),
			k(0.16, 180, { 10, -25, 0, 0, 3.0, 0 }, { 24, 12, 0 }, { L = { -0.2, 3.1, 0.1, 0, -30 }, R = { 0.2, 3.1, 0.1, 0, -30 } }, { hands = UP_HANDS, handsFrom = GUARD }),
			k(0.24, 285, { -6, -25, 0, 0, 1.6, 0 }, { -14, 12, 0 }, { L = { -0.2, 2.0, -0.55, 0, 0 }, R = { 0.2, 2.0, -0.55, 0, 0 } }, { hands = { L = { -0.55, 2.15, -0.6, 90, 0, -90, -1, 0, 0.3 }, R = { 0.55, 2.15, -0.6, 90, 0, 90, 1, 0, 0.3 } }, handsFrom = GUARD }),
			k(0.32, 360, { -14, -25, 0, 0, -0.7, -0.1 }, { 10, 12, 0 }, GUARD.feet, { handsFrom = GUARD, markers = { "Footstep" } }),
			key(0.5, GUARD, { spin = 360, handsFrom = GUARD }),
		},
	}
end

-- ===== Parry recoil (04, 2026-12-01): plays on the attacker whose punch was parried (Staggered 1.1 s) =====
-- From an extended jab, both fists are thrown up and wide off the clash (peak 0.07, held a beat), chest and head
-- knocked back; the lead (left) foot staggers back a step, then the guard comes back up by about 1.1 s.
C.Recoil = {
	Priority = Enum.AnimationPriority.Action3, Bake = BAKE,
	Keys = {
		key(0, GUARD, { j = { Root = { -6, -10, 0, 0, -0.4, -0.2 }, Waist = { 8, 0, 0 } }, hands = { L = { -0.15, 1.4, -1.9, 70, 0, -80 }, R = GR }, extend = "L", ease = "Out" }),
		key(0.07, GUARD, { j = { Root = { 15, -20, 0, 0, -0.3, 0.45 }, Waist = { 18, 10, 0 } }, hands = { L = { -0.9, 1.95, -0.25, 40, 0, -40 }, R = { 0.75, 1.75, -0.3, 40, 0, 40 } }, look = { 15, 0 }, stop = true }),
		key(0.2, GUARD, { j = { Root = { 16, -18, 0, 0, -0.35, 0.55 }, Waist = { 16, 10, 0 } }, hands = { L = { -0.95, 1.9, -0.15, 40, 0, -40 }, R = { 0.8, 1.7, -0.2, 40, 0, 40 } }, feet = { L = { 0.1, 0.4, -0.1, 20 }, R = { -0.05, 0, 0.5, 40 } }, look = { 10, 0 } }),
		key(0.36, GUARD, { j = { Root = { 10, -22, 0, 0, -0.45, 0.45 }, Waist = { 12, 10, 0 } }, hands = { L = { -0.55, 1.45, -0.6, 60, 0, -20 }, R = { 0.55, 1.4, -0.5, 60, 0, 20 } }, feet = { L = { 0.1, 0, 0.25, 20 }, R = { -0.05, 0, 0.5, 40 } }, markers = { "Footstep" } }),
		key(0.6, GUARD, { j = { Root = { 0, -25, 0, 0, -0.35, 0.15 }, Waist = { 6, 12, 0 } }, feet = { L = { 0.1, 0.15, -0.2, 20 }, R = { -0.05, 0, 0.5, 40 } } }),
		key(0.85, GUARD),
		key(1.1, GUARD),
	},
}

for _, name in { "Idle", "Walk", "DodgeForward", "DodgeBack", "DodgeLeft", "DodgeRight", "FrontKick" } do
	chestHands(C[name], GUARD)
end

return lib
