-- BenchmarkService (stage 10)
-- Our measuring stick. When Config.Participants.BotOnly is on, only bots
-- play and this service measures every round:
--   - who won,
--   - when the first and the last hider were caught (seconds after the
--     Seek phase started),
--   - mistaken shots at NPC animals,
--   - taunts,
--   - how many hiders survived.
-- After Config.Benchmark.Rounds rounds it prints a summary table to Output
-- and keeps the same text in ServerStorage/BenchmarkReport (a StringValue,
-- so tools can read it). Run it before and after every change and compare.
-- It only watches: it never changes what happens in a round.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local ParticipantService = require(script.Parent.ParticipantService)
local RoleService = require(script.Parent.RoleService)
local RoundService = require(script.Parent.RoundService)
local SeekerService = require(script.Parent.SeekerService)

local Settings = Config.Benchmark
local Phase = Types.RoundPhase
local Role = Types.Role
local LOG_PREFIX = "[Benchmark]"
local SECONDS_PER_MINUTE = 60

local BenchmarkService = {}

local finished = {} -- one record per finished round of this batch
local current = nil -- the round being measured right now
local reportValue = nil

-- Formatting -------------------------------------------------------------------

local function seconds(value)
	if value == nil then
		return "-"
	end
	return string.format("%.0f s", value)
end

local function average(values)
	if #values == 0 then
		return nil
	end
	local sum = 0
	for _, value in ipairs(values) do
		sum += value
	end
	return sum / #values
end

local TABLE_HEADER = string.format("%3s  %-7s  %11s  %10s  %6s  %8s  %8s  %6s",
	"#", "winner", "first catch", "last catch", "caught", "survived", "mistakes", "taunts")

local function formatRow(record)
	local catches = record.Catches
	return string.format("%3d  %-7s  %11s  %10s  %6s  %8d  %8d  %6d",
		record.Number,
		tostring(record.Winner),
		seconds(catches[1]),
		seconds(catches[#catches]),
		#catches .. "/" .. record.Hiders,
		record.Survived,
		record.Mistakes,
		record.Taunts)
end

local function buildSummary()
	local seekerWins = 0
	local firstCatches, lastCatches = {}, {}
	local mistakes, taunts, survived, hiders = {}, {}, {}, {}
	for _, record in ipairs(finished) do
		if record.Winner == "Seekers" then
			seekerWins += 1
		end
		if #record.Catches > 0 then
			table.insert(firstCatches, record.Catches[1])
			table.insert(lastCatches, record.Catches[#record.Catches])
		end
		table.insert(mistakes, record.Mistakes)
		table.insert(taunts, record.Taunts)
		table.insert(survived, record.Survived)
		table.insert(hiders, record.Hiders)
	end
	local rounds = #finished
	local averageSurvived = average(survived) or 0
	local averageHiders = average(hiders) or 0

	local lines = {}
	table.insert(lines, string.format("===== Benchmark: %d bot-only rounds | difficulty %s | %d participants | hide %d s, seek %d s =====",
		rounds, Config.Difficulty.Current, Config.Participants.TargetParticipants,
		finished[1].HideLength, finished[1].SeekLength))
	table.insert(lines, TABLE_HEADER)
	for _, record in ipairs(finished) do
		table.insert(lines, formatRow(record))
	end
	table.insert(lines, string.format("Seeker win rate:            %.0f%% (%d of %d)", 100 * seekerWins / rounds, seekerWins, rounds))
	table.insert(lines, string.format("Time to first catch:        avg %s (rounds with a catch: %d of %d)",
		seconds(average(firstCatches)), #firstCatches, rounds))
	table.insert(lines, string.format("Time to last catch:         avg %s", seconds(average(lastCatches))))
	table.insert(lines, string.format("Mistaken shots per round:   %.1f", average(mistakes) or 0))
	table.insert(lines, string.format("Taunts per round:           %.1f", average(taunts) or 0))
	table.insert(lines, string.format("Hiders survived per round:  %.1f of %.1f (%.0f%%)", averageSurvived, averageHiders,
		if averageHiders > 0 then 100 * averageSurvived / averageHiders else 0))
	return table.concat(lines, "\n")
end

-- Measuring --------------------------------------------------------------------

local function finishRound()
	local record = current
	current = nil
	record.Winner = RoundService:GetWinner()
	record.Survived = ReplicatedStorage.RoundState:GetAttribute("HidersLeft") or 0
	local taunts = 0
	for _, participant in ipairs(ParticipantService:GetAll()) do
		taunts += participant.RoundTaunts or 0
	end
	record.Taunts = taunts
	table.insert(finished, record)
	if Settings.PrintEachRound then
		print(LOG_PREFIX, string.format("round %d of %d: ", #finished, Settings.Rounds) .. formatRow(record))
	end
	if #finished >= Settings.Rounds then
		local summary = buildSummary()
		reportValue.Value = summary
		print(LOG_PREFIX, "\n" .. summary)
		if Settings.StopWhenDone then
			RoundService:StopAfterThisRound()
		else
			table.clear(finished)
		end
	end
end

-- How long the phase that just started will last (seconds, rounded).
local function phaseLength()
	local endsAt = ReplicatedStorage.RoundState:GetAttribute("PhaseEndsAt") or 0
	return math.floor(endsAt - Workspace:GetServerTimeNow() + 0.5)
end

local function onPhaseChanged(phase)
	if not Config.Participants.BotOnly then
		return
	end
	if phase == Phase.Hide then
		current = {
			Number = #finished + 1,
			Hiders = #RoleService:GetByRole(Role.Hider),
			HideLength = phaseLength(),
			SeekLength = 0,
			SeekStart = nil,
			Catches = {}, -- seconds after Seek started, in order
			Mistakes = 0,
		}
	elseif phase == Phase.Seek and current then
		current.SeekStart = os.clock()
		current.SeekLength = phaseLength()
	elseif phase == Phase.RoundEnd and current then
		finishRound()
	end
end

local function onHiderCaught()
	if current and current.SeekStart then
		table.insert(current.Catches, os.clock() - current.SeekStart)
	end
end

local function onMistakeMade()
	if current then
		current.Mistakes += 1
	end
end

-- Lifecycle ----------------------------------------------------------------------

function BenchmarkService:Init()
	reportValue = Instance.new("StringValue")
	reportValue.Name = "BenchmarkReport"
	reportValue.Parent = ServerStorage
	RoundService.PhaseChanged:Connect(onPhaseChanged)
	SeekerService.HiderCaught:Connect(onHiderCaught)
	SeekerService.MistakeMade:Connect(onMistakeMade)
end

function BenchmarkService:Start()
	if not Config.Participants.BotOnly then
		return
	end
	local roundSeconds = Settings.LobbyWaitSeconds + Config.Round.HidePhaseSeconds
		+ Config.Round.SeekPhaseSeconds + Settings.RoundEndSeconds
	print(LOG_PREFIX, string.format("Bot-only mode: %d rounds, summary after the last one (at most about %d minutes)",
		Settings.Rounds, math.ceil(Settings.Rounds * roundSeconds / SECONDS_PER_MINUTE)))
end

-- The finished rounds of the current batch (for tests).
function BenchmarkService:GetFinishedRounds()
	return finished
end

return BenchmarkService
