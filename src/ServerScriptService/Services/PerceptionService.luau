-- PerceptionService
-- Builds what an entity may legitimately know, so brains never cheat:
--   - threats (models tagged "Seeker"): seen only inside the view cone,
--     within view range and with a clear line of sight; heard only by
--     their footsteps within the hearing radius;
--   - sounds (shots, taunts) reported with ReportSound, heard within
--     their radius for a short time;
--   - herd mates (same HerdId) within view range;
--   - for bots: every animal-looking model they can see (tag "Animal": NPC
--     animals AND disguised hiders, without saying which is which), with
--     what anyone could see: species look, walking or not, jumping;
--   - own state: round phase and time left (public), own health, stunned.
-- No wallhacks, no reading hidden server state.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Settings = Config.Perception
local THREAT_TAG = "Seeker"
local ANIMAL_TAG = "Animal"
-- Upward speed above this counts as a jump.
local JUMP_SPEED = 4

local PerceptionService = {}

-- { { Kind, Position, Radius, Time } }
local recentSounds = {}

-- Remembers a sound (for example a blaster shot) for a short time.
function PerceptionService:ReportSound(kind, position, radius)
	table.insert(recentSounds, {
		Kind = kind,
		Position = position,
		Radius = radius,
		Time = os.clock(),
	})
end

local function forgetOldSounds()
	local now = os.clock()
	for index = #recentSounds, 1, -1 do
		if now - recentSounds[index].Time > Settings.SoundMemorySeconds then
			table.remove(recentSounds, index)
		end
	end
end

local function flatSpeed(part)
	local velocity = part.AssemblyLinearVelocity
	return Vector3.new(velocity.X, 0, velocity.Z).Magnitude
end

-- True if `target` is inside the cone in front of `eye` and nothing solid
-- blocks the straight line between them.
local function canSee(eyeCFrame, targetPosition, ignoreList)
	local offset = targetPosition - eyeCFrame.Position
	local distance = offset.Magnitude
	if distance > Settings.ViewRangeStuds then
		return false
	end
	if distance > 0.01 then
		local cosAngle = eyeCFrame.LookVector:Dot(offset.Unit)
		if cosAngle < math.cos(math.rad(Settings.ViewConeDegrees / 2)) then
			return false
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoreList
	return Workspace:Raycast(eyeCFrame.Position, offset, params) == nil
end

-- Builds the perception table for one entity.
--   allEntities: the list from BrainService (used to find herd mates)
function PerceptionService:Build(entity, allEntities)
	forgetOldSounds()
	local root = entity.Root
	local position = root.Position
	local head = entity.Model:FindFirstChild("Head")
	local eyeCFrame = CFrame.lookAlong(head and head.Position or position, root.CFrame.LookVector)

	local roundState = ReplicatedStorage:FindFirstChild("RoundState")
	local participant = entity.Participant
	local perception = {
		Position = position,
		LookVector = root.CFrame.LookVector,
		Speed = flatSpeed(root),
		Health = if participant then participant.Health else entity.Humanoid.Health,
		Role = participant and participant.Role,
		Stunned = participant ~= nil and participant.Stunned == true,
		Phase = roundState and roundState:GetAttribute("Phase"),
		TimeLeft = roundState and ((roundState:GetAttribute("PhaseEndsAt") or 0) - Workspace:GetServerTimeNow()),
		HerdMates = {},
		Threats = {},
		Heard = {},
		VisibleAnimals = {},
	}

	-- Herd mates.
	if entity.HerdId then
		for _, other in ipairs(allEntities) do
			if other ~= entity and other.HerdId == entity.HerdId and other.Root.Parent then
				local otherPosition = other.Root.Position
				if (otherPosition - position).Magnitude <= Settings.ViewRangeStuds then
					table.insert(perception.HerdMates, {
						Position = otherPosition,
						IsMoving = flatSpeed(other.Root) > Settings.FootstepsMinSpeed,
					})
				end
			end
		end
	end

	-- Threats: seen or heard.
	for _, threatModel in ipairs(CollectionService:GetTagged(THREAT_TAG)) do
		local threatRoot = threatModel:IsA("Model") and threatModel.PrimaryPart
		if threatRoot and threatModel ~= entity.Model then
			local threatPosition = threatRoot.Position
			local distance = (threatPosition - position).Magnitude
			local seen = canSee(eyeCFrame, threatPosition, { entity.Model, threatModel })
			local heard = distance <= Settings.HearFootstepsRadiusStuds
				and flatSpeed(threatRoot) > Settings.FootstepsMinSpeed
			if seen or heard then
				table.insert(perception.Threats, {
					Position = threatPosition,
					Distance = distance,
					Seen = seen,
					Heard = heard,
					-- Which way the farmer is looking (only if we can see him).
					LookVector = if seen then threatRoot.CFrame.LookVector else nil,
				})
			end
		end
	end

	-- Animals we can see (bots only: NPC animals do not need this).
	if entity.Kind == "Bot" then
		for _, animal in ipairs(CollectionService:GetTagged(ANIMAL_TAG)) do
			local animalRoot = animal ~= entity.Model and animal:IsA("Model") and animal.PrimaryPart
			if animalRoot and animal.Parent then
				local animalPosition = animalRoot.Position
				if (animalPosition - position).Magnitude <= Settings.ViewRangeStuds
					and canSee(eyeCFrame, animalPosition, { entity.Model, animal })
				then
					table.insert(perception.VisibleAnimals, {
						Key = animal, -- only used to recognise the same animal next tick
						Position = animalPosition,
						Species = animal:GetAttribute("Species"), -- what it looks like
						IsMoving = flatSpeed(animalRoot) > Settings.FootstepsMinSpeed,
						Jumping = animalRoot.AssemblyLinearVelocity.Y > JUMP_SPEED,
					})
				end
			end
		end
	end

	-- Sounds.
	local now = os.clock()
	for _, sound in ipairs(recentSounds) do
		local distance = (sound.Position - position).Magnitude
		if distance <= sound.Radius then
			table.insert(perception.Heard, {
				Kind = sound.Kind,
				Position = sound.Position,
				Distance = distance,
				Age = now - sound.Time,
			})
		end
	end

	return perception
end

function PerceptionService:Init() end
function PerceptionService:Start() end

return PerceptionService
