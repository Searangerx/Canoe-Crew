local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local raft = workspace:WaitForChild("Raft")
local raftRoot = raft:WaitForChild("RaftCore")
raftRoot:SetNetworkOwner(nil)

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "Remotes"
	remotesFolder.Parent = ReplicatedStorage
end

local paddleEvent = remotesFolder:FindFirstChild("PaddleStroke")
if not paddleEvent then
	paddleEvent = Instance.new("RemoteEvent")
	paddleEvent.Name = "PaddleStroke"
	paddleEvent.Parent = remotesFolder
end

local STROKE_COOLDOWN = 0.7
local STROKE_TARGET_VELOCITY = 14
local STROKE_UPWARD_BOOST = 3
local STROKE_TORQUE = 18
local MAX_STROKE_DISTANCE = 40

local playerCooldowns: { [Player]: number } = {}

local function isCharacterOnRaft(character: Model): boolean
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return false
	end

	local relative = raftRoot.CFrame:PointToObjectSpace(hrp.Position)
	return math.abs(relative.X) <= raftRoot.Size.X * 2 and math.abs(relative.Z) <= raftRoot.Size.Z * 2 and relative.Y > -6 and relative.Y < 12
end

paddleEvent.OnServerEvent:Connect(function(player, lookDir: Vector3, paddleWorldPos: Vector3)
	local now = os.clock()
	local last = playerCooldowns[player]
	if last and now - last < STROKE_COOLDOWN then
		return
	end
	playerCooldowns[player] = now

	if typeof(lookDir) ~= "Vector3" or lookDir.Magnitude < 0.1 then
		return
	end
	if typeof(paddleWorldPos) ~= "Vector3" then
		return
	end

	local character = player.Character
	if not character or not character.Parent then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then
		return
	end
	if humanoid.Health <= 0 then
		return
	end

	if (hrp.Position - raftRoot.Position).Magnitude > MAX_STROKE_DISTANCE then
		return
	end
	if not isCharacterOnRaft(character) then
		return
	end

	local planarDir = Vector3.new(lookDir.X, 0, lookDir.Z)
	if planarDir.Magnitude < 0.05 then
		return
	end
	planarDir = planarDir.Unit

	local mass = raftRoot.AssemblyMass
	local impulse = planarDir * STROKE_TARGET_VELOCITY * mass

	local upward = math.clamp(-lookDir.Y, 0, 1)
	if upward > 0 then
		impulse += Vector3.new(0, upward * STROKE_UPWARD_BOOST * mass, 0)
	end

	raftRoot:ApplyImpulse(impulse)

	local relativeTip = raftRoot.CFrame:PointToObjectSpace(paddleWorldPos)
	local yawTorque = -relativeTip.X * STROKE_TORQUE * mass
	if math.abs(yawTorque) > 0.01 then
		raftRoot:ApplyAngularImpulse(Vector3.new(0, yawTorque, 0))
	end
end)

local charactersOnRaft: { [Model]: number } = {}

local function trackCharacter(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then
		return
	end

	humanoid.Died:Connect(function()
		charactersOnRaft[character] = nil
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			charactersOnRaft[character] = nil
		end
	end)
end

local function onTouched(part: BasePart)
	local character = part:FindFirstAncestorOfClass("Model")
	if not character then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	if not isCharacterOnRaft(character) then
		return
	end

	charactersOnRaft[character] = os.clock()
	if not character:GetAttribute("RaftTracked") then
		trackCharacter(character)
		character:SetAttribute("RaftTracked", true)
	end
end

local function hookDescendant(descendant: Instance)
	if descendant:IsA("BasePart") then
		descendant.Touched:Connect(onTouched)
	end
end

for _, descendant in ipairs(raft:GetDescendants()) do
	hookDescendant(descendant)
end
raft.DescendantAdded:Connect(hookDescendant)

local RETENTION_TIME = 0.6
local PASSENGER_BLEND = 0.8

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for character, lastTouch in pairs(charactersOnRaft) do
		if now - lastTouch > RETENTION_TIME then
			charactersOnRaft[character] = nil
			continue
		end

		local hrp = character:FindFirstChild("HumanoidRootPart")
		if not hrp then
			charactersOnRaft[character] = nil
			continue
		end

		local raftVel = raftRoot.AssemblyLinearVelocity
		local charVel = hrp.AssemblyLinearVelocity
		local diff = Vector3.new(raftVel.X - charVel.X, 0, raftVel.Z - charVel.Z)
		if diff.Magnitude > 0.1 then
			hrp:ApplyImpulse(diff * hrp.AssemblyMass * PASSENGER_BLEND)
		end
	end
end)

