-- HudController (client)
-- The on-screen information during the game (stage 8):
--   top:          hourglass, phase and countdown; your role with its badge;
--                 the logo while waiting in the lobby
--   left:         hiders left and farmers (seekers) in this round
--   bottom left:  your points (total and this round)
--   seekers:      health bar with a heart, "STUNNED!" when at 0
--   hiders:       taunt button (also the T key) with its cooldown
--   map vote:     one button per map (when there is more than one map)
-- Everything is read from the server's mirrors (RoundState, our row in
-- ParticipantsState); the HUD never decides anything itself.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local AssetIds = require(ReplicatedStorage.Shared.AssetIds)
local Types = require(ReplicatedStorage.Shared.Types)
local UiScaler = require(script.Parent.UiScaler)

local localPlayer = Players.LocalPlayer
local Phase = Types.RoundPhase
local Role = Types.Role

local HudController = {}

local PANEL_COLOR = Color3.fromRGB(30, 30, 36)
local PHASE_NAMES = {
	Lobby = "Lobby",
	MapVote = "Vote for a map",
	Hide = "Hide!",
	Seek = "Seek!",
	RoundEnd = "Round over",
}

local ui = {} -- the widgets we update every frame
local lastTaunt = -math.huge

-- Small builders ---------------------------------------------------------------

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function panel(name, size, position, anchor, parent)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor
	frame.BackgroundColor3 = PANEL_COLOR
	frame.BackgroundTransparency = 0.25
	frame.Parent = parent
	corner(frame, 10)
	return frame
end

local function label(name, text, size, position, textSize, parent)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = position
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

local function icon(name, image, size, position, parent)
	local i = Instance.new("ImageLabel")
	i.Name = name
	i.BackgroundTransparency = 1
	i.Image = image
	i.ScaleType = Enum.ScaleType.Fit
	i.Size = UDim2.fromOffset(size, size)
	i.Position = position
	i.Parent = parent
	return i
end

-- Building the HUD ---------------------------------------------------------------

local function build(screenGui, roundState, remotes)
	-- Top: phase and timer.
	ui.phasePanel = panel("Phase", UDim2.fromOffset(380, 70), UDim2.new(0.5, 0, 0, 8), Vector2.new(0.5, 0), screenGui)
	icon("Hourglass", AssetIds.UI.Hourglass, 48, UDim2.fromOffset(10, 11), ui.phasePanel)
	ui.phaseText = label("PhaseText", "", UDim2.new(1, -74, 0, 34), UDim2.fromOffset(66, 4), 24, ui.phasePanel)
	ui.roleBadge = icon("RoleBadge", "", 26, UDim2.fromOffset(66, 38), ui.phasePanel)
	ui.roleText = label("RoleText", "", UDim2.new(1, -104, 0, 26), UDim2.fromOffset(96, 38), 16, ui.phasePanel)

	-- Lobby: the logo under the timer.
	ui.logo = icon("Logo", AssetIds.UI.Logo, 1, UDim2.new(0.5, 0, 0, 84), screenGui)
	ui.logo.Size = UDim2.fromOffset(360, 180)
	ui.logo.AnchorPoint = Vector2.new(0.5, 0)

	-- Left: hiders left and farmers.
	ui.countsPanel = panel("Counts", UDim2.fromOffset(190, 96), UDim2.new(0, 10, 0, 90), Vector2.new(0, 0), screenGui)
	icon("HiderBadge", AssetIds.UI.HiderBadge, 38, UDim2.fromOffset(8, 6), ui.countsPanel)
	ui.hidersText = label("Hiders", "", UDim2.new(1, -56, 0, 38), UDim2.fromOffset(52, 6), 18, ui.countsPanel)
	icon("SeekerBadge", AssetIds.UI.SeekerBadge, 38, UDim2.fromOffset(8, 50), ui.countsPanel)
	ui.seekersText = label("Seekers", "", UDim2.new(1, -56, 0, 38), UDim2.fromOffset(52, 50), 18, ui.countsPanel)

	-- Bottom left: points.
	ui.scorePanel = panel("Score", UDim2.fromOffset(190, 50), UDim2.new(0, 10, 1, -10), Vector2.new(0, 1), screenGui)
	ui.scoreText = label("ScoreText", "", UDim2.new(1, -16, 1, 0), UDim2.fromOffset(12, 0), 18, ui.scorePanel)

	-- Seekers: health bar.
	ui.healthPanel = panel("Health", UDim2.fromOffset(300, 56), UDim2.new(0.5, 0, 1, -16), Vector2.new(0.5, 1), screenGui)
	icon("Heart", AssetIds.UI.Heart, 44, UDim2.fromOffset(8, 6), ui.healthPanel)
	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.BackgroundColor3 = Color3.fromRGB(60, 20, 20)
	barBack.Size = UDim2.new(1, -72, 0, 22)
	barBack.Position = UDim2.fromOffset(60, 17)
	barBack.Parent = ui.healthPanel
	corner(barBack, 6)
	ui.healthBar = Instance.new("Frame")
	ui.healthBar.Name = "Bar"
	ui.healthBar.BackgroundColor3 = Color3.fromRGB(230, 60, 70)
	ui.healthBar.Size = UDim2.fromScale(1, 1)
	ui.healthBar.Parent = barBack
	corner(ui.healthBar, 6)
	ui.healthText = label("HealthText", "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 16, barBack)
	ui.healthText.TextXAlignment = Enum.TextXAlignment.Center

	-- Hiders: taunt button.
	ui.tauntButton = Instance.new("ImageButton")
	ui.tauntButton.Name = "Taunt"
	ui.tauntButton.AnchorPoint = Vector2.new(1, 1)
	ui.tauntButton.Position = UDim2.new(1, -16, 1, -16)
	ui.tauntButton.Size = UDim2.fromOffset(100, 100)
	ui.tauntButton.BackgroundColor3 = PANEL_COLOR
	ui.tauntButton.BackgroundTransparency = 0.25
	ui.tauntButton.Image = AssetIds.UI.Taunt
	ui.tauntButton.ScaleType = Enum.ScaleType.Fit
	ui.tauntButton.Parent = screenGui
	corner(ui.tauntButton, 14)
	local tauntLabel = label("Key", "T  Taunt", UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 1, -22), 15, ui.tauntButton)
	tauntLabel.TextXAlignment = Enum.TextXAlignment.Center
	tauntLabel.TextStrokeTransparency = 0.3
	ui.tauntCooldown = Instance.new("Frame")
	ui.tauntCooldown.Name = "Cooldown"
	ui.tauntCooldown.BackgroundColor3 = Color3.new(0, 0, 0)
	ui.tauntCooldown.BackgroundTransparency = 0.45
	ui.tauntCooldown.AnchorPoint = Vector2.new(0, 1)
	ui.tauntCooldown.Position = UDim2.fromScale(0, 1)
	ui.tauntCooldown.Size = UDim2.fromScale(1, 0)
	ui.tauntCooldown.Parent = ui.tauntButton
	corner(ui.tauntCooldown, 14)

	-- Map vote.
	ui.votePanel = panel("Vote", UDim2.fromOffset(420, 64), UDim2.new(0.5, 0, 0, 86), Vector2.new(0.5, 0), screenGui)
	icon("VoteIcon", AssetIds.UI.Vote, 52, UDim2.fromOffset(6, 6), ui.votePanel)
	ui.voteRow = Instance.new("Frame")
	ui.voteRow.BackgroundTransparency = 1
	ui.voteRow.Position = UDim2.fromOffset(64, 10)
	ui.voteRow.Size = UDim2.new(1, -72, 0, 44)
	ui.voteRow.Parent = ui.votePanel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.Parent = ui.voteRow
end

local function rebuildVoteButtons(roundState, voteRemote)
	for _, child in ipairs(ui.voteRow:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	for mapName in string.gmatch(roundState:GetAttribute("VoteOptions") or "", "[^,]+") do
		local button = Instance.new("TextButton")
		button.Name = mapName
		button.Size = UDim2.fromOffset(150, 44)
		button.BackgroundColor3 = Color3.fromRGB(70, 140, 80)
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 16
		button.Parent = ui.voteRow
		corner(button, 8)
		button.Activated:Connect(function()
			voteRemote:FireServer(mapName)
		end)
	end
end

-- Updating every frame -----------------------------------------------------------

local function myState()
	local folder = ReplicatedStorage:FindFirstChild("ParticipantsState")
	return folder and folder:FindFirstChild("player_" .. localPlayer.UserId)
end

local function formatSeconds(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function canTaunt(phase, role)
	return phase == Phase.Seek and role == Role.Hider
end

local function refresh(roundState)
	local phase = roundState:GetAttribute("Phase") or Phase.Lobby
	local secondsLeft = (roundState:GetAttribute("PhaseEndsAt") or 0) - Workspace:GetServerTimeNow()
	local me = myState()
	local role = me and me:GetAttribute("Role") or ""
	local inRound = phase == Phase.Hide or phase == Phase.Seek

	-- Phase and timer.
	if phase == Phase.Lobby then
		ui.phaseText.Text = "Next round in " .. formatSeconds(secondsLeft)
	else
		ui.phaseText.Text = (PHASE_NAMES[phase] or phase) .. "   " .. formatSeconds(secondsLeft)
	end

	-- Role line.
	local character = localPlayer.Character
	if role == Role.Seeker then
		ui.roleBadge.Image = AssetIds.UI.SeekerBadge
		ui.roleText.Text = "You are a FARMER - find the animals!"
	elseif role == Role.Hider then
		ui.roleBadge.Image = AssetIds.UI.HiderBadge
		local species = character and character:GetAttribute("SwappedCharacter") and character:GetAttribute("Species")
		ui.roleText.Text = if species then "You are a " .. string.lower(species) .. " - blend in!" else "You are hiding - pick an animal!"
	elseif role == Role.Spectator then
		ui.roleBadge.Image = ""
		ui.roleText.Text = "Watching this round"
	else
		ui.roleBadge.Image = ""
		ui.roleText.Text = "Waiting in the lobby"
	end

	ui.logo.Visible = phase == Phase.Lobby

	-- Counts.
	ui.countsPanel.Visible = inRound
	ui.hidersText.Text = "Hiders left: " .. tostring(roundState:GetAttribute("HidersLeft") or 0)
	ui.seekersText.Text = "Farmers: " .. tostring(roundState:GetAttribute("SeekerCount") or 0)

	-- Points.
	local score = me and me:GetAttribute("Score") or 0
	local roundPoints = me and me:GetAttribute("RoundPoints") or 0
	ui.scoreText.Text = string.format("Points: %d  (+%d)", score, roundPoints)

	-- Seeker health.
	ui.healthPanel.Visible = role == Role.Seeker and inRound
	if ui.healthPanel.Visible then
		local health = me:GetAttribute("Health") or Config.Seeker.MaxHealth
		ui.healthBar.Size = UDim2.fromScale(math.clamp(health / Config.Seeker.MaxHealth, 0, 1), 1)
		if character and character:GetAttribute("Stunned") then
			ui.healthText.Text = "STUNNED!"
		else
			ui.healthText.Text = tostring(health) .. " / " .. tostring(Config.Seeker.MaxHealth)
		end
	end

	-- Hider taunt button and its cooldown shade.
	ui.tauntButton.Visible = canTaunt(phase, role)
	local cooldownLeft = Config.Abilities.Taunt.CooldownSeconds - (os.clock() - lastTaunt)
	ui.tauntCooldown.Size = UDim2.fromScale(1, math.clamp(cooldownLeft / Config.Abilities.Taunt.CooldownSeconds, 0, 1))

	-- Map vote.
	ui.votePanel.Visible = phase == Phase.MapVote
	for _, button in ipairs(ui.voteRow:GetChildren()) do
		if button:IsA("TextButton") then
			button.Text = button.Name .. " (" .. tostring(roundState:GetAttribute("Votes_" .. button.Name) or 0) .. ")"
		end
	end
end

local function tryTaunt(roundState, useRemote)
	local me = myState()
	if not me or not canTaunt(roundState:GetAttribute("Phase"), me:GetAttribute("Role")) then
		return
	end
	if os.clock() - lastTaunt < Config.Abilities.Taunt.CooldownSeconds then
		return
	end
	lastTaunt = os.clock()
	useRemote:FireServer("Taunt", {})
end

function HudController:Start()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "Hud"
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 20 -- above the seeker's pen blackout
	UiScaler.Apply(screenGui)
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

	local roundState = ReplicatedStorage:WaitForChild("RoundState", 30)
	if not roundState then
		warn("[HudController] RoundState not found")
		return
	end
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	build(screenGui, roundState, remotes)

	local voteRemote = remotes:WaitForChild(Types.Remote.RequestMapVote)
	roundState:GetAttributeChangedSignal("VoteOptions"):Connect(function()
		rebuildVoteButtons(roundState, voteRemote)
	end)
	rebuildVoteButtons(roundState, voteRemote)

	local useRemote = remotes:WaitForChild(Types.Remote.RequestUseAbility)
	ui.tauntButton.Activated:Connect(function()
		tryTaunt(roundState, useRemote)
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.T then
			tryTaunt(roundState, useRemote)
		end
	end)

	RunService.PreRender:Connect(function()
		refresh(roundState)
	end)
end

return HudController
