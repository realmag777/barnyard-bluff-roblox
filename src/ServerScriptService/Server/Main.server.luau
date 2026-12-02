-- Main (server bootstrap)
-- The only server Script in the game. It does no game logic itself; it
-- checks that the shared setup is in place and starts every service.
--
-- How services start: each ModuleScript in ServerScriptService/Services is
-- loaded, then Init() is called on all of them (set up, no talking to other
-- services yet), then Start() on all of them (begin working). Two passes mean
-- services can safely use each other during Start().

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local LOG_PREFIX = "[Main]"

-- Setup checks -------------------------------------------------------------

-- Every remote name listed in Types must exist in ReplicatedStorage/Remotes.
local function checkRemotes()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	local missing = {}
	for _, remoteName in pairs(Types.Remote) do
		if not remotesFolder:FindFirstChild(remoteName) then
			table.insert(missing, remoteName)
		end
	end
	if #missing > 0 then
		warn(LOG_PREFIX, "Missing remotes:", table.concat(missing, ", "))
		return false
	end
	return true
end

-- Every species in AnimalCatalog.Order must have a catalog entry.
local function checkCatalog()
	local ok = true
	for _, speciesName in ipairs(AnimalCatalog.Order) do
		if not AnimalCatalog.IsValid(speciesName) then
			warn(LOG_PREFIX, "AnimalCatalog has no entry for", speciesName)
			ok = false
		end
	end
	return ok
end

-- The difficulty preset named in Config must exist.
local function checkConfig()
	local presetName = Config.Difficulty.Current
	if not Config.Difficulty.Presets[presetName] then
		warn(LOG_PREFIX, "Unknown difficulty preset:", presetName)
		return false
	end
	return true
end

-- Service loading ----------------------------------------------------------

local function loadServices()
	local servicesFolder = ServerScriptService:WaitForChild("Services")
	local services = {}
	for _, child in ipairs(servicesFolder:GetChildren()) do
		if child:IsA("ModuleScript") then
			services[child.Name] = require(child)
		end
	end
	return services
end

local function callOnAll(services, methodName)
	for serviceName, service in pairs(services) do
		if type(service[methodName]) == "function" then
			service[methodName](service)
		else
			warn(LOG_PREFIX, serviceName, "has no", methodName, "function")
		end
	end
end

local function countKeys(dictionary)
	local count = 0
	for _ in pairs(dictionary) do
		count += 1
	end
	return count
end

-- Bootstrap ----------------------------------------------------------------

local setupOk = checkRemotes() and checkCatalog() and checkConfig()
if not setupOk then
	warn(LOG_PREFIX, "Setup check failed, services were not started.")
	return
end

local services = loadServices()
callOnAll(services, "Init")
callOnAll(services, "Start")

print(LOG_PREFIX, string.format(
	"Barnyard Bluff server ready: %d species, %d services, difficulty %s.",
	#AnimalCatalog.Order,
	countKeys(services),
	Config.Difficulty.Current
))
