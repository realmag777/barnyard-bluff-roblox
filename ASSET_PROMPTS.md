# Asset prompts for ChatGPT (image generation)

## How these images get into the game
- ChatGPT produces 2D images, not 3D models. Three uses:
  1. Animal and character sheets: reference for Claude Code when it builds Part-based models, and input for an image-to-3D service (Meshy, Tripo or similar: export GLB/FBX, low-poly, under ~10k triangles). Import the result with Studio's 3D Importer into ServerStorage/Animals, then tell Claude Code "replace placeholder <species> with model <name>" (stage 11).
  2. Seamless textures: import via Asset Manager, Claude Code applies them to map surfaces.
  3. UI icons: import via Asset Manager, Claude Code wires the asset ids into the UI and AnimalCatalog.
- We drop finished images into `assets/incoming/` (any clear file names). Claude Code uploads them to Roblox itself through the Studio MCP and wires the resulting asset ids in (allowed by us on 2026-11-08). We do not upload by hand.
- Generate each image in a separate request, always starting with the same style block so everything matches.

## Style block (paste at the start of every prompt)
```
Stylized low-poly cartoon 3D game asset for a kid-friendly Roblox farm game. Chunky simple shapes, slightly oversized head, big friendly eyes, flat colors with soft gradients, smooth shading, no outlines, no text, no logos, no watermark. Clean studio lighting, pure white background, no shadow on the ground.
```

## 1. Animal turnaround sheets (one image per animal)
Template:
```
[STYLE BLOCK]
Character turnaround sheet of a {ANIMAL}, four views in one row at the same scale and the same height line: front, left side, back, three-quarter front. Neutral standing pose on all four legs (two legs for birds), legs straight, mouth closed, looking forward. Even spacing, nothing overlapping. {DETAILS}
```
Then, for image-to-3D, a single clean view:
```
[STYLE BLOCK]
Single three-quarter front view of the same {ANIMAL}, full body, centered, neutral standing pose, nothing cropped. {DETAILS}
```
{ANIMAL} / {DETAILS}:
- chicken: white chicken with a red comb and wattle, yellow beak and legs, round body, small wings folded, short tail feathers.
- pig: pink pig with a round body, flat snout with two nostrils, small floppy ears, short legs, curly tail.
- sheep: fluffy cream-white wool body like a cloud, dark grey face and legs, small ears sticking sideways.
- cow: black-and-white spotted dairy cow, pink muzzle, short curved horns, small udder, tail with a tuft.
- goat: light brown goat with a white belly, small backward horns, little beard, short upright tail.
- duck: white duck with an orange flat bill and orange webbed feet, plump body, short neck, small tail.

## 2. Seeker character (farmer)
Caught hiders turn into seekers, so several farmers run around at once. Make one base farmer, then color variants so they are easy to tell apart.

Base:
```
[STYLE BLOCK]
Character turnaround sheet of a cheerful cartoon farmer (the hunter in a hide-and-seek game): straw hat, blue denim overalls, red checkered shirt, brown boots, rosy cheeks. Four views in one row at the same scale: front, left side, back, three-quarter front. A-pose, arms slightly away from the body, empty hands.
```
Variants (same prompt, replace the clothing line, keep everything else identical):
- green overalls, yellow checkered shirt, brown cap instead of straw hat
- brown overalls, blue checkered shirt, wide straw hat with a red band
- purple overalls, white shirt with green patches, rubber boots in yellow
- orange overalls, black-and-white checkered shirt, small grey beanie

## 3. Items
Seeker blaster:
```
[STYLE BLOCK]
Cartoon toy blaster for a kid-friendly farm game: chunky wooden body, brass funnel muzzle, a small glass tank of glowing green goo on top, rounded shapes, clearly a toy. Side view and three-quarter view in one image, same scale.
```
For later (our extension, armed chickens):
```
[STYLE BLOCK]
Cartoon egg launcher sized for a chicken to carry on its back: small wooden tube with a red band, a basket of eggs as ammo, leather straps, rounded toy-like shapes. Side view and three-quarter view in one image, same scale.
```

## 4. Seamless textures (one per request, 1024x1024)
Template:
```
Seamless tileable texture, top-down flat view, stylized hand-painted cartoon look matching a kid-friendly low-poly farm game, soft colors, no lighting gradient, no shadows, no objects, edges tile perfectly. Surface: {SURFACE}
```
{SURFACE}:
- short green farm grass with a few tiny clover leaves
- packed brown dirt path with small pebbles
- golden hay strands
- red barn wood planks, vertical, with light grain
- dark wet mud with a few puddles
- light grey cobblestone
- calm blue pond water

## 5. UI icons (one per request, 512x512)
Template:
```
Game UI icon for a kid-friendly cartoon farm game, centered, round badge shape with a thick soft border, bold readable shape at small size, flat colors with a light gradient, transparent background, no text. Subject: {SUBJECT}
```
{SUBJECT}:
- head of a white chicken with a red comb (same for: pink pig, fluffy sheep, black-and-white cow, light brown goat, white duck — one icon each)
- straw hat with a target crosshair behind it (seeker role badge)
- a leaf bush with two curious eyes peeking out (hider role badge)
- a speech bubble with a musical note (taunt button)
- a red heart (seeker health)
- an hourglass (round timer)
- a ballot box with a map pin (map vote)

Crosshair (separate request):
```
Simple game crosshair, thin white ring with a small dot in the center and four short gaps, soft dark outline for readability on any background, transparent background, 256x256, no text.
```

## 6. Game logo (lobby)
```
Game logo for a kid-friendly Roblox hide-and-seek game called "Barnyard Bluff": chunky playful wooden-sign lettering, a chicken peeking from behind the letters, a few hay strands, transparent background, wide horizontal layout.
```
