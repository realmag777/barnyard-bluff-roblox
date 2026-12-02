-- BrainRegistry
-- Maps brain names to brain modules: every ModuleScript in this folder
-- (except this one) is a brain, and its name is the brain's name.
-- Swapping an entity's brain is therefore just a different name, chosen in
-- Config.Brains (per role, per bot or per difficulty).
--
-- Every brain module provides:
--   Brain.new(entity, params) -> brain
--   brain:Tick(perception, dt) -> intent or nil
--   brain:OnEvent(event)        -- e.g. { Name = "Converted" }
--   brain:Destroy()
--   brain.State                 -- short text for debugging ("Idle", ...)

local BrainRegistry = {}

local REQUIRED_FUNCTIONS = { "new", "Tick", "OnEvent", "Destroy" }

local loadedBrains = {}

-- Returns the brain module for a name, or errors with a clear message.
function BrainRegistry.Get(brainName)
	if loadedBrains[brainName] then
		return loadedBrains[brainName]
	end
	local moduleScript = script.Parent:FindFirstChild(brainName)
	if not moduleScript or moduleScript == script or not moduleScript:IsA("ModuleScript") then
		error("BrainRegistry: no brain named " .. tostring(brainName))
	end
	local brainModule = require(moduleScript)
	for _, functionName in ipairs(REQUIRED_FUNCTIONS) do
		if type(brainModule[functionName]) ~= "function" then
			error("BrainRegistry: brain " .. brainName .. " has no " .. functionName)
		end
	end
	loadedBrains[brainName] = brainModule
	return brainModule
end

-- Creates a new brain instance for an entity.
function BrainRegistry.Create(brainName, entity, params)
	return BrainRegistry.Get(brainName).new(entity, params)
end

return BrainRegistry
