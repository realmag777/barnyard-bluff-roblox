-- RoundService
-- Runs the game loop, forever:
--   Lobby -> MapVote -> (bots fill up, map loads, roles assigned)
--   -> Hide (seeker locked in the pen) -> Seek (pen gate opens)
--   -> RoundEnd (winner, points) -> back to Lobby.
-- It also handles players who join or leave in the middle of a round.
-- Benchmark mode (Config.Participants.BotOnly): only bots play, humans are
-- spectators, the waits between rounds are short, and BenchmarkService can
-- stop the loop after its last round (StopAfterThisRound).
--
-- The current phase is mirrored for clients in ReplicatedStorage/RoundState
-- (attributes Phase, PhaseEndsAt, MapName, Winner, RoundNumber, Votes_<map>,
-- HidersLeft, SeekerCount, Results = JSON of the last round's results)
-- and announced with the RoundStateChanged remote. At RoundEnd the results
-- are also sent with the RoundResults remote.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local ParticipantService = require(script.Parent.ParticipantService)
local RoleService = require(script.Parent.RoleService)
local MapService = require(script.Parent.MapService)
local ScoreService = require(script.Parent.ScoreService)
local HerdService = require(script.Parent.HerdService)
local DisguiseService = require(script.Parent.DisguiseService)

local Phase = Types.RoundPhase
local Role = Types.Role
local LOG_PREFIX = "[RoundService]"
local SEEKER_TAG = "Seeker"
local PHASE_CHECK_SECONDS = 0.25

local RoundService = {}

-- (phase) fired whenever the phase changes.
RoundService.PhaseChanged = Signal.new()

local state = {
	Phase = Phase.Lobby,
	EndsAt = 0,
	MapName = nil,
	Winner = nil,
	RoundNumber = 0,
	Votes = {}, -- [participantId] = mapName
	ForcedWinner = nil, -- set when the round must end early
}
local stateObject = nil
local remotes = nil
local random = Random.new()
local stopRequested = false -- set by StopAfterThisRound

-- Helpers ------------------------------------------------------------------

local function timings()
	if Config.Debug.FastRounds then
		return Config.Debug.FastRoundTimes
	end
	if Config.Participants.BotOnly then
		-- Benchmark: real Hide and Seek, short waits in between.
		local benchmarkTimes = table.clone(Config.Round)
		benchmarkTimes.LobbyWaitSeconds = Config.Benchmark.LobbyWaitSeconds
		benchmarkTimes.RoundEndSeconds = Config.Benchmark.RoundEndSeconds
		return benchmarkTimes
	end
	return Config.Round
end

-- Who plays this round: everyone, or only the bots in bot-only mode
-- (humans then watch from the lobby as spectators).
local function roundParticipants()
	if not Config.Participants.BotOnly then
		return ParticipantService:GetAll()
	end
	for _, human in ipairs(ParticipantService:GetHumans()) do
		RoleService:MakeSpectator(human)
	end
	return ParticipantService:GetBots()
end

local function isRoundRunning()
	return state.Phase == Phase.Hide or state.Phase == Phase.Seek
end

-- How many hiders are still in the game and how many seekers there are.
local function updateCounts()
	local hiders = 0
	for _, hider in ipairs(RoleService:GetByRole(Role.Hider)) do
		if not hider.Caught then
			hiders += 1
		end
	end
	stateObject:SetAttribute("HidersLeft", hiders)
	stateObject:SetAttribute("SeekerCount", #RoleService:GetByRole(Role.Seeker))
end

local function setPhase(phase, durationSeconds)
	updateCounts()
	state.Phase = phase
	state.EndsAt = Workspace:GetServerTimeNow() + durationSeconds
	stateObject:SetAttribute("Phase", phase)
	stateObject:SetAttribute("PhaseEndsAt", state.EndsAt)
	stateObject:SetAttribute("MapName", state.MapName or "")
	stateObject:SetAttribute("Winner", state.Winner or "")
	stateObject:SetAttribute("RoundNumber", state.RoundNumber)
	remotes[Types.Remote.RoundStateChanged]:FireAllClients(phase, state.EndsAt)
	print(LOG_PREFIX, "Phase", phase, string.format("(%d s)", durationSeconds))
	RoundService.PhaseChanged:Fire(phase)
end

-- Waits until the phase timer runs out, or until `shouldStop()` says so,
-- or until the round is forced to end.
local function waitForPhaseEnd(shouldStop)
	while Workspace:GetServerTimeNow() < state.EndsAt do
		updateCounts()
		if state.ForcedWinner or (shouldStop and shouldStop()) then
			return
		end
		task.wait(PHASE_CHECK_SECONDS)
	end
end

local function groundOf(marker)
	return marker.Position - Vector3.new(0, marker.Size.Y / 2, 0)
end

local function areaParams(part)
	return { AreaCFrame = part.CFrame, AreaSize = part.Size }
end

local function difficulty()
	return Config.Difficulty.Presets[Config.Difficulty.Current]
end

-- What a hider bot may know about the map (every player can see it): where
-- the herds are and how big, the hiding spots, the size of the farm.
local function hiderBrainParams()
	local zones = {}
	for _, zone in ipairs(MapService:GetHerdZones()) do
		table.insert(zones, { Id = zone.Id, Species = zone.Species, CFrame = zone.Part.CFrame, Size = zone.Part.Size })
	end
	local sizes = {}
	for _, animal in ipairs(HerdService:GetAnimals()) do
		sizes[animal.Species] = (sizes[animal.Species] or 0) + 1
	end
	local ground = MapService:GetGroundPart()
	return {
		HerdZones = zones,
		HerdSizes = sizes,
		HidingSpots = MapService:GetHidingSpots(),
		MapCFrame = ground.CFrame,
		MapSize = ground.Size,
		Difficulty = difficulty(),
	}
end

-- What a seeker bot may know: the patrol areas and their waypoints.
local function seekerBrainParams()
	local areas = {}
	for _, area in ipairs(MapService:GetPatrolAreas()) do
		table.insert(areas, { Id = area.Id, Waypoints = area.Waypoints })
	end
	return { PatrolAreas = areas, Difficulty = difficulty() }
end

-- Puts a participant where its role belongs right now, and gives a bot the
-- matching brain.
local function placeByRole(participant)
	if participant.Role == Role.Seeker then
		local inPen = state.Phase == Phase.Hide
		local marker = MapService:GetSpawn(if inPen then "SeekerPenSpawn" else "SeekerRespawn")
		if marker then
			ParticipantService:TeleportTo(participant, groundOf(marker), random:NextNumber(0, 2 * math.pi))
		end
		-- In the pen the seeker brain simply waits until Seek starts.
		ParticipantService:SetBotBrain(participant, Config.Brains.BotSeeker, seekerBrainParams())
	elseif participant.Role == Role.Hider then
		local spawns = MapService:GetHiderSpawns()
		local marker = spawns[random:NextInteger(1, #spawns)]
		local spread = Config.Round.SpawnSpreadStuds
		local offset = Vector3.new(random:NextNumber(-spread, spread), 0, random:NextNumber(-spread, spread))
		ParticipantService:TeleportTo(participant, groundOf(marker) + offset, random:NextNumber(0, 2 * math.pi))
		ParticipantService:SetBotBrain(participant, Config.Brains.BotHider, hiderBrainParams())
	else
		-- Spectators and lobby participants wait in the lobby.
		ParticipantService:SendToLobby(participant)
	end
end

-- Seekers carry the "Seeker" tag so animals (and later bots) notice them.
local function updateSeekerTag(participant)
	local character = participant.Character
	if not character then
		return
	end
	if participant.Role == Role.Seeker then
		CollectionService:AddTag(character, SEEKER_TAG)
	else
		CollectionService:RemoveTag(character, SEEKER_TAG)
	end
end

-- Reactions to role changes, joins and leaves -------------------------------

local function onRoleChanged(participant, oldRole, newRole)
	updateSeekerTag(participant)
	-- A caught hider becomes a seeker: respawn at the seeker spawn (after
	-- SeekerService has swapped in the farmer, hence defer).
	if isRoundRunning() and oldRole == Role.Hider and newRole == Role.Seeker then
		task.defer(placeByRole, participant)
	end
end

-- A human's character respawned (for example after resetting): put it back
-- where its role belongs.
local function onCharacterAdded(participant, character)
	updateSeekerTag(participant)
	if character:GetAttribute("SwappedCharacter") then
		return -- a disguise (or later a farmer) swap, not a respawn: stay put
	end
	if isRoundRunning() and (participant.Role == Role.Seeker or participant.Role == Role.Hider) then
		task.defer(placeByRole, participant)
	end
end

local function onParticipantAdded(participant)
	if not (isRoundRunning() or state.Phase == Phase.RoundEnd) then
		return -- joins the next round normally
	end
	if Config.Participants.MidRoundJoin == "JoinAsSeeker" and isRoundRunning() then
		RoleService:Convert(participant, Role.Seeker)
		if participant.Character then
			placeByRole(participant)
		end
	else
		RoleService:MakeSpectator(participant)
	end
	print(LOG_PREFIX, participant.DisplayName, "joined mid-round as", participant.Role)
end

local function onParticipantRemoving(participant)
	if not isRoundRunning() then
		return
	end
	if participant.Role == Role.Seeker and #RoleService:GetByRole(Role.Seeker, participant) == 0 then
		-- The last seeker left: a random hider takes over.
		local hiders = RoleService:GetByRole(Role.Hider, participant)
		if #hiders > 0 then
			local newSeeker = hiders[random:NextInteger(1, #hiders)]
			RoleService:Convert(newSeeker, Role.Seeker)
			placeByRole(newSeeker)
			print(LOG_PREFIX, "Last seeker left;", newSeeker.DisplayName, "is the new seeker")
		else
			state.ForcedWinner = "Nobody"
		end
	elseif participant.Role == Role.Hider and #RoleService:GetByRole(Role.Hider, participant) == 0 then
		print(LOG_PREFIX, "Last hider left; seekers win")
		state.ForcedWinner = "Seekers"
	end
end

local function onMapVoteRequest(player, mapName)
	local participant = ParticipantService:GetByPlayer(player)
	if not participant or state.Phase ~= Phase.MapVote then
		return
	end
	if type(mapName) ~= "string" or not table.find(Config.Maps.Available, mapName) then
		return
	end
	state.Votes[participant.Id] = mapName
end

-- Phases -------------------------------------------------------------------

local function runLobby()
	state.Winner = nil
	setPhase(Phase.Lobby, timings().LobbyWaitSeconds)
	waitForPhaseEnd()
end

local function countVotes()
	local counts = {}
	for _, mapName in ipairs(Config.Maps.Available) do
		counts[mapName] = 0
	end
	for _, mapName in pairs(state.Votes) do
		counts[mapName] += 1
	end
	for mapName, count in pairs(counts) do
		stateObject:SetAttribute("Votes_" .. mapName, count)
	end
	return counts
end

-- Returns the chosen map name.
local function runMapVote()
	local options = Config.Maps.Available
	if #options == 1 and Config.Round.SkipVoteWithOneMap then
		return options[1]
	end
	table.clear(state.Votes)
	stateObject:SetAttribute("VoteOptions", table.concat(options, ","))
	-- Bots vote at random, like a player who does not care.
	for _, bot in ipairs(ParticipantService:GetBots()) do
		state.Votes[bot.Id] = options[random:NextInteger(1, #options)]
	end
	setPhase(Phase.MapVote, timings().MapVoteSeconds)
	while Workspace:GetServerTimeNow() < state.EndsAt do
		countVotes()
		task.wait(PHASE_CHECK_SECONDS)
	end
	local counts = countVotes()
	local best, bestCount = {}, -1
	for _, mapName in ipairs(options) do
		if counts[mapName] > bestCount then
			best, bestCount = { mapName }, counts[mapName]
		elseif counts[mapName] == bestCount then
			table.insert(best, mapName)
		end
	end
	return best[random:NextInteger(1, #best)] -- ties are broken at random
end

-- Hiders still in the game (a caught hider waiting to turn into a seeker
-- does not count).
local function activeHiders()
	local list = {}
	for _, hider in ipairs(RoleService:GetByRole(Role.Hider)) do
		if not hider.Caught then
			table.insert(list, hider)
		end
	end
	return list
end

local function hidersLeft()
	return #activeHiders()
end

-- Everyone back to the lobby without a role, map gone.
local function returnEveryoneToLobby()
	for _, participant in ipairs(ParticipantService:GetAll()) do
		RoleService:ClearRole(participant)
		ParticipantService:SendToLobby(participant)
	end
	MapService:UnloadMap()
	state.MapName = nil
end

local function runRound(mapName)
	ParticipantService:FillBots()
	local participants = roundParticipants()
	if #participants < 2 then
		warn(LOG_PREFIX, "Need at least 2 participants; staying in the lobby")
		return
	end

	state.RoundNumber += 1
	state.MapName = mapName
	state.ForcedWinner = nil
	MapService:LoadMap(mapName)
	-- Hider bots decide by herd sizes, so the herds must exist first.
	HerdService:WaitUntilReady(10)
	MapService:SetEntranceOpen(false)
	MapService:SetPenGateOpen(false)
	for _, participant in ipairs(participants) do
		ParticipantService:SetField(participant, "Alive", true)
		participant.Caught = false
		ParticipantService:SetField(participant, "RoundPoints", 0)
		ParticipantService:SetField(participant, "RoundCatches", 0)
		ParticipantService:SetField(participant, "RoundTaunts", 0)
	end
	RoleService:AssignStartingRoles(participants)

	-- Hide: hiders spread out, seekers wait in the closed pen.
	setPhase(Phase.Hide, timings().HidePhaseSeconds)
	for _, participant in ipairs(participants) do
		placeByRole(participant)
	end
	waitForPhaseEnd()

	-- Seek: the gate opens; seeker bots may roam the whole map.
	if not state.ForcedWinner then
		DisguiseService:EnsureAllHidersDisguised()
		MapService:SetPenGateOpen(true)
		setPhase(Phase.Seek, timings().SeekPhaseSeconds)
		-- Seeker bots step out of the pen to the gate (their simple brain walks
		-- in straight lines and would keep bumping into the pen walls) and get
		-- the whole map as their area. Human seekers walk out on their own.
		for _, seeker in ipairs(RoleService:GetByRole(Role.Seeker)) do
			if seeker.Kind == Types.Kind.Bot then
				placeByRole(seeker)
			end
		end
		waitForPhaseEnd(function()
			return hidersLeft() == 0
		end)
	end

	-- Who won?
	if state.ForcedWinner then
		state.Winner = state.ForcedWinner
	elseif hidersLeft() > 0 then
		state.Winner = "Hiders"
	else
		state.Winner = "Seekers"
	end
	if state.Winner == "Hiders" then
		for _, hider in ipairs(activeHiders()) do
			ScoreService:AddPoints(hider, Config.Score.SurviveRound, "survived the round")
		end
	end
	-- Results of this round, for the results screen.
	local survivors = activeHiders()
	local rows = {}
	for _, participant in ipairs(ParticipantService:GetAll()) do
		if participant.Role == Role.Seeker or participant.Role == Role.Hider then
			table.insert(rows, {
				Name = participant.DisplayName,
				Kind = participant.Kind,
				Role = participant.Role,
				Survived = table.find(survivors, participant) ~= nil,
				Points = participant.RoundPoints,
				Catches = participant.RoundCatches,
				Taunts = participant.RoundTaunts,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.Points > b.Points
	end)
	local results = { Winner = state.Winner, RoundNumber = state.RoundNumber, Rows = rows }
	stateObject:SetAttribute("Results", HttpService:JSONEncode(results))
	setPhase(Phase.RoundEnd, timings().RoundEndSeconds)
	remotes[Types.Remote.RoundResults]:FireAllClients(results)
	print(LOG_PREFIX, "Round", state.RoundNumber, "winner:", state.Winner)
	waitForPhaseEnd()

	returnEveryoneToLobby()
end

-- Public -------------------------------------------------------------------

function RoundService:GetPhase()
	return state.Phase
end

function RoundService:GetWinner()
	return state.Winner
end

function RoundService:GetRoundNumber()
	return state.RoundNumber
end

-- Lets the current round finish, then stops the game loop (everyone stays
-- in the lobby). Used by the benchmark after its last round.
function RoundService:StopAfterThisRound()
	stopRequested = true
end

function RoundService:Init()
	stateObject = Instance.new("Configuration")
	stateObject.Name = "RoundState"
	stateObject.Parent = ReplicatedStorage
	remotes = ReplicatedStorage:WaitForChild("Remotes")
	RoleService.RoleChanged:Connect(onRoleChanged)
	ParticipantService.CharacterAdded:Connect(onCharacterAdded)
	ParticipantService.ParticipantAdded:Connect(onParticipantAdded)
	ParticipantService.ParticipantRemoving:Connect(onParticipantRemoving)
	remotes[Types.Remote.RequestMapVote].OnServerEvent:Connect(onMapVoteRequest)
end

function RoundService:Start()
	task.spawn(function()
		while not stopRequested do
			local ok, err = pcall(function()
				runLobby()
				runRound(runMapVote())
			end)
			if not ok then
				warn(LOG_PREFIX, "Round loop error:", err)
				pcall(returnEveryoneToLobby)
				task.wait(1)
			end
		end
		state.Winner = nil
		setPhase(Phase.Lobby, 0)
		print(LOG_PREFIX, "Round loop stopped (press Stop to end the session)")
	end)
end

return RoundService
