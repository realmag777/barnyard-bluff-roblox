# Uploaded assets (Barnyard Bluff)

Game: Barnyard Bluff, universe 10775398170, root place 134678848848853, owner user 10009139984, visibility PRIVATE.
Uploaded by Claude Code through the Studio MCP (Open Cloud Assets API, type Image) on 2026-11-08. All approved by moderation.
In the place they live in `ReplicatedStorage/Shared/AssetIds` and as MaterialVariants `BB_<Name>` in MaterialService.

| Name | Asset id | Source file (1024 px) | Original | MaterialVariant (base, studs per tile) | Used on |
|---|---|---|---|---|---|
| Grass | 82231827536438 | textures/grass.png | Seamless Clover Meadow with Daisies.png | BB_Grass (Grass, 16, organic) | farm ground |
| DirtPath | 85881999680946 | textures/dirt_path.png | Cartoon Dirt Ground with Grass and Pebbles.png | BB_DirtPath (Ground, 10, organic) | paths |
| Mud | 71112706725030 | textures/mud.png | Glossy Mud, Puddles, and Grass.png | BB_Mud (Mud, 12, organic) | pig mud patch |
| Straw | 92148543442884 | textures/straw.png | Layered Golden Straw Texture.png | BB_Straw (Fabric, 6, organic) | hay bales, haystacks, lobby bales |
| BarnPlanks | 134466906243471 | textures/barn_planks.png | Rustic Red Barn Wood Planks.png | BB_BarnPlanks (WoodPlanks, 8, regular) | barn walls and gables, coop roof |
| Cobblestone | 125679239917479 | textures/cobblestone.png | Mossy Cobblestone Path Texture.png | BB_Cobblestone (Cobblestone, 8, regular) | barn floor, seeker pen floor |
| PondWater | 80638734816711 | textures/pond_water.png | Sunlit Lily Pond Waters.png | BB_PondWater (Plastic, 18, organic) | pond (lily pad parts removed) |

## Animal icons (disguise menu), uploaded 2026-11-08, 512 px with transparency

Wired in `ReplicatedStorage/Shared/AnimalCatalog` (IconId per species).

| Species | Asset id | Source file | Original |
|---|---|---|---|
| Chicken | 122479718474173 | icons/animal_chicken.png | Cheerful Cartoon Chicken Head.png |
| Pig | 94082062275129 | icons/animal_pig.png | Happy Pink Pig Face Icon.png |
| Sheep | 101376483482608 | icons/animal_sheep.png | Cheerful Fluffy Sheep Icon.png |
| Cow | 96207090462942 | icons/animal_cow.png | Cute Holstein Cow Mascot.png |
| Goat | 93091453263833 | icons/animal_goat.png | Cheerful Glossy Goat Mascot.png |
| Duck | 94823195263976 | icons/animal_duck.png | Cheerful White Duck Mascot.png |

## Tripo models from our own pictures (stage 11 rework, 2026-11-08) — the good ones

Made with `tools/tripo.mjs` (Tripo API v3, key in `.env`), files in `assets/models/<species>/`.

| Species | Source picture | Tripo task | Roblox Model asset | Rig in the place | Credits |
|---|---|---|---|---|---|
| Pig | incoming/Cute Pink Pig Mascot Render.png | image_to_model 80357602-4b40-413a-a846-0c8529b61b42 (v3.1, standard texture, 15k faces) | 137208548617906 (GLB, one MeshPart + SurfaceAppearance); skinned 86925721756625 (FBX from tools/blender/rig_quadruped.py, 12 bones, head end auto-detected; 132972504461325 was the backwards one) | ServerStorage/Animals/PigTripo (MeshRigBuilder.BuildSkinned, legs walk); PigTripoWhole = bouncing one-mesh fallback | 30 |

Tried and not used: Tripo auto-rig of the pig (task f17ef207..., 25 credits, asset 75156729342260): only 3 legs got bones, and the FBX import put the colour map into NormalMap (blotchy). Studio `segment_mesh` on the pig tore holes at the seams.

## Generated 3D models (stage 11, 2026-11-08) — Roblox text-to-mesh, looked worse, replaced species by species

Made with Roblox Studio's built-in AI mesh generator (`generate_mesh` through the Studio MCP, prompts from ASSET_PROMPTS.md, explicit parts), published by Studio to our account.
Raw generations: `ServerStorage/Tools/GeneratedMeshes/Gen<Name>` (attribute `Prompt`); rigged versions built by `ServerStorage/Tools/MeshRigBuilder`:

| Rig in the place | Parts | Used through |
|---|---|---|
| ServerStorage/Animals/ChickenMesh, DuckMesh | body, head, 2 legs, 2 wings, tail | AnimalCatalog.ModelName |
| ServerStorage/Animals/PigMesh, SheepMesh, CowMesh, GoatMesh | body, head, 4 legs, tail | AnimalCatalog.ModelName |
| ServerStorage/Characters/FarmerMesh1..4 (straw hat + blue; cap + green; wide hat + brown; beanie + orange) | head, torso, 2 arms, 2 legs, hat | Config.Seeker.FarmerModelPrefix = "FarmerMesh" |
| ServerStorage/Characters/BlasterMesh (one mesh, Muzzle attachment, pivot at the handle) | body | Config.Seeker.BlasterModelName |

Known published model ids: sheep 101062312620479, FarmerMesh3 80051642432905, FarmerMesh4 90753998177092.
The part-built placeholders (Chicken ... Duck, Farmer1..4, Blaster) are still in the place; switch back by putting their names into the catalog / Config.

## Sounds (2026-11-08, ElevenLabs Sound Effects API, one pass, uploaded as Audio)

| Name | Asset id | File | Used for |
|---|---|---|---|
| BB Chicken Taunt | 106941895246516 | sounds/chicken_taunt.mp3 | AnimalCatalog.Chicken.TauntSoundId |
| BB Duck Taunt | 104577302342678 | sounds/duck_taunt.mp3 | AnimalCatalog.Duck.TauntSoundId |
| BB Goat Taunt | 115650877650818 | sounds/goat_taunt.mp3 | AnimalCatalog.Goat.TauntSoundId |
| BB Blaster Shot | 91226853765066 | sounds/blaster_shot.mp3 | Config.Effects.ShotSound |
| BB Goo Hit | 83670650779369 | sounds/goo_hit.mp3 | Config.Effects.HitSound |

## UI images

| Name | Asset id | Source file | Original |
|---|---|---|---|
| Crosshair | 111996872766095 | icons/crosshair.png (faint speckles removed) | Soft 3D White Crosshair Reticle.png |
| Logo | 89323683175785 | icons/logo.png (1024x512, fake checkerboard background cut out) | Barnyard Bluff Farm Logo.png |
| Heart | 81763604054899 | icons/hud_heart.png | Glossy Red Heart Icon.png |
| Hourglass | 129111202268229 | icons/hud_hourglass.png | Golden Hourglass Timer Emblem.png |
| HiderBadge | 78926654437719 | icons/role_hider.png | Curious Eyes in a Leafy Bush.png |
| SeekerBadge | 97457247371679 | icons/role_seeker.png | Straw Farmer Hat with Bullseye Target.png |
| Taunt | 113031401764188 | icons/hud_taunt.png | Glossy Purple Music Chat Bubble.png |
| Vote | 128445619778900 | icons/hud_vote.png | Map-Themed Ballot Box Icon.png |
