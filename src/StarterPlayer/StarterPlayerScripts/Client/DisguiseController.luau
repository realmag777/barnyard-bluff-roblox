-- DisguiseController (client)
-- 1. The disguise menu: six animal buttons at the bottom of the screen,
--    shown while you are a hider and the phase allows choosing (Hide).
--    Clicking sends RequestChooseDisguise; the SERVER decides and swaps
--    your character (the client never changes it itself).
-- 2. The camera: when your character changes, the camera follows the new
--    model, and its distance follows the model's height (close for a
--    chicken, further for a cow).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local AnimalCatalog = require(ReplicatedStorage.Shared.AnimalCatalog)
local Types = require(ReplicatedStorage.Shared.Types)
local UiScaler = require(script.Parent.UiScaler)

local Settings = Config.Disguise
local localPlayer = Players.LocalPlayer

local DisguiseController = {}

local BUTTON_SIZE = 96
local SELECTED_COLOR = Color3.fromRGB(255, 205, 60)
local NORMAL_COLOR = Color3.fromRGB(40, 40, 48)

local menu = nil
local buttons = {} -- [speciesName] = button

local function myRole()
	local folder = ReplicatedStorage:FindFirstChild("ParticipantsState")
	local me = folder and folder:FindFirstChild("player_" .. localPlayer.UserId)
	return me and me:GetAttribute("Role")
end

local function myCurrentSpecies()
	local character = localPlayer.Character
	if character and character:GetAttribute("SwappedCharacter") then
		return character:GetAttribute("Species")
	end
	return nil
end

local function buildMenu(chooseRemote)
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "DisguiseMenu"
	screenGui.ResetOnSpawn = false
	UiScaler.Apply(screenGui)
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

	menu = Instance.new("Frame")
	menu.Name = "Menu"
	menu.AnchorPoint = Vector2.new(0.5, 1)
	menu.Position = UDim2.new(0.5, 0, 1, -16)
	menu.Size = UDim2.fromOffset(6 * (BUTTON_SIZE + 10) + 10, BUTTON_SIZE + 46)
	menu.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	menu.BackgroundTransparency = 0.25
	menu.Visible = false
	menu.Parent = screenGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = menu

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 28)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Text = "Choose your disguise"
	title.Parent = menu

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, 30)
	row.Size = UDim2.new(1, 0, 0, BUTTON_SIZE + 10)
	row.Parent = menu
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	for index, speciesName in ipairs(AnimalCatalog.Order) do
		local species = AnimalCatalog.Get(speciesName)
		local button = Instance.new("ImageButton")
		button.Name = speciesName
		button.LayoutOrder = index
		button.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
		button.BackgroundColor3 = NORMAL_COLOR
		button.Image = species.IconId
		button.ScaleType = Enum.ScaleType.Fit
		button.Parent = row
		local buttonCorner = Instance.new("UICorner")
		buttonCorner.CornerRadius = UDim.new(0, 10)
		buttonCorner.Parent = button
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -2)
		label.Size = UDim2.new(1, 0, 0, 18)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 14
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.3
		label.Text = string.format("%d %s", index, species.DisplayName)
		label.Parent = button
		button.Activated:Connect(function()
			chooseRemote:FireServer(speciesName)
		end)
		buttons[speciesName] = button
	end
end

local function refreshMenu(roundState)
	local phase = roundState:GetAttribute("Phase")
	local canChoose = phase == Types.RoundPhase.Hide
		or (phase == Types.RoundPhase.Seek and Settings.AllowChangeDuringSeek)
	menu.Visible = canChoose and myRole() == Types.Role.Hider
	local current = myCurrentSpecies()
	for speciesName, button in pairs(buttons) do
		button.BackgroundColor3 = if speciesName == current then SELECTED_COLOR else NORMAL_COLOR
	end
end

-- Sets the camera distance once: briefly lock min = max, then free it.
local function setCameraDistance(distance)
	local previousMax = localPlayer.CameraMaxZoomDistance
	localPlayer.CameraMinZoomDistance = distance
	localPlayer.CameraMaxZoomDistance = distance
	task.wait()
	localPlayer.CameraMinZoomDistance = 0.5
	localPlayer.CameraMaxZoomDistance = previousMax
end

local function onCharacterAdded(character)
	-- When the server swaps our character (animal, farmer), Roblox's camera
	-- keeps looking at the old, deleted model. Point it at the new one.
	local humanoid = character:WaitForChild("Humanoid", 5)
	if humanoid then
		Workspace.CurrentCamera.CameraSubject = humanoid
	end
	-- Wait until the model is complete before measuring it.
	character:WaitForChild("HumanoidRootPart", 5)
	if character:GetAttribute("SwappedCharacter") then
		local height = character:GetExtentsSize().Y
		local distance = math.clamp(height * Settings.CameraDistancePerStudHeight, Settings.CameraDistanceMin, Settings.CameraDistanceMax)
		setCameraDistance(distance)
	else
		setCameraDistance(Settings.DefaultCameraDistance)
	end
end

-- Number keys 1-6 choose too (handy while running).
local function onKey(input, gameProcessed, chooseRemote)
	if gameProcessed or not menu.Visible then
		return
	end
	local keys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six }
	local index = table.find(keys, input.KeyCode)
	if index and AnimalCatalog.Order[index] then
		chooseRemote:FireServer(AnimalCatalog.Order[index])
	end
end

function DisguiseController:Start()
	local chooseRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(Types.Remote.RequestChooseDisguise)
	buildMenu(chooseRemote)
	localPlayer.CharacterAdded:Connect(onCharacterAdded)
	game:GetService("UserInputService").InputBegan:Connect(function(input, gameProcessed)
		onKey(input, gameProcessed, chooseRemote)
	end)
	local roundState = ReplicatedStorage:WaitForChild("RoundState", 30)
	if not roundState then
		return
	end
	RunService.PreRender:Connect(function()
		refreshMenu(roundState)
	end)
end

return DisguiseController
