-- BrainService
-- Keeps the list of entities that have a brain and makes them think.
-- Each brain ticks Config.Brains.TickRateHz times per second. Ticks are
-- spread over different frames (each entity starts at a different moment),
-- so 30+ animals never all think in the same frame.
--
-- One tick: PerceptionService builds what the entity knows -> the brain
-- decides -> ActionService carries out the intent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BrainRegistry = require(ServerStorage.Brains.BrainRegistry)
local ActionService = require(script.Parent.ActionService)
local PerceptionService = require(script.Parent.PerceptionService)

local LOG_PREFIX = "[BrainService]"

local BrainService = {}

local entities = {}
local tickInterval = 1 / Config.Brains.TickRateHz

-- Optional name tag showing the brain state (Config.Debug.ShowBrainState).
local function updateStateTag(entity)
	if not Config.Debug.ShowBrainState then
		return
	end
	local tag = entity.StateTag
	if not tag then
		tag = Instance.new("BillboardGui")
		tag.Name = "BrainStateTag"
		tag.Size = UDim2.fromOffset(90, 20)
		tag.StudsOffsetWorldSpace = Vector3.new(0, entity.Model:GetExtentsSize().Y * 0.5 + 1, 0)
		tag.MaxDistance = 60
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.3
		label.Font = Enum.Font.GothamBold
		label.Parent = tag
		tag.Adornee = entity.Root
		tag.Parent = entity.Model
		entity.StateTag = tag
	end
	tag.TextLabel.Text = tostring(entity.Brain.State)
end

-- Gives an entity a brain and starts ticking it.
--   entity: see Types.Entity
--   brainName: a name from BrainRegistry (e.g. Config.Brains.HerdAnimal)
function BrainService:Register(entity, brainName, params)
	entity.BrainName = brainName
	entity.Brain = BrainRegistry.Create(brainName, entity, params)
	local now = os.clock()
	entity.LastTick = now
	-- Random start offset spreads the ticks across frames.
	entity.NextTick = now + math.random() * tickInterval
	table.insert(entities, entity)
end

-- Replaces an entity's brain (used later when a bot is converted).
function BrainService:SetBrain(entity, brainName, params)
	if entity.Brain then
		entity.Brain:Destroy()
	end
	entity.BrainName = brainName
	entity.Brain = BrainRegistry.Create(brainName, entity, params)
end

function BrainService:Unregister(entity)
	local index = table.find(entities, entity)
	if index then
		table.remove(entities, index)
	end
	if entity.Brain then
		entity.Brain:Destroy()
		entity.Brain = nil
	end
end

function BrainService:GetEntities()
	return entities
end

-- Sends an event to an entity's brain ("Converted", "ShotMissed", ...).
function BrainService:SendEvent(entity, event)
	if entity.Brain then
		entity.Brain:OnEvent(event)
	end
end

local function tickEntity(entity, now)
	local dt = now - entity.LastTick
	entity.LastTick = now
	local perception = PerceptionService:Build(entity, entities)
	local ok, intentOrError = pcall(entity.Brain.Tick, entity.Brain, perception, dt)
	if not ok then
		if not entity.ReportedError then
			warn(LOG_PREFIX, entity.Id, "brain error:", intentOrError)
			entity.ReportedError = true
		end
		return
	end
	if intentOrError then
		ActionService:Execute(entity, intentOrError)
	end
	entity.Model:SetAttribute("BrainState", entity.Brain.State)
	updateStateTag(entity)
end

function BrainService:Init() end

function BrainService:Start()
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		-- Walk backwards so removing an entity does not skip the next one.
		for index = #entities, 1, -1 do
			local entity = entities[index]
			if not entity.Model.Parent then
				self:Unregister(entity)
			elseif now >= entity.NextTick then
				entity.NextTick += tickInterval
				if entity.NextTick < now then
					-- We fell behind (e.g. a lag spike); do not try to catch up.
					entity.NextTick = now + tickInterval
				end
				tickEntity(entity, now)
			end
		end
	end)
end

return BrainService
