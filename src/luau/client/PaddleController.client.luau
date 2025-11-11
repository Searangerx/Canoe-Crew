local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local backpack = player:WaitForChild("Backpack")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local paddleEvent = remotes:WaitForChild("PaddleStroke")

local RAFT_NAME = "Raft"
local PADDLE_NAME = "Paddle"
local PADDLE_COOLDOWN = 0.7
local PADDLE_MIN_INTERVAL = 0.2
local WATER_RAYCAST_DISTANCE = 12

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function findRaft(): Model?
	return workspace:FindFirstChild(RAFT_NAME)
end

local function isOnRaft(character: Model): boolean
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return false
	end

	local raft = findRaft()
	if not raft then
		return false
	end

	rayParams.FilterDescendantsInstances = { character }
	local origin = hrp.Position
	local result = workspace:Raycast(origin, Vector3.new(0, -WATER_RAYCAST_DISTANCE, 0), rayParams)
	return result ~= nil and result.Instance:IsDescendantOf(raft)
end

local function emitPaddleEffect(tool: Tool)
	local paddleTip = tool:FindFirstChild("PaddleTip")
	if not paddleTip or not paddleTip:IsA("BasePart") then
		return
	end
	local emitter = paddleTip:FindFirstChildWhichIsA("ParticleEmitter")
	if emitter then
		emitter:Emit(20)
	end
end

local function handleStroke(tool: Tool, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then
		return
	end

	local raft = findRaft()
	local raftCore = raft and raft:FindFirstChild("RaftCore")
	if not raftCore then
		return
	end

	if not isOnRaft(character) then
		return
	end

	local lookDir = hrp.CFrame.LookVector
	local paddleTip = tool:FindFirstChild("PaddleTip")
	local tipPos = paddleTip and paddleTip:IsA("BasePart") and paddleTip.Position or hrp.Position

	paddleEvent:FireServer(lookDir, tipPos)
	emitPaddleEffect(tool)
end

local function setupTool(tool: Tool)
	if tool:GetAttribute("PaddleConfigured") then
		return
	end
	tool:SetAttribute("PaddleConfigured", true)

	local animation = tool:FindFirstChildOfClass("Animation")
	if not animation then
		animation = Instance.new("Animation")
		animation.AnimationId = "rbxassetid://522635514"
		animation.Name = "AutoDigAnimation"
		animation.Parent = tool
	end

	local lastStroke = 0
	local lastActivate = 0
	local track: AnimationTrack? = nil

	local function onEquipped()
		local character = tool.Parent
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end

		local animator = humanoid:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
		track = animator:LoadAnimation(animation)
	end

	local function onUnequipped()
		if track then
			track:Stop()
			track:Destroy()
			track = nil
		end
	end

	local function onActivated()
		local now = os.clock()
		if now - lastActivate < PADDLE_MIN_INTERVAL then
			return
		end
		lastActivate = now

		local character = tool.Parent
		if not character or not character:IsA("Model") then
			return
		end

		if now - lastStroke < PADDLE_COOLDOWN then
			return
		end

		if track then
			track:Play()
		end

		handleStroke(tool, character)
		lastStroke = now
	end

	tool.Equipped:Connect(onEquipped)
	tool.Unequipped:Connect(onUnequipped)
	tool.Activated:Connect(onActivated)
end

local function inspectContainer(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Tool") and child.Name == PADDLE_NAME then
			setupTool(child)
		end
	end
	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == PADDLE_NAME then
			setupTool(child)
		end
	end)
end

inspectContainer(backpack)

if player.Character then
	inspectContainer(player.Character)
end

player.CharacterAdded:Connect(function(character)
	inspectContainer(character)
end)

