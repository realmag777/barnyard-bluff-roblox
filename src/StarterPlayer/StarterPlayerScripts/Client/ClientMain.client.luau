-- ClientMain (client bootstrap)
-- Runs on each player's computer. It checks that the client can see the
-- shared modules and the remotes, then starts every controller: each
-- ModuleScript next to this script in the Client folder that has a Start()
-- function (for example RigAnimationController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local LOG_PREFIX = "[ClientMain]"

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local found = 0
local total = 0
for _, remoteName in pairs(Types.Remote) do
	total += 1
	if remotesFolder:FindFirstChild(remoteName) then
		found += 1
	end
end

local startedControllers = {}
for _, child in ipairs(script.Parent:GetChildren()) do
	if child:IsA("ModuleScript") then
		local controller = require(child)
		if type(controller.Start) == "function" then
			-- Each controller starts in its own thread, so one that waits for
			-- something (e.g. data from the server) does not hold up the rest.
			task.spawn(controller.Start, controller)
			table.insert(startedControllers, child.Name)
		end
	end
end

print(LOG_PREFIX, string.format(
	"Client ready: %d/%d remotes visible, seek phase is %d s, controllers: %s.",
	found,
	total,
	Config.Round.SeekPhaseSeconds,
	table.concat(startedControllers, ", ")
))
