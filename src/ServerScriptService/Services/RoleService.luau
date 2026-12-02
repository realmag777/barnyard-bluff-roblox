-- RoleService
-- The only place that changes a participant's role (Seeker, Hider,
-- Spectator, or nil = waiting in the lobby). Every change fires ONE signal,
-- RoleChanged. Everything that depends on the role (where the character
-- stands, the bot's brain, the "Seeker" tag, later the character model,
-- abilities and UI) reacts to that signal, so converting a hider into a
-- seeker is a single call: RoleService:Convert(participant, "Seeker").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local ParticipantService = require(script.Parent.ParticipantService)

local LOG_PREFIX = "[RoleService]"

local RoleService = {}

-- (participant, oldRole, newRole)
RoleService.RoleChanged = Signal.new()

local random = Random.new()

local function setRole(participant, newRole)
	local oldRole = participant.Role
	if oldRole == newRole then
		return
	end
	ParticipantService:SetField(participant, "Role", newRole)
	RoleService.RoleChanged:Fire(participant, oldRole, newRole)
end

-- Who may become the starting seeker, following Config.Participants.HumanRolePreference.
local function seekerCandidates(participants)
	local preference = Config.Participants.HumanRolePreference
	local wantedKind = nil
	if preference == "PreferSeeker" then
		wantedKind = Types.Kind.Player
	elseif preference == "PreferHider" then
		wantedKind = Types.Kind.Bot
	end
	if wantedKind then
		local preferred = {}
		for _, participant in ipairs(participants) do
			if participant.Kind == wantedKind then
				table.insert(preferred, participant)
			end
		end
		if #preferred > 0 then
			return preferred
		end
	end
	return participants
end

-- Round start: exactly one seeker, everyone else a hider.
-- Returns the seeker.
function RoleService:AssignStartingRoles(participants)
	local candidates = seekerCandidates(participants)
	local seeker = candidates[random:NextInteger(1, #candidates)]
	for _, participant in ipairs(participants) do
		if participant == seeker then
			setRole(participant, Types.Role.Seeker)
		else
			setRole(participant, Types.Role.Hider)
		end
	end
	print(LOG_PREFIX, "Starting seeker:", seeker.DisplayName, "(" .. seeker.Kind .. ")")
	return seeker
end

-- Changes one participant's role (e.g. a caught hider becomes a seeker).
function RoleService:Convert(participant, newRole)
	setRole(participant, newRole)
end

function RoleService:MakeSpectator(participant)
	setRole(participant, Types.Role.Spectator)
end

-- Back to "waiting in the lobby" (no role).
function RoleService:ClearRole(participant)
	setRole(participant, nil)
end

-- All participants with this role (optionally leaving one out).
function RoleService:GetByRole(role, except)
	local list = {}
	for _, participant in ipairs(ParticipantService:GetAll()) do
		if participant.Role == role and participant ~= except then
			table.insert(list, participant)
		end
	end
	return list
end

function RoleService:Init() end
function RoleService:Start() end

return RoleService
