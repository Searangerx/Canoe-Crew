--[[
	SlotCarService
	Main server-side service managing all slot cars, handling input, and initializing from Workspace.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local BezierPath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("BezierPath"))
local SlotCarController = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Classes"):WaitForChild("SlotCarController"))

local SlotCarService = {}

-- RemoteEvents for client-server communication
local inputRemoteEvent: RemoteEvent

-- Track waypoints folder name
local TRACK_WAYPOINTS_FOLDER_NAME = "TrackWaypoints"

-- Store active car controllers
local carControllers: {[Player]: any} = {}

function SlotCarService:Init()
	-- Create RemoteEvent for input
	inputRemoteEvent = Instance.new("RemoteEvent")
	inputRemoteEvent.Name = "SlotCarInput"
	inputRemoteEvent.Parent = ReplicatedStorage
	
	-- Handle input from clients
	inputRemoteEvent.OnServerEvent:Connect(function(player: Player, isAccelerating: boolean)
		local controller = carControllers[player]
		if controller then
			controller:setAccelerating(isAccelerating)
		else
			warn("SlotCarService: Received input from", player.Name, "but no controller found")
		end
	end)
	
	-- Handle player leaving
	Players.PlayerRemoving:Connect(function(player: Player)
		local controller = carControllers[player]
		if controller then
			controller:destroy()
			carControllers[player] = nil
		end
	end)
	
	-- Handle character spawning (for players already in game)
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			self:checkForCarEntry(player)
		end
		player.CharacterAdded:Connect(function()
			self:checkForCarEntry(player)
		end)
	end
	
	Players.PlayerAdded:Connect(function(player: Player)
		player.CharacterAdded:Connect(function()
			self:checkForCarEntry(player)
		end)
	end)
	
	print("SlotCarService initialized")
end

function SlotCarService:checkForCarEntry(player: Player)
	-- Check if player is sitting in a car
	local character = player.Character
	if not character then 
		print("SlotCarService: No character for", player.Name)
		return 
	end
	
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then 
		print("SlotCarService: No humanoid for", player.Name)
		return 
	end
	
	-- Listen for when player sits in a seat
	humanoid.Seated:Connect(function(active: boolean)
		if active then
			task.wait(0.1) -- Small delay to ensure SeatPart is set
			local seat = humanoid.SeatPart
			if not seat then 
				print("SlotCarService: Player sat but no SeatPart found")
				return 
			end
			
			print("SlotCarService: Player", player.Name, "sat in seat:", seat.Name)
			print("SlotCarService: Seat parent:", seat.Parent, "Type:", seat.Parent.ClassName)
			
			-- Check if the seat is part of a slot car model
			-- Try multiple approaches to find the model
			local carModel = seat:FindFirstAncestorOfClass("Model")
			
			-- If not found, check if parent is a Model
			if not carModel and seat.Parent:IsA("Model") then
				carModel = seat.Parent
			end
			
			-- If still not found, check parent's parent
			if not carModel and seat.Parent and seat.Parent.Parent:IsA("Model") then
				carModel = seat.Parent.Parent
			end
			
			if not carModel then 
				print("SlotCarService: Seat is not part of a Model")
				print("SlotCarService: Seat hierarchy:", seat.Name, "->", seat.Parent and seat.Parent.Name or "nil", "->", seat.Parent and seat.Parent.Parent and seat.Parent.Parent.Name or "nil")
				return 
			end
			
			print("SlotCarService: Found car model:", carModel.Name)
			
			-- Check if this is a slot car (you can add a tag or attribute to identify)
			-- For now, we'll check if it has a PrimaryPart and is in Workspace
			if carModel.Parent ~= Workspace then 
				print("SlotCarService: Car model is not in Workspace, parent:", carModel.Parent)
				return 
			end
			if not carModel.PrimaryPart then 
				print("SlotCarService: Car model has no PrimaryPart")
				return 
			end
			
			print("SlotCarService: Initializing car for", player.Name)
			-- Initialize car controller for this player
			self:initializeCarForPlayer(player, carModel)
		else
			-- Player got up, clean up controller
			local controller = carControllers[player]
			if controller then
				print("SlotCarService: Player", player.Name, "got up, destroying controller")
				controller:destroy()
				carControllers[player] = nil
			end
		end
	end)
	
	-- Also check immediately if already seated
	if humanoid.SeatPart then
		task.wait(0.1)
		local seat = humanoid.SeatPart
		if seat then
			local carModel = seat:FindFirstAncestorOfClass("Model")
			if carModel and carModel.Parent == Workspace and carModel.PrimaryPart then
				print("SlotCarService: Player already seated, initializing car")
				self:initializeCarForPlayer(player, carModel)
			end
		end
	end
end

function SlotCarService:initializeCarForPlayer(player: Player, carModel: Model)
	-- Check if player already has a controller
	if carControllers[player] then
		print("SlotCarService: Player already has controller, destroying old one")
		carControllers[player]:destroy()
	end
	
	-- Find track waypoints folder
	local waypointsFolder = Workspace:FindFirstChild(TRACK_WAYPOINTS_FOLDER_NAME)
	if not waypointsFolder or not waypointsFolder:IsA("Folder") then
		warn("SlotCarService: TrackWaypoints folder not found in Workspace")
		warn("SlotCarService: Please create a folder named 'TrackWaypoints' in Workspace with waypoint Parts")
		return
	end
	
	print("SlotCarService: Found waypoints folder with", #waypointsFolder:GetChildren(), "children")
	
	-- Create path from waypoints
	local success, path = pcall(function()
		return BezierPath.fromFolder(waypointsFolder)
	end)
	
	if not success then
		warn("SlotCarService: Failed to create path from waypoints:", path)
		return
	end
	
	print("SlotCarService: Path created, total length:", path:getTotalLength())
	
	-- Create car controller
	local success2, controller = pcall(function()
		return SlotCarController.new(carModel, path, player)
	end)
	
	if not success2 then
		warn("SlotCarService: Failed to create controller:", controller)
		return
	end
	
	carControllers[player] = controller
	
	print("SlotCar initialized for player:", player.Name)
end

-- Public method to manually initialize a car (useful for testing or spawning)
function SlotCarService:createCarForPlayer(player: Player, carModel: Model?)
	-- If no car model provided, try to find one in Workspace
	if not carModel then
		carModel = Workspace:FindFirstChild("SlotCar")
		if not carModel or not carModel:IsA("Model") then
			warn("SlotCarService: No SlotCar model found in Workspace")
			return
		end
		
		-- Clone it for the player
		carModel = carModel:Clone()
		carModel.Parent = Workspace
	end
	
	-- Position player in car
	local character = player.Character
	if not character then return end
	
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	
	-- Find seat in car
	local seat = carModel:FindFirstChildOfClass("VehicleSeat")
	if not seat then
		seat = carModel:FindFirstChildOfClass("Seat")
	end
	
	if seat then
		-- Move player to seat
		character:MoveTo(seat.Position + Vector3.new(0, 5, 0))
		task.wait(0.1)
		humanoid.Sit = true
		seat:Sit(humanoid)
	end
	
	-- Initialize controller
	self:initializeCarForPlayer(player, carModel)
end

return SlotCarService

