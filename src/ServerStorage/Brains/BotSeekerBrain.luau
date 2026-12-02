-- BotSeekerBrain
-- A bot farmer. It never knows which animals are hiders; it watches them
-- and gets suspicious, exactly like a human would:
--   Patrol       walk the waypoints of a patrol area (the one with the
--                fewest team mates, see SeekerTeam), then the next area
--   Suspicion    every visible animal gets a score that grows when it acts
--                oddly (a loner, walking while its neighbours stand still,
--                standing while they walk, jumping, a taunt heard right
--                next to it) and fades over time
--   Hunt         when the most suspicious animal passes the threshold:
--                walk closer, wait the reaction time, shoot with some aim
--                error (both from the difficulty preset)
--   Investigate  walk to where a taunt was heard
-- Shooting an NPC animal by mistake makes the bot more careful (higher
-- threshold). Everything it does goes through intents and ActionService.
--
-- params (from RoundService):
--   PatrolAreas  { { Id, Waypoints = { Vector3 } } }
--   Difficulty   the preset table (ReactionSeconds, AimErrorStuds,
--                SuspicionThreshold, HerdImitation)
--   Seed

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PathFollower = require(ServerStorage.Modules.PathFollower)
local SeekerTeam = require(ServerStorage.Modules.SeekerTeam)

local Settings = Config.Brains.Seeker
local BLASTER_RANGE = Config.Abilities.Blaster.RangeStuds
local AGENT_SIZE = Vector3.new(2, 6, 1) -- a farmer, for path planning
local APPROACH_REFRESH_SECONDS = 0.5

local BotSeekerBrain = {}
BotSeekerBrain.__index = BotSeekerBrain

function BotSeekerBrain.new(entity, params)
	local self = setmetatable({}, BotSeekerBrain)
	self.Entity = entity
	self.Random = Random.new(params.Seed)
	self.Areas = params.PatrolAreas or {}
	self.Difficulty = params.Difficulty
	self.Threshold = params.Difficulty.SuspicionThreshold
	self.Suspicion = {} -- [animal key] = number
	self.Follower = PathFollower.new({
		ReachedStuds = Settings.WaypointReachedStuds,
		TimeoutSeconds = Settings.WaypointTimeoutSeconds,
		Attempts = Settings.PathAttempts,
	})
	self.Area = nil
	self.WaypointIndex = 0
	self.Target = nil -- the animal we are hunting
	self.TargetSince = 0
	self.LastShotTarget = nil
	self.HandledSounds = {} -- taunts we already reacted to
	self.Clock = 0
	self.ApproachTimer = 0
	self.State = "Patrol"
	return self
end

local function flat(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

-- Suspicion -----------------------------------------------------------------------

function BotSeekerBrain:UpdateSuspicion(perception, dt)
	local seen = {}
	for _, animal in ipairs(perception.VisibleAnimals) do
		seen[animal.Key] = true
		local neighbours, movingNeighbours = 0, 0
		for _, other in ipairs(perception.VisibleAnimals) do
			if other ~= animal and other.Species == animal.Species
				and (other.Position - animal.Position).Magnitude <= Settings.StrayRadiusStuds
			then
				neighbours += 1
				if other.IsMoving then
					movingNeighbours += 1
				end
			end
		end
		local gain = 0
		if neighbours == 0 then
			gain += Settings.StrayPerSecond * dt
		else
			local movingShare = movingNeighbours / neighbours
			if animal.IsMoving and movingShare < Settings.MovingShareLow then
				gain += Settings.AgainstRhythmPerSecond * dt
			elseif not animal.IsMoving and movingShare > Settings.MovingShareHigh then
				gain += Settings.StillWhileHerdMovesPerSecond * dt
			end
		end
		if animal.Jumping then
			gain += Settings.JumpPerSecond * dt
		end
		local value = (self.Suspicion[animal.Key] or 0) + gain
		self.Suspicion[animal.Key] = math.min(value, Settings.MaxSuspicion)
	end

	-- A taunt right next to an animal is a strong hint (once per sound).
	for _, sound in ipairs(perception.Heard) do
		local soundKey = sound.Kind .. tostring(sound.Position)
		if sound.Kind == "Taunt" and not self.HandledSounds[soundKey] then
			self.HandledSounds[soundKey] = true
			for _, animal in ipairs(perception.VisibleAnimals) do
				if (animal.Position - sound.Position).Magnitude <= Settings.TauntNearbyStuds then
					self.Suspicion[animal.Key] = math.min((self.Suspicion[animal.Key] or 0) + Settings.TauntBonus, Settings.MaxSuspicion)
				end
			end
			if Settings.InvestigateTaunts and not self.Target then
				self.State = "Investigate"
				self.Follower:Go(perception.Position, sound.Position, AGENT_SIZE)
			end
		end
	end

	-- Out of sight, suspicion slowly fades.
	for key, value in pairs(self.Suspicion) do
		if not seen[key] then
			value -= Settings.DecayPerSecond * dt
			self.Suspicion[key] = if value > 0 then value else nil
		end
	end
end

function BotSeekerBrain:MostSuspicious(perception)
	local best, bestValue = nil, self.Threshold
	for _, animal in ipairs(perception.VisibleAnimals) do
		local value = self.Suspicion[animal.Key] or 0
		if value >= bestValue then
			best, bestValue = animal, value
		end
	end
	return best
end

-- Hunting -------------------------------------------------------------------------

function BotSeekerBrain:Hunt(perception, target, dt)
	if self.Target ~= target.Key then
		self.Target = target.Key
		self.TargetSince = self.Clock
		self.Follower:Cancel()
	end
	self.State = "Hunt"
	local distance = flat(target.Position - perception.Position).Magnitude
	if distance > BLASTER_RANGE * Settings.ShootRangeFraction then
		-- Walk straight at it, refreshing the goal twice a second.
		self.ApproachTimer -= dt
		if self.ApproachTimer <= 0 then
			self.ApproachTimer = APPROACH_REFRESH_SECONDS
			return { Action = "MoveTo", Position = target.Position }
		end
		return nil
	end
	if self.Clock - self.TargetSince < self.Difficulty.ReactionSeconds then
		return { Action = "Stop" }
	end
	-- Aim at it, with the difficulty's aim error.
	local errorRadius = self.Difficulty.AimErrorStuds
	local aimError = Vector3.new(
		self.Random:NextNumber(-errorRadius, errorRadius),
		self.Random:NextNumber(-errorRadius, errorRadius) * 0.5,
		self.Random:NextNumber(-errorRadius, errorRadius)
	)
	self.LastShotTarget = target.Key
	return {
		Action = "UseAbility",
		AbilityName = "Blaster",
		Params = { Target = target.Position + aimError },
	}
end

-- Patrol --------------------------------------------------------------------------

function BotSeekerBrain:NextWaypoint(perception)
	if not self.Area or self.WaypointIndex >= #self.Area.Waypoints then
		self.Area = SeekerTeam.PickArea(self.Entity.Id, self.Areas, perception.Position)
		self.WaypointIndex = 0
		if not self.Area then
			return nil
		end
	end
	self.WaypointIndex += 1
	return self.Area.Waypoints[self.WaypointIndex]
end

function BotSeekerBrain:Patrol(perception, dt)
	if not self.Follower:IsBusy() then
		local waypoint = self:NextWaypoint(perception)
		if waypoint then
			self.Follower:Go(perception.Position, waypoint, AGENT_SIZE)
		end
		return nil
	end
	return self.Follower:Step(perception.Position, dt)
end

-- Main tick -------------------------------------------------------------------------

function BotSeekerBrain:Tick(perception, dt)
	self.Clock += dt
	if perception.Phase ~= "Seek" or perception.Stunned then
		self.State = if perception.Stunned then "Stunned" else "Waiting"
		return nil
	end
	self:UpdateSuspicion(perception, dt)

	local target = self:MostSuspicious(perception)
	if target then
		return self:Hunt(perception, target, dt)
	end
	if self.State == "Hunt" then
		-- Lost the target: back to work.
		self.Target = nil
		self.State = "Patrol"
	end
	if self.State == "Investigate" then
		if self.Follower:IsBusy() then
			return self.Follower:Step(perception.Position, dt)
		end
		self.State = "Patrol"
	end
	return self:Patrol(perception, dt)
end

-- What happened to our last shot (sent by AbilityService).
function BotSeekerBrain:OnEvent(event)
	if event.Name ~= "ShotResult" then
		return
	end
	if event.Result == "Animal" then
		-- Wrong animal: forget it and be more careful from now on.
		self.Threshold = math.min(self.Threshold + Settings.ThresholdRaiseAfterMistake, Settings.MaxThreshold)
		if self.LastShotTarget then
			self.Suspicion[self.LastShotTarget] = nil
		end
		self.Target = nil
	elseif event.Result == "Hider" then
		if self.LastShotTarget then
			self.Suspicion[self.LastShotTarget] = nil
		end
		self.Target = nil
	end
end

function BotSeekerBrain:Destroy()
	if self.Entity then
		SeekerTeam.Release(self.Entity.Id)
	end
	self.Follower:Cancel()
	self.Entity = nil
end

return BotSeekerBrain
