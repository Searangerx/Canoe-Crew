--[[
	Client Entry Point
	Initializes InputHandler for slot car input.
]]

local StarterPlayer = game:GetService("StarterPlayer")
local StarterPlayerScripts = StarterPlayer:WaitForChild("StarterPlayerScripts")

local InputHandler = require(StarterPlayerScripts:WaitForChild("Client"):WaitForChild("InputHandler"))

-- Initialize the input handler
InputHandler:Init()

