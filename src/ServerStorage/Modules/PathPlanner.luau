-- PathPlanner
-- Asks PathfindingService for a way around fences and buildings. Computing
-- a path takes a moment, so it runs in its own thread and calls back when
-- done; a brain keeps thinking meanwhile and just checks for the result.

local PathfindingService = game:GetService("PathfindingService")

local PathPlanner = {}

local MAX_AGENT_RADIUS = 2

-- from, to:   Vector3 positions
-- agentSize:  size of the walker (Vector3). The path width uses its WIDTH
--             (X), not its length: a cow is long but fits through a gate.
--             Capped so even the biggest animal fits our 6-stud gates.
-- onDone:     called with a list of Vector3 waypoints, or nil if no path
function PathPlanner.Request(from, to, agentSize, onDone)
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = math.clamp(agentSize.X / 2, 1, MAX_AGENT_RADIUS),
			AgentHeight = agentSize.Y,
			AgentCanJump = false,
		})
		local ok = pcall(function()
			path:ComputeAsync(from, to)
		end)
		if not ok or path.Status ~= Enum.PathStatus.Success then
			onDone(nil)
			return
		end
		local points = {}
		for _, waypoint in ipairs(path:GetWaypoints()) do
			table.insert(points, waypoint.Position)
		end
		onDone(points)
	end)
end

return PathPlanner
