-- ResultsController (client)
-- The end-of-round screen: who won, and for everyone who played the round
-- their role at the end, points earned this round, catches (farmers) and
-- taunts (animals), and whether an animal survived. Shown during the
-- RoundEnd phase; the data comes from RoundState.Results (sent by the
-- server as JSON).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage.Shared.AssetIds)
local Types = require(ReplicatedStorage.Shared.Types)
local UiScaler = require(script.Parent.UiScaler)

local localPlayer = Players.LocalPlayer

local ResultsController = {}

local HEADLINES = {
	Hiders = "The animals win!",
	Seekers = "The farmers win!",
	Nobody = "Nobody wins this time",
}
local ROW_HEIGHT = 30

local panel = nil
local headline = nil
local list = nil

local function cell(parent, text, x, width, alignment)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(x, 0, 0, 0)
	l.Size = UDim2.new(width, 0, 1, 0)
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 16
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = alignment or Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = text
	l.Parent = parent
	return l
end

local function build(screenGui)
	panel = Instance.new("Frame")
	panel.Name = "Results"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.55)
	panel.Size = UDim2.fromOffset(560, 500)
	panel.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
	panel.BackgroundTransparency = 0.1
	panel.Visible = false
	panel.Parent = screenGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = panel

	local logo = Instance.new("ImageLabel")
	logo.BackgroundTransparency = 1
	logo.Image = AssetIds.UI.Logo
	logo.ScaleType = Enum.ScaleType.Fit
	logo.AnchorPoint = Vector2.new(0.5, 0)
	logo.Position = UDim2.new(0.5, 0, 0, 6)
	logo.Size = UDim2.fromOffset(180, 90)
	logo.Parent = panel

	headline = Instance.new("TextLabel")
	headline.BackgroundTransparency = 1
	headline.Position = UDim2.fromOffset(0, 96)
	headline.Size = UDim2.new(1, 0, 0, 40)
	headline.Font = Enum.Font.FredokaOne
	headline.TextSize = 32
	headline.TextColor3 = Color3.fromRGB(255, 220, 90)
	headline.Parent = panel

	local header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Position = UDim2.fromOffset(20, 140)
	header.Size = UDim2.new(1, -40, 0, 24)
	header.Parent = panel
	local headerCells = {
		cell(header, "Player", 0, 0.38),
		cell(header, "Role", 0.38, 0.26),
		cell(header, "Caught / Taunts", 0.64, 0.22, Enum.TextXAlignment.Center),
		cell(header, "Points", 0.86, 0.14, Enum.TextXAlignment.Right),
	}
	for _, headerCell in ipairs(headerCells) do
		headerCell.TextColor3 = Color3.fromRGB(180, 180, 180)
	end

	list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(20, 168)
	list.Size = UDim2.new(1, -40, 1, -178)
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
end

local function show(results)
	headline.Text = HEADLINES[results.Winner] or tostring(results.Winner)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for index, row in ipairs(results.Rows or {}) do
		local line = Instance.new("Frame")
		line.LayoutOrder = index
		line.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		line.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
		line.BackgroundTransparency = if row.Name == localPlayer.DisplayName then 0 else 0.5
		line.Parent = list
		local lineCorner = Instance.new("UICorner")
		lineCorner.CornerRadius = UDim.new(0, 6)
		lineCorner.Parent = line
		local name = row.Name .. (if row.Kind == "Bot" then "  [bot]" else "")
		cell(line, "  " .. name, 0, 0.38)
		local roleText = if row.Role == "Seeker" then "farmer" elseif row.Survived then "animal (safe)" else "animal"
		cell(line, roleText, 0.38, 0.26)
		local deeds = tostring(row.Taunts) .. (if row.Taunts == 1 then " taunt" else " taunts")
		if row.Role == "Seeker" then
			deeds = tostring(row.Catches) .. " caught"
		end
		cell(line, deeds, 0.64, 0.22, Enum.TextXAlignment.Center)
		cell(line, "+" .. tostring(row.Points) .. "  ", 0.86, 0.14, Enum.TextXAlignment.Right)
	end
	panel.Visible = true
end

function ResultsController:Start()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RoundResults"
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 30
	UiScaler.Apply(screenGui)
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
	build(screenGui)

	local roundState = ReplicatedStorage:WaitForChild("RoundState", 30)
	if not roundState then
		return
	end
	local function onPhase()
		if roundState:GetAttribute("Phase") == Types.RoundPhase.RoundEnd then
			local ok, results = pcall(HttpService.JSONDecode, HttpService, roundState:GetAttribute("Results") or "")
			if ok and type(results) == "table" then
				show(results)
			end
		else
			panel.Visible = false
		end
	end
	roundState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()
end

return ResultsController
