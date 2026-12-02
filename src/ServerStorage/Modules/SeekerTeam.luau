-- SeekerTeam
-- A shared notice board for seeker bots: which patrol area each one is
-- sweeping. A bot looking for its next area picks the one the fewest team
-- mates are in, so several bot farmers split the map instead of all
-- walking the same fields. (Real players could talk to each other too, so
-- this is fair team knowledge, not cheating.)

local SeekerTeam = {}

local claims = {} -- [entityId] = areaId

function SeekerTeam.Claim(entityId, areaId)
	claims[entityId] = areaId
end

function SeekerTeam.Release(entityId)
	claims[entityId] = nil
end

-- Picks the area with the fewest other seekers in it (ties: the nearest).
-- areas = { { Id, Waypoints = { Vector3, ... } } }
function SeekerTeam.PickArea(entityId, areas, fromPosition)
	local counts = {}
	for otherId, areaId in pairs(claims) do
		if otherId ~= entityId then
			counts[areaId] = (counts[areaId] or 0) + 1
		end
	end
	local best, bestCount, bestDistance = nil, math.huge, math.huge
	for _, area in ipairs(areas) do
		local count = counts[area.Id] or 0
		local first = area.Waypoints[1]
		local distance = if first then (first - fromPosition).Magnitude else math.huge
		if count < bestCount or (count == bestCount and distance < bestDistance) then
			best, bestCount, bestDistance = area, count, distance
		end
	end
	if best then
		claims[entityId] = best.Id
	end
	return best
end

return SeekerTeam
