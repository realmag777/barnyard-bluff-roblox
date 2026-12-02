-- Config
-- Every tunable number of the game lives here. Logic scripts read these
-- values and never hardcode their own. Change a number here, press Play,
-- and the whole game uses the new value.
--
-- Lives in ReplicatedStorage so both the server and the clients can read it
-- (for example the client UI shows the same round timer length).

local Config = {}

-- Participants -------------------------------------------------------------

Config.Participants = {
	-- Bots fill empty slots up to this many participants at each round start.
	TargetParticipants = 8,
	-- "Random": anyone can be the starting seeker.
	-- "PreferSeeker": the starting seeker is a human if any human is present.
	-- "PreferHider": the starting seeker is a bot if any bot is present.
	HumanRolePreference = "PreferSeeker", -- our test setting: a human is always the starting seeker
	-- "Spectate": a human joining mid-round watches until the next round.
	-- "JoinAsSeeker": a human joining mid-round becomes a seeker right away.
	MidRoundJoin = "Spectate",
	-- true = benchmark mode (stage 10): only bots play, humans watch from
	-- the lobby as spectators, and BenchmarkService measures every round
	-- (see Config.Benchmark).
	BotOnly = false,
	-- Friendly names for bots. A small tag in the UI marks them as bots.
	BotNames = {
		"Clover", "Biscuit", "Pickles", "Nugget", "Daisy", "Muffin",
		"Peanut", "Waffles", "Sprout", "Buttons", "Pumpkin", "Toffee",
	},
	-- Shown after a bot's name above its head (the scoreboard shows a badge).
	BotNameSuffix = " (bot)",
	-- Bots look like plain Roblox characters in random colors from these.
	BotLook = {
		SkinColors = {
			Color3.fromRGB(255, 220, 185), Color3.fromRGB(234, 184, 146),
			Color3.fromRGB(198, 140, 100), Color3.fromRGB(141, 95, 65),
		},
		ShirtColors = {
			Color3.fromRGB(200, 60, 60), Color3.fromRGB(60, 120, 200), Color3.fromRGB(70, 160, 80),
			Color3.fromRGB(240, 190, 50), Color3.fromRGB(150, 80, 180), Color3.fromRGB(240, 130, 40),
		},
		PantsColors = {
			Color3.fromRGB(40, 50, 80), Color3.fromRGB(90, 70, 50), Color3.fromRGB(60, 60, 60),
		},
	},
}

-- Lobby ----------------------------------------------------------------------

Config.Lobby = {
	-- Keep bots and teleported players this far from the deck edges.
	EdgeMarginStuds = 4,
}

-- Round timing (seconds) ---------------------------------------------------

Config.Round = {
	LobbyWaitSeconds = 15,
	MapVoteSeconds = 10,
	HidePhaseSeconds = 15, -- our choice (2026-11-08); the reference game uses about 30
	SeekPhaseSeconds = 240,
	RoundEndSeconds = 8,
	-- Rounds start even with zero humans (bot-only rounds are allowed).
	MinHumansToStart = 0,
	-- With only one map there is nothing to vote for: skip the vote phase.
	SkipVoteWithOneMap = true,
	-- Hiders appear within this distance of a hider spawn marker.
	SpawnSpreadStuds = 4,
}

-- Seeker -------------------------------------------------------------------

Config.Seeker = {
	MaxHealth = 100,
	-- Health lost when a seeker shoots an NPC animal by mistake.
	NpcHitPenalty = 25,
	-- At 0 health the seeker is stunned this long, then health refills.
	StunSeconds = 3,
	WalkSpeed = 16,
	-- Number of farmer color variants in ServerStorage/Characters.
	FarmerVariantCount = 4,
	-- Farmer models are named <prefix>1 .. <prefix>4 in ServerStorage/Characters.
	-- "FarmerMesh" = generated meshes (stage 11), "Farmer" = part-built placeholders.
	FarmerModelPrefix = "FarmerMesh",
	-- Blaster model in ServerStorage/Characters ("Blaster" = placeholder).
	BlasterModelName = "BlasterMesh",
	-- Name of the blaster inside a farmer's character (the client checks it).
	BlasterNameInCharacter = "Blaster",
	-- Seekers see a black screen while locked in the pen (Hide phase).
	BlackoutDuringHide = true,
}

-- Hider --------------------------------------------------------------------

Config.Hider = {
	-- Hider walk speed comes from AnimalCatalog (per species).
	-- How long a caught hider waits before respawning as a seeker.
	ConvertRespawnSeconds = 2,
}

-- Disguise (stage 6) ---------------------------------------------------------

Config.Disguise = {
	-- Hiders choose their animal during the Hide phase. true = they may
	-- also switch during Seek (the reference game does not allow that).
	AllowChangeDuringSeek = false,
	-- Minimum time between two disguise changes of one hider.
	ChangeCooldownSeconds = 1,
	-- Hiders who did not choose by the end of Hide get a random animal.
	AutoPickAtSeekStart = true,
	-- Camera distance for a disguised player = model height x this,
	-- kept between the min and max.
	CameraDistancePerStudHeight = 3,
	CameraDistanceMin = 7,
	CameraDistanceMax = 16,
	-- Camera distance for normal (not disguised) characters.
	DefaultCameraDistance = 12.5,
}

-- Abilities ----------------------------------------------------------------
-- One entry per ability module in ServerStorage/Abilities.

Config.Abilities = {
	Blaster = {
		RangeStuds = 30,
		CooldownSeconds = 0.75,
		-- Everyone within this distance hears the shot (animals flee).
		SoundRadiusStuds = 80,
		-- Players see moving animals a little late (network delay), so a
		-- shot that just misses still counts if an animal or hider is this
		-- close to the line of fire and nothing blocks the view.
		AimToleranceStuds = 1.5,
	},
	Taunt = {
		CooldownSeconds = 10,
		-- Seekers and bots can hear a taunt within this distance.
		HearingRadiusStuds = 60,
	},
}

-- Effects and sounds (client side) ------------------------------------------
-- Placeholder sounds that ship with Roblox Studio (rbxasset://). Our own
-- sound effects can replace them in stage 11.

Config.Effects = {
	GooColor = Color3.fromRGB(110, 230, 70),
	BeamSeconds = 0.15,
	BeamWidthStuds = 0.3,
	SplashSeconds = 0.5,
	-- Shot and hit: our own ElevenLabs sounds (assets/sounds, ids in assets/ASSET_IDS.md).
	ShotSound = "rbxassetid://91226853765066",
	ShotSoundSpeed = 1,
	HitSound = "rbxassetid://83670650779369",
	HitSoundSpeed = 1,
	CaughtSound = "rbxasset://sounds/ouch.ogg",
	HurtSound = "rbxasset://sounds/oof.ogg",
	SoundVolume = 0.7,
	-- Taunt: purple music-note sparkles.
	TauntColor = Color3.fromRGB(190, 120, 255),
	TauntParticles = 18,
	-- How far away a sound can still be heard (studs).
	SoundMaxDistance = 120,
}

-- Points (leaderstats) -----------------------------------------------------

Config.Score = {
	SurviveRound = 50,
	Taunt = 5,
	CatchHider = 25,
}

-- Herds of NPC animals -----------------------------------------------------
-- Herd size ranges and walk speeds per species are in AnimalCatalog.

Config.Herds = {
	-- Spawn NPC herds in every herd zone of the loaded map.
	SpawnHerds = true,
	-- Multiplies the herd sizes from AnimalCatalog (1 = as in the catalog).
	SizeScale = 1,
	-- An NPC animal flees when a seeker is this close (seen or heard).
	FleeRadiusStuds = 15,
	-- ... or when a shot is fired this close.
	FleeFromShotRadiusStuds = 40,
	-- Fleeing animals run at their normal WalkSpeed (the same speed a
	-- disguised player has), so fleeing with them is not a giveaway.
	FleeSeconds = 2,
	-- How far an NPC animal may stray from the center of its herd.
	FlockRadiusStuds = 12,
	-- 0 = wander anywhere in the zone, 1 = always walk towards the herd.
	FlockPull = 0.6,
	-- When at least this share of nearby herd mates is walking, a standing
	-- animal soon starts walking too (herds move in waves).
	FollowHerdShare = 0.7,
	-- How soon a standing animal follows its walking herd (random range).
	FollowHerdDelaySecondsMin = 0.3,
	FollowHerdDelaySecondsMax = 1.5,
	-- Close enough to the target to count as arrived.
	ArriveDistanceStuds = 1.5,
	-- Stay this far inside the herd zone edges.
	ZoneMarginStuds = 2,
}

-- Brains -------------------------------------------------------------------

Config.Brains = {
	-- Brains think this many times per second (spread across frames).
	TickRateHz = 5,
	-- Which brain module each kind of entity uses (names from BrainRegistry).
	HerdAnimal = "HerdAnimalBrain",
	BotHider = "BotHiderBrain",
	BotSeeker = "BotSeekerBrain",
	BotLobby = "BotWanderBrain",
	-- Settings of BotHiderBrain.
	Hider = {
		-- Chance to pick the species with the biggest herd on the map
		-- (otherwise a random species that has a herd).
		PickBiggestHerdChance = 0.7,
		-- Arrived at a path waypoint when this close.
		WaypointReachedStuds = 3,
		-- Give up on a path waypoint after this long and plan again.
		WaypointTimeoutSeconds = 4,
		-- How many different target spots to try when no path is found.
		PathAttempts = 3,
		-- Choosing a hiding spot: score = cover x CoverWeight
		--   + HerdWeight if the spot is next to our own herd
		--   - distance to the spot x DistanceWeight + a little randomness.
		CoverWeight = 0.6,
		HerdWeight = 1,
		DistanceWeight = 0.004,
		SpotRandomness = 0.3,
		-- A spot within TauntSafeDistanceStuds of a known farmer (or of the
		-- farmer we just ran from) loses up to this much score.
		FarmerAvoidWeight = 3,
		-- While blending in, stay within this distance of the chosen spot.
		AnchorRadiusStuds = 10,
		-- "Herd mates" for copying the rhythm: same species within this.
		NeighbourRadiusStuds = 20,
		-- Clearly spotted = a farmer this close and facing us (degrees).
		SpottedDistanceStuds = 18,
		SpottedFacingDegrees = 30,
		-- A shot this close (heard within ShotScareSeconds) also makes us run.
		ShotScareDistanceStuds = 15,
		ShotScareSeconds = 0.5,
		-- "Just stand in my own herd" counts as a spot with this much cover.
		HerdSpotCover = 0.5,
		FleeSeconds = 2.5,
		-- Taunt only when no farmer is this close, and only now and then.
		TauntSafeDistanceStuds = 35,
		TauntChancePerSecond = 0.06,
	},
	-- Settings of BotSeekerBrain.
	Seeker = {
		WaypointReachedStuds = 4,
		WaypointTimeoutSeconds = 6,
		PathAttempts = 2,
		-- Suspicion of a visible animal grows when it behaves oddly:
		--   no animal of its kind within StrayRadiusStuds (a loner)
		StrayRadiusStuds = 14,
		StrayPerSecond = 0.25,
		--   walking while (almost) all its neighbours stand still
		AgainstRhythmPerSecond = 0.4,
		-- "Almost all stand" = less than this share walks; "almost all walk"
		-- = more than MovingShareHigh walks.
		MovingShareLow = 0.3,
		MovingShareHigh = 0.7,
		--   standing while its neighbours walk (weaker sign)
		StillWhileHerdMovesPerSecond = 0.1,
		--   jumping (animals here never jump)
		JumpPerSecond = 1.5,
		--   a taunt heard right next to it
		TauntNearbyStuds = 12,
		TauntBonus = 0.5,
		-- Suspicion fades by this much per second.
		DecayPerSecond = 0.1,
		MaxSuspicion = 1.5,
		-- Walk until the target is this share of the blaster range away.
		ShootRangeFraction = 0.8,
		-- After shooting an NPC animal by mistake the bot gets more careful.
		ThresholdRaiseAfterMistake = 0.1,
		MaxThreshold = 0.95,
		-- Go and look where a taunt was heard.
		InvestigateTaunts = true,
	},
	-- Settings of BotWanderBrain (stand, stroll a bit, stand again).
	Wander = {
		IdleSecondsMin = 2,
		IdleSecondsMax = 7,
		WalkStepStuds = 14,
		EdgeMarginStuds = 4,
	},
}

-- Perception (what an entity may legitimately know) ------------------------

Config.Perception = {
	ViewRangeStuds = 80,
	ViewConeDegrees = 110,
	HearShotRadiusStuds = 80,
	HearFootstepsRadiusStuds = 15,
	-- A sound (shot, taunt) can be heard for this long after it happened.
	SoundMemorySeconds = 1.5,
	-- Something must move faster than this (studs/s) to make footsteps.
	FootstepsMinSpeed = 2,
}

-- Maps ---------------------------------------------------------------------

Config.Maps = {
	-- Map models in ServerStorage/Maps that can be voted for.
	Available = { "TestFarm" },
	-- Where the loaded map's center (ground level) is placed in the world.
	-- The lobby sits around the world origin, south of the map.
	MapOrigin = Vector3.new(0, 1, -160),
	-- How transparent markers are when Debug.ShowMapMarkers is on.
	MarkerDebugTransparency = 0.7,
}

-- Procedural animation (client side, stage 1) ------------------------------
-- Every model tagged "ProceduralRig" is animated by code: legs swing and the
-- body bobs while walking, animals graze or peck while standing still.

Config.Animation = {
	-- Rigs farther than this from the camera are not animated (saves work).
	MaxDistanceStuds = 200,
	-- Speed (studs/s) at which the walk cycle reaches full strength.
	WalkBlendFullSpeed = 6,
	-- How quickly the walk/idle mix follows the real speed (per second).
	BlendRate = 8,
	-- One full step cycle covers this many hip heights of distance.
	StrideLengthPerHipHeight = 2.5,
	-- Small animals would otherwise step impossibly fast.
	MaxStepCyclesPerSecond = 4,
	LegSwingDegrees = 30,
	-- Skinned animals (skeleton): the lower leg folds back this far while
	-- the leg swings forward, and the tail wags.
	KneeBendDegrees = 35,
	TailWagDegrees = 20,
	TailWagCyclesPerSecond = 1.5,
	ArmSwingDegrees = 25,
	-- A farmer holds the blaster up in front: the right arm is raised this
	-- far forward (90 = straight ahead) and only sways a little when walking.
	AimArmDegrees = 80,
	AimSwayDegrees = 4,
	BobHeightStuds = 0.15,
	HeadNodDegrees = 6,
	BreathHeightStuds = 0.03,
	BreathCyclesPerSecond = 0.4,
	-- One-mesh models (JointRole "Whole", stage 11 Tripo animals): the whole
	-- animal bounces and waddles while walking and tips forward to graze.
	WholeBody = {
		BounceStuds = 0.25,
		WaddleRollDegrees = 7,
		-- Share of the MotionStyle's head-down angle the whole body tips.
		GrazeTiltShare = 0.3,
	},
	-- Idle head motion per MotionStyle (a model attribute set on each rig).
	Styles = {
		-- Cows, pigs, sheep, goats: long slow grazing with chewing.
		Graze = {
			HeadDownDegrees = 45,
			DownSecondsMin = 2,
			DownSecondsMax = 5,
			UpSecondsMin = 1.5,
			UpSecondsMax = 4,
			ChewDegrees = 4,
			ChewCyclesPerSecond = 2.5,
			HeadTurnSpeed = 4,
		},
		-- Chickens, ducks: short quick pecks.
		Peck = {
			HeadDownDegrees = 55,
			DownSecondsMin = 0.12,
			DownSecondsMax = 0.25,
			UpSecondsMin = 0.4,
			UpSecondsMax = 2,
			ChewDegrees = 0,
			ChewCyclesPerSecond = 0,
			HeadTurnSpeed = 18,
		},
		-- Farmers: no grazing, only breathing and arm swing.
		Upright = {
			HeadDownDegrees = 0,
			DownSecondsMin = 0,
			DownSecondsMax = 0,
			UpSecondsMin = 1,
			UpSecondsMax = 1,
			ChewDegrees = 0,
			ChewCyclesPerSecond = 0,
			HeadTurnSpeed = 6,
		},
	},
}

-- Debug and test tools -----------------------------------------------------

Config.Debug = {
	-- Stage 1 test: show every animal and farmer on the baseplate, walking
	-- back and forth. Off since the test farm map exists (stage 2).
	ModelShowcase = false,
	-- Load this map as soon as the server starts. nil since stage 5: the
	-- round loop loads the voted map at each round start.
	AutoLoadMap = nil,
	-- Make the invisible map markers (herd zones, hiding spots, patrol
	-- areas, waypoints, spawns) visible with name tags. Off since stage 7:
	-- the tags would show a seeker where the good hiding spots are.
	ShowMapMarkers = false,
	-- Leave the map entrance open so we can walk in from the lobby.
	-- Off since stage 5 (rounds teleport everyone in and out).
	MapEntranceOpen = false,
	-- Stage 3 test: a farmer NPC (tagged "Seeker") walks all patrol
	-- waypoints so we can watch herds flee from it. Off since stage 5.
	PatrolFarmer = false,
	-- Write each NPC's brain state (Idle / Wander / Flee) above its head.
	ShowBrainState = false,
	-- Stage 4 test (until the round loop exists): fill bots when the server
	-- starts, and again every N seconds as if a new round started
	-- (0 = only once).
	FillBotsOnStart = true,
	RefillBotsEverySeconds = 0,
	-- Short phases for quick testing (seconds). Off = the real timings above.
	FastRounds = false,
	FastRoundTimes = {
		LobbyWaitSeconds = 5,
		MapVoteSeconds = 5,
		HidePhaseSeconds = 10,
		SeekPhaseSeconds = 30,
		RoundEndSeconds = 5,
	},
	ShowcaseOrigin = Vector3.new(-24, 0, -30),
	ShowcaseSpacingStuds = 9,
	ShowcaseWalkStuds = 12,
	ShowcaseIdleSeconds = 5,
}

-- Benchmark mode (stage 10) ------------------------------------------------
-- Turned on by Config.Participants.BotOnly = true. Bots play round after
-- round; after `Rounds` rounds a summary table is printed to Output.

Config.Benchmark = {
	Rounds = 20,
	-- Stop the round loop after the last round (false = start the next batch).
	StopWhenDone = true,
	-- Also print one line for every finished round.
	PrintEachRound = true,
	-- Shorter waits between rounds (nobody needs to read the lobby or the
	-- results). Hide and Seek keep their real lengths so the numbers match
	-- real play.
	LobbyWaitSeconds = 3,
	RoundEndSeconds = 2,
}

-- Bot difficulty -----------------------------------------------------------

Config.Difficulty = {
	-- Which preset below the bots use.
	Current = "Normal",
	Presets = {
		Easy = {
			ReactionSeconds = 1.2,
			AimErrorStuds = 3,
			SuspicionThreshold = 0.85,
			-- 0 = hider bots ignore the herd rhythm, 1 = perfect imitation.
			HerdImitation = 0.4,
		},
		Normal = {
			ReactionSeconds = 0.7,
			AimErrorStuds = 1.5,
			SuspicionThreshold = 0.7,
			HerdImitation = 0.7,
		},
		Hard = {
			ReactionSeconds = 0.35,
			AimErrorStuds = 0.5,
			SuspicionThreshold = 0.55,
			HerdImitation = 0.95,
		},
	},
}

return Config
