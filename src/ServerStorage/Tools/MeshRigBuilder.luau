-- MeshRigBuilder (Studio tool, stage 11 - not used while the game runs)
-- Turns a generated mesh model (Roblox "generate mesh" with named parts
-- such as "body", "head", "front left leg") into a rig that follows our
-- rig convention, so nothing else in the game has to change:
--   - HumanoidRootPart (invisible, the only collider) = PrimaryPart
--   - Humanoid copied from the placeholder model (HipHeight recomputed)
--   - Body on the root (Motor6D "BodyJoint", JointRole Body)
--   - Head on the Body ("NeckJoint", JointRole Neck)
--   - legs on the root ("<Leg>Joint", JointRole Leg, GaitPhase 0 / 0.5)
--   - farmer arms on the Body (JointRole Arm) and an invisible
--     ArmRightHand where the blaster goes
--   - everything else (tail, wings, hat) welded to Body or Head
--   - attributes and the "ProceduralRig" tag copied from the placeholder
-- The model is turned to face -Z, scaled to the placeholder's height and
-- stands with its feet on y = 0.
--
-- How to use (Studio command bar, Edit mode):
--   local Builder = require(game.ServerStorage.Tools.MeshRigBuilder)
--   Builder.BuildAnimal(workspace["<generated model>"], game.ServerStorage.Animals.Pig, "PigMesh")
--   Builder.BuildFarmer(workspace["<generated model>"], game.ServerStorage.Characters.Farmer1, "FarmerMesh1")
-- The result is put next to the placeholder (same folder).

local MeshRigBuilder = {}

-- How far down the head (share of its height) the neck pivot sits.
local NECK_HEIGHT_SHARE = 0.2
-- How far into the head (share of its depth) from the back the neck pivot sits.
local NECK_DEPTH_SHARE = 0.15
-- Shoulder pivot: this share of the arm's height below its top.
local SHOULDER_SHARE = 0.1
local HAND_SIZE = 0.4
-- The collider (root) never reaches lower than this share of the leg
-- height, even if the body mesh does (a woolly sheep): a Humanoid needs
-- some hip height to walk instead of dragging on the ground.
local MIN_HIP_SHARE_OF_LEGS = 0.6

-- "[\"front left leg\"_geom" -> "front left leg"
local function cleanName(name)
	local clean = string.lower(name)
	clean = string.gsub(clean, "_geom", "")
	clean = string.gsub(clean, "[%[%]\"\\]", "")
	return (string.gsub(clean, "^%s*(.-)%s*$", "%1"))
end

-- All mesh parts of the generated model, by their clean name.
local function collectParts(source)
	local parts = {}
	for _, descendant in ipairs(source:GetDescendants()) do
		if descendant:IsA("BasePart") then
			parts[cleanName(descendant.Name)] = descendant
		end
	end
	return parts
end

local function findPart(parts, ...)
	for _, wanted in ipairs({ ... }) do
		for name, part in pairs(parts) do
			if string.find(name, wanted, 1, true) then
				return part, name
			end
		end
	end
	return nil
end

-- World-space box of one part: min and max corner.
local function partBox(part)
	local half = part.Size / 2
	local minCorner = Vector3.new(math.huge, math.huge, math.huge)
	local maxCorner = -minCorner
	for _, x in ipairs({ -1, 1 }) do
		for _, y in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				local corner = part.CFrame:PointToWorldSpace(half * Vector3.new(x, y, z))
				minCorner = minCorner:Min(corner)
				maxCorner = maxCorner:Max(corner)
			end
		end
	end
	return minCorner, maxCorner
end

local function boxCenter(part)
	local minCorner, maxCorner = partBox(part)
	return (minCorner + maxCorner) / 2
end

local function flat(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

-- Copies the generated parts into a fresh model, turned so `forward`
-- points to -Z, scaled to `targetHeight`, feet on y = 0, centred on x/z = 0.
-- keepChildren = true keeps everything inside the parts (a skeleton's Bones).
local function prepareModel(parts, forward, targetHeight, name, keepChildren)
	local model = Instance.new("Model")
	model.Name = name
	local copies = {}
	for partName, part in pairs(parts) do
		local copy = part:Clone()
		if not keepChildren then
			copy:ClearAllChildren()
			for _, child in ipairs(part:GetChildren()) do
				-- keep looks (SurfaceAppearance, textures), drop welds and scripts
				if child:IsA("SurfaceAppearance") or child:IsA("Decal") or child:IsA("Texture") then
					child:Clone().Parent = copy
				end
			end
		end
		copy.Anchored = true
		copy.Parent = model
		copies[partName] = copy
	end

	-- Turn to face -Z: a CFrame.Angles(0, a, 0) looks along (-sin a, 0, -cos a).
	local unitForward = flat(forward).Unit
	local currentYaw = math.atan2(-unitForward.X, -unitForward.Z)
	local boxCFrame = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(boxCFrame.Position)
	model:PivotTo(CFrame.new(boxCFrame.Position) * CFrame.Angles(0, -currentYaw, 0))

	-- Same height as the placeholder.
	local size = model:GetExtentsSize()
	model:ScaleTo(targetHeight / size.Y)

	-- Feet on the ground, centred.
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local bottomCenter = boundsCFrame.Position - Vector3.new(0, boundsSize.Y / 2, 0)
	model.WorldPivot = CFrame.new(bottomCenter)
	model:PivotTo(CFrame.new())
	return model, copies
end

local function setLooks(part)
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.Massless = true
end

local function newJoint(name, part0, part1, pivotPosition, attributes, parent)
	local pivot = CFrame.new(pivotPosition)
	local joint = Instance.new("Motor6D")
	joint.Name = name
	joint.Part0 = part0
	joint.Part1 = part1
	joint.C0 = part0.CFrame:ToObjectSpace(pivot)
	joint.C1 = part1.CFrame:ToObjectSpace(pivot)
	for key, value in pairs(attributes) do
		joint:SetAttribute(key, value)
	end
	joint.Parent = parent or part0
	return joint
end

local function weldTo(part, target)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = target
	weld.Part1 = part
	weld.Parent = part
end

-- Root = the body's box (the only collider), not lower than minBottom.
local function addRoot(model, body, minBottom)
	local minCorner, maxCorner = partBox(body)
	minCorner = Vector3.new(minCorner.X, math.max(minCorner.Y, minBottom or 0), minCorner.Z)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = maxCorner - minCorner
	root.CFrame = CFrame.new((minCorner + maxCorner) / 2)
	root.Transparency = 1
	root.CanCollide = true
	root.CanTouch = false
	root.CanQuery = true
	root.Massless = false
	root.Anchored = false
	root.Parent = model
	model.PrimaryPart = root
	return root, minCorner.Y
end

local function finish(model, placeholder, root, hipHeight)
	local humanoid = placeholder:FindFirstChildOfClass("Humanoid"):Clone()
	humanoid.HipHeight = hipHeight
	humanoid.Parent = model
	for key, value in pairs(placeholder:GetAttributes()) do
		model:SetAttribute(key, value)
	end
	model:SetAttribute("RigVersion", 2)
	model:SetAttribute("MeshModel", true)
	for _, tag in ipairs(placeholder:GetTags()) do
		model:AddTag(tag)
	end
	model.WorldPivot = root.CFrame
	model.Parent = placeholder.Parent
	return model
end

-- Animals ------------------------------------------------------------------------

-- Generated part names: body, head, legs ("... leg"), anything else
-- (tail, wings) is welded to the body.
function MeshRigBuilder.BuildAnimal(source, placeholder, newName)
	local parts = collectParts(source)
	local body = findPart(parts, "body")
	local head = findPart(parts, "head")
	assert(body and head, "generated model needs a body and a head")
	local forward = boxCenter(head) - boxCenter(body)
	local model, copies = prepareModel(parts, forward, placeholder:GetExtentsSize().Y, newName)

	local legs, extras = {}, {}
	local newBody, newHead
	for partName, part in pairs(copies) do
		if string.find(partName, "leg", 1, true) then
			table.insert(legs, part)
		elseif string.find(partName, "body", 1, true) then
			newBody = part
		elseif string.find(partName, "head", 1, true) then
			newHead = part
		else
			table.insert(extras, { Name = partName, Part = part })
		end
	end
	newBody.Name = "Body"
	newHead.Name = "Head"
	local legTopSum = 0
	for _, leg in ipairs(legs) do
		local _, legMax = partBox(leg)
		legTopSum += legMax.Y
	end
	local minHip = if #legs > 0 then legTopSum / #legs * MIN_HIP_SHARE_OF_LEGS else 0
	local root, rootBottom = addRoot(model, newBody, minHip)
	local bodyCenter = root.Position

	-- Legs: named and phased by where they really are (the generator's
	-- left/right may be from the viewer's side). Diagonal pairs step together.
	for _, leg in ipairs(legs) do
		local minCorner, maxCorner = partBox(leg)
		local center = (minCorner + maxCorner) / 2
		local side = if center.X < bodyCenter.X then "Left" else "Right"
		local legName, phase
		if #legs == 2 then
			legName = "Leg" .. side
			phase = if side == "Left" then 0 else 0.5
		else
			local front = center.Z < bodyCenter.Z
			legName = "Leg" .. (if front then "Front" else "Back") .. side
			local isFrontLeftOrBackRight = (front and side == "Left") or (not front and side == "Right")
			phase = if isFrontLeftOrBackRight then 0 else 0.5
		end
		leg.Name = legName
		newJoint(legName .. "Joint", root, leg, Vector3.new(center.X, maxCorner.Y, center.Z), { JointRole = "Leg", GaitPhase = phase }, root)
	end

	newJoint("BodyJoint", root, newBody, root.Position, { JointRole = "Body" }, root)
	local headMin, headMax = partBox(newHead)
	local headCenter = (headMin + headMax) / 2
	local neckPivot = Vector3.new(
		headCenter.X,
		headCenter.Y - (headMax.Y - headMin.Y) * NECK_HEIGHT_SHARE,
		headMax.Z - (headMax.Z - headMin.Z) * NECK_DEPTH_SHARE
	)
	newJoint("NeckJoint", newBody, newHead, neckPivot, { JointRole = "Neck" }, newBody)

	for _, extra in ipairs(extras) do
		extra.Part.Name = string.gsub(" " .. extra.Name, "%s(%a)", string.upper)
		weldTo(extra.Part, newBody)
	end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant ~= root then
			setLooks(descendant)
		end
	end
	return finish(model, placeholder, root, rootBottom)
end

-- One-mesh animals (Tripo image-to-3D) -------------------------------------------

-- Collider (root) box of a one-mesh animal, as shares of the model's size:
-- from SINGLE_HIP_SHARE of the height up to SINGLE_TOP_SHARE, and this share
-- of its width and length.
local SINGLE_HIP_SHARE = 0.2
local SINGLE_TOP_SHARE = 0.85
local SINGLE_WIDTH_SHARE = 0.8
local SINGLE_LENGTH_SHARE = 0.75

-- source: a MeshPart (with its SurfaceAppearance) of the whole animal.
-- meshForward: the direction the animal looks in the mesh's own space
-- (Tripo models look along -X).
-- The mesh hangs on the root with one Motor6D (JointRole "Whole") whose pivot
-- is on the ground under the animal, so it can bounce, waddle and tip over
-- to graze (ProceduralMotion).
function MeshRigBuilder.BuildSingleMesh(source, placeholder, newName, meshForward)
	local mesh = source:Clone()
	mesh.Name = "Body"
	mesh.CFrame = CFrame.new()
	local model, copies = prepareModel({ body = mesh }, meshForward, placeholder:GetExtentsSize().Y, newName)
	mesh:Destroy()
	local body = copies.body
	body.Name = "Body"

	local minCorner, maxCorner = partBox(body)
	local size = maxCorner - minCorner
	local center = (minCorner + maxCorner) / 2
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(size.X * SINGLE_WIDTH_SHARE, size.Y * (SINGLE_TOP_SHARE - SINGLE_HIP_SHARE), size.Z * SINGLE_LENGTH_SHARE)
	root.CFrame = CFrame.new(center.X, size.Y * (SINGLE_HIP_SHARE + SINGLE_TOP_SHARE) / 2, center.Z)
	root.Transparency = 1
	root.CanCollide = true
	root.CanTouch = false
	root.CanQuery = true
	root.Massless = false
	root.Anchored = false
	root.Parent = model
	model.PrimaryPart = root

	newJoint("BodyJoint", root, body, Vector3.new(center.X, 0, center.Z), { JointRole = "Whole" }, root)
	setLooks(body)
	return finish(model, placeholder, root, size.Y * SINGLE_HIP_SHARE)
end

-- Skinned animals (one mesh + our Blender skeleton) --------------------------------

-- Bone names from tools/blender/rig_quadruped.py -> animation roles.
-- Legs: "Leg<Front|Back|><A|B><Upper|Lower>"; diagonal pairs step together.
local function boneRole(name)
	if name == "Spine" then
		return "Body", nil
	elseif name == "Head" then
		return "Neck", nil
	elseif name == "Tail" then
		return "Tail", nil
	end
	local place, side, segment = string.match(name, "^Leg(%a-)([AB])(%u%l+)$")
	if not side then
		return nil, nil
	end
	local phase
	if place == "" then
		phase = if side == "A" then 0 else 0.5
	else
		local frontAOrBackB = (place == "Front" and side == "A") or (place == "Back" and side == "B")
		phase = if frontAOrBackB then 0 else 0.5
	end
	return (if segment == "Upper" then "Leg" else "Knee"), phase
end

-- source: the skinned MeshPart (with its Bones) from the uploaded FBX.
-- meshForward: where the animal looks in the part's own space; nil = from
-- the skeleton (Tail bone -> Head bone), which is what we normally want.
-- looks: a SurfaceAppearance to put on it (the FBX import loses the textures).
-- The mesh hangs on the root with a plain Motor6D; the bones carry the roles
-- (Spine = Body, Head = Neck, Tail, legs = Leg / Knee with GaitPhase).
function MeshRigBuilder.BuildSkinned(source, placeholder, newName, meshForward, looks)
	local mesh = source:Clone()
	mesh.CFrame = CFrame.new()
	for _, child in ipairs(mesh:GetChildren()) do
		if child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	if looks then
		looks:Clone().Parent = mesh
	end
	if not meshForward then
		local head = mesh:FindFirstChild("Head", true)
		local tail = mesh:FindFirstChild("Tail", true)
		assert(head and tail, "skeleton needs Head and Tail bones")
		meshForward = head.WorldPosition - tail.WorldPosition
	end
	local model, copies = prepareModel({ body = mesh }, meshForward, placeholder:GetExtentsSize().Y, newName, true)
	mesh:Destroy()
	local body = copies.body
	body.Name = "Body"

	local minCorner, maxCorner = partBox(body)
	local size = maxCorner - minCorner
	local center = (minCorner + maxCorner) / 2
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(size.X * SINGLE_WIDTH_SHARE, size.Y * (SINGLE_TOP_SHARE - SINGLE_HIP_SHARE), size.Z * SINGLE_LENGTH_SHARE)
	root.CFrame = CFrame.new(center.X, size.Y * (SINGLE_HIP_SHARE + SINGLE_TOP_SHARE) / 2, center.Z)
	root.Transparency = 1
	root.CanCollide = true
	root.CanTouch = false
	root.CanQuery = true
	root.Massless = false
	root.Anchored = false
	root.Parent = model
	model.PrimaryPart = root

	newJoint("MeshJoint", root, body, body.Position, {}, root)
	for _, bone in ipairs(body:GetDescendants()) do
		if bone:IsA("Bone") then
			local role, phase = boneRole(bone.Name)
			if role then
				bone:SetAttribute("JointRole", role)
				if phase then
					bone:SetAttribute("GaitPhase", phase)
				end
			end
		end
	end
	setLooks(body)
	return finish(model, placeholder, root, size.Y * SINGLE_HIP_SHARE)
end

-- Farmers ------------------------------------------------------------------------

-- Generated part names: head, torso, left/right arm, left/right leg, hat.
-- Facing comes from the arms: the character's right arm is on its right.
-- flipFacing = true if the generator named the arms from the viewer's side.
function MeshRigBuilder.BuildFarmer(source, placeholder, newName, flipFacing)
	local parts = collectParts(source)
	local torso = findPart(parts, "torso", "body")
	local head = findPart(parts, "head")
	local leftArm = findPart(parts, "left arm")
	local rightArm = findPart(parts, "right arm")
	assert(torso and head and leftArm and rightArm, "generated farmer needs torso, head and both arms")
	local rightVector = flat(boxCenter(rightArm) - boxCenter(leftArm))
	local forward = Vector3.yAxis:Cross(rightVector)
	if flipFacing then
		forward = -forward
	end
	local model, copies = prepareModel(parts, forward, placeholder:GetExtentsSize().Y, newName)

	local newTorso, newHead
	local arms, legs, extras = {}, {}, {}
	for partName, part in pairs(copies) do
		if string.find(partName, "arm", 1, true) then
			table.insert(arms, part)
		elseif string.find(partName, "leg", 1, true) then
			table.insert(legs, part)
		elseif string.find(partName, "torso", 1, true) or string.find(partName, "body", 1, true) then
			newTorso = part
		elseif string.find(partName, "head", 1, true) then
			newHead = part
		else
			table.insert(extras, { Name = partName, Part = part })
		end
	end
	newTorso.Name = "Body"
	newHead.Name = "Head"
	local root, rootBottom = addRoot(model, newTorso)
	local center = root.Position

	for _, leg in ipairs(legs) do
		local minCorner, maxCorner = partBox(leg)
		local legCenter = (minCorner + maxCorner) / 2
		local side = if legCenter.X < center.X then "Left" else "Right"
		leg.Name = "Leg" .. side
		newJoint(leg.Name .. "Joint", root, leg, Vector3.new(legCenter.X, maxCorner.Y, legCenter.Z),
			{ JointRole = "Leg", GaitPhase = if side == "Left" then 0 else 0.5 }, root)
	end
	newJoint("BodyJoint", root, newTorso, root.Position, { JointRole = "Body" }, root)
	local headMin, headMax = partBox(newHead)
	local headCenter = (headMin + headMax) / 2
	newJoint("NeckJoint", newTorso, newHead, Vector3.new(headCenter.X, headMin.Y, headCenter.Z), { JointRole = "Neck" }, newTorso)
	for _, arm in ipairs(arms) do
		local minCorner, maxCorner = partBox(arm)
		local armCenter = (minCorner + maxCorner) / 2
		local side = if armCenter.X < center.X then "Left" else "Right"
		arm.Name = "Arm" .. side
		local shoulder = Vector3.new(armCenter.X, maxCorner.Y - (maxCorner.Y - minCorner.Y) * SHOULDER_SHARE, armCenter.Z)
		newJoint(arm.Name .. "Joint", newTorso, arm, shoulder,
			{ JointRole = "Arm", GaitPhase = if side == "Left" then 0.5 else 0 }, newTorso)
		if side == "Right" then
			-- Invisible hand at the bottom of the right arm: the blaster's grip.
			local hand = Instance.new("Part")
			hand.Name = "ArmRightHand"
			hand.Size = Vector3.one * HAND_SIZE
			hand.CFrame = CFrame.new(armCenter.X, minCorner.Y + HAND_SIZE / 2, armCenter.Z)
			hand.Transparency = 1
			hand.Parent = model
			weldTo(hand, arm)
		end
	end
	for _, extra in ipairs(extras) do
		extra.Part.Name = string.gsub(" " .. extra.Name, "%s(%a)", string.upper)
		-- A hat sits on the head; anything else on the body.
		weldTo(extra.Part, if string.find(extra.Name, "hat", 1, true) then newHead else newTorso)
	end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant ~= root then
			setLooks(descendant)
		end
	end
	local hand = model:FindFirstChild("ArmRightHand")
	if hand then
		hand.CanQuery = false
	end
	return finish(model, placeholder, root, rootBottom)
end

return MeshRigBuilder
