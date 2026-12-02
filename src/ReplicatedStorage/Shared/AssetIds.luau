-- AssetIds
-- Every image we uploaded to Roblox, in one place. The source files are in
-- the project folder assets/ (originals in assets/incoming, the uploaded
-- 1024 px versions in assets/textures). Code uses these names, never raw
-- numbers.
--
-- Textures are used through MaterialVariants in MaterialService (one per
-- texture, named "BB_<Name>"), so they tile correctly on any part shape.

local AssetIds = {}

AssetIds.Textures = {
	Grass = "rbxassetid://82231827536438", -- grass with clover and daisies
	DirtPath = "rbxassetid://85881999680946", -- dirt with pebbles
	Mud = "rbxassetid://71112706725030", -- mud with puddles
	Straw = "rbxassetid://92148543442884", -- golden straw (hay bales, haystacks)
	BarnPlanks = "rbxassetid://134466906243471", -- red barn wood planks
	Cobblestone = "rbxassetid://125679239917479", -- mossy cobblestone floors
	PondWater = "rbxassetid://80638734816711", -- pond water with lily pads
}

AssetIds.UI = {
	Crosshair = "rbxassetid://111996872766095", -- seeker aiming reticle
	Logo = "rbxassetid://89323683175785", -- game logo (lobby, results)
	Heart = "rbxassetid://81763604054899", -- seeker health
	Hourglass = "rbxassetid://129111202268229", -- round timer
	HiderBadge = "rbxassetid://78926654437719", -- eyes in a bush
	SeekerBadge = "rbxassetid://97457247371679", -- straw hat with a target
	Taunt = "rbxassetid://113031401764188", -- speech bubble with a note
	Vote = "rbxassetid://128445619778900", -- ballot box with a map pin
}

-- Animal icons for the disguise menu live in AnimalCatalog (IconId per
-- species), so everything about a species stays in one place.

return AssetIds
