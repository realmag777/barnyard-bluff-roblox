-- HerdAnimalBrain
-- The brain of an NPC farm animal. Three states:
--   Idle   stand and graze for a while (the client animates the grazing)
--   Wander take a short walk, usually towards the rest of the herd
--   Flee   run away from a nearby seeker or a shot for a few seconds
-- The animal never leaves its herd zone. Timings come from AnimalCatalog
-- (each species has its own rhythm), the rest from Config.Herds.
--
-- params (given by HerdService):
--   ZoneCFrame, ZoneSize   the herd zone box
--   Species                the AnimalCatalog entry
--   Seed                   random seed, different per animal

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Settings = Config.Herds

local HerdAnimalBrain = {}
HerdAnimalBrain.__index = HerdAnimalBrain

function HerdAnimalBrain.new(entity, params)
	local self = setmetatable({}, HerdAnimalBrain)
	self.Entity = entity
	self.ZoneCFrame = params.ZoneCFrame
	self.ZoneSize = params.ZoneSize
	self.Species = params.Species
	self.Random = Random.new(params.Seed)
	self.State = "Idle"
	self.Timer = self.Random:NextNumber(0, self.Species.IdleSecondsMax)
	self.Target = nil
	return self
end

-- Keeps a point inside the herd zone (minus a small margin).
function HerdAnimalBrain:ClampToZone(point)
	local localPoint = self.ZoneCFrame:PointToObjectSpace(point)
	local halfX = math.max(self.ZoneSize.X / 2 - Settings.ZoneMarginStuds, 0)
	local halfZ = math.max(self.ZoneSize.Z / 2 - Settings.ZoneMarginStuds, 0)
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -halfX, halfX),
		localPoint.Y,
		math.clamp(localPoint.Z, -halfZ, halfZ)
	)
	return self.ZoneCFrame:PointToWorldSpace(clamped)
end

function HerdAnimalBrain:RandomFlatDirection()
	local angle = self.Random:NextNumber(0, 2 * math.pi)
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- Where is the danger? Returns a position or nil.
function HerdAnimalBrain:FindDanger(perception)
	local closest, closestDistance = nil, math.huge
	for _, threat in ipairs(perception.Threats) do
		if threat.Distance <= Settings.FleeRadiusStuds and threat.Distance < closestDistance then
			closest, closestDistance = threat.Position, threat.Distance
		end
	end
	for _, sound in ipairs(perception.Heard) do
		if sound.Kind == "Shot" and sound.Distance <= Settings.FleeFromShotRadiusStuds and sound.Distance < closestDistance then
			closest, closestDistance = sound.Position, sound.Distance
		end
	end
	return closest
end

function HerdAnimalBrain:StartFlee(perception, dangerPosition)
	local away = perception.Position - dangerPosition
	away = Vector3.new(away.X, 0, away.Z)
	if away.Magnitude < 0.1 then
		away = self:RandomFlatDirection()
	end
	local runDistance = self.Species.WalkSpeed * Settings.FleeSeconds
	self.State = "Flee"
	self.Timer = Settings.FleeSeconds
	self.Target = self:ClampToZone(perception.Position + away.Unit * runDistance)
	return { Action = "MoveTo", Position = self.Target }
end

function HerdAnimalBrain:StartWander(perception)
	local position = perception.Position
	-- Head for a point near the herd's middle (loose flocking) or, with
	-- some chance, anywhere nearby.
	local goal
	if #perception.HerdMates > 0 and self.Random:NextNumber() < Settings.FlockPull then
		local sum = position
		for _, mate in ipairs(perception.HerdMates) do
			sum += mate.Position
		end
		local herdCenter = sum / (#perception.HerdMates + 1)
		goal = herdCenter + self:RandomFlatDirection() * self.Random:NextNumber(0, Settings.FlockRadiusStuds)
	else
		goal = position + self:RandomFlatDirection() * Settings.FlockRadiusStuds
	end
	-- One walk lasts about MoveSeconds, so it covers WalkSpeed * MoveSeconds.
	local maxStep = self.Species.WalkSpeed * self.Random:NextNumber(self.Species.MoveSecondsMin, self.Species.MoveSecondsMax)
	local step = Vector3.new(goal.X - position.X, 0, goal.Z - position.Z)
	if step.Magnitude > maxStep then
		step = step.Unit * maxStep
	end
	self.Target = self:ClampToZone(position + step)
	self.State = "Wander"
	-- Safety timeout in case something blocks the way.
	self.Timer = step.Magnitude / self.Species.WalkSpeed + 1
	return { Action = "MoveTo", Position = self.Target }
end

function HerdAnimalBrain:StartIdle()
	self.State = "Idle"
	self.Timer = self.Random:NextNumber(self.Species.IdleSecondsMin, self.Species.IdleSecondsMax)
	self.Target = nil
	return { Action = "Stop" }
end

local function shareMoving(perception)
	if #perception.HerdMates == 0 then
		return 0
	end
	local moving = 0
	for _, mate in ipairs(perception.HerdMates) do
		if mate.IsMoving then
			moving += 1
		end
	end
	return moving / #perception.HerdMates
end

function HerdAnimalBrain:Tick(perception, dt)
	self.Timer -= dt

	-- Danger beats everything else.
	local danger = self:FindDanger(perception)
	if danger and self.State ~= "Flee" then
		return self:StartFlee(perception, danger)
	end

	if self.State == "Flee" then
		if self.Timer <= 0 then
			if danger then
				return self:StartFlee(perception, danger)
			end
			return self:StartIdle()
		end
		return nil
	end

	if self.State == "Wander" then
		local arrived = self.Target and (perception.Position - self.Target) * Vector3.new(1, 0, 1)
		if self.Timer <= 0 or (arrived and arrived.Magnitude <= Settings.ArriveDistanceStuds) then
			return self:StartIdle()
		end
		return nil
	end

	-- Idle: if most of the herd is on the move, join them soon.
	if shareMoving(perception) >= Settings.FollowHerdShare and self.Timer > Settings.FollowHerdDelaySecondsMax then
		self.Timer = self.Random:NextNumber(Settings.FollowHerdDelaySecondsMin, Settings.FollowHerdDelaySecondsMax)
	end
	if self.Timer <= 0 then
		return self:StartWander(perception)
	end
	return nil
end

function HerdAnimalBrain:OnEvent(_event)
	-- Herd animals react through perception only (threats and shots).
end

function HerdAnimalBrain:Destroy()
	self.Entity = nil
end

return HerdAnimalBrain
