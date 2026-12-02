-- ProceduralMotion
-- Pure math for the code-driven animation of our part-built rigs. It never
-- touches the game world: it takes numbers (speed, time) and returns poses.
-- The client's RigAnimationController feeds it and applies the result.
--
-- How a rig is described (set on the models in ServerStorage):
--   Model attribute MotionStyle = "Graze" | "Peck" | "Upright"
--   Motor6D or Bone attribute JointRole = "Body" | "Neck" | "Leg" | "Knee"
--   | "Tail" | "Arm" | "Aim" | "Whole" ("Aim" = the farmer's right arm holding
--   the blaster up in front, with a small sway while walking) (Bones: skinned meshes with a skeleton,
--   stage 11 - "Knee" bends the lower leg while the leg swings forward,
--   "Tail" wags)
--   ("Whole" = a model made of ONE mesh, e.g. from Tripo: the whole animal
--   bounces and waddles while walking and tips forward to graze, using the
--   same head timing as the MotionStyle)
--   Motor6D attribute GaitPhase = 0 or 0.5 (legs/arms with 0.5 move in
--   the opposite half of the step cycle)
-- Any future model (real meshes) only needs the same attributes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Settings = Config.Animation
local TWO_PI = 2 * math.pi

local ProceduralMotion = {}

-- Creates the per-rig animation state. `seed` makes each rig move a little
-- differently, so a herd does not graze in perfect sync.
function ProceduralMotion.NewState(seed)
	local random = Random.new(seed)
	return {
		Random = random,
		Cycle = random:NextNumber(), -- position in the step cycle, 0..1
		WalkBlend = 0, -- 0 = standing, 1 = walking at full strength
		Time = random:NextNumber() * 10, -- own clock, offset per rig
		HeadDown = false, -- is the head currently lowered to graze/peck?
		HeadTimer = random:NextNumber() * 2, -- seconds until the head toggles
		HeadPitch = 0, -- current head angle in degrees (negative = down)
	}
end

local function moveToward(current, target, rate, dt)
	local alpha = math.min(1, rate * dt)
	return current + (target - current) * alpha
end

-- Advances the state by dt seconds.
--   style      the rig's MotionStyle name
--   speed      horizontal speed in studs per second
--   hipHeight  Humanoid.HipHeight, used to scale the stride length
function ProceduralMotion.Step(state, style, speed, hipHeight, dt)
	local styleSettings = Settings.Styles[style] or Settings.Styles.Upright
	state.Time += dt

	-- Walk/idle mix follows the speed smoothly.
	local targetBlend = math.clamp(speed / Settings.WalkBlendFullSpeed, 0, 1)
	state.WalkBlend = moveToward(state.WalkBlend, targetBlend, Settings.BlendRate, dt)

	-- Step cycle: longer legs take longer strides.
	local strideLength = math.max(hipHeight, 0.1) * Settings.StrideLengthPerHipHeight
	local cyclesPerSecond = math.min(speed / strideLength, Settings.MaxStepCyclesPerSecond)
	state.Cycle = (state.Cycle + cyclesPerSecond * dt) % 1

	-- Head: walking keeps it up; standing toggles between down and up.
	local isWalking = state.WalkBlend > 0.3
	if isWalking or styleSettings.HeadDownDegrees == 0 then
		state.HeadDown = false
		state.HeadTimer = state.Random:NextNumber(styleSettings.UpSecondsMin, styleSettings.UpSecondsMax)
	else
		state.HeadTimer -= dt
		if state.HeadTimer <= 0 then
			state.HeadDown = not state.HeadDown
			if state.HeadDown then
				state.HeadTimer = state.Random:NextNumber(styleSettings.DownSecondsMin, styleSettings.DownSecondsMax)
			else
				state.HeadTimer = state.Random:NextNumber(styleSettings.UpSecondsMin, styleSettings.UpSecondsMax)
			end
		end
	end

	local targetPitch = 0
	if state.HeadDown then
		targetPitch = -styleSettings.HeadDownDegrees
		-- Chewing: a small up-and-down while the head is lowered.
		targetPitch += styleSettings.ChewDegrees * math.sin(TWO_PI * styleSettings.ChewCyclesPerSecond * state.Time)
	end
	state.HeadPitch = moveToward(state.HeadPitch, targetPitch, styleSettings.HeadTurnSpeed, dt)
end

-- Returns the joint offset (a CFrame for Motor6D.Transform) for one joint.
function ProceduralMotion.Pose(state, jointRole, gaitPhase)
	local swing = math.sin(TWO_PI * (state.Cycle + (gaitPhase or 0)))

	if jointRole == "Body" then
		-- Two bumps per step cycle while walking, slow breathing while idle.
		local bob = Settings.BobHeightStuds * math.abs(math.sin(TWO_PI * state.Cycle)) * state.WalkBlend
		local breath = Settings.BreathHeightStuds * math.sin(TWO_PI * Settings.BreathCyclesPerSecond * state.Time)
		return CFrame.new(0, bob + breath * (1 - state.WalkBlend), 0)
	elseif jointRole == "Neck" then
		local nod = Settings.HeadNodDegrees * math.sin(2 * TWO_PI * state.Cycle) * state.WalkBlend
		return CFrame.Angles(math.rad(state.HeadPitch + nod), 0, 0)
	elseif jointRole == "Leg" then
		return CFrame.Angles(math.rad(Settings.LegSwingDegrees * swing * state.WalkBlend), 0, 0)
	elseif jointRole == "Knee" then
		-- The lower leg folds back while the leg moves forward (foot lifted).
		local lift = math.max(0, math.cos(TWO_PI * (state.Cycle + (gaitPhase or 0))))
		return CFrame.Angles(math.rad(-Settings.KneeBendDegrees * lift * state.WalkBlend), 0, 0)
	elseif jointRole == "Tail" then
		local wag = math.sin(TWO_PI * Settings.TailWagCyclesPerSecond * state.Time)
		return CFrame.Angles(0, math.rad(Settings.TailWagDegrees * wag), 0)
	elseif jointRole == "Arm" then
		return CFrame.Angles(math.rad(Settings.ArmSwingDegrees * swing * state.WalkBlend), 0, 0)
	elseif jointRole == "Aim" then
		local sway = Settings.AimSwayDegrees * swing * state.WalkBlend
		return CFrame.Angles(math.rad(Settings.AimArmDegrees + sway), 0, 0)
	elseif jointRole == "Whole" then
		local whole = Settings.WholeBody
		local bounce = whole.BounceStuds * math.abs(math.sin(TWO_PI * state.Cycle)) * state.WalkBlend
		local breath = Settings.BreathHeightStuds * math.sin(TWO_PI * Settings.BreathCyclesPerSecond * state.Time)
		local roll = whole.WaddleRollDegrees * math.sin(TWO_PI * state.Cycle) * state.WalkBlend
		local pitch = state.HeadPitch * whole.GrazeTiltShare
		return CFrame.new(0, bounce + breath * (1 - state.WalkBlend), 0)
			* CFrame.Angles(math.rad(pitch), 0, math.rad(roll))
	end
	return CFrame.identity
end

return ProceduralMotion
