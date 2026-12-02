-- ActionService
-- The single entry point for anything an entity or participant can do.
-- Brains return intents; this service checks them and carries them out.
-- Human input (stage 6+) will arrive here too, after RemoteEvent checks,
-- so bots and humans go through exactly the same rules.
--
-- Movement (MoveTo, Stop, Jump) is handled here directly. Game actions
-- (ChooseDisguise now, UseAbility in stage 7) are handled by the service
-- that owns them, registered with RegisterHandler, so this file never has
-- to know about disguises or blasters.

local ActionService = {}

-- [actionName] = function(participant, intent) -> boolean
local handlers = {}

-- Another service registers how to carry out one action.
function ActionService:RegisterHandler(actionName, handler)
	handlers[actionName] = handler
end

-- Entry point for actions of a participant (humans after the RemoteEvent
-- checks, and bots through Execute below). Returns true if it was done.
function ActionService:ExecuteForParticipant(participant, intent)
	if type(intent) ~= "table" or type(intent.Action) ~= "string" then
		return false
	end
	local handler = handlers[intent.Action]
	if not handler then
		return false
	end
	return handler(participant, intent) == true
end

local LOG_PREFIX = "[ActionService]"

local function isFiniteVector(value)
	if typeof(value) ~= "Vector3" then
		return false
	end
	for _, component in ipairs({ value.X, value.Y, value.Z }) do
		-- NaN is the only value not equal to itself.
		if component ~= component or math.abs(component) == math.huge then
			return false
		end
	end
	return true
end

local function canAct(entity)
	return entity.Model.Parent ~= nil and entity.Humanoid.Health > 0
end

-- Carries out one intent for an entity. Returns true if it was done.
function ActionService:Execute(entity, intent)
	if not intent or not canAct(entity) then
		return false
	end

	if intent.Action == "MoveTo" then
		if not isFiniteVector(intent.Position) then
			return false
		end
		entity.Humanoid:MoveTo(intent.Position)
		return true
	elseif intent.Action == "Stop" then
		-- Walking to where we already stand ends the current walk.
		entity.Humanoid:MoveTo(entity.Root.Position)
		return true
	elseif intent.Action == "Jump" then
		entity.Humanoid.Jump = true
		return true
	elseif handlers[intent.Action] and entity.Participant then
		-- A bot doing a game action: same handler and checks as a human.
		return self:ExecuteForParticipant(entity.Participant, intent)
	end

	warn(LOG_PREFIX, "Action not supported yet:", tostring(intent.Action))
	return false
end

function ActionService:Init() end
function ActionService:Start() end

return ActionService
