-- ScoreService
-- Gives points (amounts in Config.Score) and keeps them in two places:
--   - participant.Score (replicated, shown on our scoreboard for everyone,
--     bots included);
--   - leaderstats/Points for human players (the standard Roblox way).

local ParticipantService = require(script.Parent.ParticipantService)

local LOG_PREFIX = "[ScoreService]"

local ScoreService = {}

local function createLeaderstats(participant)
	if participant.Kind ~= "Player" or not participant.Player then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local points = Instance.new("IntValue")
	points.Name = "Points"
	points.Value = participant.Score
	points.Parent = folder
	folder.Parent = participant.Player
end

-- Adds points to a participant. `reason` is only for the log.
function ScoreService:AddPoints(participant, amount, reason)
	ParticipantService:SetField(participant, "Score", participant.Score + amount)
	-- Points of the current round only (shown on the results screen).
	ParticipantService:SetField(participant, "RoundPoints", participant.RoundPoints + amount)
	local player = participant.Player
	local leaderstats = player and player:FindFirstChild("leaderstats")
	if leaderstats then
		leaderstats.Points.Value = participant.Score
	end
	print(LOG_PREFIX, string.format("%s +%d (%s) = %d", participant.DisplayName, amount, reason, participant.Score))
end

function ScoreService:Init()
	ParticipantService.ParticipantAdded:Connect(createLeaderstats)
end

function ScoreService:Start()
	-- Participants added before Init connected (possible in Studio).
	for _, participant in ipairs(ParticipantService:GetHumans()) do
		if participant.Player and not participant.Player:FindFirstChild("leaderstats") then
			createLeaderstats(participant)
		end
	end
end

return ScoreService
