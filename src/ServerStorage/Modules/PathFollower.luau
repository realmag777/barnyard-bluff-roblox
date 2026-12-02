-- PathFollower
-- Helps a brain walk somewhere along a path (around fences): it asks
-- PathPlanner for the path, then hands out one MoveTo intent per waypoint.
-- If a waypoint is not reached in time (stuck), it plans again from where
-- the walker is; after too many attempts it gives up (State = "Failed").
-- Brains call :Step every tick and return whatever intent it gives.
--
--   local follower = PathFollower.new({ ReachedStuds = 3, TimeoutSeconds = 4, Attempts = 3 })
--   follower:Go(fromPosition, goalPosition, agentSize)
--   local intent = follower:Step(currentPosition, dt)   -- may be nil
--   follower.State   -- "Idle", "Planning", "Walking", "Done", "Failed"

local ServerStorage = game:GetService("ServerStorage")
local PathPlanner = require(ServerStorage.Modules.PathPlanner)

local PathFollower = {}
PathFollower.__index = PathFollower

function PathFollower.new(settings)
	local self = setmetatable({}, PathFollower)
	self.ReachedStuds = settings.ReachedStuds
	self.TimeoutSeconds = settings.TimeoutSeconds
	self.MaxAttempts = settings.Attempts
	self.State = "Idle"
	self.Waypoints = nil
	self.Index = 1
	self.Timer = 0
	self.Attempts = 0
	self.Goal = nil
	self.AgentSize = nil
	self.Request = 0 -- ignores answers to old requests
	return self
end

function PathFollower:Plan(fromPosition)
	self.State = "Planning"
	self.Attempts += 1
	self.Request += 1
	local request = self.Request
	PathPlanner.Request(fromPosition, self.Goal, self.AgentSize, function(points)
		if request ~= self.Request then
			return -- a newer goal was set meanwhile
		end
		if points and #points > 0 then
			self.Waypoints = points
			self.Index = 1
			self.Timer = self.TimeoutSeconds
			self.NeedMove = true
			self.State = "Walking"
		else
			self.State = "Failed"
		end
	end)
end

-- Starts walking to a new goal.
function PathFollower:Go(fromPosition, goal, agentSize)
	self.Goal = goal
	self.AgentSize = agentSize
	self.Attempts = 0
	self:Plan(fromPosition)
end

function PathFollower:Cancel()
	self.Request += 1
	self.State = "Idle"
end

function PathFollower:IsBusy()
	return self.State == "Planning" or self.State == "Walking"
end

-- Returns a MoveTo / Stop intent when something changes, otherwise nil.
function PathFollower:Step(position, dt)
	if self.State ~= "Walking" then
		return nil
	end
	local target = self.Waypoints[self.Index]
	if not target then
		self.State = "Done"
		return { Action = "Stop" }
	end
	local flatDistance = ((target - position) * Vector3.new(1, 0, 1)).Magnitude
	if flatDistance <= self.ReachedStuds then
		self.Index += 1
		self.Timer = self.TimeoutSeconds
		self.NeedMove = true
		return self:Step(position, 0)
	end
	self.Timer -= dt
	if self.Timer <= 0 then
		-- Stuck on the way: plan again from here, or give up.
		if self.Attempts < self.MaxAttempts then
			self:Plan(position)
		else
			self.State = "Failed"
		end
		return { Action = "Stop" }
	end
	if self.NeedMove then
		self.NeedMove = false
		return { Action = "MoveTo", Position = target }
	end
	return nil
end

return PathFollower
