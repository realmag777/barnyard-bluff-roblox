-- ShowcaseService (debug tools, not game logic)
-- Two test stands, each switched on/off in Config.Debug:
--   ModelShowcase (stage 1): every animal and farmer on the baseplate,
--     walking back and forth, to look at models and animation.
--   PatrolFarmer (stage 3): one farmer NPC tagged "Seeker" walks all
--     patrol waypoints of the map (using pathfinding), so we can watch
--     herds flee from a seeker.
-- Real seekers and bots come in later stages and use brains instead.

local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local AnimalCatalog = require(ReplicatedStorage.Shared.AnimalCatalog)
local RigSpawner = require(ServerStorage.Modules.RigSpawner)
local MapService = require(script.Parent.MapService)

local Settings = Config.Debug
local LOG_PREFIX = "[ShowcaseService]"

local ShowcaseService = {}

-- Floating name tag so we know which model is which.
local function addLabel(model, text)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "ShowcaseLabel"
	billboard.Size = UDim2.fromOffset(120, 30)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, model:GetExtentsSize().Y * 0.5 + 1, 0)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.Parent = billboard
	billboard.Adornee = model.PrimaryPart
	billboard.Parent = model
end

-- Stage 1 stand ---------------------------------------------------------------

-- Walk forward, stand, walk back, stand, forever (until the model is gone).
local function walkBackAndForth(model, humanoid, startDelay)
	local home = model.PrimaryPart.Position
	local away = home + Vector3.new(0, 0, -Settings.ShowcaseWalkStuds)
	task.wait(startDelay)
	while model.Parent do
		for _, target in ipairs({ away, home }) do
			humanoid:MoveTo(target)
			humanoid.MoveToFinished:Wait()
			task.wait(Settings.ShowcaseIdleSeconds)
			if not model.Parent then
				return
			end
		end
	end
end

local function startModelShowcase()
	local folder = Instance.new("Folder")
	folder.Name = "Showcase"
	folder.Parent = Workspace
	local origin = Settings.ShowcaseOrigin
	local spacing = Settings.ShowcaseSpacingStuds

	for index, speciesName in ipairs(AnimalCatalog.Order) do
		local species = AnimalCatalog.Get(speciesName)
		local template = ServerStorage.Animals:FindFirstChild(species.ModelName)
		if template then
			local model, humanoid = RigSpawner.Spawn(template, origin + Vector3.new((index - 1) * spacing, 0, 0), 0, folder)
			humanoid.WalkSpeed = species.WalkSpeed
			addLabel(model, species.DisplayName)
			task.spawn(walkBackAndForth, model, humanoid, index * 0.8)
		end
	end
	for index = 1, Config.Seeker.FarmerVariantCount do
		local template = ServerStorage.Characters:FindFirstChild(Config.Seeker.FarmerModelPrefix .. index)
		if template then
			local position = origin + Vector3.new(index * spacing, 0, -Settings.ShowcaseWalkStuds - 12)
			local model, humanoid = RigSpawner.Spawn(template, position, 0, folder)
			humanoid.WalkSpeed = Config.Seeker.WalkSpeed
			addLabel(model, template.Name)
			task.spawn(walkBackAndForth, model, humanoid, index * 1.1)
		end
	end
end

-- Stage 3 stand ---------------------------------------------------------------

-- Walks along a path computed by PathfindingService (goes around fences).
local function walkPath(model, humanoid, goal)
	local path = PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 6,
		AgentCanJump = false,
	})
	local ok = pcall(function()
		path:ComputeAsync(model.PrimaryPart.Position, goal)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return false
	end
	for _, waypoint in ipairs(path:GetWaypoints()) do
		if not model.Parent then
			return false
		end
		humanoid:MoveTo(waypoint.Position)
		if not humanoid.MoveToFinished:Wait() then
			return false -- blocked for 8 seconds, give up on this goal
		end
	end
	return true
end

local function startPatrolFarmer(map)
	local spawnMarker = MapService:GetSpawn("SeekerRespawn")
	local template = ServerStorage.Characters:FindFirstChild(Config.Seeker.FarmerModelPrefix .. "1")
	if not spawnMarker or not template then
		warn(LOG_PREFIX, "Cannot start the patrol farmer (missing spawn or model)")
		return
	end
	local groundPosition = spawnMarker.Position - Vector3.new(0, spawnMarker.Size.Y / 2, 0)
	local model, humanoid = RigSpawner.Spawn(template, groundPosition, 0, map)
	model.Name = "DebugPatrolFarmer"
	humanoid.WalkSpeed = Config.Seeker.WalkSpeed
	model:AddTag("Seeker") -- PerceptionService treats it as a threat
	addLabel(model, "Test farmer")

	local waypoints = {}
	for _, area in ipairs(MapService:GetPatrolAreas()) do
		for _, position in ipairs(area.Waypoints) do
			table.insert(waypoints, position)
		end
	end
	print(LOG_PREFIX, "Patrol farmer walks", #waypoints, "waypoints")
	while model.Parent do
		for _, position in ipairs(waypoints) do
			if not model.Parent then
				return
			end
			walkPath(model, humanoid, position)
			task.wait(1)
		end
	end
end

function ShowcaseService:Init()
	if Settings.PatrolFarmer then
		MapService.MapLoaded:Connect(startPatrolFarmer)
	end
end

function ShowcaseService:Start()
	if Settings.ModelShowcase then
		startModelShowcase()
		print(LOG_PREFIX, "Model showcase is on")
	end
end

return ShowcaseService
