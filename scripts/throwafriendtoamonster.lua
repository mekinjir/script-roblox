if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser
pcall(function() VirtualUser = game:GetService("VirtualUser") end)
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local TARGET_PLACE_ID = 135753683017288

-- Early map guard: stop the hub from loading in unsupported places.
if game.PlaceId ~= TARGET_PLACE_ID then
    local guardGui = Instance.new("ScreenGui")
    guardGui.Name = "MEKI_MAP_GUARD"
    guardGui.IgnoreGuiInset = true
    guardGui.ResetOnSpawn = false
    guardGui.DisplayOrder = 1000000

    local parent
    pcall(function() guardGui.Parent = game:GetService("CoreGui"); parent = guardGui.Parent end)
    if not parent then
        local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
        guardGui.Parent = playerGui
    end

    local bg = Instance.new("Frame")
    bg.Size = UDim2.fromScale(1, 1)
    bg.BackgroundColor3 = Color3.fromRGB(10, 11, 16)
    bg.BorderSizePixel = 0
    bg.Parent = guardGui

    local panel = Instance.new("Frame")
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.Size = UDim2.new(0.86, 0, 0, 245)
    panel.BackgroundColor3 = Color3.fromRGB(23, 25, 34)
    panel.BorderSizePixel = 0
    panel.Parent = bg
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
    local stroke = Instance.new("UIStroke", panel)
    stroke.Thickness = 2
    stroke.Color = Color3.fromRGB(255, 75, 85)

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.new(0, 18, 0, 24)
    title.Size = UDim2.new(1, -36, 0, 42)
    title.Font = Enum.Font.GothamBlack
    title.Text = "UNSUPPORTED MAP"
    title.TextColor3 = Color3.fromRGB(255, 85, 95)
    title.TextSize = 23
    title.Parent = panel

    local desc = Instance.new("TextLabel")
    desc.BackgroundTransparency = 1
    desc.Position = UDim2.new(0, 22, 0, 78)
    desc.Size = UDim2.new(1, -44, 0, 58)
    desc.Font = Enum.Font.GothamMedium
    desc.Text = "Script ini tidak support map ini.\nSilakan teleport ke map yang didukung MEKI HUB."
    desc.TextColor3 = Color3.fromRGB(220, 223, 232)
    desc.TextSize = 14
    desc.TextWrapped = true
    desc.Parent = panel

    local teleportBtn = Instance.new("TextButton")
    teleportBtn.Position = UDim2.new(0, 22, 1, -68)
    teleportBtn.Size = UDim2.new(1, -44, 0, 46)
    teleportBtn.BackgroundColor3 = Color3.fromRGB(255, 75, 85)
    teleportBtn.BorderSizePixel = 0
    teleportBtn.Font = Enum.Font.GothamBold
    teleportBtn.Text = "TELEPORT TO SUPPORTED MAP"
    teleportBtn.TextColor3 = Color3.new(1, 1, 1)
    teleportBtn.TextSize = 13
    teleportBtn.Parent = panel
    Instance.new("UICorner", teleportBtn).CornerRadius = UDim.new(0, 9)

    teleportBtn.Activated:Connect(function()
        teleportBtn.Text = "TELEPORTING..."
        teleportBtn.Active = false
        local ok = pcall(function()
            TeleportService:Teleport(TARGET_PLACE_ID, Players.LocalPlayer)
        end)
        if not ok then
            teleportBtn.Text = "TELEPORT FAILED - TRY AGAIN"
            teleportBtn.Active = true
        end
    end)
    return
end

-- Visual bootstrap/debug panel. This also makes startup failures visible without an executor console.
local bootstrapGui = Instance.new("ScreenGui")
bootstrapGui.Name = "MEKI_BOOT_STATUS"
bootstrapGui.ResetOnSpawn = false
bootstrapGui.IgnoreGuiInset = true
bootstrapGui.DisplayOrder = 1000001
bootstrapGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
local bootstrapLabel = Instance.new("TextLabel")
bootstrapLabel.Name = "Status"
bootstrapLabel.AnchorPoint = Vector2.new(0.5, 0)
bootstrapLabel.Position = UDim2.new(0.5, 0, 0, 18)
bootstrapLabel.Size = UDim2.new(0.9, 0, 0, 42)
bootstrapLabel.BackgroundColor3 = Color3.fromRGB(20, 23, 32)
bootstrapLabel.TextColor3 = Color3.new(1, 1, 1)
bootstrapLabel.Font = Enum.Font.GothamBold
bootstrapLabel.TextSize = 14
bootstrapLabel.Text = "MEKI HUB: LOADING..."
bootstrapLabel.Parent = bootstrapGui
Instance.new("UICorner", bootstrapLabel).CornerRadius = UDim.new(0, 9)

local initOk, initError = xpcall(function()
local CONFIG = {
    AutoFarm = false,
    EquipBestLoop = false,
    X2BoostLoop = false,
    TapsPerStep = 4,
    TapInterval = 0.04,
    SkipInterval = 0.06,
    PulseInterval = 0.12,
    EquipBestInterval = 0.5,
    X2BoostInterval = 0.25,
    TeleportCheckInterval = 0.4,
    CacheRefreshInterval = 1,
    DriftThreshold = 6.5,
    UseServerClock = true,
    ThrowChildIndex = 14,
    TeleportOffset = Vector3.new(0, 2.4, 0),
}

local THEMES = {
    {Name="Blue", Accent=Color3.fromRGB(0, 120, 255), Soft=Color3.fromRGB(28, 48, 78)},
    {Name="Purple", Accent=Color3.fromRGB(157, 92, 255), Soft=Color3.fromRGB(55, 39, 78)},
    {Name="Green", Accent=Color3.fromRGB(45, 200, 125), Soft=Color3.fromRGB(30, 65, 52)},
    {Name="Red", Accent=Color3.fromRGB(245, 75, 85), Soft=Color3.fromRGB(75, 38, 43)},
    {Name="Orange", Accent=Color3.fromRGB(255, 145, 55), Soft=Color3.fromRGB(78, 52, 32)},
}
local themeIndex = 1
local running, minimized = true, false
local currentTab = "HOME"
local lastAntiAfk = 0
local ANTI_AFK_INTERVAL = 600
local rejoinBusy = false
local webhookUrl = ""
local farmStartedAt = 0
local caughtWebhookConnected = false

local ThrowRemote, MonsterRemote, StandRemote
local cachedThrowTarget, cachedThrowPart, cachedThrowPrompts, cachedThrowClicks
local lastThrowCacheTime = 0
local savedWalkSpeed, savedJumpPower, savedJumpHeight, savedUseJumpPower

local function getUiParent()
    -- PlayerGui is the most compatible parent for mobile executors such as Arceus X Neo.
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function notify(title, message, duration)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = title, Text = message, Duration = duration or 4
        })
    end)
end

local function sendFarmWebhook(data)
    if webhookUrl == "" or type(data) ~= "table" then return end
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if type(req) ~= "function" then
        notify("MEKI HUB", "Executor tidak menyediakan HTTP request untuk webhook.")
        return
    end

    local monsterName = tostring(data.Name or data.MonsterId or "Unknown")
    local income = tonumber(data.Income)
    local elapsed = farmStartedAt > 0 and math.max(0, math.floor(os.clock() - farmStartedAt)) or 0
    local duration = string.format("%02d:%02d:%02d", math.floor(elapsed/3600), math.floor((elapsed%3600)/60), elapsed%60)
    local function fmt(v)
        if v == nil then return "N/A" end
        if type(v) == "number" then return string.format("%.0f", v) end
        return tostring(v)
    end

    local embed = {
        title = "MEKI HUB • FARM CAUGHT",
        color = 5763719,
        fields = {
            {name="Player", value=LocalPlayer.Name, inline=true},
            {name="Monster", value=monsterName, inline=true},
            {name="Monster Income", value=income and (fmt(income).."/s") or "N/A", inline=true},
            {name="Rarity", value=tostring(data.Rarity or "N/A"), inline=true},
            {name="Variant", value=tostring(data.Variant or "Normal"), inline=true},
            {name="Farm Duration", value=duration, inline=true},
        },
        timestamp = DateTime.now():ToIsoDate(),
        footer = {text="MEKI HUB | Throw a Friend for Monsters"}
    }
    local payload = HttpService:JSONEncode({embeds={embed}})
    task.spawn(function()
        pcall(function()
            req({Url=webhookUrl, Method="POST", Headers={["Content-Type"]="application/json"}, Body=payload})
        end)
    end)
end

local function getRootPart()
    local char = LocalPlayer.Character
    if not char then return nil, nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp or not hrp:IsA("BasePart") then return nil, hum end
    return hrp, hum
end

local function captureDefaults(hum)
    if not hum then return end
    savedWalkSpeed = savedWalkSpeed or (hum.WalkSpeed > 0 and hum.WalkSpeed or 16)
    if hum.UseJumpPower then
        savedUseJumpPower = true
        savedJumpPower = savedJumpPower or (hum.JumpPower > 0 and hum.JumpPower or 50)
    else
        savedUseJumpPower = false
        savedJumpHeight = savedJumpHeight or (hum.JumpHeight > 0 and hum.JumpHeight or 7.2)
    end
end

local function invalidateThrowCache()
    cachedThrowTarget, cachedThrowPart, cachedThrowPrompts, cachedThrowClicks = nil, nil, nil, nil
    lastThrowCacheTime = 0
end

local function collectInteractables(root)
    local prompts, clicks = {}, {}
    if not root then return prompts, clicks end
    for _, obj in ipairs(root:GetDescendants()) do
        if obj:IsA("ProximityPrompt") then
            pcall(function() obj.MaxActivationDistance = math.max(obj.MaxActivationDistance, 1000000) end)
            table.insert(prompts, obj)
        elseif obj:IsA("ClickDetector") then
            table.insert(clicks, obj)
        end
    end
    return prompts, clicks
end

local function findPart(node)
    if not node then return nil end
    if node:IsA("BasePart") then return node end
    if node:IsA("Model") and node.PrimaryPart then return node.PrimaryPart end
    return node:FindFirstChildWhichIsA("BasePart", true)
end

local function resolveThrowTarget(force)
    local now = os.clock()
    if not force and cachedThrowTarget and cachedThrowTarget.Parent and cachedThrowPart and cachedThrowPart.Parent and now-lastThrowCacheTime < CONFIG.CacheRefreshInterval then
        return cachedThrowTarget
    end
    local map = workspace:FindFirstChild("Map")
    local base = map and map:FindFirstChild("Base")
    local folder = base and base:FindFirstChild("Throw")
    if not folder then invalidateThrowCache(); return nil end
    local children = folder:GetChildren()
    local node = children[CONFIG.ThrowChildIndex]
    if not node then
        for _, item in ipairs(children) do if findPart(item) then node=item; break end end
    end
    local part = findPart(node)
    if not node or not part then invalidateThrowCache(); return nil end
    local root = node:IsA("BasePart") and node or (node.Parent and node.Parent:IsA("Model") and node.Parent or node)
    cachedThrowTarget, cachedThrowPart = node, part
    cachedThrowPrompts, cachedThrowClicks = collectInteractables(root)
    lastThrowCacheTime = now
    return node
end

local function targetCFrame(node)
    if not node then return nil end
    if cachedThrowPart and cachedThrowPart.Parent then return cachedThrowPart.CFrame end
    if node:IsA("BasePart") then return node.CFrame end
    if node:IsA("Model") then
        local ok, cf = pcall(function() return node:GetPivot() end)
        if ok then return cf end
    end
    local part = findPart(node)
    return part and part.CFrame
end

local function teleportToTarget(cf, force)
    if typeof(cf) ~= "CFrame" then return end
    local hrp, hum = getRootPart()
    if not hrp then return end
    if hum then pcall(function() hum.Sit=false; hum.PlatformStand=false end) end
    local pos = cf.Position + CONFIG.TeleportOffset
    local dist = (Vector3.new(hrp.Position.X,0,hrp.Position.Z)-Vector3.new(pos.X,0,pos.Z)).Magnitude
    if not force and dist <= CONFIG.DriftThreshold and hrp.Position.Y >= pos.Y-2.6 then return end
    pcall(function()
        hrp.Anchored = false
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        hrp.CFrame = CFrame.new(pos)
    end)
end

local function pulseTarget()
    if cachedThrowPrompts and type(fireproximityprompt)=="function" then
        for _, prompt in ipairs(cachedThrowPrompts) do if prompt and prompt.Parent then pcall(fireproximityprompt,prompt) end end
    end
    if cachedThrowClicks and type(fireclickdetector)=="function" then
        for _, click in ipairs(cachedThrowClicks) do if click and click.Parent then pcall(fireclickdetector,click) end end
    end
    local hrp = select(1,getRootPart())
    if hrp and cachedThrowPart and cachedThrowPart.Parent and type(firetouchinterest)=="function" then
        pcall(function() firetouchinterest(hrp,cachedThrowPart,0); firetouchinterest(hrp,cachedThrowPart,1) end)
    end
end

local function fireRemote(remote, ...)
    if not remote or not remote.Parent or not remote:IsA("RemoteEvent") then return false end
    local args = {...}
    return pcall(function() remote:FireServer(table.unpack(args)) end)
end
local function fireThrowStep(shouldSkip)
    if not ThrowRemote or not ThrowRemote.Parent then
        local shared = ReplicatedStorage:FindFirstChild("Shared")
        local remotes = shared and shared:FindFirstChild("Remotes")
        ThrowRemote = remotes and remotes:FindFirstChild("Throw")
    end
    if not ThrowRemote then return end
    local stamp = CONFIG.UseServerClock and workspace:GetServerTimeNow() or tick()
    for _=1,CONFIG.TapsPerStep do pcall(function() ThrowRemote:FireServer("Tap",stamp) end) end
    if shouldSkip then pcall(function() ThrowRemote:FireServer("Skip") end) end
end

local function doServerHop()
    notify("MEKI HUB", "Mencari server dengan pemain paling sedikit...")
    task.spawn(function()
        local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
        local ok, data = pcall(function()
            local raw = game:HttpGet(url)
            return HttpService:JSONDecode(raw)
        end)
        if not ok or type(data)~="table" or type(data.data)~="table" then
            notify("SERVER HOP", "Gagal mengambil daftar server. Coba lagi.")
            return
        end
        local chosen, minPlayers = nil, math.huge
        for _, server in ipairs(data.data) do
            local playing = tonumber(server.playing) or math.huge
            if server.id ~= game.JobId and playing < (tonumber(server.maxPlayers) or 0) and playing < minPlayers then
                chosen, minPlayers = server.id, playing
            end
        end
        if chosen then
            pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, chosen, LocalPlayer) end)
        else
            notify("SERVER HOP", "Tidak menemukan server publik lain yang tersedia.")
        end
    end)
end

local function doRejoin()
    if rejoinBusy then return end
    rejoinBusy = true
    notify("MEKI HUB", "Mencoba masuk kembali ke server...")
    task.delay(1, function()
        local ok = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
        if not ok then pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end) end
        task.delay(8, function() rejoinBusy=false end)
    end)
end

-- Anti-AFK: aktif otomatis, tidak memiliki tombol UI.
LocalPlayer.Idled:Connect(function()
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new(0,0))
    end)
    lastAntiAfk = os.clock()
end)

-- Auto-rejoin: otomatis mencoba kembali jika Roblox melaporkan teleport gagal.
TeleportService.TeleportInitFailed:Connect(function(player, result, message)
    if player == LocalPlayer and running then
        task.delay(3, function()
            if running then
                rejoinBusy = false
                pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
            end
        end)
    end
end)

if LocalPlayer.Character then captureDefaults(LocalPlayer.Character:FindFirstChildOfClass("Humanoid")) end
LocalPlayer.CharacterAdded:Connect(function(char)
    savedWalkSpeed, savedJumpPower, savedJumpHeight, savedUseJumpPower = nil,nil,nil,nil
    invalidateThrowCache()
    captureDefaults(char:WaitForChild("Humanoid",5))
end)

-- Map guard
local uiParent = getUiParent()
local old = uiParent:FindFirstChild("MEKI_HUB_UI")
if old then old:Destroy() end
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "MEKI_HUB_UI"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 99999
ScreenGui.Parent = uiParent

local MainFrame = Instance.new("Frame")
MainFrame.Name="MainFrame"
local camera = workspace.CurrentCamera
local viewport = camera and camera.ViewportSize or Vector2.new(900,600)
local landscape = viewport.X >= viewport.Y
local frameW = math.clamp(math.floor(viewport.X * (landscape and 0.52 or 0.90)), 320, 820)
local frameH = math.clamp(math.floor(viewport.Y * (landscape and 0.78 or 0.78)), 300, 590)
MainFrame.Size=UDim2.fromOffset(frameW,frameH)
MainFrame.Position=UDim2.new(0.5,-frameW/2,0.5,-frameH/2)
MainFrame.BackgroundColor3=Color3.fromRGB(14,15,20)
MainFrame.BorderSizePixel=0
MainFrame.ClipsDescendants=true
MainFrame.Active=true
MainFrame.Parent=ScreenGui
local function resizeHub()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local v = cam.ViewportSize
    local isLandscape = v.X >= v.Y
    local w = math.clamp(math.floor(v.X * (isLandscape and 0.52 or 0.90)), 320, 820)
    local h = math.clamp(math.floor(v.Y * 0.78), 300, 590)
    MainFrame.Size = UDim2.fromOffset(w,h)
    MainFrame.Position = UDim2.new(0.5,-w/2,0.5,-h/2)
end
if workspace.CurrentCamera then
    workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resizeHub)
end
Instance.new("UICorner",MainFrame).CornerRadius=UDim.new(0,9)
local outline=Instance.new("UIStroke",MainFrame); outline.Thickness=1.5; outline.Color=THEMES[1].Accent

local TopBar=Instance.new("Frame",MainFrame)
TopBar.Size=UDim2.new(1,0,0,58); TopBar.BackgroundColor3=Color3.fromRGB(21,23,31); TopBar.BorderSizePixel=0
Instance.new("UICorner",TopBar).CornerRadius=UDim.new(0,9)
local topFill=Instance.new("Frame",TopBar); topFill.Size=UDim2.new(1,0,0,12); topFill.Position=UDim2.new(0,0,1,-12); topFill.BackgroundColor3=TopBar.BackgroundColor3; topFill.BorderSizePixel=0
local Brand=Instance.new("TextLabel",TopBar)
Brand.Size=UDim2.fromOffset(105,48); Brand.Position=UDim2.fromOffset(15,5); Brand.BackgroundTransparency=1
Brand.Text="Meki Hub"; Brand.TextColor3=Color3.new(1,1,1); Brand.TextSize=19; Brand.Font=Enum.Font.GothamBlack; Brand.TextXAlignment=Enum.TextXAlignment.Left
local Badge=Instance.new("TextLabel",TopBar)
Badge.Size=UDim2.fromOffset(112,24); Badge.Position=UDim2.fromOffset(125,17); Badge.BackgroundColor3=THEMES[1].Accent
Badge.Text="V3 FREEMIUM"; Badge.TextColor3=Color3.new(1,1,1); Badge.TextSize=11; Badge.Font=Enum.Font.GothamBold
Instance.new("UICorner",Badge).CornerRadius=UDim.new(1,0)
local StatsText=Instance.new("TextLabel",TopBar)
StatsText.Size=UDim2.fromOffset(115,24); StatsText.Position=UDim2.new(1,-158,0,17); StatsText.BackgroundTransparency=1
StatsText.Text="-- FPS | -- ms"; StatsText.TextColor3=Color3.fromRGB(160,165,178); StatsText.TextSize=11; StatsText.Font=Enum.Font.GothamMedium; StatsText.TextXAlignment=Enum.TextXAlignment.Right
local MinBtn=Instance.new("TextButton",TopBar)
MinBtn.Size=UDim2.fromOffset(28,28); MinBtn.Position=UDim2.new(1,-38,0,15); MinBtn.BackgroundTransparency=1; MinBtn.Text="—"; MinBtn.TextColor3=Color3.new(1,1,1); MinBtn.TextSize=18; MinBtn.Font=Enum.Font.GothamBold

local Sidebar=Instance.new("Frame",MainFrame)
Sidebar.Position=UDim2.fromOffset(0,58); Sidebar.Size=UDim2.new(0,145,1,-58); Sidebar.BackgroundColor3=Color3.fromRGB(20,22,29); Sidebar.BorderSizePixel=0
local Content=Instance.new("Frame",MainFrame)
Content.Position=UDim2.fromOffset(145,58); Content.Size=UDim2.new(1,-145,1,-58); Content.BackgroundColor3=Color3.fromRGB(14,15,20); Content.BorderSizePixel=0

local function label(parent,text,size,pos,font,color)
    local x=Instance.new("TextLabel",parent); x.BackgroundTransparency=1; x.Text=text; x.Size=size; x.Position=pos
    x.Font=font or Enum.Font.GothamMedium; x.TextColor3=color or Color3.fromRGB(235,237,242); x.TextSize=13; x.TextXAlignment=Enum.TextXAlignment.Left; x.TextYAlignment=Enum.TextYAlignment.Center
    return x
end
local pages={}
local tabButtons={}
local function createPage(name)
    local page=Instance.new("ScrollingFrame",Content); page.Name=name; page.Size=UDim2.new(1,-18,1,-18); page.Position=UDim2.fromOffset(9,9)
    page.BackgroundTransparency=1; page.BorderSizePixel=0; page.ScrollBarThickness=3; page.ScrollBarImageColor3=THEMES[1].Accent; page.CanvasSize=UDim2.new(0,0,0,0); page.Visible=false
    local layout=Instance.new("UIListLayout",page); layout.Padding=UDim.new(0,9); layout.SortOrder=Enum.SortOrder.LayoutOrder
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() page.CanvasSize=UDim2.new(0,0,0,layout.AbsoluteContentSize.Y+8) end)
    pages[name]=page; return page
end
local function card(parent,height)
    local f=Instance.new("Frame",parent); f.Size=UDim2.new(1,-2,0,height); f.BackgroundColor3=Color3.fromRGB(26,29,38); f.BorderSizePixel=0
    Instance.new("UICorner",f).CornerRadius=UDim.new(0,8)
    return f
end
local function makeTab(name,order)
    local b=Instance.new("TextButton",Sidebar); b.Size=UDim2.new(1,-12,0,42); b.Position=UDim2.fromOffset(6,10+(order-1)*50)
    b.BackgroundColor3=Color3.fromRGB(20,22,29); b.BorderSizePixel=0; b.Text=name; b.TextColor3=Color3.fromRGB(155,160,173); b.TextSize=14; b.Font=Enum.Font.GothamBold
    Instance.new("UICorner",b).CornerRadius=UDim.new(0,7)
    tabButtons[name]=b
    b.MouseButton1Click:Connect(function()
        currentTab=name
        for n,p in pairs(pages) do p.Visible=(n==name) end
        for n,btn in pairs(tabButtons) do
            btn.BackgroundColor3=(n==name) and THEMES[themeIndex].Soft or Color3.fromRGB(20,22,29)
            btn.TextColor3=(n==name) and Color3.new(1,1,1) or Color3.fromRGB(155,160,173)
        end
    end)
end

local Home=createPage("HOME")
local Main=createPage("MAIN")
local ConfigPage=createPage("CONFIG")
makeTab("HOME",1); makeTab("MAIN",2); makeTab("CONFIG",3)

-- HOME: game card plus one Roblox profile card. No duplicate account panel or server player list.
local mapCard=card(Home,86)
local MapImage=Instance.new("ImageLabel",mapCard); MapImage.Size=UDim2.fromOffset(66,66); MapImage.Position=UDim2.fromOffset(10,10); MapImage.BackgroundColor3=Color3.fromRGB(40,43,53); MapImage.Image="https://www.roblox.com/asset-thumbnail/image?assetId="..TARGET_PLACE_ID.."&width=150&height=150&format=png"
Instance.new("UICorner",MapImage).CornerRadius=UDim.new(0,7)
local MapTitle=label(mapCard,"Throw a Friend for Monsters",UDim2.new(1,-96,0,27),UDim2.fromOffset(86,11),Enum.Font.GothamBold); MapTitle.TextWrapped=true; MapTitle.TextSize=12
local PlayerCount=label(mapCard,"Players in Server: 0 / "..Players.MaxPlayers,UDim2.new(1,-96,0,22),UDim2.fromOffset(86,49),Enum.Font.GothamBold,THEMES[1].Accent); PlayerCount.TextSize=11
local profile=card(Home,88)
local Avatar=Instance.new("ImageLabel",profile); Avatar.Size=UDim2.fromOffset(54,54); Avatar.Position=UDim2.fromOffset(10,17); Avatar.BackgroundTransparency=1; Avatar.Image="rbxthumb://type=AvatarHeadShot&id="..LocalPlayer.UserId.."&w=150&h=150"
Instance.new("UICorner",Avatar).CornerRadius=UDim.new(1,0)
label(profile,LocalPlayer.DisplayName,UDim2.new(1,-84,0,23),UDim2.fromOffset(76,10),Enum.Font.GothamBold)
local ProfileInfo=label(profile,"Username: @"..LocalPlayer.Name.."\nID: "..LocalPlayer.UserId.."\nRoblox Age: "..tostring(LocalPlayer.AccountAge).." days",UDim2.new(1,-84,0,53),UDim2.fromOffset(76,32),Enum.Font.GothamMedium,Color3.fromRGB(160,165,176)); ProfileInfo.TextSize=11; ProfileInfo.TextYAlignment=Enum.TextYAlignment.Top

-- MAIN: only the features retained in the script supplied by the user.
local function makeSwitch(parent,title,initial,callback)
    local row=card(parent,48)
    label(row,title,UDim2.new(1,-80,1,0),UDim2.fromOffset(12,0),Enum.Font.GothamMedium)
    local track=Instance.new("TextButton",row); track.Size=UDim2.fromOffset(48,25); track.Position=UDim2.new(1,-60,0.5,-12); track.Text=""; track.AutoButtonColor=false; track.BackgroundColor3=Color3.fromRGB(55,59,69)
    Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)
    local knob=Instance.new("Frame",track); knob.Size=UDim2.fromOffset(17,17); knob.Position=UDim2.fromOffset(4,4); knob.BackgroundColor3=Color3.new(1,1,1); Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)
    local state=false
    local function set(v)
        state=v; track.BackgroundColor3=v and THEMES[themeIndex].Accent or Color3.fromRGB(55,59,69); knob.Position=v and UDim2.fromOffset(27,4) or UDim2.fromOffset(4,4)
        callback(v)
    end
    track.MouseButton1Click:Connect(function() set(not state) end)
    return {SetState=set}
end
local autoSwitch,equipSwitch,x2Switch

autoSwitch=makeSwitch(Main,"AUTO FARM (THROW)",false,function(state)
    CONFIG.AutoFarm=state
    if state then
        farmStartedAt=os.clock()
        CONFIG.X2BoostLoop=false; if x2Switch then x2Switch.SetState(false) end
        invalidateThrowCache()
        local node=resolveThrowTarget(true); teleportToTarget(targetCFrame(node),true)
        task.defer(function() if CONFIG.AutoFarm and running then fireThrowStep(true) end end)
    end
end)
equipSwitch=makeSwitch(Main,"EQUIP BEST",false,function(state)
    CONFIG.EquipBestLoop=state
    if state and MonsterRemote then fireRemote(MonsterRemote,"EquipBest") end
end)
x2Switch=makeSwitch(Main,"X2 BOOST",false,function(state)
    CONFIG.X2BoostLoop=state
    if state and StandRemote then fireRemote(StandRemote,"Boost") end
end)
-- CONFIG: rejoin/server-hop, compact circular theme swatches, and FARM webhook.
local themeCard=card(ConfigPage,70)
label(themeCard,"ACCENT COLOR",UDim2.new(1,-20,0,20),UDim2.fromOffset(10,3),Enum.Font.GothamBold)
-- Rejoin and Server Hop belong in CONFIG (not MAIN).
local rejoinCard=card(ConfigPage,48)
local RejoinButton=Instance.new("TextButton",rejoinCard); RejoinButton.Size=UDim2.new(1,-12,1,-10); RejoinButton.Position=UDim2.fromOffset(6,5); RejoinButton.BackgroundColor3=THEMES[1].Accent; RejoinButton.Text="REJOIN"; RejoinButton.TextColor3=Color3.new(1,1,1); RejoinButton.TextSize=13; RejoinButton.Font=Enum.Font.GothamBold
Instance.new("UICorner",RejoinButton).CornerRadius=UDim.new(0,7); RejoinButton.MouseButton1Click:Connect(doRejoin)
local hopCard=card(ConfigPage,48)
local HopButton=Instance.new("TextButton",hopCard); HopButton.Size=UDim2.new(1,-12,1,-10); HopButton.Position=UDim2.fromOffset(6,5); HopButton.BackgroundColor3=THEMES[1].Accent; HopButton.Text="SERVER HOP"; HopButton.TextColor3=Color3.new(1,1,1); HopButton.TextSize=13; HopButton.Font=Enum.Font.GothamBold
Instance.new("UICorner",HopButton).CornerRadius=UDim.new(0,7); HopButton.MouseButton1Click:Connect(doServerHop)
local themeButtons={}
local ToggleButton -- forward declaration for theme callbacks
local SaveWebhook
local themeRow=Instance.new("Frame",themeCard); themeRow.BackgroundTransparency=1
 themeRow.Position=UDim2.fromOffset(10,29); themeRow.Size=UDim2.new(1,-20,0,32)
local themeLayout=Instance.new("UIListLayout",themeRow)
themeLayout.FillDirection=Enum.FillDirection.Horizontal
themeLayout.HorizontalAlignment=Enum.HorizontalAlignment.Left
themeLayout.VerticalAlignment=Enum.VerticalAlignment.Center
themeLayout.Padding=UDim.new(0,12)
for i,t in ipairs(THEMES) do
    local b=Instance.new("TextButton",themeRow); b.Name="ThemeSwatch_"..t.Name; b.LayoutOrder=i; b.Size=UDim2.fromOffset(27,27); b.BackgroundColor3=t.Accent; b.Text=""; b.AutoButtonColor=true
    Instance.new("UICorner",b).CornerRadius=UDim.new(1,0)
    local swatchStroke=Instance.new("UIStroke",b); swatchStroke.Thickness=(i==themeIndex) and 3 or 1; swatchStroke.Color=(i==themeIndex) and Color3.new(1,1,1) or Color3.fromRGB(80,84,95)
    themeButtons[i]={Button=b,Stroke=swatchStroke}
    b.MouseButton1Click:Connect(function()
        themeIndex=i
        outline.Color=t.Accent
        Badge.BackgroundColor3=t.Accent
        HopButton.BackgroundColor3=t.Accent
        RejoinButton.BackgroundColor3=t.Accent
        local toggleOutline=ToggleButton:FindFirstChildOfClass("UIStroke")
        if toggleOutline then toggleOutline.Color=t.Accent end
        ToggleButton.BackgroundColor3=t.Soft
        if SaveWebhook then SaveWebhook.BackgroundColor3=t.Accent end
        PlayerCount.TextColor3=t.Accent
        for _,pageName in ipairs({"HOME","MAIN","CONFIG"}) do pages[pageName].ScrollBarImageColor3=t.Accent end
        for j,item in ipairs(themeButtons) do
            item.Stroke.Thickness=(j==i) and 3 or 1
            item.Stroke.Color=(j==i) and Color3.new(1,1,1) or Color3.fromRGB(80,84,95)
        end
        for name,btn in pairs(tabButtons) do
            btn.BackgroundColor3=(name==currentTab) and t.Soft or Color3.fromRGB(20,22,29)
        end
        notify("MEKI HUB", "Tema "..t.Name.." diterapkan pada UI saja.")
    end)
end
local webhookCard=card(ConfigPage,112)
label(webhookCard,"FARM CAUGHT WEBHOOK",UDim2.new(1,-20,0,20),UDim2.fromOffset(10,4),Enum.Font.GothamBold)
local WebhookBox=Instance.new("TextBox",webhookCard); WebhookBox.Size=UDim2.new(1,-20,0,34); WebhookBox.Position=UDim2.fromOffset(10,29); WebhookBox.BackgroundColor3=Color3.fromRGB(14,16,22); WebhookBox.TextColor3=Color3.new(1,1,1); WebhookBox.PlaceholderText="Tempel URL webhook Discord di sini"; WebhookBox.PlaceholderColor3=Color3.fromRGB(125,130,142); WebhookBox.Text=webhookUrl; WebhookBox.TextSize=11; WebhookBox.Font=Enum.Font.Gotham; WebhookBox.ClearTextOnFocus=false
Instance.new("UICorner",WebhookBox).CornerRadius=UDim.new(0,6)
SaveWebhook=Instance.new("TextButton",webhookCard); SaveWebhook.Size=UDim2.fromOffset(112,28); SaveWebhook.Position=UDim2.fromOffset(10,73); SaveWebhook.BackgroundColor3=THEMES[1].Accent; SaveWebhook.Text="SAVE WEBHOOK"; SaveWebhook.TextColor3=Color3.new(1,1,1); SaveWebhook.TextSize=10; SaveWebhook.Font=Enum.Font.GothamBold
Instance.new("UICorner",SaveWebhook).CornerRadius=UDim.new(0,6)
local function isDiscordWebhookUrl(value)
    if type(value) ~= "string" then return false end
    -- Lua patterns do not support regex-style optional capture groups such as (app)?;
    -- validate the two supported Discord hostnames separately.
    local standard = value:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$")
    local legacy = value:match("^https://discordapp%.com/api/webhooks/%d+/[%w_%-]+$")
    return standard ~= nil or legacy ~= nil
end

SaveWebhook.MouseButton1Click:Connect(function()
    local value = WebhookBox.Text:gsub("%s+", "")
    if value == "" then
        webhookUrl = ""
        notify("WEBHOOK", "URL webhook dikosongkan.")
        return
    end
    if not isDiscordWebhookUrl(value) then
        notify("WEBHOOK", "Format URL tidak cocok. Tempel URL Discord lengkap: discord.com/api/webhooks/ID/TOKEN")
        return
    end
    webhookUrl = value
    notify("WEBHOOK", "URL webhook berhasil disimpan selama script berjalan.")
end)

-- Branding: fixed at bottom-center, stacked on two lines.
local Branding=Instance.new("TextLabel",ScreenGui)
Branding.Name="MekiBranding"
Branding.AnchorPoint=Vector2.new(0.5,1)
Branding.Position=UDim2.new(0.5,0,1,-8)
Branding.Size=UDim2.fromOffset(240,42)
Branding.BackgroundTransparency=1
Branding.Text="Powered by : Mekinjir\nTelegram : @meki_real"
Branding.TextColor3=Color3.fromRGB(0,0,0)
Branding.TextStrokeColor3=Color3.fromRGB(255,255,255)
Branding.TextStrokeTransparency=0.65
Branding.TextSize=12
Branding.Font=Enum.Font.GothamBlack
Branding.TextXAlignment=Enum.TextXAlignment.Center
Branding.TextYAlignment=Enum.TextYAlignment.Center
Branding.TextWrapped=true
Branding.Active=false
Branding.Selectable=false

local function selectTab(name)
    currentTab=name
    for n,page in pairs(pages) do page.Visible=(n==name) end
    for n,btn in pairs(tabButtons) do
        btn.BackgroundColor3=(n==name) and THEMES[themeIndex].Soft or Color3.fromRGB(20,22,29)
        btn.TextColor3=(n==name) and Color3.new(1,1,1) or Color3.fromRGB(155,160,173)
    end
end
selectTab("HOME")

-- Floating square toggle button: tap once to hide, tap again to show.
ToggleButton=Instance.new("TextButton",ScreenGui)
ToggleButton.Name="MekiToggle"; ToggleButton.Size=UDim2.fromOffset(54,54); ToggleButton.Position=UDim2.new(0,18,0.5,-27); ToggleButton.BackgroundColor3=Color3.fromRGB(20,23,32); ToggleButton.Text="Meki\nHub"; ToggleButton.TextColor3=Color3.new(1,1,1); ToggleButton.TextSize=13; ToggleButton.Font=Enum.Font.GothamBlack; ToggleButton.BorderSizePixel=0; ToggleButton.Active=true
Instance.new("UICorner",ToggleButton).CornerRadius=UDim.new(0,9)
local toggleStroke=Instance.new("UIStroke",ToggleButton); toggleStroke.Color=THEMES[1].Accent; toggleStroke.Thickness=2
ToggleButton.BackgroundColor3=THEMES[1].Soft
ToggleButton.MouseButton1Click:Connect(function()
    minimized=not minimized
    MainFrame.Visible=not minimized
end)
MinBtn.MouseButton1Click:Connect(function() minimized=true; MainFrame.Visible=false end)

-- Drag main window and floating toggle on touch/mouse.
local function makeDraggable(handle,target)
    local dragging,dragInput,dragStart,startPos=false,nil,nil,nil
    handle.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            dragging=true; dragStart=input.Position; startPos=target.Position
            input.Changed:Connect(function() if input.UserInputState==Enum.UserInputState.End then dragging=false end end)
        end
    end)
    handle.InputChanged:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch then dragInput=input end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and input==dragInput then
            local delta=input.Position-dragStart
            target.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+delta.X,startPos.Y.Scale,startPos.Y.Offset+delta.Y)
        end
    end)
end
makeDraggable(TopBar,MainFrame)
makeDraggable(ToggleButton,ToggleButton)

-- Resolve game remotes.
task.spawn(function()
    local shared=ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared",10)
    local remotes=shared and (shared:FindFirstChild("Remotes") or shared:WaitForChild("Remotes",10))
    if remotes then
        ThrowRemote=remotes:FindFirstChild("Throw") or remotes:WaitForChild("Throw",10)
        MonsterRemote=remotes:FindFirstChild("Monster") or remotes:WaitForChild("Monster",10)
        StandRemote=remotes:FindFirstChild("Stand") or remotes:WaitForChild("Stand",10)
        local CaughtRemote=remotes:FindFirstChild("Caught") or remotes:WaitForChild("Caught",10)
        if CaughtRemote and CaughtRemote:IsA("RemoteEvent") and not caughtWebhookConnected then
            caughtWebhookConnected=true
            CaughtRemote.OnClientEvent:Connect(function(caughtData)
                if type(caughtData)=="table" then
                    sendFarmWebhook(caughtData)
                end
            end)
        end
    end
end)

-- Update HOME data periodically.
task.spawn(function()
    while running and ScreenGui.Parent do
        PlayerCount.Text="Players in Server: "..#Players:GetPlayers().." / "..Players.MaxPlayers
        task.wait(3)
    end
end)

-- Main loops, performance stats and periodic anti-AFK fallback.
local lastTap,lastSkip,lastPulse,lastTp,lastEquip,lastBoost=0,0,0,0,0,0
local fpsFrames,lastFps=0,os.clock()
RunService.Heartbeat:Connect(function()
    if not running then return end
    local now=os.clock(); fpsFrames=fpsFrames+1
    if now-lastFps>=1 then
        local ping="N/A"; pcall(function() ping=math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue()) end)
        StatsText.Text=tostring(fpsFrames).." FPS | "..tostring(ping).." ms"; fpsFrames=0; lastFps=now
    end
    if now-lastAntiAfk>=ANTI_AFK_INTERVAL then
        lastAntiAfk=now
        pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new(0,0)) end)
    end
    if CONFIG.EquipBestLoop and now-lastEquip>=CONFIG.EquipBestInterval then lastEquip=now; fireRemote(MonsterRemote,"EquipBest") end
    if CONFIG.X2BoostLoop and now-lastBoost>=CONFIG.X2BoostInterval then lastBoost=now; fireRemote(StandRemote,"Boost") end
    if CONFIG.AutoFarm then
        local target=resolveThrowTarget(false); local cf=targetCFrame(target)
        if cf and now-lastTp>=CONFIG.TeleportCheckInterval then lastTp=now; teleportToTarget(cf,false) end
        if target and now-lastPulse>=CONFIG.PulseInterval then lastPulse=now; pulseTarget() end
        if now-lastTap>=CONFIG.TapInterval then
            lastTap=now; local skip=(now-lastSkip)>=CONFIG.SkipInterval
            if skip then lastSkip=now end
            fireThrowStep(skip)
        end
    end
end)

-- Close via executor unload is not required; the square button is the hide/show control.
-- If the ScreenGui is destroyed externally, stop loops cleanly.
ScreenGui.AncestryChanged:Connect(function(_,parent)
    if parent==nil then
        running=false; CONFIG.AutoFarm=false; CONFIG.EquipBestLoop=false; CONFIG.X2BoostLoop=false
    end
end)

notify("MEKI HUB", "Loaded. Anti-AFK dan auto-rejoin handler aktif otomatis.")
end, function(err)
    return tostring(err)
end)

if initOk then
    if bootstrapGui then bootstrapGui:Destroy() end
else
    bootstrapLabel.BackgroundColor3 = Color3.fromRGB(125, 35, 42)
    bootstrapLabel.Text = "MEKI HUB ERROR: " .. tostring(initError):sub(1, 180)
    bootstrapLabel.TextWrapped = true
    bootstrapLabel.Size = UDim2.new(0.92, 0, 0, 76)
end
