--!strict

local Workspace = game:GetService("Workspace")
local Folder_Sfx = Workspace:FindFirstChild("Sfx", true)

-- Types
type Sfx = Sound | { [number]: Sound } -- each entry can either be a string, or a table of strings, or a SoundEffect object, or a table of SoundEffect objects

-- Main
local sfx = {} :: { [string]: Sfx } -- All entries in sfx use named keys, with a value type Sfx (above)

-- This is a list of filenames for all possible sound effects in the game
-- The KEYS should not be changed, as they're used all over the codebase
-- The VALUES should be updated to match the filename, minus the file extension, eg to match keys in D_Asphalt
-- VALUES can be either a single string, or a table of strings. If using a table, a random entry will be chosen
-- The files should be located in src/asphalt/sfx
-- Those files are then synced by running asphalt: asphalt sync
-- The resulting assetids are stored in shared/Data/Asphalt.luau

-- Misc
sfx.Default        = { Folder_Sfx:WaitForChild("error") }     -- used when a sound effect can't be found, falls back to this
sfx.Generic_Error  = { Folder_Sfx:WaitForChild("error") }     -- used for error noise
sfx.Notify_PopUp   = { Folder_Sfx:WaitForChild("pop-up") }    -- used when a window appears

-- UI

sfx.Button_Generic = { Folder_Sfx:WaitForChild("btn-click") } -- used by non-specific UI buttons
sfx.Button_Close   = { Folder_Sfx:WaitForChild("btn-click") } -- used to close/dismiss pop-up windows

-- Music
sfx.Music_Lobby    = Folder_Sfx:WaitForChild("happy-cheerful-folk-pop-264393")



-- Return
return sfx
