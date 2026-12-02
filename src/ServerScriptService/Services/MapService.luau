-- MapService
-- Loads a map from ServerStorage/Maps into the world and answers questions
-- about it: where the herd zones, hiding spots, patrol areas, waypoints and
-- spawns are. Brains (stage 3, 9) and later AI agents only use the stable
-- ids from here, never raw map parts.
--
-- A map model contains:
--   Ground, Structures, Fences, Nature   what you see and walk on
--   Boundary                             invisible walls (EntranceBarrier is the gate)
--   Markers/HerdZones                    boxes, attributes Id, Species, HerdCount
--   Markers/HidingSpots                  attributes Id, Cover (0..1), NearZone
--   Markers/PatrolAreas                  boxes, attribute Id
--   Markers/Waypoints                    attributes Id, AreaId, Order
--   Markers/Spawns                       SeekerPenSpawn, SeekerRespawn, HiderSpawn1..N
--   Structures/SeekerPen/PenGate         the gate seekers wait behind

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)

local LOG_PREFIX = "[MapService]"
local LOADED_MAP_NAME = "CurrentMap"

-- Colors used when Config.Debug.ShowMapMarkers is on.
local MARKER_COLORS = {
	HerdZones = Color3.fromRGB(255, 200, 0),
	HidingSpots = Color3.fromRGB(0, 200, 255),
	PatrolAreas = Color3.fromRGB(255, 80, 80),
	Waypoints = Color3.fromRGB(255, 80, 80),
	Spawns = Color3.fromRGB(180, 80, 255),
}
-- Big boxes get no name tag and stay very faint, so they do not hide the map.
local FAINT_FOLDERS = { HerdZones = true, PatrolAreas = true }

local MapService = {}

-- Fired with the map model after it is placed in the world.
MapService.MapLoaded = Signal.new()
-- Fired just before the current map is removed.
MapService.MapUnloaded = Signal.new()

local currentMap = nil

-- Helpers ------------------------------------------------------------------

local function markerFolder(folderName)
	if not currentMap then
		return nil
	end
	return currentMap.Markers:FindFirstChild(folderName)
end

local function addNameTag(part, text)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "MarkerLabel"
	billboard.Size = UDim2.fromOffset(140, 24)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	billboard.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.2
	label.Font = Enum.Font.GothamBold
	label.Parent = billboard
	billboard.Parent = part
end

local function showMarkers(map)
	for folderName, color in pairs(MARKER_COLORS) do
		local folder = map.Markers:FindFirstChild(folderName)
		if folder then
			for _, part in ipairs(folder:GetChildren()) do
				part.Color = color
				if FAINT_FOLDERS[folderName] then
					part.Transparency = 0.92
				else
					part.Transparency = Config.Maps.MarkerDebugTransparency
					addNameTag(part, part:GetAttribute("Id") or part.Name)
				end
			end
		end
	end
end

-- Loading ------------------------------------------------------------------

-- Puts a copy of ServerStorage/Maps/<mapName> into the world at
-- Config.Maps.MapOrigin. Unloads the previous map first.
function MapService:LoadMap(mapName)
	local template = ServerStorage.Maps:FindFirstChild(mapName)
	if not template then
		warn(LOG_PREFIX, "Unknown map:", mapName)
		return nil
	end
	self:UnloadMap()

	local map = template:Clone()
	map.Name = LOADED_MAP_NAME
	map:SetAttribute("SourceMap", mapName)
	map:PivotTo(CFrame.new(Config.Maps.MapOrigin))
	if Config.Debug.ShowMapMarkers then
		showMarkers(map)
	end
	map.Parent = Workspace
	currentMap = map
	self:SetEntranceOpen(Config.Debug.MapEntranceOpen)
	print(LOG_PREFIX, "Loaded", mapName)
	self.MapLoaded:Fire(map)
	return map
end

function MapService:UnloadMap()
	if currentMap then
		self.MapUnloaded:Fire(currentMap)
		currentMap:Destroy()
		currentMap = nil
	end
end

function MapService:GetCurrentMap()
	return currentMap
end

-- Opens or closes the invisible barrier in the farm's entrance gap.
function MapService:SetEntranceOpen(isOpen)
	if not currentMap then
		return
	end
	local barrier = currentMap.Boundary:FindFirstChild("EntranceBarrier")
	if barrier then
		barrier.CanCollide = not isOpen
	end
end

-- Opens or closes the seeker pen gate. Closed: solid. Open: walk-through
-- and see-through.
function MapService:SetPenGateOpen(isOpen)
	if not currentMap then
		return
	end
	local gate = currentMap.Structures.SeekerPen:FindFirstChild("PenGate")
	if gate then
		gate.CanCollide = not isOpen
		gate.Transparency = if isOpen then 0.8 else 0
	end
end

-- The parts brains use as "the whole map" and "inside the pen" areas.
function MapService:GetGroundPart()
	return currentMap and currentMap.Ground:FindFirstChild("Grass")
end

function MapService:GetPenFloor()
	return currentMap and currentMap.Structures.SeekerPen:FindFirstChild("Floor")
end

-- Queries (all return plain tables with stable ids) ------------------------

-- { { Id, Species, HerdCount, Part } }
function MapService:GetHerdZones()
	local zones = {}
	local folder = markerFolder("HerdZones")
	for _, part in ipairs(folder and folder:GetChildren() or {}) do
		table.insert(zones, {
			Id = part:GetAttribute("Id"),
			Species = part:GetAttribute("Species"),
			HerdCount = part:GetAttribute("HerdCount") or 1,
			Part = part,
		})
	end
	return zones
end

-- { { Id, Position, Cover, NearZone } }
function MapService:GetHidingSpots()
	local spots = {}
	local folder = markerFolder("HidingSpots")
	for _, part in ipairs(folder and folder:GetChildren() or {}) do
		table.insert(spots, {
			Id = part:GetAttribute("Id"),
			Position = part.Position,
			Cover = part:GetAttribute("Cover") or 0,
			NearZone = part:GetAttribute("NearZone"),
		})
	end
	return spots
end

-- { { Id, Part, Waypoints = { Position, ... } in order } }
function MapService:GetPatrolAreas()
	local areas = {}
	local areaFolder = markerFolder("PatrolAreas")
	local waypointFolder = markerFolder("Waypoints")
	for _, part in ipairs(areaFolder and areaFolder:GetChildren() or {}) do
		local areaId = part:GetAttribute("Id")
		local waypoints = {}
		for _, waypoint in ipairs(waypointFolder and waypointFolder:GetChildren() or {}) do
			if waypoint:GetAttribute("AreaId") == areaId then
				table.insert(waypoints, waypoint)
			end
		end
		table.sort(waypoints, function(a, b)
			return a:GetAttribute("Order") < b:GetAttribute("Order")
		end)
		local positions = {}
		for _, waypoint in ipairs(waypoints) do
			table.insert(positions, waypoint.Position)
		end
		table.insert(areas, { Id = areaId, Part = part, Waypoints = positions })
	end
	return areas
end

-- Returns the spawn marker part by name (e.g. "SeekerPenSpawn").
function MapService:GetSpawn(spawnName)
	local folder = markerFolder("Spawns")
	return folder and folder:FindFirstChild(spawnName)
end

-- { part, part, ... } of every HiderSpawnN marker.
function MapService:GetHiderSpawns()
	local result = {}
	local folder = markerFolder("Spawns")
	for _, part in ipairs(folder and folder:GetChildren() or {}) do
		if part:GetAttribute("Role") == "Hider" then
			table.insert(result, part)
		end
	end
	return result
end

-- A random ground-level point inside a box marker (zone or patrol area).
function MapService:RandomPointInBox(part, random)
	local half = part.Size / 2
	local localPoint = Vector3.new(
		random:NextNumber(-half.X, half.X),
		-half.Y,
		random:NextNumber(-half.Z, half.Z)
	)
	return part.CFrame:PointToWorldSpace(localPoint)
end

-- Lifecycle ----------------------------------------------------------------

function MapService:Init()
	-- Nothing to prepare.
end

function MapService:Start()
	if Config.Debug.AutoLoadMap then
		self:LoadMap(Config.Debug.AutoLoadMap)
	end
end

return MapService
