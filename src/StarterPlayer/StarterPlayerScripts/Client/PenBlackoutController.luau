-- PenBlackoutController (client)
-- While you are a seeker locked in the pen (Hide phase), the screen goes
-- black so you cannot watch where the animals go. The pen itself is a
-- closed box on the server, so even without this screen you could not
-- get out early. Switch off with Config.Seeker.BlackoutDuringHide.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiScaler = require(script.Parent.UiScaler)

local localPlayer = Players.LocalPlayer

local PenBlackoutController = {}

function PenBlackoutController:Start()
	if not Config.Seeker.BlackoutDuringHide then
		return
	end
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PenBlackout"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 5 -- above the world, below the status line
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.Visible = false
	black.Parent = screenGui
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.fromOffset(700, 80)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 28
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextWrapped = true
	text.Text = "You are the farmer! Close your eyes while the animals hide..."
	text.Parent = black
	UiScaler.Apply(screenGui)

	local roundState = ReplicatedStorage:WaitForChild("RoundState", 30)
	if not roundState then
		return
	end
	RunService.PreRender:Connect(function()
		local folder = ReplicatedStorage:FindFirstChild("ParticipantsState")
		local me = folder and folder:FindFirstChild("player_" .. localPlayer.UserId)
		black.Visible = me ~= nil
			and me:GetAttribute("Role") == Types.Role.Seeker
			and roundState:GetAttribute("Phase") == Types.RoundPhase.Hide
	end)
end

return PenBlackoutController
