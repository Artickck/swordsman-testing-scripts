-- IronGreatsword clip library (hand-keyed poses). Built by AnimAuthoring.Builder.buildAll.
-- w = Handle placement in root space (x right, y up, -z forward): {x, y, z, rx, ry, rz} with identity = blade up,
-- edge forward, or {x, y, z, bladeDir(3), edgeDir(3)}.
-- Contact keys line up with WeaponConfig Windup times.

local function merge(a, b)
	local t = table.clone(a)
	for k, v in b do t[k] = v end
	return t
end

-- Idle carry: blade resting back over the right shoulder, both hands on the grip, left foot forward.
local CARRY = {
	j = { Root = { 0, -20, 0, 0, -0.2, 0 }, Waist = { 5, -12, 0 } },
	w = { 0.8, 0.7, -0.75, 45, 0, -20 },
	feet = { L = { -0.25, 0, -0.45, 15 }, R = { 0.35, 0, 0.45, 30 } },
}

-- Idle rest (Christian, 2026-11-30): hilt at the right hip in the right hand, blade trailing down and back behind
-- him on the right with the tip near the ground; the left hand lets go and hangs (grip = false; the runtime grip
-- solver releases it for Idle and the idle fidgets).
local REST = {
	j = { Root = { 0, -12, 0, 0, -0.18, 0 }, Waist = { 3, -6, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } },
	w = { 0.9, -0.5, -0.3, 0.35, -0.37, 0.86, 0, 0.92, 0.39 },
	feet = { L = { -0.25, 0, -0.35, 12 }, R = { 0.35, 0, 0.35, 28 } },
	grip = false,
}

-- Every clip that starts from or settles back into the carry uses the rest instead (Christian, 2026-11-30): idle,
-- walk, run, dodges and every attack's first and last key share one hold, so all blends are between neighbouring
-- poses. (The old over-shoulder carry is kept as SHOULDER_CARRY; blending it against the rest made idle -> attack
-- look like a glitch.) Two-handed clips still put the left hand on the grip from their first frame.
local SHOULDER_CARRY = CARRY
CARRY = merge(REST, { grip = true })

-- Handoff poses: the next combo hit starts from these.
local L1_SETTLE = {
	j = { Root = { 0, 20, 0, 0, -0.5, -0.25 }, Waist = { -10, 30, 0 } },
	w = { -0.9, 0.4, -0.85, -0.5, -0.4, -0.75, -0.4, -0.5, 0.6 },
	feet = { L = { -0.25, 0, -1.0, 10 }, R = { 0.35, 0, 0.5, 35 } },
}
local L2_SETTLE = {
	j = { Root = { 0, -25, 0, 0, -0.3, -0.2 }, Waist = { 10, -30, 0 } },
	w = { 1.0, 2.1, -0.3, 0.45, 0.85, 0.25, 0.3, 0.2, 0.9 },
	feet = { L = { -0.3, 0, 0.1, 10 }, R = { 0.35, 0, -0.5, 20 } },
}

-- Charge (Christian, 2026-11-30: on the right shoulder, not behind the head): hilt gripped at the front of the right
-- shoulder, blade laid back over it pointing up and behind, body coiled low and turned away over the back foot.
local CHARGE = {
	j = { Root = { 0, -25, 0, 0, -0.6, 0.25 }, Waist = { 12, -22, 0 } },
	w = { 0.95, 1.15, -0.45, 0.3, 0.45, 0.84, 0, 0.88, -0.47 },
	feet = { L = { -0.3, 0, -0.7, 15 }, R = { 0.45, 0, 0.6, 40 } },
}
-- Guard (Christian, 2026-12-01: bring back the old block): hilt low in front in the right hand, blade held up to
-- the left with the flat facing forward, the left palm bracing the flat partway up the blade (leftBlade). The left
-- hand is off the grip for the block clips (AnimationController GRIP_FREE).
local BLOCK = {
	j = { Root = { 0, -10, 0, 0, -0.45, 0.1 }, Waist = { 5, 12, 0 } },
	w = { 0.75, -0.05, -0.71, -0.68, 0.68, -0.27, 0.68, 0.68, 0 },
	feet = { L = { -0.35, 0, -0.5, 10 }, R = { 0.45, 0, 0.5, 30 } },
	grip = false, leftBlade = 2.2, noRoll = true,
}
-- Run carry: blade back over the shoulder, lower and flatter than idle, torso pitched forward.
-- Moving carries: hands low at the hip so both reach the grip on any avatar, blade sloped back to the shoulder.
local LOW_CARRY = { 0.6, -0.05, -0.65, 0.25, 0.8, 0.55, 0, 0.6, -0.8 }
local WALK_CARRY = merge(CARRY, { w = LOW_CARRY })
local RUN_CARRY = { 0.6, 0.0, -0.7, 0.25, 0.75, 0.6, 0, 0.6, -0.8 }

local function key(t, pose, extra)
	return merge(merge(pose, { t = t }), extra or {})
end

local runCycle = require(script.Parent.Builder).runCycle

-- Dodge: tilt into the direction, low and compact; Follow keeps the carried blade riding the pelvis.
local function dodge(lean, feetPush, feetAir, feetPlant)
	return {
		Follow = true, FreeHand = true,
		Keys = {
			key(0, CARRY, { ease = "Out" }),
			key(0.06, CARRY, { j = { Root = lean.push, Waist = lean.waist }, feet = feetPush, ease = "Out" }),
			key(0.18, CARRY, { j = { Root = lean.air, Waist = lean.waist }, feet = feetAir, ease = "InOut" }),
			key(0.32, CARRY, { j = { Root = lean.plant, Waist = lean.waist }, feet = feetPlant, ease = "InOut", markers = { "Footstep" } }),
			key(0.5, CARRY),
		},
	}
end

local lib = {
	Shared = { Grip = { 0, 0, 0, 0, -0.55, 0 }, TwoHand = 0.85 },
	Poses = { Rest = REST, Carry = CARRY, L1Settle = L1_SETTLE, L2Settle = L2_SETTLE, Charge = CHARGE, Block = BLOCK },
	Clips = {
		Idle = {
			Loop = true, Priority = Enum.AnimationPriority.Idle, FreeHand = true,
			Keys = {
				key(0, REST),
				key(1.3, REST, {
					j = { Root = { 0, -12, 0, 0, -0.21, 0 }, Waist = { 5, -6, 0 }, LeftShoulder = { -4, 0, -11 }, LeftElbow = { 20, 0, 0 } },
					w = { 0.9, -0.52, -0.3, 0.35, -0.37, 0.86, 0, 0.92, 0.39 },
				}),
				key(2.6, REST),
			},
		},

		-- Reverse rising diagonal: low left -> high right, right foot steps through.
		Light2 = {
			Keys = {
				key(0, L1_SETTLE, { ease = "Out" }),
				key(0.1, {
					j = { Root = { 0, 35, 0, 0, -0.5, 0 }, Waist = { -10, 40, 0 } },
					w = { -1.2, 0.25, -0.3, -0.7, -0.3, 0.6, 0.5, 0.6, -0.6 },
					feet = { L = { -0.25, 0, -1.0, 10 }, R = { 0.35, 0.2, 0.1, 30 } },
					ease = "In", markers = { "TrailOn" },
				}),
				key(0.21, {
					j = { Root = { 0, -10, 0, 0, -0.4, -0.3 }, Waist = { 5, -25, 0 } },
					w = { 0.5, 1.1, -1.6, 0.35, 0.2, -0.92, 0.6, 0.8, 0 },
					feet = { L = { -0.3, 0, -0.2, 10 }, R = { 0.35, 0, -0.5, 20 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				key(0.3, {
					j = { Root = { 0, -25, 0, 0, -0.3, -0.2 }, Waist = { 10, -35, 0 } },
					w = { 1.1, 2.0, -0.6, 0.6, 0.75, -0.1, 0.5, 0.3, 0.8 },
					feet = L2_SETTLE.feet,
					ease = "Out", markers = { "TrailOff" },
				}),
				key(0.42, L2_SETTLE),
				key(0.81, CARRY),
			},
		},

		-- Finisher: rise overhead, vertical chop through the target into the ground, hold, recover.
		Light3 = {
			Keys = {
				key(0, L2_SETTLE, { ease = "Out" }),
				key(0.2, {
					j = { Root = { 0, -10, 0, 0, -0.15, 0.15 }, Waist = { 15, -10, 0 } },
					w = { 0.3, 2.6, 0.3, 0.1, 0.3, 0.95, 0, 1, 0 },
					feet = { L = { -0.3, 0.15, -0.3, 10 }, R = { 0.4, 0, 0.6, 30 } },
					ease = "In", markers = { "TrailOn" },
				}),
				key(0.3, {
					j = { Root = { 0, 0, 0, 0, -0.4, -0.2 }, Waist = { -10, 0, 0 } },
					w = { 0.2, 2.5, -1.1, 0.05, 0.95, -0.3, 0, 0, -1 },
					feet = { L = { -0.3, 0.3, -0.9, 10 }, R = { 0.4, 0, 0.7, 30 } },
					ease = "Linear",
				}),
				key(0.37, {
					j = { Root = { 0, 5, 0, 0, -0.75, -0.4 }, Waist = { -30, 5, 0 } },
					w = { 0.1, 1.0, -2.0, 0, 0.1, -1, 0, -1, 0 },
					feet = { L = { -0.3, 0, -1.2, 10 }, R = { 0.4, 0, 0.7, 30 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				-- 0.43 (was 0.47): the blade keeps its speed through contact and bites into the ground sooner.
				key(0.43, {
					j = { Root = { 0, 5, 0, 0, -0.9, -0.45 }, Waist = { -35, 5, 0 } },
					w = { 0.0, 0.25, -1.8, 0, -0.55, -0.83, 0, -0.8, 0.55 },
					feet = { L = { -0.3, 0, -1.2, 10 }, R = { 0.4, 0, 0.7, 30 } },
					ease = "InOut", markers = { "TrailOff", "Impact" },
				}),
				key(0.7, {
					j = { Root = { 0, 5, 0, 0, -0.85, -0.4 }, Waist = { -32, 5, 0 } },
					w = { 0.0, 0.3, -1.75, 0, -0.52, -0.85, 0, -0.85, 0.52 },
					feet = { L = { -0.3, 0, -1.2, 10 }, R = { 0.4, 0, 0.7, 30 } },
				}),
				key(1.14, CARRY),
			},
		},

		-- Charge draw: small dip, then haul the blade up behind the head and sink into the back leg.
		ChargeStart = {
			Keys = {
				key(0, CARRY, { ease = "InOut" }),
				key(0.12, CARRY, { j = { Root = { 0, -18, 0, 0, -0.35, 0 }, Waist = { 0, -12, 0 } }, ease = "Out" }),
				key(0.5, CHARGE),
			},
		},
		ChargeHold = {
			Loop = true,
			Keys = {
				key(0, CHARGE),
				key(0.5, CHARGE, {
					j = { Root = { 0, -27, 0, 0, -0.66, 0.28 }, Waist = { 17, -21, 0 } },
					w = { 0.97, 1.12, -0.42, 0.3, 0.42, 0.86, 0, 0.9, -0.44 },
				}),
				key(1.0, CHARGE),
			},
		},
		-- Release: explosive overhead chop with a long lunge step, blade buried in the ground, long recovery.
		Charged = {
			Keys = {
				key(0, CHARGE, { ease = "In", markers = { "TrailOn" } }),
				-- lift off the shoulder: hands rise up and forward on the right, blade upright beside the head
				key(0.13, {
					j = { Root = { 0, -18, 0, 0, -0.55, 0.05 }, Waist = { 2, -15, 0 } },
					w = { 0.8, 2.0, -1.1, 0.25, 0.95, 0.15, 0, 0.15, -0.99 }, reach = 0.6,
					feet = { L = { -0.3, 0.25, -1.0, 10 }, R = { 0.45, 0, 0.6, 40 } },
				}),
				key(0.2, {
					j = { Root = { 0, -5, 0, 0, -0.55, -0.2 }, Waist = { -10, -5, 0 } },
					w = { 0.3, 2.3, -1.8, 0.03, 0.95, -0.3, 0, -0.3, -0.95 }, reach = 0.8,
					feet = { L = { -0.3, 0.4, -1.2, 10 }, R = { 0.45, 0, 0.6, 40 } },
					ease = "Linear",
				}),
				key(0.29, {
					j = { Root = { 0, 0, 0, 0, -0.95, -0.6 }, Waist = { -35, 0, 0 } },
					w = { 0.0, 1.0, -2.3, 0, 0.05, -1, 0, -1, 0 },
					feet = { L = { -0.3, 0, -1.6, 10 }, R = { 0.45, 0, 0.7, 40 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				key(0.4, {
					j = { Root = { 0, 0, 0, 0, -1.05, -0.65 }, Waist = { -42, 0, 0 } },
					w = { 0.05, 0.2, -2.0, 0, -0.6, -0.8, 0, -0.8, 0.6 },
					feet = { L = { -0.3, 0, -1.6, 10 }, R = { 0.45, 0, 0.7, 40 } },
					ease = "InOut", markers = { "TrailOff", "Impact" },
				}),
				key(0.75, {
					j = { Root = { 0, 0, 0, 0, -1.0, -0.6 }, Waist = { -38, 0, 0 } },
					w = { 0.05, 0.25, -1.95, 0, -0.58, -0.81, 0, -0.81, 0.58 },
					feet = { L = { -0.3, 0, -1.6, 10 }, R = { 0.45, 0, 0.7, 40 } },
				}),
				key(1.27, CARRY),
			},
		},

		-- Running attack (no combat move yet; proposed 0.9 s, contact 0.25 s): carries run momentum into a
		-- leaning horizontal sweep, right to left, with a skidding plant on the left foot.
		RunAttack = {
			Keys = {
				key(0, {
					j = { Root = { -14, -10, 0, 0, -0.3, 0 }, Waist = { -6, -10, 0 } },
					w = RUN_CARRY,
					feet = { L = { -0.25, 0.3, 0.6, 10 }, R = { 0.3, 0, -0.9, 10 } },
					ease = "Out",
				}),
				key(0.1, {
					j = { Root = { -18, -35, 0, 0, -0.45, 0 }, Waist = { -5, -30, 0 } },
					w = { 1.3, 1.2, 0.6, 0.75, 0.1, 0.65, -0.65, 0, -0.75 },
					feet = { L = { -0.25, 0.4, -0.6, 10 }, R = { 0.3, 0, 0.2, 20 } },
					ease = "In", markers = { "TrailOn" },
				}),
				key(0.22, {
					j = { Root = { -10, 15, 0, 0, -0.75, -0.4 }, Waist = { -15, 25, 0 } },
					w = { 0.1, 1.0, -1.8, -0.3, -0.05, -0.95, -0.95, 0, 0.3 },
					feet = { L = { -0.3, 0, -1.4, 0 }, R = { 0.35, 0, 0.8, 40 } },
					ease = "Out", markers = { "Contact", "Footstep" },
				}),
				key(0.34, {
					j = { Root = { -5, 35, 0, 0, -0.85, -0.45 }, Waist = { -15, 40, 0 } },
					w = { -1.3, 0.8, -0.6, -0.9, -0.15, -0.3, -0.2, 0, 0.95 },
					feet = { L = { -0.3, 0, -1.4, 0 }, R = { 0.35, 0, 0.8, 40 } },
					ease = "Out", markers = { "TrailOff" },
				}),
				key(0.5, {
					j = { Root = { 0, 30, 0, 0, -0.75, -0.4 }, Waist = { -10, 35, 0 } },
					w = { -1.2, 0.75, -0.65, -0.9, -0.2, -0.3, -0.2, 0, 0.95 },
					feet = { L = { -0.3, 0, -1.4, 0 }, R = { 0.35, 0, 0.8, 40 } },
				}),
				key(0.91, CARRY),
			},
		},

		-- Locomotion, authored at WalkSpeed 16 (0.7 s cycle) and SprintSpeed 25 (0.56 s cycle).
		-- Walk: the idle hold, one-handed, the blade dragging further back with the tip just off the ground; the
		-- hand sways a little with each step and the free arm swings against the legs.
		Walk = {
			Loop = true, Priority = Enum.AnimationPriority.Movement, FreeHand = true, UpperFromIdle = 0, -- legs only in game
			Keys = (function()
				local function walkKey(t, rootY, yaw, sway, arm, feet)
					return {
						t = t,
						j = {
							Root = { -4, yaw, 0, 0, rootY, 0 }, Waist = { 4, -yaw * 0.8, 0 },
							LeftShoulder = { arm, 0, -10 }, LeftElbow = { 22 + math.abs(arm) * 0.3, 0, 0 },
						},
						w = { 0.95, -0.55 + (rootY + 0.22) * 0.5, -0.12 + sway, 0.3, -0.33, 0.9, 0, 0.94, 0.34 },
						feet = feet,
					}
				end
				return {
					walkKey(0, -0.32, -6, 0.06, -24, { L = { -0.2, 0, -0.85, 5 }, R = { 0.3, 0.15, 0.75, 10, -20 } }),
					walkKey(0.175, -0.12, -3, 0, 0, { L = { -0.2, 0, 0.05, 5 }, R = { 0.3, 0.5, -0.15, 10 } }),
					walkKey(0.35, -0.32, 0, -0.06, 24, { L = { -0.2, 0.15, 0.75, 5, -20 }, R = { 0.3, 0, -0.85, 10 } }),
					walkKey(0.525, -0.12, -3, 0, 0, { L = { -0.2, 0.5, -0.15, 5 }, R = { 0.3, 0, 0.05, 10 } }),
					walkKey(0.7, -0.32, -6, 0.06, -24, { L = { -0.2, 0, -0.85, 5 }, R = { 0.3, 0.15, 0.75, 10, -20 } }),
				}
			end)(),
		},
		-- Run: same one-handed hold, the blade trailing almost level behind, dragged by the run; torso pitched into the
		-- sprint, the free arm pumping.
		Run = {
			Loop = true, Priority = Enum.AnimationPriority.Movement, Follow = true, FreeHand = true, UpperFromIdle = 0.6,
			Keys = runCycle(0.12, -0.12, function(side, phase, p)
				local swing = ({ 1, 0.7, 0, -0.6 })[phase] * (if side == "R" then 1 else -1)
				local twist = if side == "R" then 6 else -6
				local bob = ({ -0.05, -0.08, 0.02, 0.05 })[phase]
				return {
					j = {
						Root = { -16, twist, 0, 0, p.y, 0 }, Waist = { 2, -twist * 1.1, 0 },
						LeftShoulder = { 5 + 45 * swing, 0, -12 }, LeftElbow = { 70 - 10 * swing, 0, 0 },
					},
					w = { 1.0, -0.45 + bob, 0.15 - 0.03 * swing, 0.25, -0.22, 0.94, 0, 0.97, 0.23 },
				}
			end),
		},

		-- Dodges (DodgeConfig: 0.32 s dash + 0.18 s recovery). Forward/back pitch, left/right roll.
		DodgeForward = dodge(
			{ push = { -28, 0, 0, 0, -0.75, -0.3 }, air = { -34, 0, 0, 0, -0.85, -0.4 }, plant = { -14, 0, 0, 0, -0.6, -0.2 }, waist = { -12, 0, 0 } },
			{ L = { -0.25, 0, -0.5, 10 }, R = { 0.3, 0.15, 0.9, 20 } },
			{ L = { -0.25, 0.35, -0.9, 10 }, R = { 0.3, 0.55, 0.5, 20 } },
			{ L = { -0.25, 0, -0.9, 10 }, R = { 0.3, 0, 0.6, 20 } }
		),
		DodgeBack = dodge(
			{ push = { 18, 0, 0, 0, -0.65, 0.25 }, air = { 24, 0, 0, 0, -0.7, 0.35 }, plant = { 10, 0, 0, 0, -0.6, 0.2 }, waist = { 8, 0, 0 } },
			{ L = { -0.25, 0.15, -0.9, 10 }, R = { 0.3, 0, 0.3, 20 } },
			{ L = { -0.25, 0.5, -0.4, 10 }, R = { 0.3, 0.3, 0.9, 20 } },
			{ L = { -0.25, 0, -0.4, 10 }, R = { 0.3, 0, 0.9, 20 } }
		),
		DodgeLeft = dodge(
			{ push = { 0, 5, 22, -0.25, -0.65, 0 }, air = { 0, 8, 30, -0.35, -0.75, 0 }, plant = { 0, 4, 14, -0.2, -0.6, 0 }, waist = { 0, 0, 8 } },
			{ L = { -0.6, 0.2, -0.3, 10 }, R = { 0.5, 0, 0.3, 20 } },
			{ L = { -1.0, 0.35, -0.3, 10 }, R = { 0.2, 0.5, 0.3, 20 } },
			{ L = { -0.9, 0, -0.3, 10 }, R = { 0.1, 0, 0.3, 20 } }
		),
		DodgeRight = dodge(
			{ push = { 0, -5, -22, 0.25, -0.65, 0 }, air = { 0, -8, -30, 0.35, -0.75, 0 }, plant = { 0, -4, -14, 0.2, -0.6, 0 }, waist = { 0, 0, -8 } },
			{ L = { -0.5, 0, -0.3, 10 }, R = { 0.7, 0.2, 0.3, 20 } },
			{ L = { -0.1, 0.5, -0.3, 10 }, R = { 1.1, 0.35, 0.3, 20 } },
			{ L = { 0.0, 0, -0.3, 10 }, R = { 1.0, 0, 0.3, 20 } }
		),

		-- Block and parry (logic in 04: state Blocking, Hit info.Blocked / GuardBroken, "Parry" event).
		BlockStart = { Keys = { key(0, REST, { ease = "Out" }), key(0.12, BLOCK) } },
		BlockHold = {
			Loop = true,
			Keys = {
				key(0, BLOCK),
				key(0.6, BLOCK, { j = { Root = { 0, -11, 0, 0, -0.5, 0.1 }, Waist = { 7, 12, 0 } }, w = { 0.75, -0.08, -0.71, -0.68, 0.68, -0.27, 0.68, 0.68, 0 } }),
				key(1.2, BLOCK),
			},
		},
		BlockImpact = {
			Keys = {
				key(0, BLOCK, { ease = "Out" }),
				key(0.06, BLOCK, {
					j = { Root = { 6, -14, 0, 0, -0.6, 0.45 }, Waist = { 14, 15, 0 } },
					w = { 0.75, 0.0, -0.45, -0.66, 0.7, -0.18, 0.7, 0.66, 0 },
					feet = { L = { -0.35, 0, -0.3, 10 }, R = { 0.45, 0, 0.65, 30 } },
					ease = "InOut",
				}),
				key(0.35, BLOCK),
			},
		},
		GuardBreak = {
			Keys = {
				key(0, BLOCK, { ease = "Out" }),
				key(0.12, {
					j = { Root = { 14, 10, 0, 0, -0.35, 0.6 }, Waist = { 22, -12, 0 } },
					w = { 1.1, 2.1, 0.1, 0.45, 0.85, 0.25, 0.85, -0.45, 0 },
					feet = { L = { -0.35, 0, -0.1, 10 }, R = { 0.5, 0, 1.0, 35 } },
					look = { 10, 0 },
				}),
				key(0.55, {
					j = { Root = { 10, 8, 0, 0, -0.5, 0.55 }, Waist = { 15, -10, 0 } },
					w = { 1.0, 1.6, -0.1, 0.4, 0.8, 0.45, 0.85, -0.45, 0 },
					feet = { L = { -0.35, 0, -0.1, 10 }, R = { 0.5, 0, 1.0, 35 } },
				}),
				key(0.9, CARRY),
			},
		},
		Parry = {
			Keys = {
				key(0, BLOCK, { ease = "In" }),
				key(0.07, {
					j = { Root = { 0, -25, 0, 0, -0.5, -0.1 }, Waist = { 0, -20, 0 } },
					w = { 0.95, 1.8, -1.2, 0.5, 0.85, -0.2, 0.8, -0.4, 0 },
					feet = { L = { -0.35, 0, -0.7, 10 }, R = { 0.45, 0, 0.5, 30 } },
					ease = "Out", markers = { "Contact" },
				}),
				key(0.2, {
					j = { Root = { 0, -28, 0, 0, -0.5, -0.1 }, Waist = { 2, -22, 0 } },
					w = { 1.0, 1.9, -1.1, 0.5, 0.86, -0.1, 0.8, -0.4, 0 },
					feet = { L = { -0.35, 0, -0.7, 10 }, R = { 0.45, 0, 0.5, 30 } },
				}),
				key(0.45, BLOCK),
			},
		},
	},
}

-- ===== Polished clips (baked: spline timing, hips-lead overlap, springs on wrist/head) =====
-- Keys are extremes and breakdowns, not poses to tween between: anticipation keys are marked stop (the body
-- settles into them), swing breakdowns carry velocity through contact, follow-through overshoots then rebounds.
local GS_BAKE = {
	Lead = { Root = 0.045, Waist = 0.022, Neck = -0.01, Weapon = 0.013 }, -- Weapon lead cancels the spring's lag at contact
	Springs = { Neck = { 4, 0.6 } },
	WeaponSpring = { 12, 0.5 }, -- the blade drags behind the hands and overshoots when they stop
}

-- Light1: snap the blade off the shoulder into a high-right coil while the weight rocks onto the back foot,
-- then hips drive forward, the left foot steps in, and the blade whips down-left through the target.
lib.Clips.Light1 = {
	Bake = GS_BAKE,
	Keys = {
		key(0, CARRY),
		key(0.12, {
			j = { Root = { 0, -38, 0, 0.1, -0.38, 0.15 }, Waist = { 6, -28, -4 } },
			w = { 1.15, 1.95, 0.45, 0.45, 0.6, 0.65, 0.65, 0.1, -0.55 },
			feet = { L = { -0.25, 0.08, -0.5, 15 }, R = { 0.35, 0, 0.5, 35 } },
			stop = true,
		}),
		key(0.175, {
			j = { Root = { 0, -18, 0, 0.05, -0.42, 0 }, Waist = { 0, -24, 0 } },
			w = { 1.05, 2.15, -0.35, 0.35, 0.9, -0.25, -0.3, 0.25, -0.92 },
			feet = { L = { -0.25, 0.3, -0.8, 12 }, R = { 0.35, 0, 0.5, 35 } },
			markers = { "TrailOn" },
		}),
		key(0.205, {
			j = { Root = { 0, -2, 0, 0, -0.48, -0.12 }, Waist = { -6, 0, 0 } },
			w = { 0.65, 1.55, -1.3, 0.25, 0.2, -0.95, -0.6, -0.75, -0.05 },
			feet = { L = { -0.25, 0.1, -0.95, 10 }, R = { 0.35, 0, 0.5, 35 } },
		}),
		key(0.23, {
			j = { Root = { 0, 12, 0, -0.05, -0.5, -0.25 }, Waist = { -12, 20, 0 } },
			w = { 0.05, 0.85, -1.65, -0.35, -0.1, -0.93, -0.6, -0.8, 0.15 },
			feet = { L = { -0.25, 0, -1.0, 10 }, R = { 0.35, 0, 0.5, 35 } },
			markers = { "Contact", "Footstep" },
		}),
		key(0.31, {
			j = { Root = { 0, 28, 0, -0.1, -0.58, -0.32 }, Waist = { -16, 36, 0 } },
			w = { -1.1, 0.15, -0.8, -0.6, -0.5, -0.62, -0.5, -0.35, 0.8 },
			feet = { L = { -0.25, 0, -1.0, 10 }, R = { 0.35, 0.05, 0.45, 45 } },
			markers = { "TrailOff" },
		}),
		key(0.44, L1_SETTLE, { stop = true }),
		key(0.62, {
			j = { Root = { 0, 0, 0, 0, -0.35, -0.1 }, Waist = { 0, 0, 0 } },
			w = { 0.3, 1.3, -0.9, 0.25, 0.9, -0.3, 0.3, 0.25, 0.92 },
			feet = { L = { -0.25, 0.12, -0.75, 12 }, R = { 0.35, 0, 0.5, 32 } },
		}),
		key(0.81, CARRY),
	},
}

-- Heavy (released early, from the early draw): keep hauling the blade behind the head while rising tall and
-- arching back, hang for a beat, then hips lunge forward and the whole body folds the blade down through the
-- target. Overshoots toward the ground, rebounds, and the weight is heaved back onto the shoulder.
lib.Clips.Heavy = {
	Bake = GS_BAKE,
	Keys = {
		key(0, {
			j = { Root = { 0, -22, 0, 0, -0.4, 0.15 }, Waist = { 10, -15, 0 } },
			w = { 0.9, 0.95, -0.5, 0.3, 0.5, 0.81, 0, 0.85, -0.52 },
			feet = { L = { -0.3, 0, -0.6, 15 }, R = { 0.4, 0, 0.6, 35 } },
		}),
		key(0.36, {
			j = { Root = { 8, -42, 0, 0.1, -0.15, 0.3 }, Waist = { 14, -30, 0 } },
			w = { 1.0, 1.35, -0.3, 0.25, 0.3, 0.92, 0, 0.95, -0.31 },
			feet = { L = { -0.28, 0.12, -0.6, 15 }, R = { 0.4, 0, 0.65, 40 } },
			stop = true,
		}),
		key(0.43, {
			j = { Root = { 9, -45, 0, 0.12, -0.12, 0.33 }, Waist = { 16, -33, 0 } },
			w = { 1.02, 1.4, -0.28, 0.25, 0.25, 0.93, 0, 0.96, -0.26 },
			feet = { L = { -0.28, 0.14, -0.6, 15 }, R = { 0.4, 0, 0.65, 40 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.48, {
			j = { Root = { -4, -20, 0, 0.05, -0.4, -0.15 }, Waist = { 4, -22, 0 } },
			w = { 0.5, 2.4, -1.0, 0.1, 0.95, 0.2, 0, 0.2, -0.98 },
			feet = { L = { -0.25, 0.35, -1.05, 12 }, R = { 0.4, 0, 0.65, 40 } },
		}),
		key(0.505, {
			j = { Root = { -6, -2, 0, 0, -0.65, -0.35 }, Waist = { -14, -5, 0 } },
			w = { 0.25, 2.0, -1.8, 0.05, 0.55, -0.83, 0, -0.83, -0.55 },
			feet = { L = { -0.25, 0.1, -1.35, 10 }, R = { 0.4, 0, 0.62, 40 } },
		}),
		key(0.52, {
			j = { Root = { -4, 12, 0, -0.05, -0.82, -0.5 }, Waist = { -28, 15, 0 } },
			w = { 0.05, 0.95, -2.15, -0.15, -0.25, -0.95, 0, -0.97, 0.25 },
			feet = { L = { -0.25, 0, -1.4, 10 }, R = { 0.4, 0, 0.6, 40 } },
			markers = { "Contact", "Footstep" },
		}),
		key(0.64, {
			j = { Root = { -2, 24, 0, -0.1, -0.98, -0.55 }, Waist = { -36, 28, 0 } },
			w = { -0.75, 0.2, -1.45, -0.45, -0.65, -0.6, -0.3, -0.55, 0.75 },
			feet = { L = { -0.25, 0, -1.4, 10 }, R = { 0.4, 0.05, 0.55, 50 } },
			markers = { "TrailOff" },
		}),
		key(0.76, {
			j = { Root = { 0, 22, 0, -0.08, -0.9, -0.5 }, Waist = { -30, 26, 0 } },
			w = { -0.7, 0.4, -1.4, -0.45, -0.5, -0.72, -0.3, -0.6, 0.6 },
			feet = { L = { -0.25, 0, -1.4, 10 }, R = { 0.4, 0, 0.55, 50 } },
			stop = true,
		}),
		key(1.0, {
			j = { Root = { 0, 18, 0, -0.05, -0.82, -0.45 }, Waist = { -26, 22, 0 } },
			w = { -0.65, 0.45, -1.35, -0.45, -0.5, -0.72, -0.3, -0.6, 0.6 },
			feet = { L = { -0.25, 0, -1.4, 10 }, R = { 0.4, 0, 0.55, 50 } },
			stop = true,
		}),
		key(1.18, {
			j = { Root = { 0, -5, 0, 0, -0.5, -0.15 }, Waist = { -5, 0, 0 } },
			w = { 0.3, 1.4, -0.9, 0.25, 0.9, -0.3, 0.3, 0.25, 0.92 },
			feet = { L = { -0.25, 0.15, -0.9, 15 }, R = { 0.38, 0, 0.5, 35 } },
		}),
		key(1.37, CARRY),
	},
}

-- Ground Slam (reworked for Christian, 2026-11-30): dip and swing the trailing blade further back, then rise onto
-- the toes hauling it up on straight arms until it hangs level behind the head, whip it over the top in a big
-- vertical arc, and drive it out in front on fully extended arms so the blade lands nearly flat, tip in the ground
-- far ahead. The hips keep sinking after impact, hold, then the blade is levered out and swung back down to the rest.
lib.Clips.GroundSlam = {
	Bake = GS_BAKE,
	Keys = {
		key(0, CARRY),
		key(0.08, {
			j = { Root = { 8, -10, 0, 0, -0.7, 0.15 }, Waist = { 12, -8, 0 } },
			w = { 0.95, -0.1, 0.5, 0.25, -0.35, 0.9, 0.05, 0.93, 0.35 }, reach = 0.6,
			feet = { L = { -0.35, 0, -0.5, 10 }, R = { 0.45, 0, 0.5, 30 } },
			stop = true,
		}),
		key(0.17, {
			j = { Root = { 14, -4, 0, 0, 0.2, 0.15 }, Waist = { 20, -4, 0 } },
			w = { 0.25, 3.1, 0.6, 0.03, 0.05, 1, 0, 1, -0.05 },
			feet = { L = { -0.35, 0.3, -0.6, 10 }, R = { 0.45, 0.25, 0.45, 30 } },
			stop = true, reach = 0.8, markers = { "TrailOn" },
		}),
		key(0.235, {
			j = { Root = { -4, -2, 0, 0, -0.4, -0.25 }, Waist = { -12, -2, 0 } },
			w = { 0.15, 2.3, -1.7, 0, 0.95, -0.3, 0, -0.3, -0.95 },
			feet = { L = { -0.35, 0.12, -1.0, 10 }, R = { 0.45, 0.05, 0.5, 30 } },
			reach = 1,
		}),
		key(0.28, {
			j = { Root = { -6, 0, 0, 0, -1.0, -0.5 }, Waist = { -30, 0, 0 } },
			w = { 0.05, -0.35, -2.75, 0, -0.41, -0.91, 0, -0.91, 0.41 },
			feet = { L = { -0.35, 0, -1.1, 10 }, R = { 0.45, 0, 0.55, 30 } },
			reach = 1, markers = { "Contact", "Impact", "TrailOff", "Footstep" },
		}),
		key(0.36, {
			j = { Root = { -7, 0, 0, 0, -1.15, -0.55 }, Waist = { -34, 0, 0 } },
			w = { 0.05, -0.45, -2.7, 0, -0.43, -0.9, 0, -0.9, 0.43 },
			feet = { L = { -0.35, 0, -1.1, 10 }, R = { 0.45, 0, 0.55, 30 } },
			reach = 1, stop = true,
		}),
		key(0.72, {
			j = { Root = { -5, 0, 0, 0, -1.0, -0.5 }, Waist = { -30, 0, 0 } },
			w = { 0.05, -0.38, -2.72, 0, -0.42, -0.91, 0, -0.91, 0.42 },
			feet = { L = { -0.35, 0, -1.1, 10 }, R = { 0.45, 0, 0.55, 30 } },
			reach = 1, stop = true,
		}),
		key(0.95, {
			j = { Root = { 0, -8, 0, 0, -0.6, -0.2 }, Waist = { -10, -5, 0 } },
			w = { 0.4, 0.9, -1.5, 0.15, 0.6, -0.78, 0, 0.79, 0.6 },
			feet = { L = { -0.3, 0.15, -0.7, 12 }, R = { 0.45, 0, 0.5, 30 } },
		}),
		key(1.06, {
			j = { Root = { 0, -10, 0, 0, -0.35, 0 }, Waist = { 0, -6, 0 } },
			w = { 0.85, 0.15, -0.8, 0.3, -0.95, 0, 0, 0, 1 },
			feet = { L = { -0.28, 0, -0.45, 12 }, R = { 0.4, 0, 0.4, 28 } },
		}),
		key(1.24, CARRY),
	},
}

-- Spin (04: W0.3 A0.3 R0.6). The code turns the root a full 360 degrees clockwise through Active, so the clip
-- has no root yaw there: it coils left, throws the blade out flat to the left-front (it leads as the body turns
-- right), holds it extended and leaning away from its pull, then the weight drags it down to the right and the
-- blade is heaved back onto the shoulder.
lib.Clips.Spin = {
	Bake = GS_BAKE,
	Keys = {
		key(0, CARRY),
		key(0.13, {
			j = { Root = { 0, 18, 0, 0, -0.45, 0 }, Waist = { 2, 25, 0 } },
			w = { -0.2, 1.3, -0.6, -0.45, 0.85, 0.2, -0.6, -0.1, -0.8 },
			feet = { L = { -0.45, 0, -0.45, 10 }, R = { 0.5, 0, 0.55, 30 } },
		}),
		key(0.24, {
			j = { Root = { 0, 40, 0, -0.1, -0.62, 0.1 }, Waist = { 5, 40, 0 } },
			w = { -1.2, 0.6, 0.5, -0.7, 0.05, 0.7, -0.7, 0, -0.7 },
			feet = { L = { -0.45, 0, -0.5, 10 }, R = { 0.5, 0, 0.6, 30 } },
			stop = true, markers = { "TrailOn" },
		}),
		key(0.3, {
			j = { Root = { 0, 15, -4, 0, -0.55, -0.05 }, Waist = { -3, 20, -6 } },
			w = { -1.4, 1.0, -0.8, -0.9, 0.05, -0.4, 0.4, 0, -0.9 },
			feet = { L = { -0.45, 0, -0.5, 10 }, R = { 0.5, 0, 0.6, 30 } },
			markers = { "Contact" },
		}),
		key(0.45, {
			j = { Root = { 0, 10, -8, 0, -0.6, 0 }, Waist = { -2, 15, -8 } },
			w = { -1.5, 1.05, -0.6, -0.95, 0.05, -0.3, 0.3, 0, -0.95 },
			feet = { L = { -0.45, 0, -0.5, 10 }, R = { 0.5, 0, 0.6, 30 } },
		}),
		key(0.6, {
			j = { Root = { 0, 8, -7, 0, -0.62, 0 }, Waist = { -4, 12, -6 } },
			w = { -1.45, 0.9, -0.7, -0.93, -0.05, -0.35, 0.35, 0, -0.93 },
			feet = { L = { -0.45, 0, -0.5, 10 }, R = { 0.5, 0, 0.6, 30 } },
			markers = { "TrailOff" },
		}),
		key(0.76, {
			j = { Root = { 0, -15, 0, 0, -0.72, -0.15 }, Waist = { -15, -20, 0 } },
			w = { 0.2, 0.5, -1.6, 0.3, -0.3, -0.9, 0.9, 0, 0.3 },
			feet = { L = { -0.45, 0, -0.5, 10 }, R = { 0.6, 0, 0.2, 40 } },
			markers = { "Footstep" },
		}),
		key(0.92, {
			j = { Root = { 0, -20, 0, 0, -0.78, -0.1 }, Waist = { -18, -22, 0 } },
			w = { 0.7, 0.35, -1.2, 0.5, -0.6, -0.6, 0.6, 0.2, 0.75 },
			feet = { L = { -0.45, 0, -0.5, 10 }, R = { 0.6, 0, 0.2, 40 } },
			stop = true,
		}),
		key(1.2, CARRY),
	},
}

-- ===== Variation =====
-- Light1Chain: Light1 when a new combo starts out of Light3's buried follow-through (input lands around Light3's
-- ComboAt, with the blade still in the ground). Rather than hauling it back to the shoulder first, the blade is
-- ripped up out of the ground in front (false edge leading) to an apex over the right shoulder and chopped
-- straight back down: a figure-8 against Light3's chop. From the apex on it is Light1 (same Contact), but the
-- feet stay in Light3's wide stance: the hips drive it, no step.
do
	local plant = lib.Clips.Light3.Keys[6] -- the held, blade-in-the-ground pose
	local feet = plant.feet
	local keys = {
		key(0, plant),
		key(0.06, {
			j = { Root = { 0, -10, 0, 0.05, -0.6, -0.2 }, Waist = { -10, -12, 0 } },
			w = { 0.4, 1.0, -1.4, 0.15, 0.2, -0.97, 0, -0.98, -0.2 },
			feet = feet,
		}),
		key(0.09, {
			j = { Root = { 0, -20, 0, 0.06, -0.5, -0.05 }, Waist = { -3, -20, -1 } },
			w = { 0.7, 1.6, -0.9, 0.25, 0.78, -0.57, 0, -0.59, -0.8 },
			feet = feet,
		}),
		key(0.12, {
			j = { Root = { 0, -30, 0, 0.08, -0.4, 0.12 }, Waist = { 4, -26, -3 } },
			w = { 0.9, 2.0, -0.2, 0.35, 0.93, 0.1, 0.1, 0.1, -0.99 },
			feet = feet, stop = true,
		}),
	}
	for i = 3, #lib.Clips.Light1.Keys - 1 do
		table.insert(keys, merge(lib.Clips.Light1.Keys[i], { feet = feet }))
	end
	table.insert(keys, lib.Clips.Light1.Keys[#lib.Clips.Light1.Keys]) -- recover to the carry (feet reset there)
	lib.Clips.Light1Chain = { Bake = GS_BAKE, Keys = keys }
end

-- Idle fidget 1, shoulder roll: with the tip resting, the free shoulder rolls back and round, the head turns
-- with it, then the hilt lifts a touch and the tip taps back down.
local function rest(t, extra) return key(t, REST, extra) end
local function restW(y) return { 0.9, y + 0.05, -0.3, 0.35, -0.37, 0.86, 0, 0.92, 0.39 } end
lib.Clips.IdleFidget1 = {
	Bake = GS_BAKE, Priority = Enum.AnimationPriority.Movement, FreeHand = true,
	Keys = {
		rest(0),
		rest(0.45, { j = { Root = { 0, -12, 0, 0, -0.18, 0 }, Waist = { 4, -6, 8 }, LeftShoulder = { -20, 0, -20 }, LeftElbow = { 25, 0, 0 } }, w = restW(-0.47), look = { -8, 25 }, stop = true }),
		rest(0.9, { j = { Root = { 0, -12, 0, 0, -0.2, 0 }, Waist = { 8, -6, -6 }, LeftShoulder = { 10, 0, -14 }, LeftElbow = { 30, 0, 0 } }, w = restW(-0.45), look = { 5, -15 } }),
		rest(1.25, { j = { Root = { 0, -12, 0, 0, -0.22, 0 }, Waist = { 4, -6, 0 }, LeftShoulder = { -4, 0, -11 }, LeftElbow = { 20, 0, 0 } }, w = restW(-0.6), stop = true }),
		rest(1.4, { w = restW(-0.53) }),
		rest(2.1),
	},
}

-- Idle fidget 2, heft: dip, then lever the trailing blade up behind and onto the right shoulder one-handed, let it
-- settle and roll the shoulder under the weight, then lower it back down behind to rest the tip on the ground.
lib.Clips.IdleFidget2 = {
	Bake = GS_BAKE, Priority = Enum.AnimationPriority.Movement, FreeHand = true,
	Keys = {
		rest(0),
		rest(0.3, { j = { Root = { 0, -16, 0, 0, -0.3, 0 }, Waist = { 6, -10, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = { 0.95, -0.6, -0.2, 0.35, -0.45, 0.82, 0, 0.87, 0.48 }, stop = true }),
		rest(0.6, { j = { Root = { 0, -20, 0, 0, -0.12, 0 }, Waist = { -2, -15, 0 }, LeftShoulder = { -12, 0, -14 }, LeftElbow = { 20, 0, 0 } }, w = { 1.0, 0.3, -0.5, 0.3, 0.2, 0.93, 0, 0.97, -0.22 } }),
		rest(0.85, { j = { Root = { 0, -18, 0, 0, -0.26, 0 }, Waist = { 4, -12, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = { 0.8, 0.6, -0.55, 0.2, 0.7, 0.68, 0.1, 0.77, -0.64 }, look = { 0, -15 }, stop = true }),
		rest(1.0, { j = { Root = { 0, -18, 0, 0, -0.27, 0 }, Waist = { 4, -12, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = { 0.8, 0.66, -0.55, 0.2, 0.7, 0.68, 0.1, 0.77, -0.64 }, look = { 0, -10 } }),
		rest(1.6, { j = { Root = { 0, -18, 0, 0, -0.26, 0 }, Waist = { 6, -12, 6 }, LeftShoulder = { -15, 0, -18 }, LeftElbow = { 25, 0, 0 } }, w = { 0.8, 0.64, -0.55, 0.2, 0.7, 0.68, 0.1, 0.77, -0.64 }, look = { 5, 20 } }),
		rest(2.1, { j = { Root = { 0, -18, 0, 0, -0.26, 0 }, Waist = { 4, -12, -3 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = { 0.8, 0.63, -0.55, 0.2, 0.7, 0.68, 0.1, 0.77, -0.64 } }),
		rest(2.35, { j = { Root = { 0, -18, 0, 0, -0.2, 0 }, Waist = { 2, -12, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = { 0.82, 0.75, -0.6, 0.2, 0.75, 0.63, 0.1, 0.72, -0.69 }, stop = true }),
		rest(2.65, { j = { Root = { 0, -14, 0, 0, -0.24, 0 }, Waist = { 0, -8, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = { 0.95, 0.1, -0.4, 0.3, 0.05, 0.95, 0.1, 1, -0.05 } }),
		rest(2.95, { j = { Root = { 0, -12, 0, 0, -0.22, 0 }, Waist = { 4, -6, 0 }, LeftShoulder = { -6, 0, -10 }, LeftElbow = { 18, 0, 0 } }, w = restW(-0.6), stop = true }),
		rest(3.1, { w = restW(-0.53) }),
		rest(3.5),
	},
}
-- ===== Air (Christian, 2026-12-01: jump animations for the weapons) =====
-- Jump: the legs snap straight off the ground (toes pointed), then the lead knee tucks up; it ends on Fall's first
-- pose so the hand-off is seamless. Fall: loose tuck, legs drifting. Land: knees absorb the drop (hips and legs only,
-- UpperFromIdle). The blade stays in the one-handed rest grip, the free arm out for balance.
do
	local AIR_J = { Root = { -6, -12, 0, 0, 0.05, 0 }, Waist = { 4, -6, 0 }, LeftShoulder = { 30, 0, -45 }, LeftElbow = { 25, 0, 0 } }
	local function air(t, j, feet, extra)
		return key(t, REST, merge({ j = merge(AIR_J, j or {}), feet = feet }, extra or {}))
	end
	local FALL_A = { L = { -0.25, 0.85, -0.4, 12, 5 }, R = { 0.35, 0.45, 0.35, 28, -20 } }
	local FALL_B = { L = { -0.25, 0.7, -0.3, 12, 0 }, R = { 0.35, 0.55, 0.25, 28, -15 } }
	lib.Clips.Jump = {
		Priority = Enum.AnimationPriority.Movement, FreeHand = true,
		Keys = {
			air(0, { Root = { -8, -12, 0, 0, 0.1, 0 }, LeftShoulder = { 45, 0, -35 } }, { L = { -0.25, 0, -0.1, 12, -35 }, R = { 0.35, 0.05, 0.3, 28, -40 } }, { ease = "Out" }),
			air(0.14, { Root = { -5, -12, 0, 0, 0.08, 0 }, LeftShoulder = { 35, 0, -45 } }, { L = { -0.25, 0.7, -0.5, 12, 10 }, R = { 0.35, 0.3, 0.4, 28, -30 } }),
			air(0.35, { Root = { -3, -12, 0, 0, 0.05, 0 } }, FALL_A),
		},
	}
	lib.Clips.Fall = {
		Loop = true, Priority = Enum.AnimationPriority.Movement, FreeHand = true,
		Keys = {
			air(0, { Root = { -3, -12, 0, 0, 0.05, 0 } }, FALL_A),
			air(0.45, { Root = { -5, -12, 0, 0, 0.0, 0 }, LeftShoulder = { 25, 0, -50 } }, FALL_B),
			air(0.9, { Root = { -3, -12, 0, 0, 0.05, 0 } }, FALL_A),
		},
	}
	lib.Clips.Land = {
		Priority = Enum.AnimationPriority.Action, FreeHand = true, UpperFromIdle = 0,
		Keys = {
			key(0, REST, { j = merge(REST.j, { Root = { -12, -12, 0, 0, -0.7, -0.1 }, Waist = { 8, -6, 0 } }), ease = "Out" }),
			key(0.08, REST, { j = merge(REST.j, { Root = { -15, -12, 0, 0, -0.85, -0.12 }, Waist = { 10, -6, 0 } }), ease = "InOut" }),
			key(0.35, REST),
		},
	}
end

-- ===== Double-jump flips + back handspring (Christian, 2026-12-01) =====
-- key.spin (Builder bake): whole-body somersault about the hips, + = backward. FlipBack/FlipFront: tucked flip on
-- the air jump (MovementController plays them): legs snap straight on the kick, knees to the chest through the turn,
-- open at 360 and finish on Fall's first pose. BackHandspring: the backward dodge (0.32 s dash + 0.18 s recovery):
-- sit back and throw the free arm overhead, arch over onto the left hand at 180, snap the legs down to land at
-- 0.32, absorb and settle into the rest hold. The blade stays in the right hand throughout.
do
	local FALL_A = { L = { -0.25, 0.85, -0.4, 12, 5 }, R = { 0.35, 0.45, 0.35, 28, -20 } }
	local TUCK = { L = { -0.25, 1.35, -0.75, 12, 20 }, R = { 0.35, 1.25, -0.6, 28, 20 } }
	local function k(t, spin, root, waist, ls, le, feet, extra)
		return key(t, REST, merge({ j = { Root = root, Waist = waist, LeftShoulder = ls, LeftElbow = le }, feet = feet, spin = spin }, extra or {}))
	end
	local function flip(s)
		return {
			Priority = Enum.AnimationPriority.Action2, FreeHand = true,
			Keys = {
				k(0, 0, { 6 * s, -12, 0, 0, 0.1, 0 }, { 6 * s, -6, 0 }, { 150, 0, -20 }, { 15, 0, 0 }, { L = { -0.25, 0, 0.05, 12, -35 }, R = { 0.35, 0.05, 0.2, 28, -40 } }, { ease = "Out" }),
				k(0.08, 45 * s, { -10, -12, 0, 0, 0.1, 0 }, { -8, -6, 0 }, { 70, 0, -25 }, { 60, 0, 0 }, { L = { -0.25, 0.9, -0.55, 12, 10 }, R = { 0.35, 0.75, -0.4, 28, 0 } }),
				k(0.2, 180 * s, { -16, -12, 0, 0, 0.1, 0 }, { -14, -6, 0 }, { 60, 0, -20 }, { 75, 0, 0 }, TUCK),
				k(0.32, 300 * s, { -14, -12, 0, 0, 0.1, 0 }, { -12, -6, 0 }, { 60, 0, -20 }, { 75, 0, 0 }, TUCK),
				k(0.42, 360 * s, { -5, -12, 0, 0, 0.05, 0 }, { 2, -6, 0 }, { 35, 0, -45 }, { 25, 0, 0 }, { L = { -0.25, 0.6, -0.3, 12, 0 }, R = { 0.35, 0.4, 0.3, 28, -15 } }),
				k(0.55, 360 * s, { -3, -12, 0, 0, 0.05, 0 }, { 4, -6, 0 }, { 30, 0, -45 }, { 25, 0, 0 }, FALL_A),
			},
		}
	end
	lib.Clips.FlipBack = flip(1)
	lib.Clips.FlipFront = flip(-1)
	lib.Clips.BackHandspring = {
		Priority = Enum.AnimationPriority.Action3, FreeHand = true,
		Keys = {
			k(0, 0, { 8, -12, 0, 0, -0.55, 0.35 }, { 6, -6, 0 }, { 120, 0, -15 }, { 20, 0, 0 }, { L = { -0.2, 0, 0, 0 }, R = { 0.2, 0, 0, 0 } }, { ease = "Out" }),
			k(0.07, 60, { 14, -12, 0, 0, 0.6, 0 }, { 22, -6, 0 }, { 172, 0, -8 }, { 5, 0, 0 }, { L = { -0.2, 0.7, 0.1, 0, -30 }, R = { 0.2, 0.7, 0.1, 0, -30 } }),
			k(0.16, 180, { 10, -12, 0, 0, 3.0, 0 }, { 24, -6, 0 }, { 178, 0, -6 }, { 0, 0, 0 }, { L = { -0.2, 3.1, 0.1, 0, -30 }, R = { 0.2, 3.1, 0.1, 0, -30 } }),
			k(0.24, 285, { -6, -12, 0, 0, 1.6, 0 }, { -14, -6, 0 }, { 150, 0, -15 }, { 15, 0, 0 }, { L = { -0.2, 2.0, -0.55, 0, 0 }, R = { 0.2, 2.0, -0.55, 0, 0 } }),
			k(0.32, 360, { -14, -12, 0, 0, -0.7, -0.1 }, { 10, -6, 0 }, { 60, 0, -30 }, { 40, 0, 0 }, REST.feet, { markers = { "Footstep" } }),
			key(0.5, REST, { spin = 360 }),
		},
	}
end

-- ===== Parry recoil (04, 2026-12-01): plays on the attacker whose swing was parried (Staggered 1.1 s) =====
-- From an extended swing, the blade and both arms are thrown up and back off the clash (peak 0.07, held a beat),
-- the chest knocked back with the head; the lead foot staggers back a step, then the body gathers and settles
-- into the rest hold by about 1.1 s.
lib.Clips.Recoil = {
	Priority = Enum.AnimationPriority.Action3,
	Keys = {
		key(0, CARRY, { j = { Root = { 0, -30, 0, 0, -0.4, -0.1 }, Waist = { 0, 20, 0 } }, w = { 0.1, 0.9, -1.7, -0.3, 0.25, -0.92, 0, -1, 0 }, feet = { L = { -0.25, 0, -0.9, 10 }, R = { 0.35, 0, 0.5, 30 } }, ease = "Out" }),
		key(0.07, CARRY, { j = { Root = { 14, -15, 0, 0, -0.3, 0.45 }, Waist = { 22, -12, 0 } }, w = { 0.95, 2.1, 0.05, 0.4, 0.8, 0.45, 0.85, -0.45, 0 }, feet = { L = { -0.25, 0, -0.9, 10 }, R = { 0.35, 0, 0.5, 30 } }, look = { 14, 0 }, stop = true }),
		key(0.2, CARRY, { j = { Root = { 15, -12, 0, 0, -0.35, 0.55 }, Waist = { 20, -10, 0 } }, w = { 1.0, 2.0, 0.15, 0.42, 0.78, 0.47, 0.85, -0.45, 0 }, feet = { L = { -0.25, 0.4, -0.3, 10 }, R = { 0.35, 0, 0.5, 30 } }, look = { 10, 0 } }),
		key(0.36, CARRY, { j = { Root = { 10, -15, 0, 0, -0.5, 0.45 }, Waist = { 14, -10, 0 } }, w = { 0.95, 1.5, 0.1, 0.4, 0.7, 0.6, 0.85, -0.45, 0 }, feet = { L = { -0.25, 0, 0.55, 10 }, R = { 0.35, 0, 0.5, 30 } }, markers = { "Footstep" } }),
		key(0.6, CARRY, { j = { Root = { 4, -14, 0, 0, -0.35, 0.2 }, Waist = { 6, -8, 0 } }, w = { 0.95, 0.6, -0.2, 0.35, 0.1, 0.93, 0, 0.95, -0.1 }, feet = { L = { -0.25, 0.25, 0.0, 12 }, R = { 0.35, 0, 0.45, 30 } } }),
		key(0.85, CARRY),
		key(1.1, CARRY),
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
-- Recoveries into the rest: when the blade arrives from in front (more than a right angle away from the trailing
-- hold), it swings down past the right leg like a pendulum on the way back instead of being interpolated through
-- the middle; this also keeps the sword arm from ending twisted round against the idle's (the crossfade swung it).
local DROP = { j = { Root = { 0, -10, 0, 0, -0.35, 0 }, Waist = { 0, -6, 0 } }, w = { 0.85, 0.15, -0.8, 0.3, -0.95, 0, 0, 0, 1 } }
local function addDrop(name)
	local keys = lib.Clips[name].Keys
	local last, prev = keys[#keys], keys[#keys - 1]
	local u = Vector3.new(prev.w[4], prev.w[5], prev.w[6]).Unit
	if #prev.w == 9 and u:Dot(Vector3.new(REST.w[4], REST.w[5], REST.w[6]).Unit) < 0 then
		table.insert(keys, #keys, merge(DROP, { t = prev.t + (last.t - prev.t) * 0.5, feet = prev.feet }))
	end
end
-- (Light1 has too short a recovery for the extra swing; it returns directly.)
for _, name in { "Light3", "Heavy", "Charged", "RunAttack", "Spin" } do addDrop(name) end

throwArms({ "Light1", "Light2", "Light3", "Heavy", "Charged", "Spin", "RunAttack", "Light1Chain" })

return lib
