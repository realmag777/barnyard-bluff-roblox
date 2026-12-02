-- Taunt (ability)
-- A hider (disguised as an animal) makes their animal's sound with a small
-- burst of music notes and earns points. It is a risk: everyone nearby
-- hears WHERE the sound came from, but nothing shows WHO made it.
-- Cooldown and points in Config (Abilities.Taunt, Score.Taunt).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local AnimalCatalog = require(ReplicatedStorage.Shared.AnimalCatalog)

local Settings = Config.Abilities.Taunt

local Taunt = {
	Name = "Taunt",
	AllowedRoles = { "Hider" },
	AllowedPhases = { "Seek" },
	CooldownSeconds = Settings.CooldownSeconds,
}

function Taunt.Validate(participant, _params)
	local character = participant.Character
	return participant.Species ~= nil and character ~= nil and character.PrimaryPart ~= nil
end

function Taunt.Execute(participant, _params, context)
	local species = AnimalCatalog.Get(participant.Species)
	local position = participant.Character.PrimaryPart.Position
	context.Score:AddPoints(participant, Config.Score.Taunt, "taunt")
	context.Participants:SetField(participant, "RoundTaunts", participant.RoundTaunts + 1)
	context.Perception:ReportSound("Taunt", position, Settings.HearingRadiusStuds)
	-- Only where and which sound: the clients are not told who it was.
	context.SendFeedback({
		Ability = "Taunt",
		Position = position,
		SoundId = species.TauntSoundId,
		SoundSpeed = species.TauntSoundSpeed,
	})
end

return Taunt
