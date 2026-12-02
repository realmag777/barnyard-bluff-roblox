-- RigAnimationController (client)
-- Finds every model tagged "ProceduralRig" (animals, farmers) and animates
-- its joints every frame using ProceduralMotion.
--
-- Why on the client: animation is only for the eyes. Motor6D.Transform is
-- not sent over the network, so each player's computer animates what it
-- sees, the server stays free for game logic, and nothing stutters.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ProceduralMotion = require(ReplicatedStorage.Shared.ProceduralMotion)

local RIG_TAG = "ProceduralRig"

local RigAnimationController = {}

-- [Model] = { Joints = { {Motor or Bone, Role, Phase, Rest} }, State = ..., JointsDirty = bool }
--
-- Two kinds of joints:
--   Motor6D (part-built and segmented rigs): Transform = the pose directly,
--     because their joint frames are lined up with the model.
--   Bone (skinned meshes with a skeleton): a bone's own axes point anywhere,
--     so the pose (given in model axes) is turned into the bone's axes:
--     Transform = Rest^-1 * pose * Rest, Rest = the bone's rest rotation in
--     the MODEL's space (root part axes). The mesh part itself may be turned
--     inside the model, so its own axes are not good enough: with them a
--     leg swing became a sideways kick and the pigs seemed to run backwards.
local trackedRigs = {}
local nextSeed = 1

-- A bone's rest rotation in the model's (root part's) space, ignoring
-- Transform: bone chain inside the mesh part, then the mesh part inside the
-- model.
local function boneRestRotation(model, bone)
	local cframe = bone.CFrame
	local parent = bone.Parent
	while parent and parent:IsA("Bone") do
		cframe = parent.CFrame * cframe
		parent = parent.Parent
	end
	local root = model.PrimaryPart
	if parent and parent:IsA("BasePart") and root then
		cframe = root.CFrame:ToObjectSpace(parent.CFrame) * cframe
	end
	return cframe.Rotation
end

local function collectJoints(model)
	local joints = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		local isJoint = descendant:IsA("Motor6D") or descendant:IsA("Bone")
		local role = isJoint and descendant:GetAttribute("JointRole")
		if role then
			table.insert(joints, {
				Motor = if descendant:IsA("Motor6D") then descendant else nil,
				Bone = if descendant:IsA("Bone") then descendant else nil,
				Rest = if descendant:IsA("Bone") then boneRestRotation(model, descendant) else nil,
				Role = role,
				Phase = descendant:GetAttribute("GaitPhase") or 0,
			})
		end
	end
	return joints
end

local function startTracking(model)
	if trackedRigs[model] or not model:IsA("Model") then
		return
	end
	local record = {
		Joints = collectJoints(model),
		State = ProceduralMotion.NewState(nextSeed),
		JointsDirty = false,
	}
	nextSeed += 1
	-- Parts can arrive later (streaming); re-collect joints when they do.
	record.Connection = model.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Motor6D") or descendant:IsA("Bone") then
			record.JointsDirty = true
		end
	end)
	trackedRigs[model] = record
end

local function stopTracking(model)
	local record = trackedRigs[model]
	if record then
		record.Connection:Disconnect()
		trackedRigs[model] = nil
	end
end

local function animateRig(model, record, cameraPosition, dt)
	local root = model.PrimaryPart
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	if (root.Position - cameraPosition).Magnitude > Config.Animation.MaxDistanceStuds then
		return
	end
	if record.JointsDirty then
		record.Joints = collectJoints(model)
		record.JointsDirty = false
	end

	local velocity = root.AssemblyLinearVelocity
	local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local style = model:GetAttribute("MotionStyle") or "Upright"
	ProceduralMotion.Step(record.State, style, horizontalSpeed, humanoid.HipHeight, dt)

	for _, joint in ipairs(record.Joints) do
		local pose = ProceduralMotion.Pose(record.State, joint.Role, joint.Phase)
		if joint.Motor then
			joint.Motor.Transform = pose
		else
			joint.Bone.Transform = joint.Rest:Inverse() * pose * joint.Rest
		end
	end
end

function RigAnimationController:Start()
	for _, model in ipairs(CollectionService:GetTagged(RIG_TAG)) do
		startTracking(model)
	end
	CollectionService:GetInstanceAddedSignal(RIG_TAG):Connect(startTracking)
	CollectionService:GetInstanceRemovedSignal(RIG_TAG):Connect(stopTracking)

	-- Transforms are applied right after PreSimulation, so set them here.
	RunService.PreSimulation:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local cameraPosition = camera.CFrame.Position
		for model, record in pairs(trackedRigs) do
			if model.Parent then
				animateRig(model, record, cameraPosition, dt)
			end
		end
	end)
end

return RigAnimationController
