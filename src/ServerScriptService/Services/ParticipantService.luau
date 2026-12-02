-- ParticipantService
-- The ONLY place in the game that knows about the Players service.
-- Real players and bots both become "participants" here, with the same
-- fields (see Types.Participant). Round, role, scoring and UI logic only
-- ever work with participants, so they never care who is human.
--
-- Bots: FillBots() adds or removes bots so that humans + bots =
-- Config.Participants.TargetParticipants. It is called at each round start
-- (stage 5); a human who joins frees one bot slot at the next call.
--
-- For the client UI every participant is mirrored as a Configuration in
-- ReplicatedStorage/ParticipantsState (attributes: DisplayName, Kind,
-- Role, Species, Score, Alive).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)
local RigSpawner = require(ServerStorage.Modules.RigSpawner)
local BotAnimator = require(ServerStorage.Modules.BotAnimator)
local BrainService = require(script.Parent.BrainService)

local Settings = Config.Participants
local LOG_PREFIX = "[ParticipantService]"

-- Fields the clients can see (mirrored as attributes). Species is NOT
-- mirrored on purpose: it would tell every seeker which animal each hider
-- is. A player sees their own species on their own character model.
local REPLICATED_FIELDS = {
	DisplayName = true, Kind = true, Role = true, Score = true, Alive = true, Health = true,
	-- This round only (reset at each round start): for the results screen.
	RoundPoints = true, RoundCatches = true, RoundTaunts = true,
}

local ParticipantService = {}

ParticipantService.ParticipantAdded = Signal.new() -- (participant)
ParticipantService.ParticipantRemoving = Signal.new() -- (participant)
ParticipantService.ParticipantChanged = Signal.new() -- (participant, fieldName)
-- A human's character (re)spawned. Bots never respawn on their own.
ParticipantService.CharacterAdded = Signal.new() -- (participant, character)

local participants = {} -- [Id] = participant
local joinOrder = {} -- Ids, oldest first (used to pick which bot leaves)
local stateFolder = nil
local botFolder = nil
local nextBotNumber = 1
local random = Random.new()
local isFilling = false -- FillBots must never run twice at the same time

-- Registration ---------------------------------------------------------------

local function register(participant)
	participants[participant.Id] = participant
	table.insert(joinOrder, participant.Id)
	local state = Instance.new("Configuration")
	state.Name = participant.Id
	for fieldName in pairs(REPLICATED_FIELDS) do
		local value = participant[fieldName]
		state:SetAttribute(fieldName, if value == nil then "" else value)
	end
	state.Parent = stateFolder
	ParticipantService.ParticipantAdded:Fire(participant)
end

local function unregister(participant)
	ParticipantService.ParticipantRemoving:Fire(participant)
	participants[participant.Id] = nil
	local index = table.find(joinOrder, participant.Id)
	if index then
		table.remove(joinOrder, index)
	end
	local state = stateFolder:FindFirstChild(participant.Id)
	if state then
		state:Destroy()
	end
end

local function newParticipant(id, displayName, kind)
	return {
		Id = id,
		DisplayName = displayName,
		Kind = kind,
		Player = nil,
		Character = nil,
		Role = nil, -- nil = waiting in the lobby
		Species = nil,
		Alive = true,
		Health = Config.Seeker.MaxHealth,
		Score = 0,
		RoundPoints = 0,
		RoundCatches = 0,
		RoundTaunts = 0,
		BrainName = nil,
	}
end

-- Humans -------------------------------------------------------------------

local function onPlayerAdded(player)
	local participant = newParticipant("player_" .. player.UserId, player.DisplayName, "Player")
	participant.Player = player
	participant.Character = player.Character
	player.CharacterAdded:Connect(function(character)
		participant.Character = character
		ParticipantService.CharacterAdded:Fire(participant, character)
	end)
	register(participant)
	print(LOG_PREFIX, player.DisplayName, "joined")
end

local function onPlayerRemoving(player)
	local participant = participants["player_" .. player.UserId]
	if participant then
		unregister(participant)
		print(LOG_PREFIX, player.DisplayName, "left")
	end
end

-- Bots ---------------------------------------------------------------------

local function pickBotName()
	local used = {}
	for _, participant in pairs(participants) do
		used[participant.DisplayName] = true
	end
	local free = {}
	for _, name in ipairs(Settings.BotNames) do
		if not used[name] then
			table.insert(free, name)
		end
	end
	if #free > 0 then
		return free[random:NextInteger(1, #free)]
	end
	return "Bot " .. nextBotNumber
end

local function pickColor(list)
	return list[random:NextInteger(1, #list)]
end

-- Builds a plain Roblox character in random colors.
local function createBotCharacter(participant)
	local look = Settings.BotLook
	local description = Instance.new("HumanoidDescription")
	local skin = pickColor(look.SkinColors)
	local shirt = pickColor(look.ShirtColors)
	local pants = pickColor(look.PantsColors)
	description.HeadColor = skin
	description.LeftArmColor = skin
	description.RightArmColor = skin
	description.TorsoColor = shirt
	description.LeftLegColor = pants
	description.RightLegColor = pants
	local model = Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	model.Name = participant.Id
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayName = participant.DisplayName .. Settings.BotNameSuffix
	model:SetAttribute("ParticipantId", participant.Id)
	return model
end

local function randomLobbyPoint()
	local deck = Workspace.Lobby.Deck
	local half = deck.Size / 2 - Vector3.new(Config.Lobby.EdgeMarginStuds, 0, Config.Lobby.EdgeMarginStuds)
	return deck.CFrame:PointToWorldSpace(Vector3.new(
		random:NextNumber(-half.X, half.X),
		deck.Size.Y / 2,
		random:NextNumber(-half.Z, half.Z)
	))
end

-- Puts a bot's character in the lobby and gives it the lobby brain.
function ParticipantService:SpawnBotInLobby(participant)
	if participant.Entity then
		BrainService:Unregister(participant.Entity)
	end
	if participant.Character then
		participant.Character:Destroy()
	end
	local model = createBotCharacter(participant)
	local _, humanoid = RigSpawner.Place(model, randomLobbyPoint(), random:NextNumber(0, 2 * math.pi), botFolder)
	BotAnimator.Attach(model)
	participant.Character = model

	local deck = Workspace.Lobby.Deck
	local entity = {
		Id = participant.Id,
		Kind = "Bot",
		Model = model,
		Humanoid = humanoid,
		Root = model.PrimaryPart,
		Participant = participant,
	}
	participant.Entity = entity
	participant.BrainName = Config.Brains.BotLobby
	BrainService:Register(entity, Config.Brains.BotLobby, {
		AreaCFrame = deck.CFrame,
		AreaSize = deck.Size,
		Seed = random:NextInteger(1, 1e9),
	})
end

-- Moves a participant's character so its feet stand on groundPosition.
-- Works the same for humans and bots.
function ParticipantService:TeleportTo(participant, groundPosition, yawRadians)
	local character = participant.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if not humanoid or not root then
		return false
	end
	local rootHeight = humanoid.HipHeight + root.Size.Y / 2
	character:PivotTo(CFrame.new(groundPosition + Vector3.new(0, rootHeight, 0)) * CFrame.Angles(0, yawRadians or 0, 0))
	-- Stop any walk that was heading somewhere else.
	humanoid:MoveTo(root.Position)
	return true
end

-- Character swapping (disguise now, farmer in stage 7) ------------------------

local function groundBelow(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if not humanoid or not root then
		return nil, 0
	end
	local ground = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	local look = root.CFrame.LookVector
	return ground, math.atan2(-look.X, -look.Z)
end

-- Puts newModel in the world where the participant's current character
-- stands and makes it the participant's character. The old one is removed.
-- The new model is marked SwappedCharacter = true so other services know
-- this is a swap, not a respawn.
function ParticipantService:SwapCharacter(participant, newModel)
	local old = participant.Character
	local ground, yaw = groundBelow(old)
	ground = ground or randomLobbyPoint()
	newModel:SetAttribute("SwappedCharacter", true)
	newModel:SetAttribute("ParticipantId", participant.Id)

	if participant.Kind == "Player" then
		local player = participant.Player
		newModel.Name = player.Name
		RigSpawner.Place(newModel, ground, yaw, Workspace)
		-- Remember the new character right away: player.CharacterAdded
		-- arrives a moment later (deferred events), and code running in
		-- between (e.g. a teleport) must already move the new model.
		participant.Character = newModel
		player.Character = newModel -- fires CharacterAdded (later)
		newModel.PrimaryPart:SetNetworkOwner(player) -- the player steers it
	else
		newModel.Name = participant.Id
		local _, humanoid = RigSpawner.Place(newModel, ground, yaw, botFolder)
		participant.Character = newModel
		local entity = participant.Entity
		if entity then
			entity.Model = newModel
			entity.Humanoid = humanoid
			entity.Root = newModel.PrimaryPart
			entity.StateTag = nil
		end
	end
	if old and old ~= newModel then
		old:Destroy()
	end
	if participant.Kind == "Bot" then
		-- Humans get this through player.CharacterAdded; bots need it too
		-- (for example to move the "Seeker" tag to the new model).
		ParticipantService.CharacterAdded:Fire(participant, newModel)
	end
end

-- Gives the participant their normal look back (plain Roblox character).
function ParticipantService:RestoreDefaultCharacter(participant)
	local character = participant.Character
	if not character or not character:GetAttribute("SwappedCharacter") then
		return -- already normal
	end
	if participant.Kind == "Player" then
		-- A fresh avatar; Roblox spawns it at the lobby SpawnLocation.
		participant.Player:LoadCharacter()
	else
		local model = createBotCharacter(participant)
		self:SwapCharacter(participant, model)
		model:SetAttribute("SwappedCharacter", nil) -- it is the normal look again
		BotAnimator.Attach(model)
	end
end

-- Gives a bot a different brain (for example when a round starts).
function ParticipantService:SetBotBrain(participant, brainName, params)
	if participant.Kind ~= "Bot" or not participant.Entity then
		return
	end
	params.Seed = params.Seed or random:NextInteger(1, 1e9)
	participant.BrainName = brainName
	BrainService:SetBrain(participant.Entity, brainName, params)
end

-- Sends a participant back to the lobby deck (bots get the lobby brain).
function ParticipantService:SendToLobby(participant)
	self:TeleportTo(participant, randomLobbyPoint(), random:NextNumber(0, 2 * math.pi))
	if participant.Kind == "Bot" then
		local deck = Workspace.Lobby.Deck
		self:SetBotBrain(participant, Config.Brains.BotLobby, { AreaCFrame = deck.CFrame, AreaSize = deck.Size })
	end
end

function ParticipantService:AddBot()
	local participant = newParticipant("bot_" .. nextBotNumber, pickBotName(), "Bot")
	nextBotNumber += 1
	register(participant)
	self:SpawnBotInLobby(participant)
	return participant
end

function ParticipantService:RemoveBot(participant)
	if participant.Entity then
		BrainService:Unregister(participant.Entity)
		participant.Entity = nil
	end
	if participant.Character then
		participant.Character:Destroy()
		participant.Character = nil
	end
	unregister(participant)
end

-- Adds or removes bots so that humans + bots = TargetParticipants
-- (or only bots when Config.Participants.BotOnly is on).
-- Returns how many bots were added and removed.
function ParticipantService:FillBots()
	while isFilling do
		task.wait()
	end
	isFilling = true
	local humans = #self:GetHumans()
	local wantedBots = Settings.TargetParticipants
	if not Settings.BotOnly then
		wantedBots = math.max(0, Settings.TargetParticipants - humans)
	end
	local bots = self:GetBots()
	local added, removed = 0, 0
	-- The newest bots leave first.
	while #bots > wantedBots do
		self:RemoveBot(table.remove(bots))
		removed += 1
	end
	while #bots < wantedBots do
		table.insert(bots, self:AddBot())
		added += 1
	end
	print(LOG_PREFIX, string.format("FillBots: %d humans, %d bots (+%d / -%d)", humans, #bots, added, removed))
	isFilling = false
	return added, removed
end

-- Changing fields (always through here, so clients stay in sync) -------------

function ParticipantService:SetField(participant, fieldName, value)
	participant[fieldName] = value
	if REPLICATED_FIELDS[fieldName] then
		local state = stateFolder:FindFirstChild(participant.Id)
		if state then
			state:SetAttribute(fieldName, if value == nil then "" else value)
		end
	end
	self.ParticipantChanged:Fire(participant, fieldName)
end

-- Queries ------------------------------------------------------------------

-- All participants, oldest first.
function ParticipantService:GetAll()
	local list = {}
	for _, id in ipairs(joinOrder) do
		table.insert(list, participants[id])
	end
	return list
end

function ParticipantService:GetHumans()
	local list = {}
	for _, participant in ipairs(self:GetAll()) do
		if participant.Kind == "Player" then
			table.insert(list, participant)
		end
	end
	return list
end

function ParticipantService:GetBots()
	local list = {}
	for _, participant in ipairs(self:GetAll()) do
		if participant.Kind == "Bot" then
			table.insert(list, participant)
		end
	end
	return list
end

function ParticipantService:GetById(id)
	return participants[id]
end

-- For RemoteEvent handlers: which participant sent this request?
function ParticipantService:GetByPlayer(player)
	return participants["player_" .. player.UserId]
end

-- Lifecycle ----------------------------------------------------------------

function ParticipantService:Init()
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "ParticipantsState"
	stateFolder.Parent = ReplicatedStorage
	botFolder = Instance.new("Folder")
	botFolder.Name = "Bots"
	botFolder.Parent = Workspace
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

function ParticipantService:Start()
	-- Players who joined before we connected (possible in Studio).
	for _, player in ipairs(Players:GetPlayers()) do
		if not self:GetByPlayer(player) then
			onPlayerAdded(player)
		end
	end
	if Config.Debug.FillBotsOnStart then
		task.spawn(function()
			self:FillBots()
			local every = Config.Debug.RefillBotsEverySeconds
			while every > 0 do
				task.wait(every)
				self:FillBots()
			end
		end)
	end
end

return ParticipantService
