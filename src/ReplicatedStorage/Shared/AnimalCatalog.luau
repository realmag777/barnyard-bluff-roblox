-- AnimalCatalog
-- Describes every animal species in one place: which model to use, how big
-- it is, how fast it walks, how big its herds are and how it idles.
--
-- Swapping a model (stage 11: placeholders -> generated meshes) only changes
-- the model in ServerStorage/Animals and the entry here. Nothing else.
--
-- Lives in ReplicatedStorage so the client can read it too (for example the
-- disguise menu shows the species names and icons).

local AnimalCatalog = {}

-- The order species appear in, for example in the disguise menu.
AnimalCatalog.Order = { "Chicken", "Pig", "Sheep", "Cow", "Goat", "Duck" }

-- Fields of every species entry:
--   DisplayName      text shown to players
--   ModelName        name of the model in ServerStorage/Animals. Stage 11:
--                    "<Species>Tripo" = one-mesh model made by Tripo from our
--                    own picture (the good ones), "<Species>Mesh" = Roblox
--                    text-to-mesh rigs, "<Species>" = part-built placeholders.
--                    All stay in the place: put another name here to switch.
--   Size             model size in studs (width, height, length), measured
--                    from the model named in ModelName
--   WalkSpeed        Humanoid.WalkSpeed for NPCs, bots and disguised players
--   HerdSizeMin/Max  how many NPC animals a herd of this species has
--   IdleSecondsMin/Max  how long it stands and grazes between walks
--   MoveSecondsMin/Max  how long one short walk lasts
--   TauntSoundId     sound played on taunt (pig, sheep, cow: Pro Sound Effects
--                    library; chicken, duck, goat: our own ElevenLabs sounds)
--   TauntSoundSpeed  playback speed (pitch) of that sound
--   IconId           UI icon asset id
AnimalCatalog.Species = {
	Chicken = {
		DisplayName = "Chicken",
		ModelName = "ChickenMesh",
		Size = Vector3.new(2.0, 2.8, 2.3),
		WalkSpeed = 12,
		HerdSizeMin = 4,
		HerdSizeMax = 7,
		IdleSecondsMin = 2,
		IdleSecondsMax = 5,
		MoveSecondsMin = 0.5,
		MoveSecondsMax = 1.5,
		TauntSoundId = "rbxassetid://106941895246516",
		TauntSoundSpeed = 1,
		IconId = "rbxassetid://122479718474173",
	},
	Pig = {
		DisplayName = "Pig",
		ModelName = "PigTripo", -- Tripo image-to-3D from our own pig picture
		Size = Vector3.new(2.44, 2.75, 3.38),
		WalkSpeed = 10,
		HerdSizeMin = 3,
		HerdSizeMax = 5,
		IdleSecondsMin = 5,
		IdleSecondsMax = 11,
		MoveSecondsMin = 1,
		MoveSecondsMax = 3,
		TauntSoundId = "rbxassetid://9117352464",
		TauntSoundSpeed = 1,
		IconId = "rbxassetid://94082062275129",
	},
	Sheep = {
		DisplayName = "Sheep",
		ModelName = "SheepMesh",
		Size = Vector3.new(3.8, 3.4, 4.5),
		WalkSpeed = 10,
		HerdSizeMin = 5,
		HerdSizeMax = 8,
		IdleSecondsMin = 4,
		IdleSecondsMax = 10,
		MoveSecondsMin = 1,
		MoveSecondsMax = 2.5,
		TauntSoundId = "rbxassetid://9119066036",
		TauntSoundSpeed = 1,
		IconId = "rbxassetid://101376483482608",
	},
	Cow = {
		DisplayName = "Cow",
		ModelName = "CowMesh",
		Size = Vector3.new(3.4, 5.1, 6.3),
		WalkSpeed = 8,
		HerdSizeMin = 2,
		HerdSizeMax = 4,
		IdleSecondsMin = 6,
		IdleSecondsMax = 14,
		MoveSecondsMin = 1,
		MoveSecondsMax = 2.5,
		TauntSoundId = "rbxassetid://9113626093",
		TauntSoundSpeed = 0.9,
		IconId = "rbxassetid://96207090462942",
	},
	Goat = {
		DisplayName = "Goat",
		ModelName = "GoatMesh",
		Size = Vector3.new(2.7, 3.9, 3.6),
		WalkSpeed = 13,
		HerdSizeMin = 3,
		HerdSizeMax = 5,
		IdleSecondsMin = 3,
		IdleSecondsMax = 8,
		MoveSecondsMin = 0.8,
		MoveSecondsMax = 2,
		TauntSoundId = "rbxassetid://115650877650818",
		TauntSoundSpeed = 1,
		IconId = "rbxassetid://93091453263833",
	},
	Duck = {
		DisplayName = "Duck",
		ModelName = "DuckMesh",
		Size = Vector3.new(1.2, 2.3, 2.2),
		WalkSpeed = 11,
		HerdSizeMin = 4,
		HerdSizeMax = 6,
		IdleSecondsMin = 2,
		IdleSecondsMax = 6,
		MoveSecondsMin = 0.5,
		MoveSecondsMax = 2,
		TauntSoundId = "rbxassetid://104577302342678",
		TauntSoundSpeed = 1,
		IconId = "rbxassetid://94823195263976",
	},
}

-- Returns the entry for a species name, or nil if it does not exist.
function AnimalCatalog.Get(speciesName)
	return AnimalCatalog.Species[speciesName]
end

-- Returns true if the name is a known species.
function AnimalCatalog.IsValid(speciesName)
	return AnimalCatalog.Species[speciesName] ~= nil
end

return AnimalCatalog
