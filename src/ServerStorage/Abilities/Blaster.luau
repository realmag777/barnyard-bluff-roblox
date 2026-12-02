-- Blaster (ability)
-- The seeker's goo blaster. The client only says where the player aims
-- (params.Target, a point in the world). The SERVER shoots: a ray from the
-- seeker's head towards that point, at most Config.Abilities.Blaster.RangeStuds
-- long. Whatever the ray hits first decides the result:
--   an NPC animal  -> mistake: the seeker loses health (SeekerService)
--   a hider        -> caught (SeekerService)
--   anything else  -> miss
-- If the exact ray hits no animal or hider, a slightly thicker check
-- (Config AimToleranceStuds) catches targets right next to the line of
-- fire, as long as nothing blocks the view - this makes up for the small
-- network delay with which players see moving animals.
-- Every shot is a sound that animals and (stage 9) bots can hear.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Settings = Config.Abilities.Blaster
local HERD_TAG = "HerdAnimal"

local Blaster = {
	Name = "Blaster",
	AllowedRoles = { "Seeker" },
	AllowedPhases = { "Seek" },
	CooldownSeconds = Settings.CooldownSeconds,
}

local function isFiniteVector(value)
	if typeof(value) ~= "Vector3" then
		return false
	end
	for _, component in ipairs({ value.X, value.Y, value.Z }) do
		if component ~= component or math.abs(component) == math.huge then
			return false
		end
	end
	return true
end

-- The model a hit part belongs to, if it is an animal or a participant.
local function findOwner(part)
	local current = part
	while current and current ~= Workspace do
		if current:IsA("Model") and (current:HasTag(HERD_TAG) or current:GetAttribute("ParticipantId")) then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- Everything a shot may hit on purpose: NPC animals and other participants.
local function possibleTargets(shooter, context)
	local list = {}
	local herds = Workspace:FindFirstChild("Herds")
	if herds then
		table.insert(list, herds)
	end
	for _, participant in ipairs(context.Participants:GetAll()) do
		if participant ~= shooter and participant.Character then
			table.insert(list, participant.Character)
		end
	end
	return list
end

-- The thicker check: a sphere swept along the shot, only against targets,
-- then a normal ray to make sure nothing blocks the way to that target.
local function nearMiss(shooter, origin, direction, context)
	local includeParams = RaycastParams.new()
	includeParams.FilterType = Enum.RaycastFilterType.Include
	includeParams.FilterDescendantsInstances = possibleTargets(shooter, context)
	local sweep = Workspace:Spherecast(origin, Settings.AimToleranceStuds, direction, includeParams)
	if not sweep then
		return nil, nil
	end
	local candidate = findOwner(sweep.Instance)
	if not candidate then
		return nil, nil
	end
	local viewParams = RaycastParams.new()
	viewParams.FilterType = Enum.RaycastFilterType.Exclude
	viewParams.FilterDescendantsInstances = { shooter.Character }
	local toTarget = sweep.Position - origin
	local view = Workspace:Raycast(origin, toTarget * 1.05, viewParams)
	if view and findOwner(view.Instance) == candidate then
		return candidate, view.Position
	end
	return nil, nil
end

function Blaster.Validate(participant, params)
	local character = participant.Character
	return isFiniteVector(params.Target) and character ~= nil and character.PrimaryPart ~= nil
end

function Blaster.Execute(participant, params, context)
	local character = participant.Character
	local head = character:FindFirstChild("Head") or character.PrimaryPart
	local origin = head.Position
	local offset = params.Target - origin
	if offset.Magnitude < 0.01 then
		return
	end
	local direction = offset.Unit * Settings.RangeStuds

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	local hit = Workspace:Raycast(origin, direction, rayParams)

	local result = "Miss"
	local hitPosition = if hit then hit.Position else origin + direction
	local owner = hit and findOwner(hit.Instance)
	if not owner then
		local nearOwner, nearPosition = nearMiss(participant, origin, direction, context)
		if nearOwner then
			owner, hitPosition = nearOwner, nearPosition
		end
	end
	if owner and owner:HasTag(HERD_TAG) then
		result = "Animal"
		context.Seekers:PenalizeMistake(participant)
	elseif owner then
		local victim = context.Participants:GetById(owner:GetAttribute("ParticipantId"))
		if victim and context.Seekers:CatchHider(participant, victim) then
			result = "Hider"
		end
	end

	context.Perception:ReportSound("Shot", origin, Settings.SoundRadiusStuds)
	context.SendFeedback({
		Ability = "Blaster",
		ShooterId = participant.Id,
		Origin = origin,
		HitPosition = hitPosition,
		Result = result,
	})
end

return Blaster
