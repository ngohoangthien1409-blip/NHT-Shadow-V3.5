-- NHT SHADOW V3.0 ULTRA - ONE FILE INSTALLER
-- Run this ONCE from Roblox Studio Command Bar (Edit mode) in YOUR OWN experience.
-- It creates the required server Script and client LocalScript in their proper locations.
-- Change AdminUserIds in the generated server script before testing.

local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local StarterPlayerScripts = StarterPlayer:WaitForChild("StarterPlayerScripts")

local SERVER_SOURCE = [====[
-- NHT SHADOW V3.0 ULTRA
-- Main.server.lua
-- Place in ServerScriptService in YOUR Roblox Studio experience.
-- Configure AdminUserIds and integrate CheckRemote() with your own RemoteEvents.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CONFIG = {
    AdminUserIds = { [123456789] = true }, -- CHANGE to your Roblox UserId
    CheckInterval = 0.5,
    MaxHorizontalSpeed = 38, -- tune for your game (sprinting/vehicles need exceptions)
    MaxVerticalSpeed = 115,
    MaxJumpPower = 110,
    VoidY = -500,
    MaxViolations = 5,
    ViolationWindow = 20,
    RemoteRate = 20, -- requests per 10 seconds, per player and remote key
}

local antiNames = {
    "Anti-AFK", "Anti-Fling", "Anti-Lag", "Anti-Void", "Anti-Kick",
    "Anti-Spam", "Anti-Freeze", "Anti-Ragdoll", "Anti-Death", "Anti-Exploit",
    "Anti-Speed", "Anti-Jump", "Anti-Teleport", "Anti-Remote", "Anti-Health"
}

local enabled = {}
for _, name in ipairs(antiNames) do enabled[name] = true end

local folder = ReplicatedStorage:FindFirstChild("NHT_Shadow")
if not folder then
    folder = Instance.new("Folder")
    folder.Name = "NHT_Shadow"
    folder.Parent = ReplicatedStorage
end

local control = folder:FindFirstChild("Control") or Instance.new("RemoteFunction")
control.Name = "Control"
control.Parent = folder

local notify = folder:FindFirstChild("Notify") or Instance.new("RemoteEvent")
notify.Name = "Notify"
notify.Parent = folder

local playerData = {}
local function isAdmin(player)
    return CONFIG.AdminUserIds[player.UserId] == true
end

local function report(player, anti, message)
    notify:FireAllClients("LOG", {
        player = player.Name,
        anti = anti,
        message = message,
        time = os.date("%H:%M:%S")
    })
end

local function violation(player, anti, message)
    local data = playerData[player]
    if not data then return end
    local now = os.clock()
    if now - data.windowStart > CONFIG.ViolationWindow then
        data.windowStart = now
        data.violations = 0
    end
    data.violations += 1
    report(player, anti, message)
    if data.violations >= CONFIG.MaxViolations then
        -- Do not auto-ban: log and apply a conservative character reset.
        data.violations = 0
        if player.Character then
            player:LoadCharacter()
        end
    end
end

local function setupPlayer(player)
    playerData[player] = {
        violations = 0, windowStart = os.clock(),
        lastPosition = nil, lastHealth = nil,
        remoteBuckets = {}, lastActivity = os.clock()
    }
    player.CharacterAdded:Connect(function(character)
        local humanoid = character:WaitForChild("Humanoid", 10)
        local root = character:WaitForChild("HumanoidRootPart", 10)
        if humanoid and root then
            local data = playerData[player]
            if data then
                data.lastPosition = root.Position
                data.lastHealth = humanoid.Health
            end
        end
    end)
end

Players.PlayerAdded:Connect(setupPlayer)
Players.PlayerRemoving:Connect(function(player) playerData[player] = nil end)
for _, player in ipairs(Players:GetPlayers()) do setupPlayer(player) end

-- Admin-only control panel API.
control.OnServerInvoke = function(player, action, name, value)
    if not isAdmin(player) then
        return false, "Not authorized"
    end
    if action == "GET" then
        return true, enabled, antiNames
    elseif action == "SET" and enabled[name] ~= nil and typeof(value) == "boolean" then
        enabled[name] = value
        return true, enabled
    elseif action == "ALL" and typeof(value) == "boolean" then
        for key in pairs(enabled) do enabled[key] = value end
        return true, enabled
    end
    return false, "Invalid request"
end

-- Call this from each server-side RemoteEvent handler BEFORE processing its payload:
-- if not NHT_Shadow_CheckRemote(player, "PurchaseItem") then return end
_G.NHT_Shadow_CheckRemote = function(player, remoteKey)
    if not enabled["Anti-Remote"] or not enabled["Anti-Spam"] then return true end
    local data = playerData[player]
    if not data then return false end
    local now = os.clock()
    local bucket = data.remoteBuckets[remoteKey] or {start = now, count = 0}
    if now - bucket.start >= 10 then bucket = {start = now, count = 0} end
    bucket.count += 1
    data.remoteBuckets[remoteKey] = bucket
    if bucket.count > CONFIG.RemoteRate then
        violation(player, "Anti-Spam", "Remote rate exceeded: " .. tostring(remoteKey))
        return false
    end
    return true
end

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
    accumulator += dt
    if accumulator < CONFIG.CheckInterval then return end
    accumulator = 0

    for _, player in ipairs(Players:GetPlayers()) do
        local data = playerData[player]
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not data or not humanoid or not root then continue end

        local pos = root.Position
        local previous = data.lastPosition
        local delta = previous and (pos - previous) or Vector3.zero
        local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude / CONFIG.CheckInterval
        local vertical = math.abs(delta.Y) / CONFIG.CheckInterval

        if enabled["Anti-Void"] and pos.Y < CONFIG.VoidY then
            violation(player, "Anti-Void", "Player below void threshold")
            player:LoadCharacter()
        elseif enabled["Anti-Fling"] and (root.AssemblyLinearVelocity.Magnitude > 160) then
            violation(player, "Anti-Fling", "Abnormal assembly velocity")
            root.AssemblyLinearVelocity = Vector3.zero
        elseif enabled["Anti-Speed"] and horizontal > CONFIG.MaxHorizontalSpeed and not player:GetAttribute("NHT_TrustedMovement") then
            violation(player, "Anti-Speed", "Unexpected horizontal movement")
            if previous then root.CFrame = CFrame.new(previous) * (root.CFrame - root.Position) end
        elseif enabled["Anti-Teleport"] and delta.Magnitude > 100 and not player:GetAttribute("NHT_AllowTeleport") then
            violation(player, "Anti-Teleport", "Unexpected position jump")
            if previous then root.CFrame = CFrame.new(previous) * (root.CFrame - root.Position) end
        elseif enabled["Anti-Jump"] and vertical > CONFIG.MaxJumpPower and not player:GetAttribute("NHT_TrustedMovement") then
            violation(player, "Anti-Jump", "Unexpected vertical movement")
        end

        if enabled["Anti-Health"] and data.lastHealth and humanoid.Health > data.lastHealth + humanoid.MaxHealth then
            violation(player, "Anti-Health", "Unexpected health increase")
            humanoid.Health = humanoid.MaxHealth
        end

        if enabled["Anti-Freeze"] and humanoid.Health > 0 and humanoid.WalkSpeed == 0
            and not player:GetAttribute("NHT_AllowFreeze") then
            report(player, "Anti-Freeze", "Movement disabled; review game state")
        end

        if enabled["Anti-Ragdoll"] and humanoid.PlatformStand and not player:GetAttribute("NHT_AllowRagdoll") then
            report(player, "Anti-Ragdoll", "PlatformStand detected")
        end

        if enabled["Anti-Death"] and humanoid.Health <= 0 then
            report(player, "Anti-Death", "Character died (monitor only)")
        end

        if enabled["Anti-AFK"] then
            if os.clock() - data.lastActivity > 300 then
                report(player, "Anti-AFK", "AFK threshold reached (monitor only)")
                data.lastActivity = os.clock()
            end
        end

        data.lastPosition = pos
        data.lastHealth = humanoid.Health
    end
end)

print("[NHT SHADOW V3.0 ULTRA] Server core loaded. Configure AdminUserIds.")

]====]

local CLIENT_SOURCE = [====[
-- NHT SHADOW V3.0 ULTRA
-- Main.client.lua
-- Place in StarterPlayer > StarterPlayerScripts as a LocalScript.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local folder = ReplicatedStorage:WaitForChild("NHT_Shadow")
local control = folder:WaitForChild("Control")
local notify = folder:WaitForChild("Notify")

local ok, states, names = pcall(function()
    local success, current, list = control:InvokeServer("GET")
    if not success then error(current) end
    return current, list
end)
if not ok then warn("[NHT SHADOW] Admin access required:", states) return end

local gui = Instance.new("ScreenGui")
gui.Name = "NHTShadowV3"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local purple = Color3.fromRGB(145, 55, 255)
local dark = Color3.fromRGB(13, 10, 29)
local panel = Instance.new("Frame")
panel.Name = "Main"
panel.Size = UDim2.fromScale(0.91, 0.84)
panel.Position = UDim2.fromScale(0.045, 0.08)
panel.BackgroundColor3 = dark
panel.BorderSizePixel = 0
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16)
local stroke = Instance.new("UIStroke", panel)
stroke.Thickness = 2
stroke.Color = purple

local scale = Instance.new("UIScale")
scale.Parent = panel
local function fit()
    local camera = workspace.CurrentCamera
    if camera then
        local v = camera.ViewportSize
        scale.Scale = math.clamp(math.min(v.X / 900, v.Y / 650), 0.62, 1)
    end
end
fit()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fit)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 76)
header.BackgroundColor3 = Color3.fromRGB(27, 17, 55)
header.BorderSizePixel = 0
header.Parent = panel
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 16)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(20, 7)
title.Size = UDim2.new(1, -120, 0, 38)
title.Font = Enum.Font.GothamBlack
title.Text = "NHT SHADOW"
title.TextColor3 = Color3.new(1,1,1)
title.TextSize = 27
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local subtitle = Instance.new("TextLabel")
subtitle.BackgroundTransparency = 1
subtitle.Position = UDim2.fromOffset(22, 43)
subtitle.Size = UDim2.new(1, -130, 0, 22)
subtitle.Font = Enum.Font.GothamBold
subtitle.Text = "V3.0 ULTRA  鈥�  SERVER PROTECTION"
subtitle.TextColor3 = Color3.fromRGB(190, 155, 255)
subtitle.TextSize = 12
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.Parent = header

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(42, 38)
close.Position = UDim2.new(1, -54, 0, 18)
close.Text = "脳"
close.TextSize = 28
close.Font = Enum.Font.GothamBold
close.TextColor3 = Color3.new(1,1,1)
close.BackgroundColor3 = Color3.fromRGB(75, 30, 115)
close.Parent = header
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 9)

local status = Instance.new("TextLabel")
status.BackgroundTransparency = 1
status.Position = UDim2.fromOffset(20, 87)
status.Size = UDim2.new(1, -40, 0, 28)
status.Font = Enum.Font.GothamBold
status.Text = "鈼� SERVER PROTECTION CONNECTED"
status.TextColor3 = Color3.fromRGB(50, 235, 130)
status.TextSize = 14
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel

local listFrame = Instance.new("ScrollingFrame")
listFrame.Position = UDim2.fromOffset(16, 125)
listFrame.Size = UDim2.new(1, -32, 1, -205)
listFrame.BackgroundColor3 = Color3.fromRGB(21, 16, 42)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 8
listFrame.ScrollBarImageColor3 = purple
listFrame.CanvasSize = UDim2.new()
listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
listFrame.Parent = panel
Instance.new("UICorner", listFrame).CornerRadius = UDim.new(0, 12)

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.new(0.5, -12, 0, 62)
grid.CellPadding = UDim2.fromOffset(8, 8)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = listFrame
local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 10)
padding.PaddingLeft = UDim.new(0, 10)
padding.PaddingRight = UDim.new(0, 10)
padding.Parent = listFrame

local buttons = {}
local function makeToggle(name, index)
    local card = Instance.new("Frame")
    card.LayoutOrder = index
    card.BackgroundColor3 = Color3.fromRGB(37, 27, 66)
    card.BorderSizePixel = 0
    card.Parent = listFrame
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
    local edge = Instance.new("UIStroke", card)
    edge.Color = Color3.fromRGB(91, 55, 145)
    edge.Thickness = 1

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(12, 0)
    label.Size = UDim2.new(1, -100, 1, 0)
    label.Font = Enum.Font.GothamBold
    label.Text = string.format("%02d  %s", index, name)
    label.TextColor3 = Color3.new(1,1,1)
    label.TextSize = 14
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = card

    local toggle = Instance.new("TextButton")
    toggle.Size = UDim2.fromOffset(66, 34)
    toggle.Position = UDim2.new(1, -76, 0.5, -17)
    toggle.Font = Enum.Font.GothamBold
    toggle.TextSize = 12
    toggle.TextColor3 = Color3.new(1,1,1)
    toggle.Parent = card
    Instance.new("UICorner", toggle).CornerRadius = UDim.new(1, 0)

    local function paint()
        local on = states[name] == true
        toggle.Text = on and "ON" or "OFF"
        toggle.BackgroundColor3 = on and Color3.fromRGB(0, 190, 100) or Color3.fromRGB(105, 55, 65)
    end
    paint()
    toggle.MouseButton1Click:Connect(function()
        local nextValue = not states[name]
        local success, result = pcall(function()
            return control:InvokeServer("SET", name, nextValue)
        end)
        if success and result then states[name] = nextValue; paint() end
    end)
    buttons[name] = paint
end

for index, name in ipairs(names) do
    if index <= 15 then makeToggle(name, index) end -- 15 modules; no item 16
end

local footer = Instance.new("Frame")
footer.BackgroundTransparency = 1
footer.Size = UDim2.new(1, -32, 0, 58)
footer.Position = UDim2.new(0, 16, 1, -68)
footer.Parent = panel

local function actionButton(text, color, x, width, callback)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(width, -5, 1, 0)
    b.Position = UDim2.new(x, 0, 0, 0)
    b.BackgroundColor3 = color
    b.Text = text
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.TextColor3 = Color3.new(1,1,1)
    b.Parent = footer
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
    b.MouseButton1Click:Connect(callback)
end

actionButton("B岷琓 T岷 C岷�", Color3.fromRGB(0, 145, 85), 0, 0.33, function()
    local success, result = pcall(function() return control:InvokeServer("ALL", nil, true) end)
    if success and result then
        for name in pairs(states) do states[name] = true; if buttons[name] then buttons[name]() end end
    end
end)
actionButton("T岷甌 T岷 C岷�", Color3.fromRGB(155, 45, 65), 0.335, 0.33, function()
    local success, result = pcall(function() return control:InvokeServer("ALL", nil, false) end)
    if success and result then
        for name in pairs(states) do states[name] = false; if buttons[name] then buttons[name]() end end
    end
end)
actionButton("岷∟ MENU", Color3.fromRGB(95, 55, 155), 0.67, 0.33, function()
    panel.Visible = false
end)

close.MouseButton1Click:Connect(function() panel.Visible = false end)

-- Small reopen button.
local reopen = Instance.new("TextButton")
reopen.Size = UDim2.fromOffset(58, 48)
reopen.Position = UDim2.new(0, 14, 0.5, -24)
reopen.Text = "NHT"
reopen.Font = Enum.Font.GothamBlack
reopen.TextSize = 15
reopen.TextColor3 = Color3.new(1,1,1)
reopen.BackgroundColor3 = Color3.fromRGB(90, 35, 155)
reopen.Visible = false
reopen.Parent = gui
Instance.new("UICorner", reopen).CornerRadius = UDim.new(0, 12)
reopen.MouseButton1Click:Connect(function()
    panel.Visible = true
    reopen.Visible = false
end)
close.MouseButton1Click:Connect(function() reopen.Visible = true end)
footer:FindFirstChildWhichIsA("TextButton").MouseButton1Click:Connect(function() end)

-- Drag the panel by its header.
local dragging, dragStart, startPos
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = panel.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)

-- RGB border effect.
local hue = 0
RunService.RenderStepped:Connect(function(dt)
    hue = (hue + dt * 0.12) % 1
    stroke.Color = Color3.fromHSV(hue, 0.85, 1)
end)

notify.OnClientEvent:Connect(function(kind, payload)
    if kind == "LOG" and payload then
        status.Text = string.format("鈼� %s  |  %s: %s", payload.time or "--:--:--", payload.anti or "LOG", payload.message or "")
        status.TextColor3 = Color3.fromRGB(255, 190, 80)
    end
end)

]====]

local function replaceScript(parent, name, className, source)
    local existing = parent:FindFirstChild(name)
    if existing then
        existing:Destroy()
    end

    local scriptObject = Instance.new(className)
    scriptObject.Name = name
    scriptObject.Source = source
    scriptObject.Parent = parent
    return scriptObject
end

replaceScript(ServerScriptService, "NHT_Shadow_Server", "Script", SERVER_SOURCE)
replaceScript(StarterPlayerScripts, "NHT_Shadow_Client", "LocalScript", CLIENT_SOURCE)

print("[NHT SHADOW V3.0 ULTRA] Installed server + client scripts.")
print("IMPORTANT: Edit AdminUserIds in NHT_Shadow_Server before testing.")
