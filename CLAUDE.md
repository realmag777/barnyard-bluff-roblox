# Barnyard Bluff — learning clone of Roblox "Animal Hide and Seek"

## Context
- Father and daughter learning Roblox development together. On 2026-11-08 the place was published once as a PRIVATE game (by us, File → Publish), only so that Studio MCP permissions and asset uploads work (they need a published game). Never make the game public, never change its access, visibility or settings, never publish place versions yourself — publishing is always our own action.
- Reference game: Roblox "Animal Hide and Seek". We copy it as closely as practical so it serves as a benchmark for our own version. Our own ideas (e.g. armed chickens) come only after the clone works.
- There are only two of us. The game must be fully playable with 2 humans + bots, 1 human + bots, and 0 humans (bot-only rounds). Real players may join or leave at any moment.

## Working rules for Claude Code
1. Use the Roblox Studio MCP tools. Studio must be open with this place loaded; if the MCP connection is missing, stop and tell us.
2. Work strictly one stage at a time (see "Stages"). At the end of each stage: stop, list exactly what we should test (Play dropdown: Test (F5), or Server & Clients with N clients (F7)). Before telling us where anything is in Studio, check the project skill `roblox-reference` (Studio UI changed in 2025-2026), and wait for our OK.
3. We are learning Luau. After each stage, explain in plain language what each new script does and why it lives where it lives.
4. Code comments in English. Clear names, small ModuleScripts, no clever one-liners.
5. Server-authoritative: the server decides roles, hits, conversions, timers, scores. Clients only send input requests through RemoteEvents, and the server validates them.
6. Every tunable number (timers, speeds, ranges, cooldowns, bot difficulty, herd sizes, participant counts) lives in ReplicatedStorage/Shared/Config. No magic numbers in logic.
7. Never delete or replace existing objects/scripts we made by hand without asking first.
8. Do not build anything marked "design only" until we explicitly approve it.
9. After each stage, update the "Progress" section at the bottom of this file.
10. Assets: we put images into `assets/incoming/`. You may upload them to Roblox yourself through the Studio MCP (`open_cloud_invoke`, Assets API, scopes `asset:read` / `asset:write`, files from the approved folder `assets/`) and wire the asset ids in (allowed 2026-11-08). Uploads are permanent assets on our account and go through moderation; upload only our own images. Publishing or opening the game to others stays forbidden.

## Core rules
- Flow: Lobby -> map vote -> role assignment -> Hide phase -> Seek phase -> round end + scores -> Lobby.
- Roles at round start: exactly 1 seeker, picked at random among all participants (humans and bots). Everyone else is a hider.
- Config.HumanRolePreference: "Random" (default), "PreferSeeker" (the starting seeker is always a human if any human is present), "PreferHider" (the starting seeker is always a bot if any bot is present).
- Hiders pick an animal disguise: chicken, pig, sheep, cow, goat, duck. Their character becomes that animal model. The map holds herds of NPC animals of the same species that wander and graze.
- Hide phase (30 s): the seeker is locked in a pen with the screen blacked out.
- Seek phase (4 min): seekers have a blaster (left mouse button, short range, cooldown).
- Conversion: a hider that gets shot is caught and immediately becomes a seeker. It respawns at the seeker spawn as a farmer with a blaster and hunts the remaining hiders. This works the same for humans and bots (a converted bot switches from its hider brain to its seeker brain).
- Mistakes: hitting an NPC animal costs that seeker health (our rule, tunable). At 0 health that seeker is stunned for a few seconds and its health refills (tunable); the round goes on.
- Taunt (T key): hider plays a funny animal sound with a small particle burst, earns points, has a cooldown. Reveals position by sound only.
- Win: seekers win when no hiders are left. Hiders win if at least one hider survives the timer.
- Points (leaderstats): survive round, taunt, catch a hider (points go to the seeker who shot). No shop yet.
- Joining and leaving:
  - A human who joins during a round waits as a spectator until the next round (Config.MidRoundJoin = "Spectate"; alternative "JoinAsSeeker" for later testing).
  - At each round start, bots fill the missing slots up to Config.TargetParticipants (default 8). When a human joins, one bot slot is freed at the next round start.
  - If the last seeker leaves mid-round, a random remaining hider becomes the seeker. If the last hider leaves, seekers win.
- Controls: WASD move, Space jump, LMB shoot (seeker), T taunt (hider), mouse camera.

## Architecture (must be in place from the start)

### Participants, not Players
- ParticipantService is the only place that knows about the Players service.
- A Participant = { Id, DisplayName, Kind = "Player" | "Bot", Character, Role = "Seeker" | "Hider" | "Spectator", Species, Alive, Health, Score, BrainName }.
- Real players and bots register the same way. Round, role, conversion, scoring, hit and UI logic only ever work with Participants.
- Bots get friendly generated names and look like normal participants in the scoreboard (with a small bot tag).

### Roles as data
- RoleService owns role changes: AssignStartingRoles(), Convert(participant, "Seeker"), MakeSpectator(participant).
- Every role change fires one signal (RoleChanged). Character swap, abilities, UI and brain swap all react to that signal, so conversion is one call and nothing else needs to know about it.

### One action API for humans and bots
- ActionService is the single entry point for anything a participant can do: MoveTo, Jump, ChooseDisguise, UseAbility(abilityName, params).
- Human input arrives via RemoteEvents and is routed into ActionService after validation.
- Bot brains call the same ActionService. A bot can do exactly what a human can and nothing more (same cooldowns, same ranges, same aim rules).

### Abilities
- AbilityService + one ModuleScript per ability (Blaster, Taunt for now). Each ability declares: who may use it (role/species), cooldown, server validation, effect.
- New ideas later (e.g. a chicken with an egg launcher) must be addable as a new ability module plus a Config entry, without touching round logic.

### Brains
- Every controlled entity has a Brain: herd NPC animals, bot hiders, bot seekers.
- Brain interface: Brain.new(entity, params), Brain:Tick(perception, dt) -> intent, Brain:OnEvent(event) for things like "I was converted", "shot missed", "heard taunt", Brain:Destroy().
- An intent is executed through ActionService. Brains never move parts or change state directly.
- PerceptionService builds what an entity may legitimately know: raycast line of sight within a view cone and range, hearing of taunts/shots/footsteps within a radius, own role, health, round phase and time left. No wallhacks, no reading hidden server state.
- BrainRegistry maps brain names to modules, so any entity's brain can be swapped through Config (per role, per bot, or per difficulty).
- Built-in brains (local, rule-based):
  - HerdAnimalBrain: wander inside its zone, graze/idle pauses, loose flocking with its herd, species-specific timing, short flee when a seeker or a shot is near.
  - BotHiderBrain: picks the species with the biggest herd on the map, picks a hiding spot by scoring (cover, distance from seekers, closeness to own herd), imitates nearby NPCs' rhythm (moves when they move, pauses when they pause), taunts only when no seeker is near, flees and re-hides when clearly spotted.
  - BotSeekerBrain: sweeps the map along waypoints, keeps a suspicion score per visible animal (moves against the herd rhythm, jumps, strays from its herd, taunt heard nearby), shoots only when suspicion passes a threshold and the target is in range, raises its threshold after a mistaken shot. Several bot seekers split the map between them instead of all chasing the same spot.
- Difficulty knobs in Config: reaction time, aim error, suspicion threshold, how well hiders imitate the herd.
- Brain ticks run at a fixed low rate (e.g. 5 Hz) and are spread across frames so 20+ entities stay cheap.

### AI agent brains (design only — do not build until we approve)
Goal: later, each bot can be an LLM agent (DeepSeek or Qwen through their HTTP APIs), built the way agent frameworks like Hermes or OpenClaw work: an agent loop with observations, tools, and memory.
Leave these hooks now so this drops in without rewriting anything:
- AgentBrain is just another Brain module registered in BrainRegistry. Switching a bot to it is a Config change.
- Two layers, because an LLM answers in seconds, not milliseconds:
  - Planner (LLM, every 3-10 s or on important events): receives a compact text/JSON observation and returns a high-level decision via tool calls.
  - Executor (local Luau, every tick): carries out the current plan using the same movement and aiming code as the rule-based brains. If the LLM is slow, fails or returns garbage, the executor keeps going and falls back to the rule-based brain.
- Tools the agent may call map one-to-one onto ActionService intents, for example: choose_disguise(species), go_to_spot(spot_id), follow_herd(herd_id), stay_still(seconds), taunt(), flee(), patrol_area(area_id), inspect(animal_id), shoot(animal_id). Spots, herds and areas have stable ids so the LLM never handles raw coordinates.
- Observation builder: turns PerceptionService output into a short structured summary (role, phase, time left, visible animals with ids and simple behaviour notes, heard sounds, own health, recent events). Keep it small to keep tokens cheap.
- Per-agent memory: a short rolling log of what happened this round plus an optional persona/strategy text per bot (e.g. "careful chicken", "aggressive farmer").
- LLMGateway module: one place that knows how to call a model (provider, model name, timeout, rate limit per agent, total budget per round). Never hardcode API keys in scripts. When we reach this stage, first report the options for keeping the key out of the place file and for calling the API from a Studio play session (HttpService enabled, Roblox Secrets, or a small local proxy) and which ones actually work locally.
- Logging: every planner call logs observation size, latency, chosen tool and outcome, so we can compare agent bots with rule-based bots in benchmark mode.

### Animals catalog
- AnimalCatalog (Shared) describes each species: model name, size, walk speed, herd size range, idle timings, sound ids, icon id.
- All animal models share one structure: Humanoid + HumanoidRootPart as PrimaryPart, so MoveTo/PathfindingService work the same for NPCs, bots and disguised players.
- Placeholder models are built from Parts first. Swapping in real meshes later must only change the model in ServerStorage/Animals and the catalog entry, nothing else.
- Seekers use a farmer model. Several farmer color variants exist so multiple seekers are easy to tell apart.

### Folder layout
- ServerScriptService/Server/Main (bootstrap only)
- ServerScriptService/Services/* (ParticipantService, RoundService, RoleService, ActionService, AbilityService, PerceptionService, BrainService, ScoreService, MapService)
- ServerStorage/Brains/* (HerdAnimalBrain, BotHiderBrain, BotSeekerBrain, later AgentBrain), ServerStorage/Agent/* (later: LLMGateway, ObservationBuilder, AgentTools, AgentMemory)
- ServerStorage/Abilities/*, ServerStorage/Animals/*, ServerStorage/Characters/* (farmer variants), ServerStorage/Maps/*
- ReplicatedStorage/Shared/* (Config, AnimalCatalog, Types), ReplicatedStorage/Remotes/*
- StarterPlayer/StarterPlayerScripts/Client/* (input, camera, UI controllers)
- StarterGui/* (UI)

## Stages
0. Setup check: confirm MCP works, create the folder layout, Config, AnimalCatalog skeleton, Types, Remotes. Nothing playable yet.
1. Placeholder models: six part-built animals with clearly different silhouettes and colors plus a part-built farmer with 4 color variants, consistent rig structure, simple procedural walk bob and idle "grazing" motion in code.
2. Test farm map: fenced fields, barn, haystacks, trees, bushes, pond, mud patch, lobby platform, seeker pen, seeker respawn point, named herd zones, named hiding spots, patrol areas (ids ready for brains and later for agents). Keep it small enough to test quickly.
3. Herds: spawn herds per zone from Config, HerdAnimalBrain running. Test: herds look alive and natural for 2 minutes.
4. Participants and bots: ParticipantService, bot fill to TargetParticipants, human join/leave handling, bots spawn as plain characters in the lobby.
5. Round loop and roles: lobby wait, map vote (one map now, system ready for more), RoleService with HumanRolePreference, Hide phase, Seek phase, end and scoring, back to lobby, mid-round join/leave rules. Must run with 2 humans + bots, 1 human + bots, and 0 humans.
6. Disguise: hider picks an animal (UI with six buttons), character becomes the animal model, camera adjusts to its size. Bots choose through their brain.
7. Seeker kit and conversion: pen + blackout during Hide phase, Blaster ability with server raycast, hit NPC -> health penalty and stun, hit hider -> conversion to seeker (respawn as farmer variant with blaster), hit effects and sounds.
8. Taunt ability, HUDs (timer and phase for all; hiders left, seekers count and own health for seekers; own score), end-of-round results screen.
9. Rule-based bot brains: PerceptionService, BotHiderBrain, BotSeekerBrain (incl. map splitting between several seekers), brain swap on conversion, difficulty knobs. A human should be able to play as starting seeker against bot hiders and as hider against bot seekers.
10. Benchmark mode: bot-only rounds (Config.BotOnly = true), run 20 rounds, print a summary table: seeker win rate, average time to first catch and to last catch, mistaken shots per round, taunts per round, how many hiders survived. This is our measuring stick for every later change.
11. Asset swap: we import meshes/textures/icons made from ASSET_PROMPTS.md; you replace placeholders through the catalog and wire icons into the UI.
12. Design only, then build after approval: AgentBrain (LLM agents via DeepSeek/Qwen), our own extensions such as armed chickens.

## Progress
- Stage 0 (2026-11-08) done, waiting for OK. MCP connected to Studio "Place1". Created:
  - Folders: ServerScriptService/Server, ServerScriptService/Services (empty), ServerStorage/{Brains, Abilities, Animals, Characters, Maps} (empty), ReplicatedStorage/Shared, ReplicatedStorage/Remotes, StarterPlayerScripts/Client. ServerStorage/Agent is not created yet (design only).
  - ReplicatedStorage/Shared/Config: all tunables (participants, round timers, seeker, abilities, score, herds, brains, perception, difficulty presets).
  - ReplicatedStorage/Shared/AnimalCatalog: 6 species with size, walk speed, herd size, idle/move timings; sound and icon ids empty.
  - ReplicatedStorage/Shared/Types: constant names (roles, kinds, phases, abilities, remotes) + Luau types (Participant, Intent, Perception, Brain, AbilityDefinition).
  - ReplicatedStorage/Remotes: RequestMapVote, RequestChooseDisguise, RequestUseAbility (client->server); RoundStateChanged, RoleChanged, AbilityFeedback, RoundResults (server->client).
  - ServerScriptService/Server/Main: setup checks, then loads every ModuleScript in Services and calls Init() then Start().
  - StarterPlayerScripts/Client/ClientMain: checks the client sees Shared and Remotes.
  - Verified with Play: server prints "6 species, 0 services, difficulty Normal", client prints "7/7 remotes visible".
- Stage 1 (2026-11-08) done, waiting for OK. Created:
  - ServerStorage/Animals: Chicken, Duck, Pig, Sheep, Goat, Cow; ServerStorage/Characters: Farmer1 (blue/red, straw hat), Farmer2 (green/yellow, cap), Farmer3 (brown/blue, wide straw hat with red band), Farmer4 (orange/white, beanie). All built from Parts.
  - Rig convention (every model): Model.PrimaryPart = HumanoidRootPart (invisible, the only collider and the only part with mass); Humanoid (R15 rig type, HipHeight = ground to root bottom, no name/health display, RequiresNeck off); Body attached to root by Motor6D "BodyJoint"; Head attached to Body by "NeckJoint"; legs attached to the root ("<Leg>Joint"), farmer arms to Body; decorations welded. Motor6D attributes JointRole (Body/Neck/Leg/Arm) and GaitPhase (0 / 0.5); model attributes Kind, Species or Variant, MotionStyle (Graze/Peck/Upright), RigVersion = 1; CollectionService tag "ProceduralRig". Real meshes later only need the same names/attributes.
  - ReplicatedStorage/Shared/ProceduralMotion: pure animation math (step cycle, body bob, breathing, grazing/pecking head). Numbers in Config.Animation.
  - StarterPlayerScripts/Client/RigAnimationController: animates every "ProceduralRig" on the client via Motor6D.Transform (PreSimulation). ClientMain now starts every controller module in the Client folder.
  - ServerScriptService/Services/ShowcaseService: debug stand (Config.Debug.ModelShowcase = true) that spawns every animal and farmer on the baseplate and walks them back and forth. Turn it off once the map exists.
  - AnimalCatalog.Size updated to the measured model sizes.
  - Verified with Play: models stand at the right height, walk at catalog speeds, legs swing ±30°, chickens peck; no errors in Output.
- Stage 2 (2026-11-08) done, waiting for OK. Created:
  - ServerStorage/Maps/TestFarm (160 x 160 studs, ~480 parts, MapId "test_farm"; pivot = ground-top center). Ground (grass, dirt paths, mud patch, pond with sand), Structures (Barn with hay bales and stalls, SeekerPen with roof and PenGate, ChickenCoop), Fences (perimeter with entrance arch, SheepField, CowField, PigPen — fields have gaps as gates), Nature (12 trees incl. orchard, 13 bushes, 3 haystacks, 3 rocks), Boundary (invisible 24-stud walls; EntranceBarrier in the gate gap).
  - Markers (invisible, ids as attributes): HerdZones 6 (cow_field, sheep_field, pig_mud, pond_shore, barnyard, goat_orchard; Species, HerdCount), HidingSpots 20 (Cover 0..1, NearZone), PatrolAreas 5 + Waypoints 19 (AreaId, Order), Spawns (SeekerPenSpawn, SeekerRespawn, HiderSpawn1..6). Checked: no marker stands inside a solid part.
  - Workspace/Lobby: permanent wooden deck with fence, sign, benches around the original SpawnLocation (Baseplate and SpawnLocation untouched). Opening on the north side towards the farm.
  - ServerScriptService/Services/MapService: LoadMap/UnloadMap (map placed at Config.Maps.MapOrigin = (0, 1, -160), named Workspace.CurrentMap), SetEntranceOpen, GetHerdZones, GetHidingSpots, GetPatrolAreas, GetSpawn, GetHiderSpawns, RandomPointInBox.
  - Config: Maps section; Debug.AutoLoadMap = "TestFarm", Debug.ShowMapMarkers = true (colored markers with id tags), Debug.MapEntranceOpen = true; Debug.ModelShowcase switched off.
  - Verified with Play: map loads, ground at y = 1, a character walks from the lobby through the entrance into the barn; no errors.
  - Note: calling require() on a service from the MCP execute_luau tool gives a separate copy of the module (empty state); inspect Workspace objects instead.
- Stage 3 (2026-11-08) done, waiting for OK. Created:
  - Brain pipeline: BrainService (ticks every entity at Config.Brains.TickRateHz, start offsets spread ticks over frames; perception -> brain:Tick -> ActionService; pcall per brain; model attribute BrainState; optional state tags via Config.Debug.ShowBrainState), PerceptionService (threats = models tagged "Seeker": seen via view cone + range + raycast, heard via footsteps radius; sounds via ReportSound with radius and memory time; herd mates by HerdId), ActionService (MoveTo / Stop / Jump with NaN/inf checks; ChooseDisguise and UseAbility come later).
  - ServerStorage/Brains/BrainRegistry (every ModuleScript in Brains is a brain, checked for new/Tick/OnEvent/Destroy) and HerdAnimalBrain (Idle / Wander / Flee; loose flocking towards the herd center, follows the herd when most mates walk, flees from seekers within 15 studs and shots within 40, never leaves its zone).
  - HerdService: on MapService.MapLoaded fills each herd zone (size from AnimalCatalog x Config.Herds.SizeScale) into Workspace/Herds, registers brains; removes them on MapUnloaded. MapService got MapLoaded / MapUnloaded signals (ReplicatedStorage/Shared/Signal).
  - ServerStorage/Modules/RigSpawner: shared "put a rig on the ground" helper (hip height, disabled tip-over states, server network ownership).
  - ShowcaseService rewritten as debug tools: ModelShowcase (off) and PatrolFarmer (Config.Debug.PatrolFarmer = true): a Farmer1 NPC tagged "Seeker" walks all patrol waypoints with PathfindingService.
  - Tuning: idle times in AnimalCatalog raised, cow walks shorter, Config.Herds.FollowHerdShare = 0.7 and FollowHerdDelaySeconds 0.3..1.5.
  - Verified with Play: 30-31 animals; over 60 s each herd walks 17-24 % of the time and grazes the rest, average 7 studs from the herd center, nobody leaves its zone or gets stuck; chickens flee within 0.5-1 s when the farmer comes close and calm down after ~2 s; no errors.
- Stage 4 (2026-11-08) done, waiting for OK. Created:
  - ServerScriptService/Services/ParticipantService — the only module that touches Players. Humans (id player_<UserId>) and bots (id bot_<n>, friendly name from Config.Participants.BotNames) share one participant shape; signals ParticipantAdded / ParticipantRemoving / ParticipantChanged; SetField keeps ReplicatedStorage/ParticipantsState (one Configuration per participant: DisplayName, Kind, Role, Species, Score, Alive) in sync for clients; FillBots() (newest bots leave first, guarded against running twice at once); GetAll / GetHumans / GetBots / GetById / GetByPlayer.
  - Bots: plain R15 characters from Players:CreateHumanoidModelFromDescriptionAsync in random colors (Config.Participants.BotLook), name "<Name> (bot)" over the head, Workspace/Bots, placed on the lobby deck, entity in BrainService with ServerStorage/Brains/BotLobbyBrain (strolls the deck; Config.Lobby). ServerStorage/Modules/BotAnimator plays the walk/idle animations read from the character's own Animate script on the server. RigSpawner got Place() for models that are created, not cloned.
  - StarterPlayerScripts/Client/ScoreboardController: our own participant list top right (name, BOT badge, role or "lobby", score); Roblox's player list is hidden because it cannot show bots. ClientMain now starts each controller in its own thread.
  - Until the round loop exists: Config.Debug.FillBotsOnStart / RefillBotsEverySeconds = 20 stand in for "round start".
  - ServerScriptService/Services/TestHarnessService (debug): runs only when a test is started by StudioTestService with { Scenario = ... } args and reports via EndTest. Scenario "Participants" (ExpectedHumans, KickOne).
  - Textures (2026-11-08, between stages 4 and 5, on our request): place published privately (universe 10775398170) so MCP asset uploads work; 7 textures from assets/incoming resized to 1024 px (assets/textures), uploaded as Image assets (ids in assets/ASSET_IDS.md and ReplicatedStorage/Shared/AssetIds), applied through MaterialVariants BB_<Name> in MaterialService to the TestFarm template (ground, paths, mud, pond, barn walls, hay, barn and pen floors, coop roof) and the lobby hay bales; textured parts are white so the texture shows its own colors; lily pad parts removed. Note: in a fresh session textures need a moment to stream in. After publishing, Ctrl+S = File → Save to Roblox (a cloud save with version history; it does not change what players see — that is Publish, Alt+P, which only we do). For the local git copy use File → Download a Copy and overwrite Place1.rbxl.
  - Verified: 0 humans (ExecuteRunModeAsync) -> 8 bots on the lobby deck; 1 human (Play) -> 8 bots at start, 7 after the next refill, bots stroll with walk animation; 2 humans (ExecuteMultiplayerTestAsync) -> 2 + 6, after one is kicked 1 + 6, after the next FillBots 1 + 7; no errors.
- Stage 5 (2026-11-08) done, waiting for OK. Created:
  - RoundService: endless loop Lobby -> MapVote (skipped while only one map, Config.Round.SkipVoteWithOneMap; bots vote at random; humans via RequestMapVote, checked: phase, string, known map; ties random) -> FillBots, LoadMap, entrance closed, pen gate closed, AssignStartingRoles -> Hide (seekers at SeekerPenSpawn, hiders spread around HiderSpawns) -> Seek (gate open, seeker bots roam the map) -> RoundEnd (winner: Hiders if any left, else Seekers; ForcedWinner on leaves; SurviveRound points to remaining hiders) -> everyone back to the lobby, roles cleared, map unloaded. pcall around each round; on error everyone returns to the lobby. Mirror ReplicatedStorage/RoundState (Phase, PhaseEndsAt server time, MapName, Winner, RoundNumber, VoteOptions, Votes_<map>) + RoundStateChanged remote. Seekers' characters get the "Seeker" tag (animals flee from them).
  - Join/leave mid-round: joiner -> Spectator (MidRoundJoin "Spectate") or seeker ("JoinAsSeeker"); last seeker leaves -> random hider becomes seeker; last hider leaves -> seekers win; a respawned human is put back by role.
  - RoleService (AssignStartingRoles with HumanRolePreference, Convert, MakeSpectator, ClearRole, GetByRole; one RoleChanged signal), ScoreService (AddPoints -> participant.Score + leaderstats/Points for humans).
  - ParticipantService: CharacterAdded signal, TeleportTo, SetBotBrain, SendToLobby. MapService: SetPenGateOpen, GetGroundPart, GetPenFloor.
  - ServerStorage/Brains/BotWanderBrain replaces BotLobbyBrain; until stage 9 Config.Brains.BotHider / BotSeeker also point to it (Config.Brains.Wander).
  - Client RoundStatusController: status line (phase, countdown, own role, winner) and map vote buttons — temporary until the stage 8 HUD.
  - Config: Round.SkipVoteWithOneMap, Round.SpawnSpreadStuds, Debug.FastRounds + FastRoundTimes; Debug.AutoLoadMap = nil, MapEntranceOpen = false, PatrolFarmer = false, RefillBotsEverySeconds = 0.
  - TestHarness scenario "Round" (args ExpectedHumans, Preference, KickSeeker, AddPlayer, RemoveHiders, SeekSeconds, LobbySeconds; captures RoundEnd and the following Lobby on the spot).
  - Fix after our play test: seeker bots stayed stuck in the pen during Seek (straight-line wander hits the pen walls); now at Seek start seeker bots are placed at SeekerRespawn outside the gate. Verified in Test mode: the seeker bot leaves the pen and walks the farm.
  - Verified: 0 humans (bot seeker in the closed pen, 7 hiders on the map, gate opens at Seek, Hiders win, +50 each, all 8 back on the lobby deck, map unloaded); 1 human with PreferHider (human is a hider on the map, +50); 2 humans with PreferSeeker (human seeker; kicked during Seek -> a bot hider becomes seeker); a player joining during Seek becomes Spectator and returns to the lobby with everyone; all hiders leaving -> Seekers win. Status line shows "Hide! 0:24 | you are a HIDER". Note: Output shows harmless "Asset content representation is being generated" warnings while Roblox processes the new textures.
- Stage 6 (2026-11-08) done, waiting for OK. Created:
  - Six animal icons uploaded (assets/icons, ids in assets/ASSET_IDS.md) and set as AnimalCatalog.IconId.
  - ActionService: RegisterHandler / ExecuteForParticipant; game actions are handled by the owning service, bots' game intents go through the same handler as humans.
  - ParticipantService: SwapCharacter (new model where the old stood, marked SwappedCharacter; humans: player.Character + network owner = player; bots: entity fields updated) and RestoreDefaultCharacter (humans LoadCharacter, bots a new plain character). Species is no longer replicated to all clients (would reveal hiders).
  - DisguiseService: ChooseDisguise handler (checks: hider, phase Hide or Seek if Config.Disguise.AllowChangeDuringSeek, valid species, cooldown) from the RequestChooseDisguise remote or bot intents; EnsureAllHidersDisguised at Seek start (random animal for those who did not choose); back to normal look when no longer a hider; re-disguise after a respawn.
  - BotHiderBrain (stage 6 version): picks the biggest herd's species (Config.Brains.Hider.PickBiggestHerdChance, else random present species), walks to that herd zone with ServerStorage/Modules/PathPlanner (path width from body width, max radius 2; up to 3 target spots), then grazes with the species' rhythm. RoundService passes herd zones and sizes and now waits for HerdService:WaitUntilReady before assigning roles.
  - Client: DisguiseController (six icon buttons, keys 1-6, current choice highlighted, shown to hiders during Hide; camera distance from model height, Config.Disguise), UiScaler (all our UI scales down in small windows; the Studio viewport here is about 588 x 405).
  - Verified in Test mode: menu shows during Hide; clicking Pig and pressing 3 turned the player into a pig / sheep (walk speed from the catalog, player owns the model); all 6 hider bots reached their herd zones; a human who does not choose gets a random animal at Seek; after the round everyone is back to normal in the lobby. Found and fixed during testing: path width used body length (cows could not pass gates), bots picked species before herds existed, overlapping UI in the small viewport.
- Stage 7 (2026-11-08) done, waiting for OK. Created:
  - SeekerService: role -> Seeker swaps the character to Farmer1..4 in turn (n-th seeker gets variant n) with ServerStorage/Characters/Blaster (part-built toy blaster, Muzzle attachment) welded to the right hand; Health (replicated) -25 per NPC hit (Config.Seeker.NpcHitPenalty), at 0 stunned for StunSeconds (WalkSpeed 0, no shooting), then healed; CatchHider: hider freezes (Caught), shooter +CatchHider points, after Config.Hider.ConvertRespawnSeconds RoleService:Convert -> farmer at SeekerRespawn (RoundService.onRoleChanged places converted hiders). Back to normal look when no longer a seeker. Caught hiders do not count as survivors.
  - AbilityService (abilities = ModuleScripts in ServerStorage/Abilities with Name, AllowedRoles, AllowedPhases, CooldownSeconds, Validate, Execute; shared checks: role, phase, stunned/caught, cooldown; context with Participants, Perception, Seekers, SendFeedback) + ServerStorage/Abilities/Blaster: client sends only the aim point; the server rays from the seeker's head (RangeStuds), NPC -> penalty, hider -> catch; if the exact ray misses, a Spherecast with AimToleranceStuds against animals/participants plus a line-of-sight ray (makes up for network delay on moving animals); every shot is reported as a sound (animals flee); AbilityFeedback to all clients.
  - Client: BlasterController (crosshair image instead of the mouse pointer while armed, LMB fires), EffectsController (goo beam from the blaster muzzle, splash, confetti when a hider is caught, placeholder rbxasset sounds from Config.Effects), PenBlackoutController (black screen for seekers during Hide; status line stays on top), HP / STUNNED in the status line. Crosshair image uploaded (assets/ASSET_IDS.md).
  - Fixes found by playing: after a server-side character swap Roblox's camera kept following the deleted old model (DisguiseController now sets CameraSubject on every CharacterAdded — this also affected stage 6 disguises); player.CharacterAdded arrives deferred, so SwapCharacter now sets participant.Character immediately (the human seeker had stayed in the lobby instead of the pen); bots' swaps fire ParticipantService.CharacterAdded too (Seeker tag moves to the farmer).
  - Config: Seeker.BlackoutDuringHide, Abilities.Blaster.SoundRadiusStuds / AimToleranceStuds, Effects section; Debug.ShowMapMarkers = false (tags would reveal hiding spots).
  - Verified by playing as the seeker (Test mode): farmer with blaster in the closed pen, black screen during Hide; real mouse click shot; 4 hits on a cow -> HP 75/50/25/0 -> stunned, no shooting while stunned, healed after 3 s; shooting a moving hider bot -> caught, +25, 2 s later it is Farmer2 with a blaster at the pen gate, tagged Seeker; full round test still passes; no errors.
- Stage 8 (2026-11-08) done, waiting for OK. Created:
  - Taunt ability (ServerStorage/Abilities/Taunt): hiders, Seek phase, T key or HUD button, cooldown Config.Abilities.Taunt; plays the species' sound (AnimalCatalog.TauntSoundId / TauntSoundSpeed) with purple music-note particles, +Config.Score.Taunt points, reported to PerceptionService as a "Taunt" sound (HearingRadiusStuds); clients are told only where and which sound, not who. Sounds: Pro Sound Effects library (licensed, free on Roblox): pig 9117352464, sheep 9119066036, cow 9113626093 (bull bellow), goat = sheep pitched up; chicken and duck = sheep pitched high as PLACEHOLDERS until we provide real cluck/quack sounds.
  - Round stats: participant RoundPoints / RoundCatches / RoundTaunts (replicated, reset at round start); RoundState HidersLeft / SeekerCount (updated every phase tick); results (winner, rows sorted by round points) as RoundState.Results JSON + RoundResults remote.
  - Client HudController (replaces the temporary RoundStatusController): hourglass + phase + countdown, role badge and line ("You are a pig - blend in!"), logo in the lobby, hiders left / farmers counts, points (total and this round), seeker health bar with heart and STUNNED, hider taunt button with cooldown shade, map vote panel. ResultsController: end-of-round screen with logo, headline, per-player role (farmer / animal / animal (safe)), caught or taunts, round points; own row highlighted.
  - Uploaded HUD images: logo (fake checkerboard background removed by flood fill + 4 enclosed pockets), heart, hourglass, hider badge, seeker badge, taunt bubble, vote ballot (ids in assets/ASSET_IDS.md and AssetIds.UI).
  - Verified by playing both roles (Test mode): as farmer - HUD during the blackout and Seek, catching a bot updates "Hiders left 7 -> 6, Farmers 1 -> 2" and "Points 25 (+25)", results screen shows "1 caught +25"; as a pig - T taunts once (+5, second press blocked by cooldown, shade visible), results "animal (safe) 1 taunt +55". No errors. Config.Participants.HumanRolePreference is "PreferSeeker" (our test setting).
- Stage 9 (2026-11-08) done, waiting for OK. Created:
  - PerceptionService.Build also returns Role, Stunned, Phase, TimeLeft (public RoundState), a farmer's LookVector when seen, and for bots VisibleAnimals: every model tagged "Animal" (NPC animals and disguised hiders alike) in view range + cone + line of sight, with only what anyone could see (species look, walking, jumping). HerdService and DisguiseService add the "Animal" tag.
  - ServerStorage/Modules/PathFollower (shared path walking for bots: Go / Step -> intent / Cancel / IsBusy, retries, ignores stale path answers) and SeekerTeam (several bot seekers split the patrol areas: each claims the area with the fewest claims, nearest on ties; released on Destroy).
  - BotSeekerBrain: Patrol (own area's waypoints) -> suspicion per visible animal (loner away from its kind, walking against the herd rhythm, standing while the herd walks, jumping, taunt heard next to it; fades over time) -> Investigate (walks to heard taunts) -> Hunt (approach to ShootRangeFraction x blaster range, wait ReactionSeconds, shoot with AimErrorStuds) -> Waiting / Stunned. A mistaken shot raises its threshold (ThresholdRaiseAfterMistake, up to MaxThreshold); AbilityService sends every shooter a "ShotResult" brain event.
  - BotHiderBrain rewritten: Choose (species) -> Travel (PathFollower to the best spot: cover, next to own herd, distance, away from known farmers) -> Blend (copies nearby same-species animals' walk/stand waves with difficulty HerdImitation, else own species timing; taunts now and then only when no farmer is within TauntSafeDistanceStuds) -> Flee when clearly spotted (a seen farmer within SpottedDistanceStuds facing it) or a shot close by, then re-hides away from where the farmer was (FarmerAvoidWeight).
  - Brain swap on conversion works through RoleChanged (a caught bot hider becomes a BotSeekerBrain farmer). RoundService passes hider params (herd zones and sizes, hiding spots, map box, difficulty) and seeker params (patrol areas with waypoints, difficulty).
  - SeekerService signals HiderCaught / MistakeMade. TestHarness scenario "BotRound" (HideSeconds, SeekSeconds, Preference): catches with times, mistaken shots, taunts, brain-state samples.
  - Config: Brains.Hider and Brains.Seeker sections (all knobs above), Difficulty presets used by both brains; Round.HidePhaseSeconds = 15 (our request, was 30).
  - Verified: bot-only round 150 s (Normal): 3 catches (16 s, 60 s, 83 s; one by a converted bot), 11 mistaken shots, 1 stun, 17 taunts, Hiders win; human hider who stands still was caught by a converted bot seeker at 66 s; human farmer standing in front of a hider bot -> it flees and re-hides 36-60 studs away; no errors in Output. Tuning numbers (mistakes, taunt rate) is stage 10's job.
- Stage 10 (2026-11-08) done, waiting for OK. Created:
  - Benchmark mode = Config.Participants.BotOnly = true: FillBots keeps TargetParticipants bots, only bots play (RoundService.roundParticipants; humans become Spectators in the lobby), short waits between rounds (Config.Benchmark.LobbyWaitSeconds / RoundEndSeconds), real Hide and Seek lengths.
  - ServerScriptService/Services/BenchmarkService: only watches. Per round: winner, first and last catch (seconds after Seek start, from SeekerService.HiderCaught), mistaken shots (SeekerService.MistakeMade), taunts (participants' RoundTaunts), hiders at start and surviving (RoundState.HidersLeft). Prints a line per round (Benchmark.PrintEachRound) and after Benchmark.Rounds (20) the summary table: seeker win rate, avg time to first / last catch, mistaken shots per round, taunts per round, hiders survived; also kept in ServerStorage/BenchmarkReport. Benchmark.StopWhenDone stops the loop (RoundService:StopAfterThisRound, phase Lobby).
  - TestHarness scenario "Benchmark" (Rounds, HideSeconds, SeekSeconds) for a quick machinery check.
  - benchmarks/RESULTS.md: how to run, where to record results (date, git tag, what changed).
  - Verified: 3-round check with seek shortened to 60 s: 8 bots played, the human was a spectator, per-round lines and the summary printed, loop stopped after round 3; no errors. Config.Participants.BotOnly is back to false.
  - Baseline (20 rounds, Normal, real timings, tag stage10, in benchmarks/RESULTS.md): seeker win rate 30 %, first catch avg 28 s, last catch avg 153 s, 7.4 mistaken shots and 27.6 taunts per round, 2.2 of 7 hiders survive; no errors.
- Stage 11 (2026-11-08) done, waiting for OK. assets/incoming had only images (all icons and textures were already wired in stages 6-8), no 3D models, so:
  - 11 meshes generated with Roblox Studio's AI mesh generator (Studio MCP generate_mesh, prompts from ASSET_PROMPTS.md, explicit named parts): 6 animals, 4 farmers, the blaster. Raw results in ServerStorage/Tools/GeneratedMeshes.
  - ServerStorage/Tools/MeshRigBuilder (Studio tool, not run by the game): turns a generated model to face -Z, scales it to the placeholder's height, puts it on y = 0 and rigs it by our convention (HumanoidRootPart = body box, not lower than 60 % of the leg height; Body/Neck/Leg/Arm Motor6Ds with JointRole and GaitPhase by real leg position; tail, wings, hat welded; invisible ArmRightHand for the blaster; attributes, Humanoid and ProceduralRig tag copied from the placeholder). Results: ServerStorage/Animals/<Species>Mesh, ServerStorage/Characters/FarmerMesh1..4, BlasterMesh (Muzzle attachment, pivot at the handle).
  - Wiring: AnimalCatalog ModelName = "<Species>Mesh" and Size = new measured sizes; Config.Seeker.FarmerModelPrefix = "FarmerMesh", BlasterModelName = "BlasterMesh" (SeekerService, ShowcaseService read them). Placeholders stay in the place: switching back = old names in the catalog / Config. HerdService now gives brains the species name instead of the model name.
  - Verified: model showcase (temporary) - all meshes walk and graze with the procedural animation; Play as farmer - FarmerMesh1 in the pen with BlasterMesh in the right hand (funnel forward, goo comes from the muzzle), sheep herds made of meshes, hider bots disguised as meshes; bot round 120 s - 2 catches incl. the human pig, so shots hit mesh models; no errors. Output shows many harmless "Asset content representation is being generated" lines until Roblox has processed the new meshes.
  - Not used (yet): turnaround sheets and single-view renders (they were references), icon sheets 2-5 (duplicates of the wired icons), egg launcher (our later idea), real chicken/duck sounds still missing.
  - Rework after our review (2026-11-08): the Roblox text-to-mesh animals looked worse than the placeholders. Now image-to-3D from OUR pictures through the Tripo API (tools/tripo.mjs, key in .env, git-ignored): pig first - Tripo model (30 credits) uploaded as a Roblox Model, rigged by MeshRigBuilder.BuildSingleMesh as ServerStorage/Animals/PigTripo (one mesh on a Motor6D with the new JointRole "Whole": ProceduralMotion bounces and waddles it while walking and tips it forward to graze; Config.Animation.WholeBody). AnimalCatalog.Pig.ModelName = "PigTripo". Verified in Play: the pig pen is full of the new pigs, a human disguised as a pig gets it too, walking pigs roll ~7°, bounce 0.25, graze tilt ~13°; no errors. Other species still use the "<Species>Mesh" models until we do them the same way (Tripo balance after the pig: 175 credits).
  - Sounds: ElevenLabs (one pass) chicken/duck/goat taunts, blaster shot, goo hit, uploaded as Audio and wired (AnimalCatalog TauntSoundId, Config.Effects.ShotSound/HitSound).
