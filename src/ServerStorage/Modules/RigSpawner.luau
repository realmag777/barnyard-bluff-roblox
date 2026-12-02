-- RigSpawner
-- Puts a copy of one of our rigs (animal or farmer model) into the world,
-- standing correctly on the ground. Used by HerdService and the debug
-- tools; later also for disguised players and seekers.

local RigSpawner = {}

-- Humanoid states that make no sense for our rigs (they would tip over).
local DISABLED_STATES = {
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.Climbing,
}

-- Puts an existing model (not in the world yet) on the ground.
-- groundPosition:  where its feet should stand
-- yawRadians:      which way it faces (rotation around the vertical axis)
-- parent:          where to put it
-- Returns the model and its Humanoid.
function RigSpawner.Place(model, groundPosition, yawRadians, parent)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	for _, state in ipairs(DISABLED_STATES) do
		humanoid:SetStateEnabled(state, false)
	end
	-- R15 rule: root center height = HipHeight + half the root height.
	local rootHeight = humanoid.HipHeight + model.PrimaryPart.Size.Y / 2
	model:PivotTo(CFrame.new(groundPosition + Vector3.new(0, rootHeight, 0)) * CFrame.Angles(0, yawRadians or 0, 0))
	model.Parent = parent
	-- The server owns the physics of NPC rigs so they move smoothly for all.
	model.PrimaryPart:SetNetworkOwner(nil)
	return model, humanoid
end

-- Same as Place, but for a copy of a template rig from ServerStorage.
function RigSpawner.Spawn(template, groundPosition, yawRadians, parent)
	return RigSpawner.Place(template:Clone(), groundPosition, yawRadians, parent)
end

return RigSpawner
