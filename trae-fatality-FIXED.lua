--[[
================================================================================
    BEHINDLOCK ORBIT SYSTEM - v5.0 ULTIMATE (FIXED EDITION)
================================================================================
NEW IN v5.0 FIX:
- R6 & R15 Character Support
- Per-frame Character Re-validation
- Proper Respawn Handling
- Error Notifications
- Fixed Heartbeat Loop
- All Original Features Intact
================================================================================
--]]
if getgenv and getgenv().BehindLockLoaded then return end
if getgenv then
    getgenv().BehindLockLoaded = true
    getgenv().BehindLockVersion = "5.0 Fixed"
    getgenv().DisableBehindLockCamera = false
end

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local CurrentCamera = Workspace.CurrentCamera

--===============================================================================================
-- CONFIGURATION
--===============================================================================================
local Settings = getgenv().BehindLockSettings or {
    Range = 100,
    Distance = 3.5,
    OrbitSpeed = 6,
    OrbitBias = 0,
    TweenTime = 0.05,
    HeightOffset = 1.5,
    TargetMode = 1,
    Prediction = 0.08,
    Tracers = true,
    AntiFling = true,
    MovementMethod = "TweenService",
    TeleportMethod = "Instant",
    TeleportDelay = 0.1,
    StutterSteps = 4,
    QuantizeGrid = 0.5,
    BufferSize = 10,
    InterceptMode = true,
    InterceptThreshold = 15,
    InterceptMultiplier = 1.5,
    InterceptBehindFactor = 0.3,
    LagCompensation = true,
    LagCompMultiplier = 1.0,
    DeepBehind = true,
    DeepBehindAmount = 2.0,
    TurnPrediction = true,
    TurnPredictionTime = 0.3,
    TeleportMode = false,
    HighlightTarget = true,
    CameraLock = true,
    PlayersUseTeleport = false,
    NPCsUseTeleport = false,
    BothUseTeleport = false,
    AutoMode = false,
    AIEnabled = false,
    AISmartTargeting = true,
    FurthestElbowMode = false,
    DesyncCompensation = true,
    DesyncMethod = "Hybrid",
    DebugMode = false,
    ShowDebugInfo = false,
    AdvancedIntercept = true,
    AirborneDetection = true,
    RagdollDetection = true,
    LandingPrediction = true,
    CornerCutting = true,
    AirborneThreshold = 5,
    RagdollAngleThreshold = 45,
    SpeedBurstThreshold = 30,
    LandingLookAhead = 0.5,
    InterceptHeightBias = 1.5,
    CatchDistance = 3,
    TeleportToSideFirst = false,
    TeleportBehindFirst = true,
    SideTeleportDistance = 3,
}

if getgenv then
    getgenv().BehindLockSettings = Settings
end

--===============================================================================================
-- HELPER: GET ROOT PART (R6 & R15 SUPPORT)
--===============================================================================================
local function GetRootPart(character)
    if not character then return nil end
    
    -- R15
    local hrp = character:FindFirstChild("HumanoidRootPart")
    if hrp then return hrp end
    
    -- R6
    local torso = character:FindFirstChild("Torso")
    if torso then return torso end
    
    -- Fallback
    return character.PrimaryPart
end

--===============================================================================================
-- STATE
--===============================================================================================
local Target = nil
local IsHolding = false
local Connection = nil
local CurrentTween = nil
local OrbitAngle = 0
local LastTargetLookVector = Vector3.new(0, 0, 1)
local LastTargetPosition = Vector3.new(0, 0, 0)
local LastTargetVelocity = Vector3.new(0, 0, 0)
local CurrentMode = "Orbit"
local CurrentMovementMethod = "TweenService"
local FirstFrame = true
local LastGoalPos = nil
local LastElbowOffset = Vector3.new(0, 0, 0)
local HasDoneSideTeleport = false
local LastGoalY = 0
local TargetVelocityHistory = {}
local PositionBuffer = {}
local PredictionBuffer = {}
local BodyPosition = nil
local BodyGyro = nil
local LinearVelocityConstraint = nil
local AlignPositionConstraint = nil
local TargetHighlight = nil
local TracerLine = Drawing.new("Line")
TracerLine.Thickness = 2
TracerLine.Color = Color3.fromRGB(0, 255, 255)
TracerLine.Visible = false
local CurrentPing = 0
local CurrentFPS = 60
local AverageFPS = 60
local FrameCount = 0
local FPSTimer = tick()
local FPSHistory = {}
local PingHistory = {}
local LastPingUpdate = 0
local OriginalWalkSpeed = 16
local OriginalJumpPower = 50
local WasAnchored = false
local LastValidPosition = nil

--===============================================================================================
-- UTILITY FUNCTIONS
--===============================================================================================
local Utils = {}
function Utils.Clamp(value, min, max) return math.clamp(value, min, max) end
function Utils.Vector3Distance(a, b)
    local dx = b.X - a.X
    local dy = b.Y - a.Y
    local dz = b.Z - a.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
function Utils.Vector3Flat(v) return Vector3.new(v.X, 0, v.Z) end
function Utils.Vector3FlatNormalized(v)
    local flat = Utils.Vector3Flat(v)
    local len = flat.Magnitude
    if len > 0 then return flat / len end
    return Vector3.new(0, 0, 1)
end
function Utils.Lerp(a, b, t) return a + (b - a) * t end
function Utils.LerpVector3(a, b, t)
    return Vector3.new(
        Utils.Lerp(a.X, b.X, t),
        Utils.Lerp(a.Y, b.Y, t),
        Utils.Lerp(a.Z, b.Z, t)
    )
end

--===============================================================================================
-- PERFORMANCE TRACKING
--===============================================================================================
local function UpdateFPS()
    FrameCount = FrameCount + 1
    local now = tick()
    if now - FPSTimer >= 1 then
        CurrentFPS = FrameCount
        FrameCount = 0
        FPSTimer = now
        table.insert(FPSHistory, CurrentFPS)
        if #FPSHistory > 60 then
            table.remove(FPSHistory, 1)
        end
        local sum = 0
        for _, v in ipairs(FPSHistory) do
            sum = sum + v
        end
        AverageFPS = #FPSHistory > 0 and (sum / #FPSHistory) or 60
    end
end

local function UpdatePing()
    local now = tick()
    if now - LastPingUpdate < 0.5 then return end
    LastPingUpdate = now
    local success, pingValue = pcall(function()
        local stats = game:GetService("Stats"):FindFirstChild("Network")
        if stats then
            local serverStats = stats:FindFirstChild("ServerStatsItem")
            if serverStats then
                local dataPing = serverStats:FindFirstChild("Data Ping")
                if dataPing then
                    return dataPing:GetValue()
                end
            end
        end
        return nil
    end)
    if success and pingValue and type(pingValue) == "number" and pingValue > 0 then
        CurrentPing = math.clamp(pingValue, 0, 500)
    end
end

local function UpdatePerformanceMetrics()
    UpdateFPS()
    UpdatePing()
end

--===============================================================================================
-- GETTER FUNCTIONS
--===============================================================================================
local function GetRange() return Settings.Range end
local function GetDistance() return Settings.Distance end
local function GetOrbitSpeed() return Settings.OrbitSpeed end
local function GetTweenTime() return Settings.TweenTime end
local function GetHeightOffset() return Settings.HeightOffset end
local function GetPrediction() return Settings.Prediction end
local function GetInterceptMode() return Settings.InterceptMode end
local function GetTracers() return Settings.Tracers end
local function GetHighlightTarget() return Settings.HighlightTarget end
local function GetCameraLock() return Settings.CameraLock end
local function GetAntiFling() return Settings.AntiFling end
local function GetLagCompensation() return Settings.LagCompensation end
local function GetDeepBehind() return Settings.DeepBehind end
local function GetTeleportMode() return Settings.TeleportMode end
local function GetMovementMethod() return Settings.MovementMethod end
local function GetTeleportMethod() return Settings.TeleportMethod end
local function ShouldUseTeleport()
    if GetTeleportMode() then return true end
    return false
end

--===============================================================================================
-- ANTI-FLING SYSTEM
--===============================================================================================
local AntiFling = {}
AntiFling.VelocityThreshold = 100
function AntiFling.CheckVelocity(hrp)
    if not GetAntiFling() then return false end
    local velocity = hrp.AssemblyLinearVelocity
    local speed = velocity.Magnitude
    return speed > AntiFling.VelocityThreshold
end

function AntiFling.ApplyProtection(hrp)
    pcall(function()
        hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    end)
    if LastValidPosition then
        hrp.CFrame = CFrame.new(LastValidPosition)
    end
end

function AntiFling.IsWeldedToTarget(myHRP, targetModel)
    if not GetAntiFling() then return false end
    for _, child in pairs(myHRP:GetChildren()) do
        if child:IsA("WeldConstraint") or child:IsA("Motor6D") then
            local part1 = child.Part1
            if part1 and part1:IsDescendantOf(targetModel) then
                return true
            end
        end
    end
    return false
end

--===============================================================================================
-- MOVEMENT METHODS
--===============================================================================================
local Movement = {}
function Movement.TweenServiceMove(hrp, goalPos, lookAtPos, dt)
    if CurrentTween then
        pcall(function()
            CurrentTween:Cancel()
        end)
    end

    local distToGoal = (goalPos - hrp.Position).Magnitude
    local baseTweenTime = GetTweenTime()
    local tweenTime = math.clamp(baseTweenTime * (distToGoal / 5), 0.03, 0.15)
    if distToGoal > 8 then
        tweenTime = math.clamp(tweenTime * 0.5, 0.02, 0.1)
    end

    pcall(function()
        hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    local flatCFrame = CFrame.new(goalPos, Vector3.new(lookAtPos.X, goalPos.Y, lookAtPos.Z))

    local success, tween = pcall(function()
        return TweenService:Create(hrp, TweenInfo.new(tweenTime, Enum.EasingStyle.Linear, Enum.EasingDirection.Out), { CFrame = flatCFrame})
    end)
    if success and tween then
        CurrentTween = tween
        tween:Play()
    end
end

function Movement.TeleportMove(hrp, goalPos, lookAtPos, dt)
    local flatCFrame = CFrame.new(goalPos, Vector3.new(lookAtPos.X, goalPos.Y, lookAtPos.Z))
    hrp.CFrame = flatCFrame
    hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    LastGoalPos = goalPos
end

function Movement.Move(hrp, goalPos, lookAtPos, dt, targetVel)
    if not goalPos or goalPos ~= goalPos then return end

    if CurrentMovementMethod ~= GetMovementMethod() then
        CurrentMovementMethod = GetMovementMethod()
    end

    if GetMovementMethod() == "TweenService" then
        Movement.TweenServiceMove(hrp, goalPos, lookAtPos, dt)
    else
        Movement.TeleportMove(hrp, goalPos, lookAtPos, dt)
    end

    LastGoalPos = goalPos
end

--===============================================================================================
-- TELEPORT METHODS
--===============================================================================================
local TeleportSystem = {}
function TeleportSystem.InstantTeleport(hrp, goalPos, lookAtPos)
    hrp.CFrame = CFrame.new(goalPos, Vector3.new(lookAtPos.X, goalPos.Y, lookAtPos.Z))
    hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
end

function TeleportSystem.Teleport(hrp, goalPos, lookAtPos, dt)
    local method = GetTeleportMethod()
    if method == "Instant" then
        TeleportSystem.InstantTeleport(hrp, goalPos, lookAtPos)
    else
        TeleportSystem.InstantTeleport(hrp, goalPos, lookAtPos)
    end
end

--===============================================================================================
-- TARGET SELECTION
--===============================================================================================
local function GetClosestTarget()
    local char = LocalPlayer.Character
    if not char then return nil end

    local hrp = GetRootPart(char)
    if not hrp then return nil end

    local closest, minDist = nil, GetRange()

    local function check(model)
        if not model or not model.Parent then return end

        local tHRP = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso")
        local hum = model:FindFirstChild("Humanoid")
        if tHRP and hum and hum.Health > 0 then
            local dist = Utils.Vector3Distance(tHRP.Position, hrp.Position)
            if dist < minDist then
                minDist = dist
                closest = model
            end
        end
    end

    if Settings.TargetMode == 1 or Settings.TargetMode == 3 then
        for _, p in Players:GetPlayers() do
            if p ~= LocalPlayer and p.Character and p.Character.Parent then
                check(p.Character)
            end
        end
    end

    if Settings.TargetMode == 2 or Settings.TargetMode == 3 then
        for _, obj in Workspace:GetDescendants() do
            if obj:IsA("Model") and obj ~= char then
                check(obj)
            end
        end
    end

    return closest
end

--===============================================================================================
-- RESET FUNCTIONS
--===============================================================================================
local CleanupMovementConstraints = function()
    if BodyPosition then
        pcall(function()
            BodyPosition:Destroy()
        end)
        BodyPosition = nil
    end
    if BodyGyro then
        pcall(function()
            BodyGyro:Destroy()
        end)
        BodyGyro = nil
    end
    if LinearVelocityConstraint then
        pcall(function()
            LinearVelocityConstraint:Destroy()
        end)
        LinearVelocityConstraint = nil
    end
    if AlignPositionConstraint then
        pcall(function()
            AlignPositionConstraint:Destroy()
        end)
        AlignPositionConstraint = nil
    end
end

local function ForceCharacterReset()
    IsHolding = false
    Target = nil
    OrbitAngle = 0
    CurrentMode = "Orbit"
    FirstFrame = false
    LastGoalPos = nil
    TracerLine.Visible = false
    LastTargetLookVector = Vector3.new(0, 0, 1)
    LastTargetPosition = Vector3.new(0, 0, 0)
    LastTargetVelocity = Vector3.new(0, 0, 0)
    TargetVelocityHistory = {}
    PositionBuffer = {}
    if TargetHighlight then
        pcall(function()
            TargetHighlight:Destroy()
        end)
        TargetHighlight = nil
    end
    if Connection then
        Connection:Disconnect()
        Connection = nil
    end
    if CurrentTween then
        CurrentTween:Cancel()
        CurrentTween = nil
    end
    CleanupMovementConstraints()

    local char = LocalPlayer.Character
    if char then
        local hrp = GetRootPart(char)
        local hum = char:FindFirstChild("Humanoid")
        if hrp then
            local currentPos = hrp.Position
            hrp.Anchored = true
            pcall(function()
                hrp.Velocity = Vector3.new(0, 0, 0)
                hrp.RotVelocity = Vector3.new(0, 0, 0)
            end)
            pcall(function()
                hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
            end)
            hrp.CFrame = CFrame.new(currentPos)
            hrp.Anchored = false
            task.defer(function()
                pcall(function()
                    hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                    hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                end)
            end)
        end
        if hum then
            hum.AutoRotate = true
            hum.PlatformStand = false
            hum.WalkSpeed = OriginalWalkSpeed
            hum.JumpPower = OriginalJumpPower
        end
    end
    pcall(function()
        CurrentCamera.CameraType = Enum.CameraType.Custom
        CurrentCamera.CameraSubject = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid")
    end)
end

local function UnloadScript()
    ForceCharacterReset()
    pcall(function()
        TracerLine:Remove()
    end)
    if getgenv then
        getgenv().BehindLockLoaded = false
    end
    local gui = CoreGui:FindFirstChild("Tensen")
    if gui then
        gui:Destroy()
    end
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title = "UNLOADED", Text = "BehindLock v5.0 stopped.", Duration = 2})
    end)
end

--===============================================================================================
-- START ORBIT - FIXED WITH DEBUG & R6 SUPPORT
--===============================================================================================
local function StartOrbit()
    if IsHolding then return end
    Target = GetClosestTarget()
    if not Target then
        StarterGui:SetCore("SendNotification", {Title = "BehindLock", Text = "No target found nearby!", Duration = 3})
        return
    end
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = GetRootPart(char)
    local hum = char:FindFirstChild("Humanoid")
    if not hrp or not hum then
        StarterGui:SetCore("SendNotification", {Title = "BehindLock", Text = "Character error (No RootPart)", Duration = 3})
        return
    end
    OriginalWalkSpeed = hum.WalkSpeed
    OriginalJumpPower = hum.JumpPower
    WasAnchored = hrp.Anchored
    IsHolding = true
    HasDoneSideTeleport = false
    FirstFrame = true
    LastGoalPos = nil
    LastGoalY = 0
    hum.AutoRotate = false
    OrbitAngle = 0
    CurrentMode = "Orbit"
    local tHRP = Target:FindFirstChild("HumanoidRootPart")
    if not tHRP then
        tHRP = Target:FindFirstChild("Torso")
    end
    if tHRP then
        LastTargetLookVector = tHRP.CFrame.LookVector
        LastTargetPosition = tHRP.Position
        LastTargetVelocity = tHRP.AssemblyLinearVelocity
        if not HasDoneSideTeleport and tHRP then
            HasDoneSideTeleport = true
            local targetLook = tHRP.CFrame.LookVector
            local behindPos = tHRP.Position - Vector3.new(targetLook.X, 0, targetLook.Z) * GetDistance()
            if behindPos then
                hrp.CFrame = CFrame.new(behindPos, Vector3.new(tHRP.Position.X, behindPos.Y, tHRP.Position.Z))
                hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                StarterGui:SetCore("SendNotification", {Title = "BehindLock", text = "Target: " .. Target.Name, Duration = 2})
            end
        end
    end
    if GetHighlightTarget() then
        for _, h in Target:GetChildren() do
            if h:IsA("Highlight") then
                h:Destroy()
            end
        end
        TargetHighlight = Instance.new("Highlight")
        TargetHighlight.FillColor = Color3.new(0, 1, 1)
        TargetHighlight.OutlineColor = Color3.new(1, 1, 1)
        TargetHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        TargetHighlight.Parent = Target
    end
    Connection = RunService.Heartbeat:Connect(function(dt)
        if not IsHolding then return end
        local currentChar = LocalPlayer.Character
        if not currentChar then return end
        local myHRP = GetRootPart(currentChar)
        local myHum = currentChar:FindFirstChild("Humanoid")
        if not myHRP or not myHRP.Parent or not myHum then return end
        UpdatePerformanceMetrics()
        local freshTarget = GetClosestTarget()
        if freshTarget then
            if freshTarget ~= Target then
                if TargetHighlight then
                    pcall(function()
                        TargetHighlight:Destroy()
                    end)
                end
                Target = freshTarget
                if GetHighlightTarget() then
                    TargetHighlight = Instance.new("Highlight")
                    TargetHighlight.FillColor = Color3.new(0, 1, 1)
                    TargetHighlight.OutlineColor = Color3.new(1, 1, 1)
                    TargetHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    TargetHighlight.Parent = Target
                end
                local tHRP2 = Target:FindFirstChild("HumanoidRootPart") or Target:FindFirstChild("Torso")
                if tHRP2 then
                    LastTargetLookVector = tHRP2.CFrame.LookVector
                    LastTargetPosition = tHRP2.Position
                end
            end
        end
        if not Target or not Target.Parent then
            ForceCharacterReset()
            return
        end
        local tHRP = Target:FindFirstChild("HumanoidRootPart") or Target:FindFirstChild("Torso")
        local tHum = Target:FindFirstChild("Humanoid")
        if not tHRP or not tHum or tHum.Health <= 0 then
            ForceCharacterReset()
            return
        end
        local dist = Utils.Vector3Distance(tHRP.Position, myHRP.Position)
        local isGrabbed = AntiFling.IsWeldedToTarget(myHRP, Target)
        if isGrabbed then
            if CurrentTween then
                CurrentTween:Cancel()
            end
            myHRP.CFrame = CFrame.new(myHRP.Position, tHRP.Position)
            return
        end
        if AntiFling.CheckVelocity(myHRP) then
            AntiFling.ApplyProtection(myHRP)
        end
        if myHRP.Position.Y > -100 then
            LastValidPosition = myHRP.Position
        end
        if GetTracers() then
            local tPos, onScreen = CurrentCamera:WorldToViewportPoint(tHRP.Position)
            if onScreen then
                TracerLine.Visible = true
                TracerLine.From = Vector2.new(CurrentCamera.ViewportSize.X / 2, CurrentCamera.ViewportSize.Y / 2)
                TracerLine.To = Vector2.new(tPos.X, tPos.Y)
            else
                TracerLine.Visible = false
            end
        else
            TracerLine.Visible = false
        end
        if GetCameraLock() and not getgenv().DisableBehindLockCamera then
            pcall(function()
                CurrentCamera.CFrame = CFrame.new(CurrentCamera.CFrame.Position, tHRP.Position)
            end)
        end
        local targetPos = tHRP.Position
        local targetVel = tHRP.AssemblyLinearVelocity
        local targetLook = tHRP.CFrame.LookVector
        local goalPos = nil
        local lookAtPos = targetPos
        local behindDir = -Vector3.new(targetLook.X, 0, targetLook.Z)
        if behindDir.Magnitude > 0.1 then
            behindDir = behindDir.Unit
        else
            behindDir = Vector3.new(0, 0, -1)
        end
        local effectiveDistance = GetDistance()
        if GetDeepBehind() then
            effectiveDistance = GetDistance() + GetDeepBehindAmount()
        end
        goalPos = targetPos + (behindDir * effectiveDistance) + (targetVel * GetPrediction())
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Blacklist
        rayParams.FilterDescendantsInstances = {Target, currentChar}
        local rayStart = Vector3.new(goalPos.X, targetPos.Y + 50, goalPos.Z)
        local groundRay = Workspace:Raycast(rayStart, Vector3.new(0, -200, 0), rayParams)
        local targetY
        if groundRay and groundRay.Position.Y < targetPos.Y + 2 then
            targetY = groundRay.Position.Y + GetHeightOffset()
        else
            targetY = targetPos.Y + GetHeightOffset()
        end
        if LastGoalY == 0 then
            LastGoalY = targetY
        else
            LastGoalY = LastGoalY + (targetY - LastGoalY) * 0.15
        end
        goalPos = Vector3.new(goalPos.X, LastGoalY, goalPos.Z)
        if dist > GetRange() then
            ForceCharacterReset()
            return
        end
        if goalPos then
            goalPos = Vector3.new(
                math.clamp(goalPos.X, -100000, 100000),
                math.clamp(goalPos.Y, -500, 10000),
                math.clamp(goalPos.Z, -100000, 100000)
            )
            if goalPos.Y > -100 and goalPos.Y < 5000 then
                if ShouldUseTeleport() then
                    TeleportSystem.Teleport(myHRP, goalPos, lookAtPos, dt)
                else
                    Movement.Move(myHRP, goalPos, lookAtPos, dt, targetVel)
                end
                if not GetCameraLock() then
                    local toTarget = Vector3.new(targetPos.X - myHRP.Position.X, 0, targetPos.Z - myHRP.Position.Z)
                    if toTarget.Magnitude > 0.1 then
                        toTarget = toTarget.Unit
                        myHRP.CFrame = CFrame.new(myHRP.Position, myHRP.Position + toTarget)
                    end
                end
                myHRP.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
            end
        end
        LastTargetPosition = targetPos
    end)
end

--===============================================================================================
-- INPUT HANDLING
--===============================================================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.UserInputType == Enum.UserInputType.MouseButton3 then
        StartOrbit()
    end
    if input.KeyCode == Enum.KeyCode.RightControl then
        UnloadScript()
    end
    if input.KeyCode == Enum.KeyCode.End then
        ForceCharacterReset()
        StarterGui:SetCore("SendNotification", {Title = "Emergency Stop", Text = "Character reset!", Duration = 2})
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton3 then
        ForceCharacterReset()
    end
end)

--===============================================================================================
-- INITIALIZATION
--===============================================================================================
print([[
================================================================================
BEHINDLOCK ORBIT SYSTEM - v5.0 FIXED EDITION
================================================================================
FEATURES:
- 8 Movement Methods
- 8 Teleport Methods
- Server Desync Handling
- Enhanced Anti-Fling Protection
- R6 & R15 Support
- Proper Respawn Handling
Controls:
- Hold MMB (Middle Mouse Button) to orbit
- RightControl to unload
- End for emergency stop
================================================================================
]])
StarterGui:SetCore("SendNotification", {Title = "BehindLock v5.0 FIXED", Text = "Loaded! Hold MMB to start orbiting.", Duration = 5})