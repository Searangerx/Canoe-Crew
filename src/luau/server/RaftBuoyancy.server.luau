-- RaftBuoyancy (server-side) — supports float points as Attachments OR Parts (spheres).
-- Model layout (example):
-- Raft [PrimaryPart = RaftCore]
--  ├─ RaftCore (BasePart)
--  ├─ Buoyancy (Folder)
--  │   ├─ FP_FrontLeft  (Attachment OR Part)
--  │   ├─ FP_FrontRight (Attachment OR Part)
--  │   ├─ FP_MidLeft    (Attachment OR Part)
--  │   ├─ FP_MidRight   (Attachment OR Part)
--  │   ├─ FP_BackLeft   (Attachment OR Part)
--  │   └─ FP_BackRight  (Attachment OR Part)
--  └─ RaftBuoyancy (this Script)

local RunService = game:GetService("RunService")

local raft = workspace:WaitForChild("Raft")
local root = raft:FindFirstChild("RaftCore")
assert(root and root:IsA("BasePart"), "RaftCore BasePart required")
raft.PrimaryPart = root

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = { raft }
rayParams.IgnoreWater = false

-- ====== TUNABLES ======
local WATER_DENSITY = 500 -- conceptual density, reduced because terrain water adds buoyancy
local GRAVITY = workspace.Gravity
local DISPLACEMENT_PER_POINT = 0.05 -- smaller manual displacement; terrain water helps lift
local MAX_SUBMERGE_DEPTH = 1.2 -- studs depth for full submersion
local VERTICAL_DAMP = 180 -- counters bobbing
local LATERAL_DRAG = 8 -- resists sideways skids
local ANGULAR_DAMP = 2.5 -- reduces spin over time
local FLOW_VECTOR = Vector3.new(0, 0, 0) -- downstream current
local FLOW_COUPLING = 1.25 -- carry strength with current
local EXTRA_BOTTOM_STABILITY = 0.35 -- soft "keel" torque (0..2 good)
local HEAVE_DAMP_CURVE = 0.4 -- how fast vertical damping ramps as points submerge
local WATER_SAMPLE_HEIGHT = 30
local WATER_SAMPLE_DEPTH = 60

-- ====== HELPERS ======
local function sampleWaterHeight(pos: Vector3)
	local origin = pos + Vector3.new(0, WATER_SAMPLE_HEIGHT, 0)
	local direction = Vector3.new(0, -WATER_SAMPLE_DEPTH, 0)
	local result = workspace:Raycast(origin, direction, rayParams)
	if result and result.Material == Enum.Material.Water then
		return result.Position.Y
	end
	return nil
end

local function getPointVelocity(worldPos: Vector3)
	-- assembly linear + rotational component (ω × r)
	local v = root.AssemblyLinearVelocity
	local r = worldPos - root.AssemblyCenterOfMass
	local w = root.AssemblyAngularVelocity
	local rot = Vector3.new(
		w.Y * r.Z - w.Z * r.Y,
		w.Z * r.X - w.X * r.Z,
		w.X * r.Y - w.Y * r.X
	)
	return v + rot
end

-- Build list of float points: ensure each point has an Attachment with a VectorForce.
local buoyFolder = raft:FindFirstChild("Buoyancy")
assert(buoyFolder, "Missing 'Buoyancy' folder")

type FP = { att: Attachment, vf: VectorForce }
local points: { FP } = {}

local function ensureAttachmentFor(partOrAtt: Instance): Attachment
	if partOrAtt:IsA("Attachment") then
		return partOrAtt
	elseif partOrAtt:IsA("BasePart") then
		-- If a sphere/part marker: create (or reuse) a child Attachment positioned at the part's CFrame
		local att = partOrAtt:FindFirstChildOfClass("Attachment")
		if not att then
			att = Instance.new("Attachment")
			att.Name = "FP_Attach"
			att.Parent = partOrAtt
		end
		-- Keep Attachment at the part's origin (default)
		return att
	else
		return nil :: any
	end
end

for _, child in ipairs(buoyFolder:GetChildren()) do
	local att = ensureAttachmentFor(child)
	if att then
		local vf = att:FindFirstChildWhichIsA("VectorForce")
		if not vf then
			vf = Instance.new("VectorForce")
			vf.Attachment0 = att
			vf.RelativeTo = Enum.ActuatorRelativeTo.World
			vf.Force = Vector3.zero
			vf.Parent = att
		else
			vf.Attachment0 = att
			vf.RelativeTo = Enum.ActuatorRelativeTo.World
		end
		table.insert(points, { att = att, vf = vf })
	end
end
assert(#points >= 4, "Need at least 4 float points; 6 recommended for stability")

-- If your sphere Parts are Massless & non-collide, you're good. They won't affect raft mass.

RunService.Heartbeat:Connect(function(dt)
	if not raft.Parent then
		return
	end

	for _, fp in ipairs(points) do
		local att = fp.att
		local vf = fp.vf

		local p = att.WorldPosition
		local surfaceHeight = sampleWaterHeight(p)
		if not surfaceHeight then
			vf.Force = Vector3.zero
			continue
		end

		local depth = surfaceHeight - p.Y
		if depth > 0 then
			local sub = math.clamp(depth / MAX_SUBMERGE_DEPTH, 0, 1)
			local subEase = math.pow(sub, HEAVE_DAMP_CURVE)

			-- Buoyant lift
			local lift = WATER_DENSITY * GRAVITY * DISPLACEMENT_PER_POINT * sub

			-- Damping & flow
			local vel = getPointVelocity(p)
			local dampY = -vel.Y * VERTICAL_DAMP * subEase

			local horizVel = Vector3.new(vel.X, 0, vel.Z)
			local flow = (FLOW_VECTOR - horizVel) * FLOW_COUPLING * subEase
			local lateralDrag = -horizVel * LATERAL_DRAG * subEase

			vf.Force = Vector3.new(flow.X + lateralDrag.X, lift + dampY, flow.Z + lateralDrag.Z)
		else
			vf.Force = Vector3.zero
		end
	end

	-- mild angular damping
	if ANGULAR_DAMP > 0 then
		root:ApplyAngularImpulse(-root.AssemblyAngularVelocity * ANGULAR_DAMP * root.AssemblyMass * dt)
	end

	-- optional soft keel
	if EXTRA_BOTTOM_STABILITY > 0 then
		local up = root.CFrame.UpVector
		local torque = up:Cross(Vector3.yAxis) * EXTRA_BOTTOM_STABILITY * root.AssemblyMass
		root:ApplyAngularImpulse(torque * dt)
	end
end)

