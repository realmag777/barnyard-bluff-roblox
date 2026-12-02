-- TestHarnessService (debug tool, not game logic)
-- Runs automatic test scenarios, but ONLY when a test session was started
-- by StudioTestService with arguments like { Scenario = "Participants" }
-- (from a plugin or the Studio MCP). In a normal Play session it does
-- nothing. It reports back with StudioTestService:EndTest(report).
--
-- Scenario "Participants" (stage 4), args:
--   ExpectedHumans  how many players the test started with (0 for Run mode)
--   KickOne         true = kick one player, then refill bots again
--
-- Scenario "Round" (stage 5): plays one fast round and checks every phase.
--   ExpectedHumans, Preference (HumanRolePreference to use),
--   KickSeeker      during Seek, kick the seeker (must be a human)
--   AddPlayer       during Seek, add one more client (multiplayer only)
--   RemoveHiders    during Seek, remove all hider bots (last hider leaves)
--
-- Scenario "BotRound" (stage 9): one round played by the bot brains,
-- reports catches, mistakes, taunts and brain states.
--   HideSeconds, SeekSeconds, LobbySeconds, Preference
--
-- Scenario "Benchmark" (stage 10): bot-only mode for `Rounds` rounds,
-- returns the summary table. SeekSeconds / HideSeconds shorten the phases
-- (only to check the machinery quickly; real benchmarks use real times).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ParticipantService = require(script.Parent.ParticipantService)
local RoleService = require(script.Parent.RoleService)
local RoundService = require(script.Parent.RoundService)
local MapService = require(script.Parent.MapService)
local SeekerService = require(script.Parent.SeekerService)

local TestHarnessService = {}

local testArgs = nil

local function countParticipants()
	return #ParticipantService:GetHumans(), #ParticipantService:GetBots()
end

local function botsOnLobbyDeck()
	local deck = Workspace.Lobby.Deck
	local count = 0
	for _, bot in ipairs(ParticipantService:GetBots()) do
		local character = bot.Character
		if character and character.PrimaryPart then
			local localPosition = deck.CFrame:PointToObjectSpace(character.PrimaryPart.Position)
			if math.abs(localPosition.X) <= deck.Size.X / 2 and math.abs(localPosition.Z) <= deck.Size.Z / 2 then
				count += 1
			end
		end
	end
	return count
end

local function runParticipantsScenario(args)
	local lines = {}
	local function log(text)
		table.insert(lines, text)
	end
	-- Wait until all expected players are connected.
	local waited = 0
	while #Players:GetPlayers() < args.ExpectedHumans and waited < 30 do
		waited += task.wait(0.5)
	end
	task.wait(1)
	ParticipantService:FillBots()
	local humans, bots = countParticipants()
	log(string.format("start: %d humans + %d bots = %d (target %d), bots on lobby deck: %d",
		humans, bots, humans + bots, Config.Participants.TargetParticipants, botsOnLobbyDeck()))

	if args.KickOne and humans > 0 then
		local player = Players:GetPlayers()[1]
		player:Kick("Test: leaving on purpose")
		task.wait(2)
		humans, bots = countParticipants()
		log(string.format("after one player left: %d humans + %d bots (bots wait for the next round start)", humans, bots))
		ParticipantService:FillBots()
		humans, bots = countParticipants()
		log(string.format("after next FillBots: %d humans + %d bots = %d", humans, bots, humans + bots))
	end
	local names = {}
	for _, participant in ipairs(ParticipantService:GetAll()) do
		table.insert(names, participant.DisplayName .. "(" .. participant.Kind .. ")")
	end
	log("participants: " .. table.concat(names, ", "))
	return table.concat(lines, "\n")
end

-- Round scenario --------------------------------------------------------------

local function insideBox(part, position)
	local localPosition = part.CFrame:PointToObjectSpace(position)
	return math.abs(localPosition.X) <= part.Size.X / 2 and math.abs(localPosition.Z) <= part.Size.Z / 2
end

local function waitForPhase(phase, timeout)
	local waited = 0
	while RoundService:GetPhase() ~= phase and waited < timeout do
		waited += task.wait(0.1)
	end
	return RoundService:GetPhase() == phase
end

local function rolesSummary()
	local counts = { Seeker = 0, Hider = 0, Spectator = 0, None = 0 }
	local seekers = {}
	for _, participant in ipairs(ParticipantService:GetAll()) do
		local role = participant.Role or "None"
		counts[role] += 1
		if role == "Seeker" then
			table.insert(seekers, participant.DisplayName .. "(" .. participant.Kind .. ")")
		end
	end
	return string.format("seekers %d [%s], hiders %d, spectators %d, no role %d",
		counts.Seeker, table.concat(seekers, ","), counts.Hider, counts.Spectator, counts.None)
end

-- "disguised 5/7 (Sheep, Sheep, ...), humans: Pig" for the hiders.
local function disguiseSummary()
	local hiders, disguised, species, humans = 0, 0, {}, {}
	for _, participant in ipairs(ParticipantService:GetAll()) do
		if participant.Role == "Hider" then
			hiders += 1
			local character = participant.Character
			if character and character:GetAttribute("SwappedCharacter") then
				disguised += 1
				table.insert(species, tostring(participant.Species))
				if participant.Kind == "Player" then
					table.insert(humans, participant.DisplayName .. "=" .. tostring(participant.Species))
				end
			end
		end
	end
	return string.format("disguised hiders %d/%d (%s); humans: %s", disguised, hiders, table.concat(species, ","),
		#humans > 0 and table.concat(humans, ",") or "none disguised")
end

local function stillSwapped()
	local count = 0
	for _, participant in ipairs(ParticipantService:GetAll()) do
		local character = participant.Character
		if character and character:GetAttribute("SwappedCharacter") then
			count += 1
		end
	end
	return count
end

local function runRoundScenario(args)
	local lines = {}
	local function log(text)
		table.insert(lines, text)
	end
	local phases = {}
	local firstRoundEnd = nil -- what the first RoundEnd looked like, captured on the spot
	local lobbyAfterRound = nil -- the lobby right after that round, captured on the spot
	local function lobbySnapshot()
		local inLobby, total = 0, 0
		local deck = Workspace.Lobby.Deck
		for _, participant in ipairs(ParticipantService:GetAll()) do
			total += 1
			local root = participant.Character and participant.Character.PrimaryPart
			if root and insideBox(deck, root.Position) then
				inLobby += 1
			end
		end
		return string.format("back in Lobby: %s; on the lobby deck %d/%d; map loaded: %s; still disguised right away: %d",
			rolesSummary(), inLobby, total, tostring(MapService:GetCurrentMap() ~= nil), stillSwapped())
	end
	RoundService.PhaseChanged:Connect(function(phase)
		table.insert(phases, phase)
		if phase == "Lobby" and firstRoundEnd and not lobbyAfterRound then
			lobbyAfterRound = lobbySnapshot()
		end
		if phase == "RoundEnd" and not firstRoundEnd then
			local scores = {}
			for _, participant in ipairs(ParticipantService:GetAll()) do
				if participant.Score > 0 then
					table.insert(scores, participant.DisplayName .. "=" .. participant.Score)
				end
			end
			firstRoundEnd = "RoundEnd: winner " .. tostring(RoundService:GetWinner())
				.. "; points: " .. (#scores > 0 and table.concat(scores, ", ") or "none")
		end
	end)
	local waited = 0
	while #Players:GetPlayers() < args.ExpectedHumans and waited < 30 do
		waited += task.wait(0.5)
	end

	if not waitForPhase("Hide", 40) then
		return "never reached Hide; phases: " .. table.concat(phases, " > ")
	end
	task.wait(1)
	log("Hide: " .. rolesSummary())
	local penFloor = MapService:GetPenFloor()
	local ground = MapService:GetGroundPart()
	local seekersInPen, hidersOnMap, hiderCount = 0, 0, 0
	for _, participant in ipairs(ParticipantService:GetAll()) do
		local root = participant.Character and participant.Character.PrimaryPart
		if root and participant.Role == "Seeker" and insideBox(penFloor, root.Position) then
			seekersInPen += 1
		end
		if participant.Role == "Hider" then
			hiderCount += 1
			if root and insideBox(ground, root.Position) then
				hidersOnMap += 1
			end
		end
	end
	local gate = MapService:GetCurrentMap().Structures.SeekerPen.PenGate
	log(string.format("Hide: seekers in pen %d, hiders on the map %d/%d, pen gate solid: %s",
		seekersInPen, hidersOnMap, hiderCount, tostring(gate.CanCollide)))
	log("Hide (1 s in): " .. disguiseSummary())

	if not waitForPhase("Seek", 30) then
		return table.concat(lines, "\n") .. "\nnever reached Seek; phases: " .. table.concat(phases, " > ")
	end
	task.wait(0.5)
	log("Seek: pen gate solid: " .. tostring(gate.CanCollide))
	log("Seek: " .. disguiseSummary())

	if args.KickSeeker then
		local seeker = RoleService:GetByRole("Seeker")[1]
		if seeker and seeker.Player then
			seeker.Player:Kick("Test: seeker leaves")
			task.wait(1.5)
			log("after the seeker left: " .. rolesSummary())
		else
			log("KickSeeker skipped: the seeker is not a human")
		end
	end
	if args.AddPlayer then
		local knownIds = {}
		for _, participant in ipairs(ParticipantService:GetHumans()) do
			knownIds[participant.Id] = true
		end
		StudioTestService:AddPlayers(1)
		local newcomer = nil
		local addWait = 0
		while not newcomer and addWait < 30 do
			addWait += task.wait(0.5)
			for _, participant in ipairs(ParticipantService:GetHumans()) do
				if not knownIds[participant.Id] then
					newcomer = participant
				end
			end
		end
		task.wait(1)
		log(string.format("player joined during %s after %.0f s: %s, role %s", RoundService:GetPhase(), addWait,
			newcomer and newcomer.DisplayName or "nobody", tostring(newcomer and newcomer.Role)))
	end
	if args.RemoveHiders then
		for _, hider in ipairs(RoleService:GetByRole("Hider")) do
			if hider.Kind == "Bot" then
				ParticipantService:RemoveBot(hider)
			end
		end
		log("removed all hider bots")
	end

	local endWait = 0
	while not firstRoundEnd and endWait < 60 do
		endWait += task.wait(0.1)
	end
	if not firstRoundEnd then
		return table.concat(lines, "\n") .. "\nnever reached RoundEnd; phases: " .. table.concat(phases, " > ")
	end
	log(firstRoundEnd)

	local lobbyWait = 0
	while not lobbyAfterRound and lobbyWait < 20 do
		lobbyWait += task.wait(0.1)
	end
	log(lobbyAfterRound or "never returned to Lobby")
	task.wait(3)
	log("3 s later, characters still disguised: " .. stillSwapped())
	log("phases: " .. table.concat(phases, " > "))
	return table.concat(lines, "\n")
end

-- BotRound scenario (stage 9): watch one round played by the bot brains
-- and report what happened: catches with times, mistakes, taunts, winner,
-- and what the bots were doing.
local function runBotRoundScenario(args)
	local lines = {}
	local function log(text)
		table.insert(lines, text)
	end
	local seekStart = nil
	local events = {}
	local mistakes = 0
	SeekerService.HiderCaught:Connect(function(seeker, hider)
		table.insert(events, string.format("%.0fs %s caught %s", os.clock() - (seekStart or os.clock()), seeker.DisplayName, hider.DisplayName))
	end)
	SeekerService.MistakeMade:Connect(function()
		mistakes += 1
	end)
	if not waitForPhase("Hide", 40) then
		return "never reached Hide"
	end
	log("Hide: " .. rolesSummary())
	if not waitForPhase("Seek", 40) then
		return "never reached Seek"
	end
	seekStart = os.clock()
	-- Sample the bots' brain states every 5 seconds.
	local samples = {}
	while RoundService:GetPhase() == "Seek" do
		for _, participant in ipairs(ParticipantService:GetBots()) do
			local character = participant.Character
			local stateName = (participant.Role or "?") .. ":" .. tostring(character and character:GetAttribute("BrainState"))
			samples[stateName] = (samples[stateName] or 0) + 1
		end
		task.wait(5)
	end
	local seekSeconds = os.clock() - seekStart
	local taunts = 0
	for _, participant in ipairs(ParticipantService:GetAll()) do
		taunts += participant.RoundTaunts
	end
	log(string.format("Seek lasted %.0f s; winner %s", seekSeconds, tostring(RoundService:GetWinner() or "(not set yet)")))
	log("catches: " .. (#events > 0 and table.concat(events, "; ") or "none"))
	log("mistaken shots at NPC animals: " .. mistakes .. "; taunts: " .. taunts)
	local states = {}
	for name, count in pairs(samples) do
		table.insert(states, name .. "=" .. count)
	end
	table.sort(states)
	log("brain states seen (every 5 s): " .. table.concat(states, ", "))
	task.wait(1)
	log("winner: " .. tostring(RoundService:GetWinner()))
	return table.concat(lines, "\n")
end

local function runBenchmarkScenario(args)
	local report = game:GetService("ServerStorage"):WaitForChild("BenchmarkReport")
	local lines = {}
	if waitForPhase("Hide", 60) then
		local humanRoles = {}
		for _, human in ipairs(ParticipantService:GetHumans()) do
			table.insert(humanRoles, human.DisplayName .. "=" .. tostring(human.Role))
		end
		table.insert(lines, "Hide: " .. rolesSummary() .. "; humans: " .. (#humanRoles > 0 and table.concat(humanRoles, ",") or "none"))
	end
	local waited = 0
	local limit = (args.Rounds or 1) * 400
	while report.Value == "" and waited < limit do
		waited += task.wait(1)
	end
	task.wait(args.LobbySeconds or 3)
	table.insert(lines, report.Value ~= "" and report.Value or "no report after " .. waited .. " s")
	table.insert(lines, "after the batch: phase " .. tostring(RoundService:GetPhase()) .. ", map loaded: " .. tostring(MapService:GetCurrentMap() ~= nil))
	return table.concat(lines, "\n")
end

local SCENARIOS = {
	Participants = runParticipantsScenario,
	Round = runRoundScenario,
	BotRound = runBotRoundScenario,
	Benchmark = runBenchmarkScenario,
}

function TestHarnessService:Init()
	local ok, args = pcall(function()
		return StudioTestService:GetTestArgs()
	end)
	if ok and type(args) == "table" and SCENARIOS[args.Scenario] then
		testArgs = args
		if args.Scenario == "Participants" then
			-- This scenario controls bot filling itself.
			Config.Debug.FillBotsOnStart = false
		elseif args.Scenario == "Round" or args.Scenario == "BotRound" then
			Config.Debug.FastRounds = true
			Config.Debug.FastRoundTimes = {
				LobbyWaitSeconds = args.LobbySeconds or 3,
				MapVoteSeconds = 2,
				HidePhaseSeconds = args.HideSeconds or 4,
				SeekPhaseSeconds = args.SeekSeconds or 8,
				RoundEndSeconds = 2,
			}
			if args.Preference then
				Config.Participants.HumanRolePreference = args.Preference
			end
		elseif args.Scenario == "Benchmark" then
			Config.Participants.BotOnly = true
			Config.Benchmark.Rounds = args.Rounds or 2
			if args.SeekSeconds then
				Config.Debug.FastRounds = true
				Config.Debug.FastRoundTimes = {
					LobbyWaitSeconds = args.LobbySeconds or 3,
					MapVoteSeconds = 2,
					HidePhaseSeconds = args.HideSeconds or Config.Round.HidePhaseSeconds,
					SeekPhaseSeconds = args.SeekSeconds,
					RoundEndSeconds = 2,
				}
			end
		end
	end
end

function TestHarnessService:Start()
	if not testArgs then
		return
	end
	task.spawn(function()
		local ok, report = pcall(SCENARIOS[testArgs.Scenario], testArgs)
		if not ok then
			report = "scenario error: " .. tostring(report)
		end
		StudioTestService:EndTest(report)
	end)
end

return TestHarnessService
