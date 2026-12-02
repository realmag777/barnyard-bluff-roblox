-- BotAnimator
-- Plain Roblox characters normally get their walk/idle animations from a
-- LocalScript called "Animate". LocalScripts only run for real players, so
-- a bot would slide around stiffly. This module reads the animation ids
-- from the bot's own Animate script and plays them from the server
-- (animations played on the server are seen by every player).

local BotAnimator = {}

-- Below this speed (studs/s) the bot counts as standing.
local WALK_THRESHOLD = 0.5
-- The default walk animation looks right at this speed.
local WALK_ANIMATION_SPEED = 16

local function findAnimation(animateScript, folderName, animationName)
	local folder = animateScript:FindFirstChild(folderName)
	return folder and folder:FindFirstChild(animationName)
end

-- Call once after the bot model is in the world.
function BotAnimator.Attach(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local animateScript = model:FindFirstChild("Animate")
	if not animator or not animateScript then
		return
	end
	local idleAnimation = findAnimation(animateScript, "idle", "Animation1")
	local walkAnimation = findAnimation(animateScript, "walk", "WalkAnim")
	if not idleAnimation or not walkAnimation then
		return
	end
	local idleTrack = animator:LoadAnimation(idleAnimation)
	local walkTrack = animator:LoadAnimation(walkAnimation)
	idleTrack.Looped = true
	walkTrack.Looped = true
	idleTrack:Play()

	humanoid.Running:Connect(function(speed)
		if speed > WALK_THRESHOLD then
			if not walkTrack.IsPlaying then
				idleTrack:Stop(0.2)
				walkTrack:Play(0.2)
			end
			walkTrack:AdjustSpeed(speed / WALK_ANIMATION_SPEED)
		elseif walkTrack.IsPlaying then
			walkTrack:Stop(0.2)
			idleTrack:Play(0.2)
		end
	end)
	-- The LocalScript would never run for a bot; remove it to avoid confusion.
	animateScript:Destroy()
end

return BotAnimator
