--[[
	Server Entry Point
	Initializes SlotCarService and sets up the slot car system.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local SlotCarService = require(ServerScriptService:WaitForChild("Server"):WaitForChild("SlotCarService"))

-- Initialize the slot car service
SlotCarService:Init()

