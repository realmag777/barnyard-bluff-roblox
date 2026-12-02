-- SeekerService
-- Everything that belongs to being a seeker:
--   - becoming a farmer: when someone's role becomes Seeker, their character
--     is swapped for a farmer model (variant 1, 2, ... in turn, so several
--     seekers look different; names from Config.Seeker.FarmerModelPrefix)
--     with the blaster (Config.Seeker.BlasterModelName) in the right hand;
--   - health: shooting an NPC animal by mistake costs health; at 0 the
--     seeker is stunned for a few seconds and then healed;
--   - catching: a hit hider freezes, the shooter gets points, and after
--     Config.Hider.ConvertRespawnSeconds the hider becomes a seeker (which
--     turns them into a farmer through the same RoleChanged signal).
-- When someone stops being a seeker, their normal look comes back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local ParticipantService = require(script.Parent.ParticipantService)
local RoleService = require(script.Parent.RoleService)
local ScoreService = require(script.Parent.ScoreService)

local Settings = Config.Seeker
local LOG_PREFIX = "[SeekerService]"
local Role = Types.Role

local SeekerService = {}

-- (seeker, hider) a hider was caught.
SeekerService.HiderCaught = Signal.new()
-- (seeker) a seeker shot an NPC animal by mistake.
SeekerService.MistakeMade = Signal.new()

local function currentPhase()
	local roundState = ReplicatedStorage:FindFirstChild("RoundState")
	return roundState and roundState:GetAttribute("Phase")
end

-- Puts the blaster's grip into the farmer's right hand and switches that
-- arm to the "Aim" pose (raised forward, ProceduralMotion). The blaster is
-- welded to the hand while the arm still hangs down, so it is turned back
-- by the aim angle: once the arm is raised, the barrel points straight ahead.
local function attachBlaster(farmer)
	local hand = farmer:FindFirstChild("ArmRightHand")
	local template = ServerStorage.Characters:FindFirstChild(Settings.BlasterModelName)
	if not hand or not template then
		return
	end
	local blaster = template:Clone()
	-- Always "Blaster" inside the farmer, whatever the template is called
	-- ("Blaster", "BlasterMesh"): the client's BlasterController looks for
	-- this name to know you are armed (show crosshair, allow shooting).
	blaster.Name = Settings.BlasterNameInCharacter
	blaster:PivotTo(hand.CFrame * CFrame.Angles(math.rad(-Config.Animation.AimArmDegrees), 0, 0))
	local armJoint = farmer:FindFirstChild("ArmRightJoint", true)
	if armJoint then
		armJoint:SetAttribute("JointRole", "Aim")
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = blaster.PrimaryPart
	weld.Parent = blaster.PrimaryPart
	blaster.Parent = farmer
end

local function equipFarmer(participant)
	-- The n-th seeker gets farmer variant n (wrapping around).
	local seekerNumber = #RoleService:GetByRole(Role.Seeker)
	local variant = ((seekerNumber - 1) % Settings.FarmerVariantCount) + 1
	local template = ServerStorage.Characters:FindFirstChild(Settings.FarmerModelPrefix .. variant)
	if not template then
		warn(LOG_PREFIX, "No farmer model", variant)
		return
	end
	local farmer = template:Clone()
	attachBlaster(farmer)
	ParticipantService:SwapCharacter(participant, farmer)
	farmer:FindFirstChildOfClass("Humanoid").WalkSpeed = Settings.WalkSpeed
end

local function setStunned(participant, isStunned)
	participant.Stunned = isStunned
	local character = participant.Character
	if character then
		character:SetAttribute("Stunned", isStunned)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = if isStunned then 0 else Settings.WalkSpeed
		end
	end
end

local function onRoleChanged(participant, oldRole, newRole)
	if newRole == Role.Seeker then
		participant.Caught = false
		setStunned(participant, false)
		ParticipantService:SetField(participant, "Health", Settings.MaxHealth)
		equipFarmer(participant)
	elseif oldRole == Role.Seeker then
		setStunned(participant, false)
		ParticipantService:RestoreDefaultCharacter(participant)
	end
end

-- A seeker's character respawned as a normal avatar: farmer again.
local function onCharacterAdded(participant, character)
	if not character:GetAttribute("SwappedCharacter") and participant.Role == Role.Seeker then
		task.defer(equipFarmer, participant)
	end
end

-- Public ---------------------------------------------------------------------

function SeekerService:IsStunned(participant)
	return participant.Stunned == true
end

-- The seeker shot an NPC animal: lose health; at 0, stunned for a while.
function SeekerService:PenalizeMistake(seeker)
	if seeker.Stunned then
		return
	end
	SeekerService.MistakeMade:Fire(seeker)
	local health = math.max(0, seeker.Health - Settings.NpcHitPenalty)
	ParticipantService:SetField(seeker, "Health", health)
	if health > 0 then
		return
	end
	print(LOG_PREFIX, seeker.DisplayName, "is stunned")
	setStunned(seeker, true)
	task.delay(Settings.StunSeconds, function()
		if seeker.Role == Role.Seeker then
			setStunned(seeker, false)
			ParticipantService:SetField(seeker, "Health", Settings.MaxHealth)
		end
	end)
end

-- The seeker hit a hider. Returns true if it counted as a catch.
function SeekerService:CatchHider(seeker, hider)
	if hider.Role ~= Role.Hider or hider.Caught then
		return false
	end
	hider.Caught = true
	local character = hider.Character
	if character then
		character:SetAttribute("Caught", true)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = 0
		end
	end
	ScoreService:AddPoints(seeker, Config.Score.CatchHider, "caught " .. hider.DisplayName)
	ParticipantService:SetField(seeker, "RoundCatches", seeker.RoundCatches + 1)
	print(LOG_PREFIX, seeker.DisplayName, "caught", hider.DisplayName)
	SeekerService.HiderCaught:Fire(seeker, hider)
	task.delay(Config.Hider.ConvertRespawnSeconds, function()
		if hider.Role == Role.Hider and currentPhase() == Types.RoundPhase.Seek then
			RoleService:Convert(hider, Role.Seeker)
		end
	end)
	return true
end

function SeekerService:Init()
	RoleService.RoleChanged:Connect(onRoleChanged)
	ParticipantService.CharacterAdded:Connect(onCharacterAdded)
end

function SeekerService:Start() end

return SeekerService
