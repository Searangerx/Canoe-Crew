--[[
	InputHandler
	Captures W key input on client and sends to server via RemoteEvent.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local InputHandler = {}

local inputRemoteEvent: RemoteEvent
local isAccelerating = false

function InputHandler:Init()
	-- Get RemoteEvent from ReplicatedStorage
	inputRemoteEvent = ReplicatedStorage:WaitForChild("SlotCarInput")
	
	-- Track W key state
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		
		if input.KeyCode == Enum.KeyCode.W then
			isAccelerating = true
			print("InputHandler: W pressed, sending to server")
			inputRemoteEvent:FireServer(true)
		end
	end)
	
	UserInputService.InputEnded:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		
		if input.KeyCode == Enum.KeyCode.W then
			isAccelerating = false
			print("InputHandler: W released, sending to server")
			inputRemoteEvent:FireServer(false)
		end
	end)
	
	print("InputHandler initialized")
end

return InputHandler

