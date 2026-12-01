local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer

--// KONFIGURASI \\
local TARGET_PLACE_ID = 135753683017288 -- ID Map "Throw a Friend for Monsters"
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
	CacheRefreshInterval = 1.0,
	DriftThreshold = 6.5,
	UseServerClock = true,
	ThrowChildIndex = 14,
	TeleportOffset = Vector3.new(0, 2.4, 0),
}

--// IKON VEKTOR \\
local ICONS = {
	Home = "rbxassetid://10723407389",
	Main = "rbxassetid://10734950819",
	Warning = "rbxassetid://10734898355",
}

local running = true
local currentTab = "Home"

local ThrowRemote, MonsterRemote, StandRemote
local cachedThrowTarget, cachedThrowPart, cachedThrowPrompts, cachedThrowClicks, lastThrowCacheTime
local savedWalkSpeed, savedJumpPower, savedJumpHeight, savedUseJumpPower

--// FUNGSI UTILITAS \\
local function getUiParent()
	if typeof(gethui) == "function" then
		local ok, res = pcall(gethui)
		if ok and typeof(res) == "Instance" then return res end
	end
	if LocalPlayer then
		local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then return pg end
	end
	return CoreGui
end

local function invalidateThrowCache()
	cachedThrowTarget, cachedThrowPart, cachedThrowPrompts, cachedThrowClicks, lastThrowCacheTime = nil, nil, nil, nil, 0
end

local function getRootPart()
	local char = LocalPlayer and LocalPlayer.Character
	if not char or not char.Parent then return nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then return nil, hum end
	return hrp, hum
end

local function captureCharacterDefaults(humanoid)
	if not humanoid then return end
	if not savedWalkSpeed then savedWalkSpeed = humanoid.WalkSpeed > 0 and humanoid.WalkSpeed or 16 end
	if humanoid.UseJumpPower then
		savedUseJumpPower = true
		if not savedJumpPower then savedJumpPower = humanoid.JumpPower > 0 and humanoid.JumpPower or 50 end
	else
		savedUseJumpPower = false
		if not savedJumpHeight then savedJumpHeight = humanoid.JumpHeight > 0 and humanoid.JumpHeight or 7.2 end
	end
end

local function restoreCharacterMovement()
	local hrp, humanoid = getRootPart()
	if hrp then
		pcall(function()
			hrp.Anchored = false
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	if humanoid then
		pcall(function()
			humanoid.PlatformStand = false
			humanoid.Sit = false
			if savedWalkSpeed and humanoid.WalkSpeed <= 0 then humanoid.WalkSpeed = savedWalkSpeed end
		end)
	end
end

if LocalPlayer then
	LocalPlayer.CharacterAdded:Connect(function(char)
		savedWalkSpeed, savedJumpPower, savedJumpHeight, savedUseJumpPower = nil, nil, nil, nil
		invalidateThrowCache()
		local hum = char:WaitForChild("Humanoid", 5)
		captureCharacterDefaults(hum)
	end)
	if LocalPlayer.Character then captureCharacterDefaults(LocalPlayer.Character:FindFirstChildOfClass("Humanoid")) end
end

local function collectInteractables(root)
	local prompts, clicks = {}, {}
	if not root then return prompts, clicks end
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			pcall(function() desc.MaxActivationDistance = math.max(desc.MaxActivationDistance, 1e6) end)
			table.insert(prompts, desc)
		elseif desc:IsA("ClickDetector") then
			table.insert(clicks, desc)
		end
	end
	return prompts, clicks
end

local function findPrimaryPart(node)
	if not node then return nil end
	if node:IsA("BasePart") then return node end
	if node:IsA("Model") and node.PrimaryPart and node.PrimaryPart:IsA("BasePart") then return node.PrimaryPart end
	return node:FindFirstChildWhichIsA("BasePart", true)
end

local function resolveThrowTarget(forceRefresh)
	local now = os.clock()
	if not forceRefresh and cachedThrowTarget and cachedThrowTarget.Parent and (now - lastThrowCacheTime) < CONFIG.CacheRefreshInterval then
		if cachedThrowPart and cachedThrowPart.Parent then return cachedThrowTarget end
	end
	local map = workspace:FindFirstChild("Map")
	local base = map and map:FindFirstChild("Base")
	local throwFolder = base and base:FindFirstChild("Throw")
	if not throwFolder then invalidateThrowCache(); return nil end
	local children = throwFolder:GetChildren()
	local node = children[CONFIG.ThrowChildIndex]
	if not node then
		for _, candidate in ipairs(children) do
			if findPrimaryPart(candidate) then node = candidate; break end
		end
	end
	if not node then invalidateThrowCache(); return nil end
	local part = findPrimaryPart(node)
	if not part then invalidateThrowCache(); return nil end
	local root = node:IsA("BasePart") and node or (node.Parent and node.Parent:IsA("Model") and node.Parent or node)
	cachedThrowTarget, cachedThrowPart = node, part
	cachedThrowPrompts, cachedThrowClicks = collectInteractables(root)
	lastThrowCacheTime = now
	return node
end

local function getNodeCFrame(node, partCache)
	if partCache and partCache.Parent then return partCache.CFrame end
	if not node or not node.Parent then return nil end
	if node:IsA("BasePart") then return node.CFrame end
	if node:IsA("Model") then
		local ok, cf = pcall(function() return node:GetPivot() end)
		if ok and typeof(cf) == "CFrame" then return cf end
	end
	local part = findPrimaryPart(node)
	return part and part.CFrame or nil
end

local function getStandingPosition(basePos, offset)
	local off = offset or Vector3.new(0, 2.4, 0)
	local standHeight = math.clamp(off.Y, 2.0, 2.8)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	if LocalPlayer and LocalPlayer.Character then params.FilterDescendantsInstances = {LocalPlayer.Character} end
	local rayOrigin = Vector3.new(basePos.X, basePos.Y + 12, basePos.Z)
	local rayResult = workspace:Raycast(rayOrigin, Vector3.new(0, -40, 0), params)
	if rayResult then return Vector3.new(basePos.X + off.X, rayResult.Position.Y + standHeight, basePos.Z + off.Z) end
	return Vector3.new(basePos.X + off.X, basePos.Y + standHeight, basePos.Z + off.Z)
end

local function teleportToCFrame(cf, offset, force)
	if typeof(cf) ~= "CFrame" then return end
	local hrp, hum = getRootPart()
	if not hrp then return end
	if hum then pcall(function() if hum.Sit then hum.Sit = false end; if hum.PlatformStand then hum.PlatformStand = false end end) end
	local dest = getStandingPosition(cf.Position, offset)
	local horizontalDist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(dest.X, 0, dest.Z)).Magnitude
	local belowGround = hrp.Position.Y < (dest.Y - 2.6)
	if not force and horizontalDist <= CONFIG.DriftThreshold and not belowGround then return end
	pcall(function()
		hrp.Anchored = false
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(dest)
	end)
end

local function pulseCached(prompts, clicks, part)
	if prompts and typeof(fireproximityprompt) == "function" then
		for i = 1, #prompts do local p = prompts[i]; if p and p.Parent then pcall(fireproximityprompt, p) end end
	end
	if clicks and typeof(fireclickdetector) == "function" then
		for i = 1, #clicks do local c = clicks[i]; if c and c.Parent then pcall(fireclickdetector, c) end end
	end
	local hrp = select(1, getRootPart())
	if hrp and part and part.Parent and typeof(firetouchinterest) == "function" then
		pcall(function() firetouchinterest(hrp, part, 0); firetouchinterest(hrp, part, 1) end)
	end
end

local function fireRemoteSafe(remote, ...)
	if not remote or not remote.Parent or not remote:IsA("RemoteEvent") then return false end
	local args = { ... }
	return pcall(function() remote:FireServer(table.unpack(args)) end)
end

local function fireEquipBest() fireRemoteSafe(MonsterRemote, "EquipBest") end
local function fireX2Boost() if CONFIG.X2BoostLoop then fireRemoteSafe(StandRemote, "Boost") end end

local function fireThrowStep(now, shouldSkip)
	if not ThrowRemote or not ThrowRemote.Parent then
		local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
		local remotes = sharedFolder and sharedFolder:FindFirstChild("Remotes")
		if remotes then ThrowRemote = remotes:FindFirstChild("Throw") end
	end
	if not ThrowRemote or not ThrowRemote:IsA("RemoteEvent") then return end
	local stamp = CONFIG.UseServerClock and workspace:GetServerTimeNow() or tick()
	for _ = 1, CONFIG.TapsPerStep do pcall(function() ThrowRemote:FireServer("Tap", stamp) end) end
	if shouldSkip then pcall(function() ThrowRemote:FireServer("Skip") end) end
end

local function serverHop()
	local success, result = pcall(function()
		local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
		local response = HttpService:GetAsync(url)
		return HttpService:JSONDecode(response)
	end)
	
	if success and result and result.data then
		local lowestPlayerServer = nil
		local minPlayers = 999
		for _, server in ipairs(result.data) do
			if server.playing < minPlayers and server.id ~= game.JobId and server.playing > 0 then
				minPlayers = server.playing
				lowestPlayerServer = server.id
			end
		end
		if lowestPlayerServer then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, lowestPlayerServer, LocalPlayer)
		end
	else
		TeleportService:Teleport(game.PlaceId, LocalPlayer)
	end
end

--// UI INITIALIZATION \\
local uiParent = getUiParent()
if uiParent:FindFirstChild("MEKIHubV3") then uiParent.MEKIHubV3:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "MEKIHubV3"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999999
ScreenGui.Parent = uiParent

--// DETEKSI MAP BERDASARKAN PLACE ID \\
if game.PlaceId ~= TARGET_PLACE_ID then
	local WrongMapFrame = Instance.new("Frame")
	WrongMapFrame.Size = UDim2.fromOffset(350, 180)
	WrongMapFrame.Position = UDim2.new(0.5, -175, 0.5, -90)
	WrongMapFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
	WrongMapFrame.Parent = ScreenGui
	local WMCorner = Instance.new("UICorner"); WMCorner.CornerRadius = UDim.new(0, 6); WMCorner.Parent = WrongMapFrame
	local WMStroke = Instance.new("UIStroke"); WMStroke.Color = Color3.fromRGB(255, 50, 50); WMStroke.Thickness = 2; WMStroke.Parent = WrongMapFrame

	local WMIcon = Instance.new("ImageLabel")
	WMIcon.Size = UDim2.fromOffset(40, 40); WMIcon.Position = UDim2.new(0.5, -20, 0, 15)
	WMIcon.BackgroundTransparency = 1; WMIcon.Image = ICONS.Warning; WMIcon.ImageColor3 = Color3.fromRGB(255, 100, 100); WMIcon.Parent = WrongMapFrame

	local WMText = Instance.new("TextLabel")
	WMText.Size = UDim2.new(1, -20, 0, 50); WMText.Position = UDim2.fromOffset(10, 60)
	WMText.BackgroundTransparency = 1; WMText.Text = "SCRIPT TIDAK SUPPORT MAP INI\nHanya bisa berjalan di map:\nThrow a friend for the monster"
	WMText.TextColor3 = Color3.fromRGB(255, 100, 100); WMText.TextSize = 14; WMText.Font = Enum.Font.GothamBold
	WMText.TextWrapped = true; WMText.Parent = WrongMapFrame

	local WMButton = Instance.new("TextButton")
	WMButton.Size = UDim2.new(1, -40, 0, 40); WMButton.Position = UDim2.new(0.5, -150, 1, -60)
	WMButton.BackgroundColor3 = Color3.fromRGB(0, 120, 255); WMButton.Text = "TELEPORT KE MAP YANG BENAR"
	WMButton.TextColor3 = Color3.fromRGB(255, 255, 255); WMButton.TextSize = 14; WMButton.Font = Enum.Font.GothamBold; WMButton.Parent = WrongMapFrame
	local WMBCorner = Instance.new("UICorner"); WMBCorner.CornerRadius = UDim.new(0, 6); WMBCorner.Parent = WMButton

	WMButton.MouseButton1Click:Connect(function()
		pcall(function() TeleportService:Teleport(TARGET_PLACE_ID, LocalPlayer) end)
	end)
	
	running = false
	return
end

--// MAIN UI FRAME \\
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.fromOffset(520, 330)
MainFrame.Position = UDim2.new(0.5, -260, 0.5, -165)
MainFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
MainFrame.BorderSizePixel = 0
MainFrame.ClipsDescendants = true
MainFrame.Active = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner"); MainCorner.CornerRadius = UDim.new(0, 6); MainCorner.Parent = MainFrame
local MainStroke = Instance.new("UIStroke"); MainStroke.Color = Color3.fromRGB(0, 170, 255); MainStroke.Thickness = 1.5; MainStroke.Parent = MainFrame

-- Top Bar
local TopBar = Instance.new("Frame")
TopBar.Name = "TopBar"; TopBar.Size = UDim2.new(1, 0, 0, 40); TopBar.BackgroundColor3 = Color3.fromRGB(20, 25, 35); TopBar.BorderSizePixel = 0; TopBar.Parent = MainFrame
local TopCorner = Instance.new("UICorner"); TopCorner.CornerRadius = UDim.new(0, 6); TopCorner.Parent = TopBar
local TopFill = Instance.new("Frame"); TopFill.Size = UDim2.new(1, 0, 0, 10); TopFill.Position = UDim2.new(0, 0, 1, -10); TopFill.BackgroundColor3 = Color3.fromRGB(20, 25, 35); TopFill.BorderSizePixel = 0; TopFill.Parent = TopBar

local Title = Instance.new("TextLabel")
Title.Size = UDim2.fromOffset(100, 40); Title.Position = UDim2.fromOffset(15, 0)
Title.BackgroundTransparency = 1; Title.Text = "MEKI HUB"; Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.TextSize = 18; Title.Font = Enum.Font.GothamBold; Title.TextXAlignment = Enum.TextXAlignment.Left; Title.Parent = TopBar

local Badge = Instance.new("TextLabel")
Badge.Size = UDim2.fromOffset(110, 20); Badge.Position = UDim2.fromOffset(115, 10)
Badge.BackgroundColor3 = Color3.fromRGB(0, 120, 255); Badge.Text = "V3 FREEMIUM"
Badge.TextColor3 = Color3.fromRGB(255, 255, 255); Badge.TextSize = 11; Badge.Font = Enum.Font.GothamBold; Badge.Parent = TopBar
local BadgeCorner = Instance.new("UICorner"); BadgeCorner.CornerRadius = UDim.new(1, 0); BadgeCorner.Parent = Badge

local StatsText = Instance.new("TextLabel")
StatsText.Name = "StatsText"; StatsText.Size = UDim2.fromOffset(120, 20); StatsText.Position = UDim2.new(1, -160, 0.5, -10)
StatsText.BackgroundTransparency = 1; StatsText.Text = "-- FPS | -- ms"
StatsText.TextColor3 = Color3.fromRGB(150, 150, 160); StatsText.TextSize = 12; StatsText.Font = Enum.Font.GothamMedium
StatsText.TextXAlignment = Enum.TextXAlignment.Right; StatsText.Parent = TopBar

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.fromOffset(30, 30); CloseBtn.Position = UDim2.new(1, -35, 0.5, -15)
CloseBtn.BackgroundTransparency = 1; CloseBtn.Text = "X"; CloseBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
CloseBtn.TextSize = 16; CloseBtn.Font = Enum.Font.GothamBold; CloseBtn.Parent = TopBar

-- Sidebar & Content Area
local Sidebar = Instance.new("Frame")
Sidebar.Size = UDim2.new(0, 150, 1, -40); Sidebar.Position = UDim2.fromOffset(0, 40)
Sidebar.BackgroundColor3 = Color3.fromRGB(20, 22, 28); Sidebar.BorderSizePixel = 0; Sidebar.Parent = MainFrame

local ContentArea = Instance.new("Frame")
ContentArea.Size = UDim2.new(1, -150, 1, -40); ContentArea.Position = UDim2.fromOffset(150, 40)
ContentArea.BackgroundColor3 = Color3.fromRGB(15, 15, 20); ContentArea.BorderSizePixel = 0; ContentArea.Parent = MainFrame

-- Fungsi Pembuat Tombol Sidebar
local function makeSidebarButton(text, yPos, iconAsset, isTab)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -10, 0, 36); btn.Position = UDim2.fromOffset(5, yPos)
	btn.BackgroundColor3 = isTab and Color3.fromRGB(35, 40, 55) or Color3.fromRGB(20, 22, 28)
	btn.Text = text; btn.TextColor3 = isTab and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(150, 150, 160)
	btn.TextSize = 14; btn.Font = Enum.Font.GothamBold; btn.TextXAlignment = Enum.TextXAlignment.Left; btn.Parent = Sidebar

	local btnCorner = Instance.new("UICorner"); btnCorner.CornerRadius = UDim.new(0, 6); btnCorner.Parent = btn
	local padding = Instance.new("UIPadding"); padding.PaddingLeft = UDim.new(0, 35); padding.Parent = btn

	local iconLabel = Instance.new("ImageLabel")
	iconLabel.Size = UDim2.fromOffset(16, 16); iconLabel.Position = UDim2.fromOffset(10, 10)
	iconLabel.BackgroundTransparency = 1; iconLabel.Image = iconAsset; 
	iconLabel.ImageColor3 = isTab and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(150, 150, 160); iconLabel.Parent = btn

	if isTab then
		local indicator = Instance.new("Frame")
		indicator.Size = UDim2.fromOffset(3, 20); indicator.Position = UDim2.new(0, 0, 0.5, -10)
		indicator.BackgroundColor3 = Color3.fromRGB(0, 170, 255); indicator.Parent = btn
	end
	return btn
end

-- HOME TAB
local HomeContent = Instance.new("Frame")
HomeContent.Size = UDim2.new(1, -20, 1, -20); HomeContent.Position = UDim2.fromOffset(10, 10)
HomeContent.BackgroundTransparency = 1; HomeContent.Parent = ContentArea

local MapImg = Instance.new("ImageLabel")
MapImg.Size = UDim2.fromOffset(60, 60); MapImg.Position = UDim2.fromOffset(0, 0)
MapImg.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
-- MENGGUNAKAN API THUMBNAIL ROBLOX UNTUK MENGAMBIL GAMBAR MAP OTOMATIS
MapImg.Image = "https://www.roblox.com/asset-thumbnail/image?assetId="..TARGET_PLACE_ID.."&width=150&height=150&format=png"
MapImg.Parent = HomeContent
local MapImgCorner = Instance.new("UICorner"); MapImgCorner.CornerRadius = UDim.new(0, 6); MapImgCorner.Parent = MapImg

local MapTitle = Instance.new("TextLabel")
MapTitle.Size = UDim2.new(1, -70, 0, 30); MapTitle.Position = UDim2.fromOffset(70, 0)
MapTitle.BackgroundTransparency = 1; MapTitle.Text = "Throw a Friend for Monsters"
MapTitle.TextColor3 = Color3.fromRGB(255, 255, 255); MapTitle.TextSize = 16; MapTitle.Font = Enum.Font.GothamBold
MapTitle.TextXAlignment = Enum.TextXAlignment.Left; MapTitle.TextWrapped = true; MapTitle.Parent = HomeContent

local MapServerInfo = Instance.new("TextLabel")
MapServerInfo.Size = UDim2.new(1, -70, 0, 20); MapServerInfo.Position = UDim2.fromOffset(70, 30)
MapServerInfo.BackgroundTransparency = 1; MapServerInfo.Name = "MapServerInfo"
MapServerInfo.Text = "Players in Server: "..#Players:GetPlayers().." / "..Players.MaxPlayers
MapServerInfo.TextColor3 = Color3.fromRGB(0, 170, 255); MapServerInfo.TextSize = 12; MapServerInfo.Font = Enum.Font.GothamBold
MapServerInfo.TextXAlignment = Enum.TextXAlignment.Left; MapServerInfo.Parent = HomeContent

-- Info Pembuat
local CreatorInfo = Instance.new("Frame")
CreatorInfo.Size = UDim2.new(1, 0, 0, 50); CreatorInfo.Position = UDim2.fromOffset(0, 70)
CreatorInfo.BackgroundColor3 = Color3.fromRGB(25, 28, 36); CreatorInfo.Parent = HomeContent
local CICorner = Instance.new("UICorner"); CICorner.CornerRadius = UDim.new(0, 6); CICorner.Parent = CreatorInfo

local CreatorText = Instance.new("TextLabel")
CreatorText.Size = UDim2.new(1, -20, 1, 0); CreatorText.Position = UDim2.fromOffset(10, 0)
CreatorText.BackgroundTransparency = 1; CreatorText.Text = "Script by: "..LocalPlayer.DisplayName.." (@"..LocalPlayer.Name..")\nID Pembuat: "..LocalPlayer.UserId
CreatorText.TextColor3 = Color3.fromRGB(200, 200, 200); CreatorText.TextSize = 13; CreatorText.Font = Enum.Font.GothamMedium
CreatorText.TextXAlignment = Enum.TextXAlignment.Left; CreatorText.TextYAlignment = Enum.TextYAlignment.Center; CreatorText.Parent = CreatorInfo

-- Profile Box
local ProfileBox = Instance.new("Frame")
ProfileBox.Size = UDim2.new(1, 0, 0, 70); ProfileBox.Position = UDim2.fromOffset(0, 130)
ProfileBox.BackgroundColor3 = Color3.fromRGB(25, 28, 36); ProfileBox.Parent = HomeContent
local PBCorner = Instance.new("UICorner"); PBCorner.CornerRadius = UDim.new(0, 8); PBCorner.Parent = ProfileBox

local PBIcon = Instance.new("ImageLabel")
PBIcon.Size = UDim2.fromOffset(50, 50); PBIcon.Position = UDim2.fromOffset(10, 10)
PBIcon.BackgroundTransparency = 1; PBIcon.Image = "rbxthumb://type=AvatarHeadShot&id="..LocalPlayer.UserId.."&w=150&h=150"
PBIcon.Parent = ProfileBox
local PBIconCorner = Instance.new("UICorner"); PBIconCorner.CornerRadius = UDim.new(1, 0); PBIconCorner.Parent = PBIcon

local PBName = Instance.new("TextLabel")
PBName.Size = UDim2.new(1, -80, 0, 24); PBName.Position = UDim2.fromOffset(70, 10)
PBName.BackgroundTransparency = 1; PBName.Text = LocalPlayer.DisplayName
PBName.TextColor3 = Color3.fromRGB(255, 255, 255); PBName.TextSize = 16; PBName.Font = Enum.Font.GothamBold
PBName.TextXAlignment = Enum.TextXAlignment.Left; PBName.Parent = ProfileBox

local PBUsername = Instance.new("TextLabel")
PBUsername.Size = UDim2.new(1, -80, 0, 16); PBUsername.Position = UDim2.fromOffset(70, 30)
PBUsername.BackgroundTransparency = 1; PBUsername.Text = "Username: @"..LocalPlayer.Name
PBUsername.TextColor3 = Color3.fromRGB(150, 150, 160); PBUsername.TextSize = 12; PBUsername.Font = Enum.Font.GothamMedium
PBUsername.TextXAlignment = Enum.TextXAlignment.Left; PBUsername.Parent = ProfileBox

local PBID = Instance.new("TextLabel")
PBID.Size = UDim2.new(1, -80, 0, 16); PBID.Position = UDim2.fromOffset(70, 46)
PBID.BackgroundTransparency = 1; PBID.Text = "ID: "..LocalPlayer.UserId
PBID.TextColor3 = Color3.fromRGB(150, 150, 160); PBID.TextSize = 12; PBID.Font = Enum.Font.GothamMedium
PBID.TextXAlignment = Enum.TextXAlignment.Left; PBID.Parent = ProfileBox

-- MAIN TAB
local MainContent = Instance.new("Frame")
MainContent.Size = UDim2.new(1, -20, 1, -20); MainContent.Position = UDim2.fromOffset(10, 10)
MainContent.BackgroundTransparency = 1; MainContent.Visible = false; MainContent.Parent = ContentArea

local function makeSwitchRow(parent, name, yPos, onChanged)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 45); row.Position = UDim2.fromOffset(0, yPos)
	row.BackgroundColor3 = Color3.fromRGB(25, 28, 36); row.Parent = parent
	local rowCorner = Instance.new("UICorner"); rowCorner.CornerRadius = UDim.new(0, 6); rowCorner.Parent = row

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -70, 1, 0); label.Position = UDim2.fromOffset(10, 0)
	label.BackgroundTransparency = 1; label.Text = name; label.TextColor3 = Color3.fromRGB(238, 240, 245)
	label.TextSize = 14; label.Font = Enum.Font.GothamMedium; label.TextXAlignment = Enum.TextXAlignment.Left; label.Parent = row

	local track = Instance.new("TextButton")
	track.Size = UDim2.fromOffset(50, 26); track.Position = UDim2.new(1, -60, 0.5, -13)
	track.BackgroundColor3 = Color3.fromRGB(50, 55, 65); track.Text = ""; track.AutoButtonColor = false; track.Parent = row
	local trackCorner = Instance.new("UICorner"); trackCorner.CornerRadius = UDim.new(1, 0); trackCorner.Parent = track

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18); knob.Position = UDim2.fromOffset(4, 4)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255); knob.Parent = track
	local knobCorner = Instance.new("UICorner"); knobCorner.CornerRadius = UDim.new(1, 0); knobCorner.Parent = knob

	local active = false
	local function setVisualState(isOn)
		active = isOn
		track.BackgroundColor3 = isOn and Color3.fromRGB(0, 170, 255) or Color3.fromRGB(50, 55, 65)
		knob.Position = isOn and UDim2.fromOffset(28, 4) or UDim2.fromOffset(4, 4)
	end

	track.MouseButton1Click:Connect(function() setVisualState(not active); onChanged(active) end)
	return { SetState = setVisualState }
end

local ServerHopBtn = Instance.new("TextButton")
ServerHopBtn.Size = UDim2.new(1, 0, 0, 45); ServerHopBtn.Position = UDim2.fromOffset(0, 150)
ServerHopBtn.BackgroundColor3 = Color3.fromRGB(0, 120, 255); ServerHopBtn.Text = "SERVER HOP (CARI SEPI)"
ServerHopBtn.TextColor3 = Color3.fromRGB(255, 255, 255); ServerHopBtn.TextSize = 14; ServerHopBtn.Font = Enum.Font.GothamBold; ServerHopBtn.Parent = MainContent
local SHBCorner = Instance.new("UICorner"); SHBCorner.CornerRadius = UDim.new(0, 6); SHBCorner.Parent = ServerHopBtn
ServerHopBtn.MouseButton1Click:Connect(serverHop)

local autoSwitch, equipSwitch, x2BoostSwitch
autoSwitch = makeSwitchRow(MainContent, "AUTO FARM (THROW)", 0, function(state)
	CONFIG.AutoFarm = state
	if state then
		CONFIG.X2BoostLoop = false; x2BoostSwitch.SetState(false); invalidateThrowCache()
		local target = resolveThrowTarget(true); local cf = getNodeCFrame(target, cachedThrowPart)
		if cf then teleportToCFrame(cf, CONFIG.TeleportOffset, true) end
		task.defer(function() if CONFIG.AutoFarm and running then fireThrowStep(os.clock(), true) end end)
	else restoreCharacterMovement() end
end)

equipSwitch = makeSwitchRow(MainContent, "EQUIP BEST", 55, function(state)
	CONFIG.EquipBestLoop = state; if state then fireEquipBest() end
end)

x2BoostSwitch = makeSwitchRow(MainContent, "X2 BOOST", 110, function(state)
	CONFIG.X2BoostLoop = state; if state then fireX2Boost() end
end)

-- Tab Switching System
local TabButtons = {}
local function selectTab(tabName)
	currentTab = tabName
	for name, btn in pairs(TabButtons) do
		btn.BackgroundColor3 = (name == tabName) and Color3.fromRGB(35, 40, 55) or Color3.fromRGB(20, 22, 28)
		btn.TextColor3 = (name == tabName) and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(150, 150, 160)
		for _, child in ipairs(btn:GetChildren()) do
			if child:IsA("ImageLabel") then
				child.ImageColor3 = (name == tabName) and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(150, 150, 160)
			elseif child:IsA("Frame") then
				child:Destroy() -- Hapus indikator lama
			end
		end
		if name == tabName then
			local indicator = Instance.new("Frame")
			indicator.Size = UDim2.fromOffset(3, 20); indicator.Position = UDim2.new(0, 0, 0.5, -10)
			indicator.BackgroundColor3 = Color3.fromRGB(0, 170, 255); indicator.Parent = btn
		end
	end
	HomeContent.Visible = (tabName == "Home")
	MainContent.Visible = (tabName == "Main")
end

TabButtons["Home"] = makeSidebarButton("Home", 10, ICONS.Home, true)
TabButtons["Main"] = makeSidebarButton("Main", 50, ICONS.Main, false)
TabButtons["Home"].MouseButton1Click:Connect(function() selectTab("Home") end)
TabButtons["Main"].MouseButton1Click:Connect(function() selectTab("Main") end)

-- Dragging Logic
local dragging, dragInput, dragStart, startPos
TopBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = MainFrame.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then dragging = false end
		end)
	end
end)
TopBar.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		dragInput = input
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and input == dragInput then
		local delta = input.Position - dragStart
		MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)

-- Close Button Logic
CloseBtn.MouseButton1Click:Connect(function()
	running = false
	CONFIG.AutoFarm = false; CONFIG.EquipBestLoop = false; CONFIG.X2BoostLoop = false
	invalidateThrowCache()
	restoreCharacterMovement()
	ScreenGui:Destroy()
end)

-- Remote Resolver
task.spawn(function()
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 10)
	local remotes = sharedFolder and (sharedFolder:FindFirstChild("Remotes") or sharedFolder:WaitForChild("Remotes", 10))
	if remotes then
		ThrowRemote = remotes:FindFirstChild("Throw") or remotes:WaitForChild("Throw", 10)
		MonsterRemote = remotes:FindFirstChild("Monster") or remotes:WaitForChild("Monster", 10)
		StandRemote = remotes:FindFirstChild("Stand") or remotes:WaitForChild("Stand", 10)
	end
end)

-- Main Loop & Stats Update
local lastTap, lastSkip, lastPrompt, lastTpCheck, lastEquip, lastX2Boost = 0, 0, 0, 0, 0, 0
local fps = 60
local lastFpsTime = tick()
local frameCount = 0

RunService.Heartbeat:Connect(function()
	if not running then return end
	local now = os.clock()

	-- Update Stats
	frameCount = frameCount + 1
	if tick() - lastFpsTime >= 1 then
		fps = frameCount
		frameCount = 0
		lastFpsTime = tick()
		
		local ping = "N/A"
		pcall(function()
			ping = math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue())
		end)
		
		StatsText.Text = fps.." FPS | "..ping.." ms"
	end

	-- Logic Autofarm
	if CONFIG.EquipBestLoop and now - lastEquip >= CONFIG.EquipBestInterval then
		lastEquip = now
		fireEquipBest()
	end

	if CONFIG.X2BoostLoop and now - lastX2Boost >= CONFIG.X2BoostInterval then
		lastX2Boost = now
		fireX2Boost()
	end

	if CONFIG.AutoFarm then
		local target = resolveThrowTarget(false)
		local targetCf = target and getNodeCFrame(target, cachedThrowPart)

		if targetCf and now - lastTpCheck >= CONFIG.TeleportCheckInterval then
			lastTpCheck = now
			teleportToCFrame(targetCf, CONFIG.TeleportOffset, false)
		end

		if target and now - lastPrompt >= CONFIG.PulseInterval then
			lastPrompt = now
			pulseCached(cachedThrowPrompts, cachedThrowClicks, cachedThrowPart)
		end

		if now - lastTap >= CONFIG.TapInterval then
			lastTap = now
			local shouldSkip = (now - lastSkip) >= CONFIG.SkipInterval
			if shouldSkip then lastSkip = now end
			fireThrowStep(now, shouldSkip)
		end
	end
end)