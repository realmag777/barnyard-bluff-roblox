-- BotWanderBrain
-- The simplest bot brain: stand a while, stroll to a random spot inside an
-- area, stand again. Used for bots in the lobby, and (until stage 9 brings
-- BotHiderBrain and BotSeekerBrain) for hider and seeker bots in a round.
--
-- params:
--   AreaCFrame, AreaSize   the box to stay in (lobby deck, map, seeker pen)
--   Seed                   random seed

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Settings = Config.Brains.Wander

local BotWanderBrain = {}
BotWanderBrain.__index = BotWanderBrain

function BotWanderBrain.new(entity, params)
	local self = setmetatable({}, BotWanderBrain)
	self.Entity = entity
	self.AreaCFrame = params.AreaCFrame
	self.AreaSize = params.AreaSize
	self.Random = Random.new(params.Seed)
	self.State = "Idle"
	self.Timer = self.Random:NextNumber(0, Settings.IdleSecondsMax)
	return self
end

function BotWanderBrain:PickSpot(position)
	local angle = self.Random:NextNumber(0, 2 * math.pi)
	local step = Vector3.new(math.cos(angle), 0, math.sin(angle)) * Settings.WalkStepStuds
	local localPoint = self.AreaCFrame:PointToObjectSpace(position + step)
	local halfX = math.max(self.AreaSize.X / 2 - Settings.EdgeMarginStuds, 0)
	local halfZ = math.max(self.AreaSize.Z / 2 - Settings.EdgeMarginStuds, 0)
	return self.AreaCFrame:PointToWorldSpace(Vector3.new(
		math.clamp(localPoint.X, -halfX, halfX),
		localPoint.Y,
		math.clamp(localPoint.Z, -halfZ, halfZ)
	))
end

function BotWanderBrain:Tick(perception, dt)
	self.Timer -= dt
	if self.Timer > 0 then
		return nil
	end
	if self.State == "Idle" then
		self.State = "Walk"
		-- Safety timeout: a walk never takes longer than this.
		self.Timer = Settings.WalkStepStuds / math.max(self.Entity.Humanoid.WalkSpeed, 1) + 1
		return { Action = "MoveTo", Position = self:PickSpot(perception.Position) }
	end
	self.State = "Idle"
	self.Timer = self.Random:NextNumber(Settings.IdleSecondsMin, Settings.IdleSecondsMax)
	return { Action = "Stop" }
end

function BotWanderBrain:OnEvent(_event) end

function BotWanderBrain:Destroy()
	self.Entity = nil
end

return BotWanderBrain
