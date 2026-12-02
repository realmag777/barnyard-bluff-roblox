-- BlasterController (client)
-- While you are an armed seeker in the Seek phase: the mouse pointer
-- becomes our crosshair, and the left mouse button asks the server to
-- fire (RequestUseAbility "Blaster" with the point you aim at). The
-- server does the real shot and decides what was hit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local AssetIds = require(ReplicatedStorage.Shared.AssetIds)
local Types = require(ReplicatedStorage.Shared.Types)

local localPlayer = Players.LocalPlayer
local AIM_DISTANCE = 500 -- how far we look for the aimed-at point
local CROSSHAIR_SIZE = 44

local BlasterController = {}

local crosshair = nil
local lastShot = 0

local function isArmed(roundState)
	local folder = ReplicatedStorage:FindFirstChild("ParticipantsState")
	local me = folder and folder:FindFirstChild("player_" .. localPlayer.UserId)
	local character = localPlayer.Character
	return me ~= nil
		and me:GetAttribute("Role") == Types.Role.Seeker
		and roundState:GetAttribute("Phase") == Types.RoundPhase.Seek
		and character ~= nil
		and character:FindFirstChild(Config.Seeker.BlasterNameInCharacter) ~= nil
		and not character:GetAttribute("Stunned")
end

-- The world point under the mouse pointer.
local function aimPoint()
	local camera = Workspace.CurrentCamera
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { localPlayer.Character }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * AIM_DISTANCE
end

local function buildCrosshair()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "Crosshair"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 10
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
	crosshair = Instance.new("ImageLabel")
	crosshair.Name = "Reticle"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(CROSSHAIR_SIZE, CROSSHAIR_SIZE)
	crosshair.BackgroundTransparency = 1
	crosshair.Image = AssetIds.UI.Crosshair
	crosshair.Visible = false
	crosshair.Parent = screenGui
end

function BlasterController:Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local useRemote = remotes:WaitForChild(Types.Remote.RequestUseAbility)
	local roundState = ReplicatedStorage:WaitForChild("RoundState", 30)
	if not roundState then
		return
	end
	buildCrosshair()

	-- Crosshair follows the mouse while armed; the normal pointer otherwise.
	RunService.PreRender:Connect(function()
		local armed = isArmed(roundState)
		crosshair.Visible = armed
		UserInputService.MouseIconEnabled = not armed
		if armed then
			local mouse = UserInputService:GetMouseLocation()
			crosshair.Position = UDim2.fromOffset(mouse.X, mouse.Y)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if not isArmed(roundState) then
			return
		end
		-- Same cooldown as the server, so we do not spam requests it would refuse.
		if os.clock() - lastShot < Config.Abilities.Blaster.CooldownSeconds then
			return
		end
		lastShot = os.clock()
		useRemote:FireServer("Blaster", { Target = aimPoint() })
	end)
end

return BlasterController
