-- ScoreboardController (client)
-- Shows every participant (players and bots) in a list at the top right:
-- name, a small BOT badge for bots, role and score. It reads the mirror
-- the server keeps in ReplicatedStorage/ParticipantsState, so it never
-- needs to ask the server anything.
-- Roblox's own player list cannot show bots, so it is hidden.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local UiScaler = require(script.Parent.UiScaler)

local ScoreboardController = {}

local ROW_HEIGHT = 24
local PANEL_WIDTH = 240
local BOT_BADGE_COLOR = Color3.fromRGB(90, 140, 220)
local ROW_COLOR = Color3.fromRGB(30, 30, 35)

local listFrame = nil
local rows = {} -- [Configuration] = row Frame

local function makeLabel(parent, name, text, xScale, widthScale, alignment)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(xScale, 0)
	label.Size = UDim2.fromScale(widthScale, 1)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 14
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = alignment
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = text
	label.Parent = parent
	return label
end

local function refreshRow(state, row)
	local isBot = state:GetAttribute("Kind") == "Bot"
	row.NameLabel.Text = state:GetAttribute("DisplayName")
	row.BotBadge.Visible = isBot
	local role = state:GetAttribute("Role")
	row.RoleLabel.Text = if role == "" then "lobby" else string.lower(role)
	row.ScoreLabel.Text = tostring(state:GetAttribute("Score"))
	-- Sort: highest score first, then humans before bots, then by first letter.
	local score = tonumber(state:GetAttribute("Score")) or 0
	local botOffset = if isBot then 500 else 0
	local firstLetter = string.byte(row.NameLabel.Text) or 0
	row.LayoutOrder = -score * 1000 + botOffset + firstLetter
end

local function addRow(state)
	local row = Instance.new("Frame")
	row.Name = state.Name
	row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	row.BackgroundColor3 = ROW_COLOR
	row.BackgroundTransparency = 0.35
	row.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = row
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = row

	makeLabel(row, "NameLabel", "", 0, 0.5, Enum.TextXAlignment.Left)
	local badge = makeLabel(row, "BotBadge", "BOT", 0.5, 0.14, Enum.TextXAlignment.Center)
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = BOT_BADGE_COLOR
	badge.TextSize = 11
	badge.Font = Enum.Font.GothamBold
	badge.Size = UDim2.new(0.14, 0, 0, 16)
	badge.Position = UDim2.new(0.5, 0, 0.5, -8)
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0, 4)
	badgeCorner.Parent = badge
	local roleLabel = makeLabel(row, "RoleLabel", "", 0.66, 0.2, Enum.TextXAlignment.Left)
	roleLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	makeLabel(row, "ScoreLabel", "", 0.86, 0.14, Enum.TextXAlignment.Right)

	row.Parent = listFrame
	rows[state] = row
	refreshRow(state, row)
	state.AttributeChanged:Connect(function()
		refreshRow(state, row)
	end)
end

local function removeRow(state)
	local row = rows[state]
	if row then
		row:Destroy()
		rows[state] = nil
	end
end

local function buildPanel()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "Scoreboard"
	screenGui.ResetOnSpawn = false
	UiScaler.Apply(screenGui)
	screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	listFrame = Instance.new("Frame")
	listFrame.Name = "List"
	listFrame.AnchorPoint = Vector2.new(1, 0)
	listFrame.Position = UDim2.new(1, -12, 0, 12)
	listFrame.Size = UDim2.new(0, PANEL_WIDTH, 0, 0)
	listFrame.AutomaticSize = Enum.AutomaticSize.Y
	listFrame.BackgroundTransparency = 1
	listFrame.Parent = screenGui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listFrame
end

function ScoreboardController:Start()
	-- Our list replaces Roblox's player list (which cannot show bots).
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)
	buildPanel()
	local stateFolder = ReplicatedStorage:WaitForChild("ParticipantsState", 30)
	if not stateFolder then
		warn("[ScoreboardController] ParticipantsState not found")
		return
	end
	for _, state in ipairs(stateFolder:GetChildren()) do
		addRow(state)
	end
	stateFolder.ChildAdded:Connect(addRow)
	stateFolder.ChildRemoved:Connect(removeRow)
end

return ScoreboardController
