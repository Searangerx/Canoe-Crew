--[[
	BezierPath Module
	Generates smooth Bezier curves from waypoint Parts and provides path sampling functions.
]]

local BezierPath = {}

-- Cubic Bezier curve calculation
local function cubicBezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	t = math.clamp(t, 0, 1)
	local u = 1 - t
	local tt = t * t
	local uu = u * u
	local uuu = uu * u
	local ttt = tt * t
	
	return uuu * p0 + 3 * uu * t * p1 + 3 * u * tt * p2 + ttt * p3
end

-- Calculate derivative (direction) of Bezier curve
local function cubicBezierDerivative(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	t = math.clamp(t, 0, 1)
	local u = 1 - t
	local uu = u * u
	local tt = t * t
	
	return 3 * uu * (p1 - p0) + 6 * u * t * (p2 - p1) + 3 * tt * (p3 - p2)
end

-- Calculate approximate length of a Bezier curve segment
local function calculateSegmentLength(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, samples: number?): number
	samples = samples or 20
	local length = 0
	local prevPoint = p0
	
	for i = 1, samples do
		local t = i / samples
		local point = cubicBezier(p0, p1, p2, p3, t)
		length += (point - prevPoint).Magnitude
		prevPoint = point
	end
	
	return length
end

-- BezierPath class
local BezierPathClass = {}
BezierPathClass.__index = BezierPathClass

function BezierPathClass.new(waypoints: {BasePart})
	if #waypoints < 2 then
		error("BezierPath requires at least 2 waypoints")
	end
	
	local self = setmetatable({}, BezierPathClass)
	
	-- Store waypoint positions
	self.waypoints = {}
	for _, waypoint in ipairs(waypoints) do
		table.insert(self.waypoints, waypoint.Position)
	end
	
	-- Generate control points for smooth Bezier curves
	self.controlPoints = {}
	self.segmentLengths = {}
	self.totalLength = 0
	
	-- For each segment between waypoints, create control points
	for i = 1, #self.waypoints - 1 do
		local p0 = self.waypoints[i]
		local p1 = self.waypoints[i + 1]
		
		-- Calculate control points for smooth transitions
		local direction: Vector3
		if i == 1 then
			-- First segment: use direction to next waypoint
			direction = (self.waypoints[i + 1] - self.waypoints[i]).Unit
		elseif i == #self.waypoints - 1 then
			-- Last segment: use direction from previous waypoint
			direction = (self.waypoints[i] - self.waypoints[i - 1]).Unit
		else
			-- Middle segments: average direction
			local dir1 = (self.waypoints[i + 1] - self.waypoints[i]).Unit
			local dir2 = (self.waypoints[i] - self.waypoints[i - 1]).Unit
			direction = (dir1 + dir2).Unit
		end
		
		-- Control point distance based on segment length
		local segmentLength = (p1 - p0).Magnitude
		local controlDistance = segmentLength * 0.3 -- 30% of segment length
		
		local cp1 = p0 + direction * controlDistance
		local cp2 = p1 - direction * controlDistance
		
		table.insert(self.controlPoints, {
			p0 = p0,
			cp1 = cp1,
			cp2 = cp2,
			p1 = p1
		})
		
		-- Calculate segment length
		local segLength = calculateSegmentLength(p0, cp1, cp2, p1)
		table.insert(self.segmentLengths, segLength)
		self.totalLength += segLength
	end
	
	return self
end

-- Get the segment index and local t value for a given distance along the path
function BezierPathClass:getSegmentAtDistance(distance: number): (number, number)
	distance = math.clamp(distance, 0, self.totalLength)
	
	local accumulatedLength = 0
	for i, segLength in ipairs(self.segmentLengths) do
		if accumulatedLength + segLength >= distance then
			local localDistance = distance - accumulatedLength
			local t = localDistance / segLength
			return i, t
		end
		accumulatedLength += segLength
	end
	
	-- If we reach here, we're at the end
	return #self.segmentLengths, 1
end

-- Get position at a given distance along the path
function BezierPathClass:getPositionAtDistance(distance: number): Vector3
	local segmentIndex, t = self:getSegmentAtDistance(distance)
	local segment = self.controlPoints[segmentIndex]
	
	return cubicBezier(segment.p0, segment.cp1, segment.cp2, segment.p1, t)
end

-- Get forward direction at a given distance along the path
function BezierPathClass:getDirectionAtDistance(distance: number): Vector3
	local segmentIndex, t = self:getSegmentAtDistance(distance)
	local segment = self.controlPoints[segmentIndex]
	
	local derivative = cubicBezierDerivative(segment.p0, segment.cp1, segment.cp2, segment.p1, t)
	return derivative.Unit
end

-- Get curve radius at a given distance (approximate)
function BezierPathClass:getCurveRadiusAtDistance(distance: number): number
	local segmentIndex, t = self:getSegmentAtDistance(distance)
	local segment = self.controlPoints[segmentIndex]
	
	-- Sample points around current position to estimate radius
	local centerPos = cubicBezier(segment.p0, segment.cp1, segment.cp2, segment.p1, t)
	local offset = 0.1
	local pos1 = cubicBezier(segment.p0, segment.cp1, segment.cp2, segment.p1, math.max(0, t - offset))
	local pos2 = cubicBezier(segment.p0, segment.cp1, segment.cp2, segment.p1, math.min(1, t + offset))
	
	local dir1 = (centerPos - pos1).Unit
	local dir2 = (pos2 - centerPos).Unit
	
	-- Calculate approximate radius from arc
	local angle = math.acos(math.clamp(dir1:Dot(dir2), -1, 1))
	if angle < 0.01 then
		return math.huge -- Straight line
	end
	
	local chordLength = (pos2 - pos1).Magnitude
	local radius = chordLength / (2 * math.sin(angle / 2))
	
	return math.max(radius, 1) -- Minimum radius of 1 stud
end

-- Get total path length
function BezierPathClass:getTotalLength(): number
	return self.totalLength
end

-- Create BezierPath from a folder containing waypoint Parts
function BezierPath.fromFolder(folder: Folder): any
	local waypoints = {}
	
	-- Collect all Parts from folder
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") then
			table.insert(waypoints, child)
		end
	end
	
	-- Sort by name if they have numeric names, otherwise use insertion order
	table.sort(waypoints, function(a, b)
		local numA = tonumber(a.Name)
		local numB = tonumber(b.Name)
		if numA and numB then
			return numA < numB
		end
		return a.Name < b.Name
	end)
	
	if #waypoints < 2 then
		error("BezierPath.fromFolder: Need at least 2 waypoint Parts in folder")
	end
	
	return BezierPathClass.new(waypoints)
end

return BezierPath

