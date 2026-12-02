-- EffectsController (client)
-- Shows what the server reports through AbilityFeedback: a green goo beam
-- from the blaster to the hit point, a splash, and sounds; for a taunt the
-- animal sound and music notes. Purely visual; nothing here changes the game.
--   Result "Miss"   beam + splash
--   Result "Animal" beam + splash + the shooter says "oof" (lost health)
--   Result "Hider"  beam + big confetti burst + "ouch" (caught!)

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local Settings = Config.Effects

local EffectsController = {}

local effectsFolder = nil

-- Characters live directly in Workspace (players) or in Workspace/Bots.
local function findCharacter(participantId)
	local places = { Workspace }
	local bots = Workspace:FindFirstChild("Bots")
	if bots then
		table.insert(places, bots)
	end
	for _, place in ipairs(places) do
		for _, model in ipairs(place:GetChildren()) do
			if model:IsA("Model") and model:GetAttribute("ParticipantId") == participantId then
				return model
			end
		end
	end
	return nil
end

local function effectPart(size, cframe, shape)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Settings.GooColor
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Parent = effectsFolder
	return part
end

local function fadeAndRemove(part, seconds, growTo)
	local goal = { Transparency = 1 }
	if growTo then
		goal.Size = growTo
	end
	TweenService:Create(part, TweenInfo.new(seconds), goal):Play()
	Debris:AddItem(part, seconds)
end

local function playSound(soundId, position, speed)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = Workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = Settings.SoundVolume
	sound.PlaybackSpeed = speed or 1
	sound.RollOffMaxDistance = Settings.SoundMaxDistance
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 3)
end

local function confetti(position)
	local anchor = effectPart(Vector3.new(0.2, 0.2, 0.2), CFrame.new(position))
	anchor.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Settings.GooColor, Color3.fromRGB(255, 230, 90))
	emitter.Speed = NumberRange.new(10, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Size = NumberSequence.new(0.5, 0)
	emitter.Rate = 0
	emitter.Parent = anchor
	emitter:Emit(40)
	Debris:AddItem(anchor, 1.5)
end

-- A taunt: the animal's sound and a burst of music notes where it was made.
local function onTaunt(payload)
	playSound(payload.SoundId, payload.Position, payload.SoundSpeed)
	local anchor = effectPart(Vector3.new(0.2, 0.2, 0.2), CFrame.new(payload.Position + Vector3.new(0, 2, 0)))
	anchor.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Settings.TauntColor)
	emitter.LightEmission = 0.6
	emitter.Speed = NumberRange.new(3, 6)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.Acceleration = Vector3.new(0, 4, 0)
	emitter.Lifetime = NumberRange.new(0.8, 1.2)
	emitter.Size = NumberSequence.new(0.6, 0)
	emitter.Rate = 0
	emitter.Parent = anchor
	emitter:Emit(Settings.TauntParticles)
	Debris:AddItem(anchor, 2)
end

local function onFeedback(payload)
	if type(payload) ~= "table" then
		return
	end
	if payload.Ability == "Taunt" then
		onTaunt(payload)
		return
	end
	if payload.Ability ~= "Blaster" then
		return
	end
	local shooter = findCharacter(payload.ShooterId)
	local muzzle = shooter and shooter:FindFirstChild("Muzzle", true)
	local from = if muzzle then muzzle.WorldPosition else payload.Origin
	local to = payload.HitPosition
	local length = (to - from).Magnitude

	-- Beam of goo.
	local beam = effectPart(
		Vector3.new(Settings.BeamWidthStuds, Settings.BeamWidthStuds, length),
		CFrame.lookAt((from + to) / 2, to)
	)
	fadeAndRemove(beam, Settings.BeamSeconds)
	playSound(Settings.ShotSound, from, Settings.ShotSoundSpeed)

	-- Splash where it landed.
	local splash = effectPart(Vector3.new(0.6, 0.6, 0.6), CFrame.new(to), Enum.PartType.Ball)
	fadeAndRemove(splash, Settings.SplashSeconds, Vector3.new(2.5, 2.5, 2.5))
	playSound(Settings.HitSound, to, Settings.HitSoundSpeed)

	if payload.Result == "Hider" then
		confetti(to)
		playSound(Settings.CaughtSound, to)
	elseif payload.Result == "Animal" then
		playSound(Settings.HurtSound, from)
	end
end

function EffectsController:Start()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "ClientEffects"
	effectsFolder.Parent = Workspace
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	remotes:WaitForChild(Types.Remote.AbilityFeedback).OnClientEvent:Connect(onFeedback)
end

return EffectsController
