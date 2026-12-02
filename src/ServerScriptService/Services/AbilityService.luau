-- AbilityService
-- Runs abilities (Blaster now, Taunt in stage 8, our own ideas later).
-- Every ModuleScript in ServerStorage/Abilities is one ability and
-- declares (see Types.AbilityDefinition):
--   Name, AllowedRoles, AllowedPhases, CooldownSeconds,
--   Validate(participant, params, context) -> boolean
--   Execute(participant, params, context)
-- The common checks live here, so a new ability (an egg launcher for
-- chickens?) is just a new module plus a Config entry.
--
-- Humans: RequestUseAbility remote -> ActionService -> UseAbility handler.
-- Bots: brain intent { Action = "UseAbility", AbilityName, Params }
--       -> ActionService -> the same handler.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local ActionService = require(script.Parent.ActionService)
local ParticipantService = require(script.Parent.ParticipantService)
local PerceptionService = require(script.Parent.PerceptionService)
local SeekerService = require(script.Parent.SeekerService)
local ScoreService = require(script.Parent.ScoreService)
local BrainService = require(script.Parent.BrainService)

local LOG_PREFIX = "[AbilityService]"

local AbilityService = {}

local abilities = {} -- [name] = ability module
local lastUse = {} -- [participantId .. "/" .. abilityName] = os.clock()
local context = nil -- what abilities may use (built in Init)

local function currentPhase()
	local roundState = ReplicatedStorage:FindFirstChild("RoundState")
	return roundState and roundState:GetAttribute("Phase")
end

-- Tries to use an ability. Returns true if it was used.
function AbilityService:Use(participant, abilityName, params)
	local ability = abilities[abilityName]
	if not ability or type(params) ~= "table" then
		return false
	end
	if not table.find(ability.AllowedRoles, participant.Role) then
		return false
	end
	if not table.find(ability.AllowedPhases, currentPhase()) then
		return false
	end
	if participant.Stunned or participant.Caught then
		return false
	end
	local key = participant.Id .. "/" .. abilityName
	local last = lastUse[key]
	if last and os.clock() - last < ability.CooldownSeconds then
		return false
	end
	if not ability.Validate(participant, params, context) then
		return false
	end
	lastUse[key] = os.clock()
	ability.Execute(participant, params, context)
	return true
end

local function onRemoteRequest(player, abilityName, params)
	local participant = ParticipantService:GetByPlayer(player)
	if participant and type(abilityName) == "string" then
		ActionService:ExecuteForParticipant(participant, {
			Action = "UseAbility",
			AbilityName = abilityName,
			Params = params,
		})
	end
end

function AbilityService:Init()
	for _, moduleScript in ipairs(ServerStorage.Abilities:GetChildren()) do
		if moduleScript:IsA("ModuleScript") then
			local ability = require(moduleScript)
			abilities[ability.Name] = ability
		end
	end
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local feedbackRemote = remotes[Types.Remote.AbilityFeedback]
	context = {
		Participants = ParticipantService,
		Perception = PerceptionService,
		Seekers = SeekerService,
		Score = ScoreService,
		-- Tell every client what happened, so they can show effects, and
		-- tell a bot shooter's brain how its shot went.
		SendFeedback = function(payload)
			feedbackRemote:FireAllClients(payload)
			local shooter = payload.ShooterId and ParticipantService:GetById(payload.ShooterId)
			if shooter and shooter.Entity then
				BrainService:SendEvent(shooter.Entity, { Name = "ShotResult", Result = payload.Result })
			end
		end,
	}
	ActionService:RegisterHandler("UseAbility", function(participant, intent)
		return self:Use(participant, intent.AbilityName, intent.Params)
	end)
	remotes[Types.Remote.RequestUseAbility].OnServerEvent:Connect(onRemoteRequest)
	local names = {}
	for name in pairs(abilities) do
		table.insert(names, name)
	end
	print(LOG_PREFIX, "Abilities:", table.concat(names, ", "))
end

function AbilityService:Start() end

return AbilityService
