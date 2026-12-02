-- UiScaler (client helper, not a controller: it has no Start)
-- Our UI is laid out for a screen about 1100 pixels wide. In a smaller
-- window (for example the Studio viewport) everything is scaled down so
-- panels do not overlap; on bigger screens it stays at normal size.

local Workspace = game:GetService("Workspace")

local UiScaler = {}

local DESIGN_WIDTH = 1100
local MIN_SCALE = 0.55

local function currentScale()
	local camera = Workspace.CurrentCamera
	local width = camera and camera.ViewportSize.X or DESIGN_WIDTH
	return math.clamp(width / DESIGN_WIDTH, MIN_SCALE, 1)
end

-- Adds a UIScale to a ScreenGui and keeps it updated when the window resizes.
function UiScaler.Apply(screenGui)
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = currentScale()
	uiScale.Parent = screenGui
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			uiScale.Scale = currentScale()
		end)
	end
	return uiScale
end

return UiScaler
