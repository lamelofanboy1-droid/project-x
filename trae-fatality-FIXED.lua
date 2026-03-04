-- BehindLock v5.0 Fix
-- This script includes R6/R15 support, proper character handling and the GetRootPart helper function.

local Players = game:GetService("Players")

local function GetRootPart(character)
    if character:IsA("Model") and character:FindFirstChild("HumanoidRootPart") then
        return character.HumanoidRootPart
    elseif character:IsA("Player") then
        return GetRootPart(character.Character)
    end
    return nil
end

local function onPlayerAdded(player)
    player.CharacterAdded:Connect(function(character)
        -- Ensure proper character handling
        local rootPart = GetRootPart(character)
        if rootPart then
            -- Do something with rootPart
            print(rootPart.Name)
        end
    end)
end

Players.PlayerAdded:Connect(onPlayerAdded)

for _, player in ipairs(Players:GetPlayers()) do
    onPlayerAdded(player)
end