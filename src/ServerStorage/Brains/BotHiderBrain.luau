-- BotHiderBrain (stage 9)
-- A bot hider. States:
--   Choose  pick an animal: usually the species with the biggest herd on
--           the map (Config.Brains.Hider.PickBiggestHerdChance); sent as a
--           ChooseDisguise intent, so the same checks apply as for a human
--   Travel  walk (around fences) to the best hiding spot: scored by cover,
--           being next to our own herd, distance, and known farmers nearby
--   Blend   stay near the spot and copy the rhythm of nearby animals of
--           our kind: walk when they walk, stand when they stand (how
--           reliably = difficulty HerdImitation); otherwise our species'
--           own idle/walk timing. Taunt now and then, only when no farmer
--           is close.
--   Flee    clearly spotted (a farmer close and facing us) or a shot close
--           by: run away for a moment, then pick a new spot and Travel
-- Everything it does goes through intents and ActionService.
--
-- params (from RoundService, map knowledge every player has):
--   HerdZones    { { Id, Species, CFrame, Size } }
--   HerdSizes    { [species] = number of NPC animals }
--   HidingSpots  { { Id, Position, Cover, NearZone } }
--   MapCFrame, MapSize   the playable ground
--   Difficulty   the preset table; Seed

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local AnimalCatalog = require(ReplicatedStorage.Shared.AnimalCatalog)
local PathFollower = require(ServerStorage.Modules.PathFollower)

local Settings = Config.Brains.Hider
local Shares = Config.Brains.Seeker -- MovingShareLow / High: the same idea of "most stand / most walk"
local ZONE_MARGIN = Config.Herds.ZoneMarginStuds
local FARMER_WORRY_DISTANCE = Settings.TauntSafeDistanceStuds

local BotHiderBrain = {}
BotHiderBrain.__index = BotHiderBrain

function BotHiderBrain.new(entity, params)
	local self = setmetatable({}, BotHiderBrain)
	self.Entity = entity
	self.Random = Random.new(params.Seed)
	self.HerdZones = params.HerdZones or {}
	self.HerdSizes = params.HerdSizes or {}
	self.Spots = params.HidingSpots or {}
	self.MapCFrame = params.MapCFrame
	self.MapSize = params.MapSize
	self.Difficulty = params.Difficulty
	self.Follower = PathFollower.new({
		ReachedStuds = Settings.WaypointReachedStuds,
		TimeoutSeconds = Settings.WaypointTimeoutSeconds,
		Attempts = Settings.PathAttempts,
	})
	self.State = "Choose"
	self.Timer = 0
	self.Zone = nil
	self.Anchor = nil
	self.Walking = false
	self.WaveDecision = nil -- did we decide to follow the current herd wave?
	self.LastThreats = {}
	self.FledFrom = nil -- where the farmer was when we last ran away
	return self
end

local function flat(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

function BotHiderBrain:Species()
	local participant = self.Entity.Participant
	return participant and participant.Species
end

function BotHiderBrain:AgentSize()
	return self.Entity.Model:GetExtentsSize()
end

-- Keeps a point on the playable ground.
function BotHiderBrain:ClampToMap(point)
	if not self.MapCFrame then
		return point
	end
	local localPoint = self.MapCFrame:PointToObjectSpace(point)
	local halfX = self.MapSize.X / 2 - ZONE_MARGIN * 2
	local halfZ = self.MapSize.Z / 2 - ZONE_MARGIN * 2
	return self.MapCFrame:PointToWorldSpace(Vector3.new(
		math.clamp(localPoint.X, -halfX, halfX),
		localPoint.Y,
		math.clamp(localPoint.Z, -halfZ, halfZ)
	))
end

-- Choosing ------------------------------------------------------------------------

function BotHiderBrain:PickSpecies()
	local present = {}
	local biggest, biggestSize = nil, -1
	for _, zone in ipairs(self.HerdZones) do
		if not table.find(present, zone.Species) then
			table.insert(present, zone.Species)
		end
		local size = self.HerdSizes[zone.Species] or 0
		if size > biggestSize then
			biggest, biggestSize = zone.Species, size
		end
	end
	if #present == 0 then
		return AnimalCatalog.Order[self.Random:NextInteger(1, #AnimalCatalog.Order)]
	end
	if self.Random:NextNumber() < Settings.PickBiggestHerdChance then
		return biggest
	end
	return present[self.Random:NextInteger(1, #present)]
end

function BotHiderBrain:ZoneFor(speciesName)
	local matching = {}
	for _, zone in ipairs(self.HerdZones) do
		if zone.Species == speciesName then
			table.insert(matching, zone)
		end
	end
	if #matching == 0 then
		return nil
	end
	return matching[self.Random:NextInteger(1, #matching)]
end

function BotHiderBrain:RandomPointInZone(zone)
	local half = zone.Size / 2
	return zone.CFrame:PointToWorldSpace(Vector3.new(
		self.Random:NextNumber(-half.X + ZONE_MARGIN, half.X - ZONE_MARGIN),
		-half.Y,
		self.Random:NextNumber(-half.Z + ZONE_MARGIN, half.Z - ZONE_MARGIN)
	))
end

-- The best place to hide right now.
function BotHiderBrain:PickAnchor(position)
	local candidates = {}
	for _, spot in ipairs(self.Spots) do
		table.insert(candidates, spot)
	end
	if self.Zone then
		-- Simply standing inside our own herd is always an option.
		table.insert(candidates, { Position = self:RandomPointInZone(self.Zone), Cover = Settings.HerdSpotCover, NearZone = self.Zone.Id })
	end
	-- Farmers we know about: the ones we perceive now, plus the one we
	-- just ran from (we may not see him any more, but we remember).
	local farmerPositions = {}
	for _, threat in ipairs(self.LastThreats) do
		table.insert(farmerPositions, threat.Position)
	end
	if self.FledFrom then
		table.insert(farmerPositions, self.FledFrom)
	end
	local best, bestScore = nil, -math.huge
	for _, spot in ipairs(candidates) do
		local score = spot.Cover * Settings.CoverWeight
		if self.Zone and spot.NearZone == self.Zone.Id then
			score += Settings.HerdWeight
		end
		score -= (spot.Position - position).Magnitude * Settings.DistanceWeight
		for _, farmerPosition in ipairs(farmerPositions) do
			local distance = flat(spot.Position - farmerPosition).Magnitude
			if distance < FARMER_WORRY_DISTANCE then
				score -= (FARMER_WORRY_DISTANCE - distance) / FARMER_WORRY_DISTANCE * Settings.FarmerAvoidWeight
			end
		end
		score += self.Random:NextNumber() * Settings.SpotRandomness
		if score > bestScore then
			best, bestScore = spot, score
		end
	end
	return if best then best.Position else position
end

function BotHiderBrain:StartTravel(position)
	self.Anchor = self:PickAnchor(position)
	self.State = "Travel"
	self.Follower:Go(position, self.Anchor, self:AgentSize())
end

-- Danger ---------------------------------------------------------------------------

-- Returns the position we must run away from, or nil.
function BotHiderBrain:Danger(perception)
	local facingCos = math.cos(math.rad(Settings.SpottedFacingDegrees))
	for _, threat in ipairs(perception.Threats) do
		if threat.Seen and threat.LookVector and threat.Distance <= Settings.SpottedDistanceStuds then
			local towardsMe = flat(perception.Position - threat.Position)
			if towardsMe.Magnitude > 0.1 and flat(threat.LookVector).Unit:Dot(towardsMe.Unit) >= facingCos then
				return threat.Position
			end
		end
	end
	for _, sound in ipairs(perception.Heard) do
		if sound.Kind == "Shot" and sound.Distance <= Settings.ShotScareDistanceStuds and sound.Age < Settings.ShotScareSeconds then
			return sound.Position
		end
	end
	return nil
end

function BotHiderBrain:StartFlee(perception, dangerPosition)
	local away = flat(perception.Position - dangerPosition)
	if away.Magnitude < 0.1 then
		local angle = self.Random:NextNumber(0, 2 * math.pi)
		away = Vector3.new(math.cos(angle), 0, math.sin(angle))
	end
	local species = AnimalCatalog.Get(self:Species() or "") or AnimalCatalog.Get("Sheep")
	local speed = species.WalkSpeed
	self.Follower:Cancel()
	self.FledFrom = dangerPosition
	self.State = "Flee"
	self.Timer = Settings.FleeSeconds
	return { Action = "MoveTo", Position = self:ClampToMap(perception.Position + away.Unit * speed * Settings.FleeSeconds) }
end

-- Blending in ------------------------------------------------------------------------

function BotHiderBrain:Blend(perception, dt)
	local speciesName = self:Species()
	local species = AnimalCatalog.Get(speciesName or "") or AnimalCatalog.Get("Sheep")

	-- Neighbours of our kind and how many of them walk.
	local neighbours, moving = {}, 0
	for _, animal in ipairs(perception.VisibleAnimals) do
		if animal.Species == speciesName and (animal.Position - perception.Position).Magnitude <= Settings.NeighbourRadiusStuds then
			table.insert(neighbours, animal)
			if animal.IsMoving then
				moving += 1
			end
		end
	end
	local share = if #neighbours > 0 then moving / #neighbours else 0

	-- Decide once per herd "wave" whether we copy it.
	local waveNow = #neighbours > 0 and ((not self.Walking and share > Shares.MovingShareHigh) or (self.Walking and share < Shares.MovingShareLow))
	if waveNow and self.WaveDecision == nil then
		self.WaveDecision = self.Random:NextNumber() < self.Difficulty.HerdImitation
	elseif not waveNow then
		self.WaveDecision = nil
	end
	local copyNow = waveNow and self.WaveDecision == true

	self.Timer -= dt
	if self.Walking then
		if copyNow or self.Timer <= 0 then
			self.Walking = false
			self.Timer = self.Random:NextNumber(species.IdleSecondsMin, species.IdleSecondsMax)
			return { Action = "Stop" }
		end
		return nil
	end

	-- Standing: maybe taunt, maybe start a walk.
	if perception.Phase == "Seek" and self.Random:NextNumber() < Settings.TauntChancePerSecond * dt then
		local farmerClose = false
		for _, threat in ipairs(perception.Threats) do
			if threat.Distance < Settings.TauntSafeDistanceStuds then
				farmerClose = true
			end
		end
		if not farmerClose then
			return { Action = "UseAbility", AbilityName = "Taunt", Params = {} }
		end
	end
	if copyNow or self.Timer <= 0 then
		self.Walking = true
		self.Timer = self.Random:NextNumber(species.MoveSecondsMin, species.MoveSecondsMax)
		-- Walk towards the middle of our neighbours (or our spot), but never
		-- far from the spot.
		local centre = self.Anchor or perception.Position
		if #neighbours > 0 then
			local sum = Vector3.zero
			for _, animal in ipairs(neighbours) do
				sum += animal.Position
			end
			centre = sum / #neighbours
		end
		local angle = self.Random:NextNumber(0, 2 * math.pi)
		local goal = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * self.Random:NextNumber(0, Settings.AnchorRadiusStuds / 2)
		if self.Anchor and flat(goal - self.Anchor).Magnitude > Settings.AnchorRadiusStuds then
			goal = self.Anchor + flat(goal - self.Anchor).Unit * Settings.AnchorRadiusStuds
		end
		local step = flat(goal - perception.Position)
		local maxStep = species.WalkSpeed * self.Timer
		if step.Magnitude > maxStep then
			step = step.Unit * maxStep
		end
		return { Action = "MoveTo", Position = self:ClampToMap(perception.Position + step) }
	end
	return nil
end

-- Main tick -----------------------------------------------------------------------------

function BotHiderBrain:Tick(perception, dt)
	self.LastThreats = perception.Threats

	if self.State == "Choose" then
		local speciesName = self:Species()
		if speciesName then
			self.Zone = self:ZoneFor(speciesName)
			self:StartTravel(perception.Position)
			return nil
		end
		self.Timer -= dt
		if self.Timer <= 0 then
			self.Timer = 1 -- ask again in a second if it did not work
			return { Action = "ChooseDisguise", Species = self:PickSpecies() }
		end
		return nil
	end

	-- Danger first (only while farmers are out).
	if perception.Phase == "Seek" and self.State ~= "Flee" then
		local danger = self:Danger(perception)
		if danger then
			return self:StartFlee(perception, danger)
		end
	end

	if self.State == "Flee" then
		self.Timer -= dt
		if self.Timer <= 0 then
			self:StartTravel(perception.Position) -- re-hide somewhere new
		end
		return nil
	end

	if self.State == "Travel" then
		if self.Follower:IsBusy() then
			return self.Follower:Step(perception.Position, dt)
		end
		-- Arrived, or no way there: blend in where we are.
		if self.Follower.State == "Failed" then
			self.Anchor = perception.Position
		end
		self.State = "Blend"
		self.Walking = false
		self.Timer = 0
	end

	return self:Blend(perception, dt)
end

function BotHiderBrain:OnEvent(_event) end

function BotHiderBrain:Destroy()
	self.Follower:Cancel()
	self.Entity = nil
end

return BotHiderBrain
