-- HerdService
-- When a map is loaded, fills every herd zone with NPC animals of the
-- zone's species and gives each animal a brain. When the map goes away,
-- the herds go with it.
--
-- Herd size: random between the species' HerdSizeMin and HerdSizeMax in
-- AnimalCatalog, times Config.Herds.SizeScale. Number of herds per zone:
-- the zone's HerdCount attribute in the map.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local AnimalCatalog = require(ReplicatedStorage.Shared.AnimalCatalog)
local RigSpawner = require(ServerStorage.Modules.RigSpawner)
local MapService = require(script.Parent.MapService)
local BrainService = require(script.Parent.BrainService)

local LOG_PREFIX = "[HerdService]"
local HERD_TAG = "HerdAnimal"

local HerdService = {}

local herdFolder = nil
local spawnedEntities = {}
local random = Random.new()
local herdsReady = false -- true once every herd of the current map exists

local function spawnAnimal(species, zone, groundPosition, herdId, number)
	local template = ServerStorage.Animals:FindFirstChild(species.ModelName)
	if not template then
		warn(LOG_PREFIX, "No model for", species.ModelName)
		return
	end
	local model, humanoid = RigSpawner.Spawn(template, groundPosition, random:NextNumber(0, 2 * math.pi), herdFolder)
	humanoid.WalkSpeed = species.WalkSpeed
	local entityId = herdId .. "_" .. number
	model.Name = entityId
	model:SetAttribute("EntityId", entityId)
	model:SetAttribute("HerdId", herdId)
	model:AddTag(HERD_TAG)
	model:AddTag("Animal") -- anything that looks like an animal (bots look at these)

	local entity = {
		Id = entityId,
		Kind = "Herd",
		Model = model,
		Humanoid = humanoid,
		Root = model.PrimaryPart,
		Species = zone.Species, -- the species name, not the model name
		HerdId = herdId,
	}
	BrainService:Register(entity, Config.Brains.HerdAnimal, {
		ZoneCFrame = zone.Part.CFrame,
		ZoneSize = zone.Part.Size,
		Species = species,
		Seed = random:NextInteger(1, 1e9),
	})
	table.insert(spawnedEntities, entity)
end

local function spawnHerds()
	herdsReady = false
	if not Config.Herds.SpawnHerds then
		herdsReady = true
		return
	end
	herdFolder = Instance.new("Folder")
	herdFolder.Name = "Herds"
	herdFolder.Parent = Workspace

	local total = 0
	for _, zone in ipairs(MapService:GetHerdZones()) do
		local species = AnimalCatalog.Get(zone.Species)
		if not species then
			warn(LOG_PREFIX, "Zone", zone.Id, "has unknown species", tostring(zone.Species))
			continue
		end
		for herdNumber = 1, zone.HerdCount do
			local herdId = zone.Id .. "_herd" .. herdNumber
			local size = math.max(1, math.round(random:NextInteger(species.HerdSizeMin, species.HerdSizeMax) * Config.Herds.SizeScale))
			local center = MapService:RandomPointInBox(zone.Part, random)
			for number = 1, size do
				local angle = random:NextNumber(0, 2 * math.pi)
				local distance = random:NextNumber(0, Config.Herds.FlockRadiusStuds / 2)
				local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
				local groundPosition = zone.Part.CFrame:PointToWorldSpace(
					zone.Part.CFrame:PointToObjectSpace(center + offset) * Vector3.new(1, 0, 1)
						- Vector3.new(0, zone.Part.Size.Y / 2, 0)
				)
				spawnAnimal(species, zone, groundPosition, herdId, number)
				total += 1
			end
			task.wait() -- spread the work over frames
		end
	end
	print(LOG_PREFIX, "Spawned", total, "animals")
	herdsReady = true
end

local function removeHerds()
	herdsReady = false
	for _, entity in ipairs(spawnedEntities) do
		BrainService:Unregister(entity)
	end
	table.clear(spawnedEntities)
	if herdFolder then
		herdFolder:Destroy()
		herdFolder = nil
	end
end

function HerdService:GetAnimals()
	return spawnedEntities
end

-- Waits (up to timeoutSeconds) until all herds of the map exist.
function HerdService:WaitUntilReady(timeoutSeconds)
	local waited = 0
	while not herdsReady and waited < timeoutSeconds do
		waited += task.wait(0.1)
	end
	return herdsReady
end

function HerdService:Init()
	-- Connect in Init so we never miss a map loaded during Start.
	MapService.MapLoaded:Connect(spawnHerds)
	MapService.MapUnloaded:Connect(removeHerds)
end

function HerdService:Start() end

return HerdService
