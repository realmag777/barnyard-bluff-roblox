-- DisguiseService
-- Turns hiders into animals.
--   - Humans click an animal in the disguise menu -> RequestChooseDisguise
--     remote -> ActionService -> ChooseDisguise handler below.
--   - Bots return the intent { Action = "ChooseDisguise", Species = ... }
--     from their brain -> ActionService -> the same handler.
-- The handler checks: the participant is a hider, the phase allows it
-- (Hide; Seek only if Config.Disguise.AllowChangeDuringSeek), the species
-- exists, and the cooldown has passed. Then the character is swapped for
-- a copy of the animal model from ServerStorage/Animals.
-- When a participant stops being a hider (round over, converted), the
-- normal look comes back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local AnimalCatalog = require(ReplicatedStorage.Shared.AnimalCatalog)
local Types = require(ReplicatedStorage.Shared.Types)
local ParticipantService = require(script.Parent.ParticipantService)
local RoleService = require(script.Parent.RoleService)
local ActionService = require(script.Parent.ActionService)

local Settings = Config.Disguise
local LOG_PREFIX = "[DisguiseService]"

local DisguiseService = {}

local lastChange = {} -- [participantId] = os.clock() of the last change
local random = Random.new()

-- The phase comes from the RoundState mirror (no require of RoundService,
-- which would make the services depend on each other in a circle).
local function currentPhase()
	local roundState = ReplicatedStorage:FindFirstChild("RoundState")
	return roundState and roundState:GetAttribute("Phase")
end

local function phaseAllowsChange()
	local phase = currentPhase()
	return phase == Types.RoundPhase.Hide
		or (phase == Types.RoundPhase.Seek and Settings.AllowChangeDuringSeek)
end

-- Swaps the character for the animal, no checks (callers check).
local function applyDisguise(participant, speciesName)
	local species = AnimalCatalog.Get(speciesName)
	local template = ServerStorage.Animals:FindFirstChild(species.ModelName)
	if not template then
		warn(LOG_PREFIX, "No model for", speciesName)
		return false
	end
	local model = template:Clone()
	-- Same "Animal" tag as the NPC animals: bots must not be able to tell
	-- a disguised hider apart by its tags.
	model:AddTag("Animal")
	ParticipantService:SwapCharacter(participant, model)
	model:FindFirstChildOfClass("Humanoid").WalkSpeed = species.WalkSpeed
	ParticipantService:SetField(participant, "Species", speciesName)
	lastChange[participant.Id] = os.clock()
	return true
end

-- The ChooseDisguise action (for humans and bots alike).
local function onChooseDisguise(participant, intent)
	local speciesName = intent.Species
	if participant.Role ~= Types.Role.Hider then
		return false
	end
	if not phaseAllowsChange() then
		return false
	end
	if type(speciesName) ~= "string" or not AnimalCatalog.IsValid(speciesName) then
		return false
	end
	if speciesName == participant.Species then
		return true -- already this animal
	end
	local last = lastChange[participant.Id]
	if last and os.clock() - last < Settings.ChangeCooldownSeconds then
		return false
	end
	return applyDisguise(participant, speciesName)
end

-- Request from a human's disguise menu.
local function onRemoteRequest(player, speciesName)
	local participant = ParticipantService:GetByPlayer(player)
	if participant then
		ActionService:ExecuteForParticipant(participant, {
			Action = "ChooseDisguise",
			Species = speciesName,
		})
	end
end

local function undisguise(participant)
	if participant.Species == nil then
		return
	end
	ParticipantService:SetField(participant, "Species", nil)
	ParticipantService:RestoreDefaultCharacter(participant)
end

local function onRoleChanged(participant, oldRole, newRole)
	if oldRole == Types.Role.Hider and newRole ~= Types.Role.Hider then
		if newRole == Types.Role.Seeker then
			-- Caught: SeekerService swaps the animal straight into a farmer,
			-- so only forget the species here.
			ParticipantService:SetField(participant, "Species", nil)
		else
			undisguise(participant)
		end
	end
end

-- A disguised human respawned as a normal avatar (for example after
-- falling off the map): put the disguise back on.
local function onCharacterAdded(participant, character)
	if character:GetAttribute("SwappedCharacter") then
		return -- this is our own swap
	end
	if participant.Role == Types.Role.Hider and participant.Species then
		task.defer(applyDisguise, participant, participant.Species)
	end
end

-- Called by RoundService when Hide ends: hiders who did not choose get a
-- random animal, so nobody runs around as a human among the herds.
function DisguiseService:EnsureAllHidersDisguised()
	if not Settings.AutoPickAtSeekStart then
		return
	end
	for _, hider in ipairs(RoleService:GetByRole(Types.Role.Hider)) do
		if not hider.Species then
			local speciesName = AnimalCatalog.Order[random:NextInteger(1, #AnimalCatalog.Order)]
			applyDisguise(hider, speciesName)
			print(LOG_PREFIX, hider.DisplayName, "did not choose; random animal:", speciesName)
		end
	end
end

function DisguiseService:Init()
	ActionService:RegisterHandler("ChooseDisguise", onChooseDisguise)
	RoleService.RoleChanged:Connect(onRoleChanged)
	ParticipantService.CharacterAdded:Connect(onCharacterAdded)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	remotes[Types.Remote.RequestChooseDisguise].OnServerEvent:Connect(onRemoteRequest)
end

function DisguiseService:Start() end

return DisguiseService
