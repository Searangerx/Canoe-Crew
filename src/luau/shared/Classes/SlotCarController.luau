--[[
	SlotCarController Class
	Manages individual car physics, path following, and drifting mechanics.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BezierPath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("BezierPath"))

local SlotCarController = {}
SlotCarController.__index = SlotCarController

-- Configuration constants
local MAX_SPEED = 150 -- studs per second
local ACCELERATION_RATE = 50 -- studs per second squared
local BRAKE_RATE = 40 -- studs per second squared
local SAFE_CURVE_SPEED_MULTIPLIER = 0.8 -- multiplier for safe speed based on curve radius
local DRIFT_FORCE_MULTIPLIER = 0.5 -- how strong drift effects are
local PATH_LOOKAHEAD_DISTANCE = 5 -- studs ahead to sample for steering
local DRIFT_DAMPING = 0.9 -- damping factor for drift (0-1, higher = less drift)

function SlotCarController.new(carModel: Model, path: any, player: Player?)
	if not carModel.PrimaryPart then
		error("SlotCarController: carModel must have a PrimaryPart")
	end
	
	local self = setmetatable({}, SlotCarController)
	
	self.carModel = carModel
	self.primaryPart = carModel.PrimaryPart
	self.path = path
	self.player = player
	
	-- Ensure PrimaryPart is unanchored for physics
	self.primaryPart.Anchored = false
	
	-- State
	self.currentSpeed = 0
	self.currentDistance = 0 -- distance along path
	self.isAccelerating = false
	self.driftVelocity = Vector3.new(0, 0, 0)
	
	-- Create AlignPosition and AlignOrientation for smooth movement
	self.alignPosition = Instance.new("AlignPosition")
	self.alignPosition.MaxForce = math.huge
	self.alignPosition.MaxVelocity = math.huge
	self.alignPosition.Responsiveness = 200
	self.alignPosition.Attachment0 = self.primaryPart:FindFirstChildOfClass("Attachment")
	
	if not self.alignPosition.Attachment0 then
		-- Create attachment if it doesn't exist
		local attachment = Instance.new("Attachment")
		attachment.Name = "SlotCarAttachment"
		attachment.Parent = self.primaryPart
		self.alignPosition.Attachment0 = attachment
	end
	
	self.alignOrientation = Instance.new("AlignOrientation")
	self.alignOrientation.MaxTorque = math.huge
	self.alignOrientation.MaxAngularVelocity = math.huge
	self.alignOrientation.Responsiveness = 200
	self.alignOrientation.Attachment0 = self.alignPosition.Attachment0
	
	-- Create invisible part to hold target attachment
	local targetPart = Instance.new("Part")
	targetPart.Name = "TargetPart"
	targetPart.Anchored = true
	targetPart.CanCollide = false
	targetPart.Transparency = 1
	targetPart.Size = Vector3.new(1, 1, 1)
	targetPart.Parent = self.carModel
	
	-- Create target attachment for alignment (on target part)
	local targetAttachment = Instance.new("Attachment")
	targetAttachment.Name = "TargetAttachment"
	targetAttachment.Parent = targetPart
	self.alignPosition.Attachment1 = targetAttachment
	self.alignOrientation.Attachment1 = targetAttachment
	
	self.targetPart = targetPart
	
	-- Parent align objects
	self.alignPosition.Parent = self.primaryPart
	self.alignOrientation.Parent = self.primaryPart
	
	-- Set initial position on path
	self.currentDistance = 0
	local initialPos = self.path:getPositionAtDistance(0)
	self.primaryPart.CFrame = CFrame.lookAt(initialPos, initialPos + self.path:getDirectionAtDistance(0))
	
	-- Start update loop
	self.connection = RunService.Heartbeat:Connect(function(deltaTime)
		self:update(deltaTime)
	end)
	
	return self
end

function SlotCarController:setAccelerating(accelerating: boolean)
	self.isAccelerating = accelerating
end

function SlotCarController:update(deltaTime: number)
	-- Update speed based on input
	if self.isAccelerating then
		self.currentSpeed = math.min(self.currentSpeed + ACCELERATION_RATE * deltaTime, MAX_SPEED)
	else
		self.currentSpeed = math.max(self.currentSpeed - BRAKE_RATE * deltaTime, 0)
	end
	
	-- Update position along path
	self.currentDistance = (self.currentDistance + self.currentSpeed * deltaTime) % self.path:getTotalLength()
	
	-- Get target position and direction
	local targetPos = self.path:getPositionAtDistance(self.currentDistance)
	local targetDirection = self.path:getDirectionAtDistance(self.currentDistance)
	
	-- Look ahead for better steering
	local lookAheadDistance = self.currentDistance + PATH_LOOKAHEAD_DISTANCE
	if lookAheadDistance > self.path:getTotalLength() then
		lookAheadDistance = lookAheadDistance - self.path:getTotalLength()
	end
	local lookAheadDirection = self.path:getDirectionAtDistance(lookAheadDistance)
	
	-- Blend current and look-ahead direction
	local blendedDirection = (targetDirection + lookAheadDirection * 0.3).Unit
	
	-- Calculate curve radius and safe speed
	local curveRadius = self.path:getCurveRadiusAtDistance(self.currentDistance)
	local safeSpeed = math.sqrt(curveRadius * SAFE_CURVE_SPEED_MULTIPLIER * 9.81) -- simplified physics
	
	-- Calculate drift if overspeeding
	local overspeed = math.max(0, self.currentSpeed - safeSpeed)
	local driftAmount = overspeed * DRIFT_FORCE_MULTIPLIER
	
	-- Calculate drift direction (perpendicular to path, outward from curve)
	local rightVector = blendedDirection:Cross(Vector3.new(0, 1, 0)).Unit
	local upVector = blendedDirection:Cross(rightVector).Unit
	
	-- Determine which way is "outward" based on curve direction
	-- For simplicity, we'll use the right vector
	local driftDirection = rightVector
	
	-- Apply drift velocity
	if driftAmount > 0 then
		self.driftVelocity = self.driftVelocity:Lerp(driftDirection * driftAmount, 0.1)
	else
		-- Dampen drift when not overspeeding
		self.driftVelocity = self.driftVelocity * DRIFT_DAMPING
	end
	
	-- Calculate final target position with drift
	local finalTargetPos = targetPos + self.driftVelocity * deltaTime
	
	-- Calculate target orientation
	local targetCFrame = CFrame.lookAt(finalTargetPos, finalTargetPos + blendedDirection)
	
	-- Apply slight rotation based on drift (visual feedback)
	if driftAmount > 0 then
		local driftRotation = CFrame.Angles(0, 0, math.rad(driftAmount * 2))
		targetCFrame = targetCFrame * driftRotation
	end
	
	-- Update target part for alignment
	self.targetPart.CFrame = targetCFrame
	
	-- Keep target part at car's Y level (prevent vertical drift)
	local currentY = self.primaryPart.Position.Y
	local targetY = finalTargetPos.Y
	local adjustedPos = Vector3.new(finalTargetPos.X, math.max(currentY - 0.5, targetY), finalTargetPos.Z)
	self.targetPart.Position = adjustedPos
end

function SlotCarController:destroy()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
	
	if self.alignPosition then
		self.alignPosition:Destroy()
	end
	
	if self.alignOrientation then
		self.alignOrientation:Destroy()
	end
	
	if self.targetPart then
		self.targetPart:Destroy()
	end
end

function SlotCarController:getSpeed(): number
	return self.currentSpeed
end

function SlotCarController:getDistance(): number
	return self.currentDistance
end

return SlotCarController

