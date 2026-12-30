--[[
	BlueSix  -  UI demo / template
	Pure UI only: every callback is a placeholder you can wire to your own core later.

	In the bundled build (dist/BlueSix_Demo.lua) the line below is replaced by the
	whole library, so the file can be pasted straight into an executor.
]]
local BlueSix = loadstring(readfile("BlueSix/BlueSix.lua"))() --@@LOAD_LIBRARY@@

if game and type(game.IsLoaded) == "function" and not game:IsLoaded() then
	pcall(function() game.Loaded:Wait() end)
end

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	pcall(function()
		local deadline = os.clock() + 15
		while not Players.LocalPlayer and os.clock() < deadline do
			task.wait(0.05)
		end
	end)
	LocalPlayer = Players.LocalPlayer
end

local Window = BlueSix:CreateWindow({
	Title     = "BlueSix",
	Subtitle  = "Premium  •  v" .. BlueSix.Version,
	Status    = "Ready",
	ToggleKey = Enum.KeyCode.RightShift,
	Blur      = true,
	Intro     = {
		Title     = "BlueSix",
		Subtitle  = "Loading BlueSix...",
		ReadyText = "Ready",
		Duration  = 4.2,
	},
	-- Size   = Vector2.new(720, 470),
	-- Theme  = "Midnight",            -- Midnight | BlueSix | Amethyst | Frost
})

local Tabs = {
	Profile  = Window:AddTab({ Name = "Profile",     Icon = "profile",    Description = "Account overview & current experience", Columns = 1 }),
	Home     = Window:AddTab({ Name = "Home",        Icon = "home",       Description = "Welcome back  •  Extensible API + Auto Run + Floating HUDs" }),
	Aim      = Window:AddTab({ Name = "Aim",         Icon = "aim",        Description = "Aim assistance settings" }),
	Vision   = Window:AddTab({ Name = "Vision",      Icon = "vision",     Description = "ESP & visual settings" }),
	Movement = Window:AddTab({ Name = "Movement",    Icon = "movement",   Description = "Character movement" }),
	Music    = Window:AddTab({ Name = "Music",       Icon = "music",      Description = "Drag player out to detach as floating HUD", Columns = 1 }),
	Players  = Window:AddTab({ Name = "Players",        Icon = "playerlist", Description = "Everyone in this server" }),
	Fashion  = Window:AddTab({ Name = "Custom Fashion", Icon = "fashion",    Description = "Dynamic body cosmetics" }),
	Logs     = Window:AddTab({ Name = "Logs",           Icon = "logs",       Description = "Script activity", Columns = 1 }),
	Server   = Window:AddTab({ Name = "Server Logs", Icon = "serverlogs", Description = "Joins, leaves and chat", Columns = 1 }),
	Settings = Window:AddTab({ Name = "Settings",    Icon = "settings",   Description = "Customize BlueSix" }),
}

local function placeholder(name)
	return function(value)
		print(("[BlueSix] %s -> %s"):format(name, tostring(value)))
	end
end

local function escapeRich(str)
	return (tostring(str or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function getProp(obj, prop, fallback)
	local ok, val = pcall(function() return obj[prop] end)
	if ok and val ~= nil then return val end
	return fallback
end

local ProfileUI = {}
local ScriptLog, ServerLog
local CoreConns = {}
local CoreCleanup = {}

local function getServiceSafe(name)
	local ok, svc = pcall(function() return game:GetService(name) end)
	return ok and svc or nil
end

local function coreConnect(sig, fn)
	if not sig then return nil end
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then
		table.insert(CoreConns, c)
		return c
	end
	return nil
end

local function logActivity(text, kind)
	if ScriptLog and ScriptLog.Log then
		pcall(function() ScriptLog:Log(text, kind or "info") end)
	end
end

local function isMasterOn()
	return BlueSix.Flags.Master ~= false
end

local function isFirstPerson(char)
	local cam = workspace.CurrentCamera
	if not (cam and char) then return false end
	local ok, fp = pcall(function()
		local head = char:FindFirstChild("Head")
		if head then
			return (cam.CFrame.Position - head.Position).Magnitude < 2.0
		end
		return false
	end)
	return ok and fp or false
end

local function getCharParts(player)
	local p = player or LocalPlayer
	if not p then return nil, nil, nil end
	local ok, char = pcall(function() return p.Character end)
	if not ok or not char then return nil, nil, nil end
	local hum, root
	pcall(function() hum = char:FindFirstChildOfClass("Humanoid") end)
	pcall(function() root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart end)
	return char, hum, root
end

local function isTeammate(player)
	if not player or player == LocalPlayer then return true end
	local ok, same = pcall(function()
		return LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
	end)
	return ok and same or false
end

local function getGuiRoot()
	local ok, hui = pcall(function() return typeof(gethui) == "function" and gethui() end)
	if ok and hui then return hui end
	local cg = getServiceSafe("CoreGui")
	if cg then return cg end
	local ok2, pg = pcall(function() return LocalPlayer:WaitForChild("PlayerGui") end)
	return ok2 and pg or nil
end

local RunService       = getServiceSafe("RunService")
local UserInputService = getServiceSafe("UserInputService")
local Lighting         = getServiceSafe("Lighting")
local SoundService     = getServiceSafe("SoundService")
local GuiService       = getServiceSafe("GuiService")

local function getMouseScreenPos()
	if not UserInputService then return Vector2.zero end
	local okM, m = pcall(function() return UserInputService:GetMouseLocation() end)
	if not okM or typeof(m) ~= "Vector2" then return Vector2.zero end
	return m
end

local function getGuiInsetVec()
	if not GuiService then return Vector2.zero end
	local ok, v = pcall(function() return GuiService:GetGuiInset() end)
	return (ok and typeof(v) == "Vector2") and v or Vector2.zero
end

local mouseBindAliases = {
	MouseButton1 = Enum.UserInputType.MouseButton1, MB1 = Enum.UserInputType.MouseButton1, LMB = Enum.UserInputType.MouseButton1,
	MouseButton2 = Enum.UserInputType.MouseButton2, MB2 = Enum.UserInputType.MouseButton2, RMB = Enum.UserInputType.MouseButton2,
	MouseButton3 = Enum.UserInputType.MouseButton3, MB3 = Enum.UserInputType.MouseButton3, MMB = Enum.UserInputType.MouseButton3,
}

local function toKeyEnum(k)
	if typeof(k) == "EnumItem" then return k end
	if type(k) == "string" and k ~= "" and k ~= "None" then
		if mouseBindAliases[k] then return mouseBindAliases[k] end
		local ok, v = pcall(function() return Enum.KeyCode[k] end)
		return ok and v or nil
	end
	return nil
end

local function isKeyHeld(key)
	local bind = toKeyEnum(key)
	if not bind or not UserInputService then return false end
	if bind.EnumType == Enum.UserInputType then
		local ok, down = pcall(function() return UserInputService:IsMouseButtonPressed(bind) end)
		return ok and down or false
	end
	local ok, down = pcall(function() return UserInputService:IsKeyDown(bind) end)
	return ok and down or false
end

---------------------------------------------------------------------------
-- Profile
---------------------------------------------------------------------------
do
	local TweenService = getServiceSafe("TweenService")
	local RunService = getServiceSafe("RunService")
	local root = Tabs.Profile.Left
	local pUI = { surfaces = {}, texts = {}, subTexts = {}, accents = {}, fadeBgs = {}, islandBgs = {}, rowHover = {} }
	local startClock = os.clock()

	local clipboardFn = (typeof(setclipboard) == "function" and setclipboard)
		or (typeof(toclipboard) == "function" and toclipboard)
		or (typeof(syn) == "table" and typeof(syn.write_clipboard) == "function" and syn.write_clipboard)
		or nil

	local function copyValue(val, label)
		local s = tostring(val or "")
		if clipboardFn then pcall(clipboardFn, s) end
		pcall(function() BlueSix:PlaySFX("click") end)
		BlueSix:Notify({ Title = "Copied", Content = label .. " copied to clipboard", Duration = 2 })
	end

	local function corner(parent, r)
		local c = Instance.new("UICorner")
		c.CornerRadius = typeof(r) == "UDim" and r or UDim.new(0, r or 12)
		c.Parent = parent
		return c
	end

	local function pad(parent, t, b, l, r)
		local p = Instance.new("UIPadding")
		p.PaddingTop = UDim.new(0, t or 0)
		p.PaddingBottom = UDim.new(0, b or 0)
		p.PaddingLeft = UDim.new(0, l or 0)
		p.PaddingRight = UDim.new(0, r or 0)
		p.Parent = parent
		return p
	end

	local function wireHover(btn, idleT, hoverT)
		local info = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		btn.MouseEnter:Connect(function()
			if TweenService then
				pcall(function() TweenService:Create(btn, info, { BackgroundTransparency = hoverT }):Play() end)
			else
				btn.BackgroundTransparency = hoverT
			end
		end)
		btn.MouseLeave:Connect(function()
			if TweenService then
				pcall(function() TweenService:Create(btn, info, { BackgroundTransparency = idleT }):Play() end)
			else
				btn.BackgroundTransparency = idleT
			end
		end)
	end

	local function makeGlassCard(parent, name, size, radius, transp, layoutOrder)
		local f = Instance.new("Frame")
		f.Name = name
		f.BackgroundColor3 = BlueSix.Theme.Surface
		f.BackgroundTransparency = transp or 0.945
		f.BorderSizePixel = 0
		f.Size = size
		f.LayoutOrder = layoutOrder or 0
		f.ZIndex = 2
		f.Parent = parent
		corner(f, radius or 14)
		table.insert(pUI.surfaces, f)
		return f
	end

	local function makeLabel(parent, text, sz, weight, isSub, pos, size, xAlign, z)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Text = tostring(text or "")
		l.TextSize = sz or 12
		l.Font = weight or Enum.Font.Gotham
		l.TextColor3 = isSub and BlueSix.Theme.SubText or BlueSix.Theme.Text
		if pos then l.Position = pos end
		if size then l.Size = size end
		l.TextXAlignment = xAlign or Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.ZIndex = z or 3
		l.Parent = parent
		table.insert(isSub and pUI.subTexts or pUI.texts, l)
		return l
	end

	local function makeActionPill(parent, text, onClick, layoutOrder)
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.Name = text
		b.BackgroundColor3 = BlueSix.Theme.Surface
		b.BackgroundTransparency = 0.90
		b.BorderSizePixel = 0
		b.AutomaticSize = Enum.AutomaticSize.X
		b.Size = UDim2.fromOffset(0, 24)
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 10
		b.TextColor3 = BlueSix.Theme.Text
		b.Text = text
		b.LayoutOrder = layoutOrder or 0
		b.ZIndex = 5
		b.Parent = parent
		corner(b, UDim.new(1, 0))
		pad(b, 0, 0, 10, 10)
		wireHover(b, 0.90, 0.78)
		b.Activated:Connect(onClick)
		table.insert(pUI.surfaces, b)
		table.insert(pUI.texts, b)
		return b
	end

	local function makeBadge(parent, text, bgColor, txtColor, layoutOrder)
		local f = Instance.new("Frame")
		f.BackgroundColor3 = bgColor
		f.BackgroundTransparency = 0.80
		f.BorderSizePixel = 0
		f.AutomaticSize = Enum.AutomaticSize.X
		f.Size = UDim2.fromOffset(0, 18)
		f.LayoutOrder = layoutOrder or 0
		f.ZIndex = 5
		f.Parent = parent
		corner(f, UDim.new(1, 0))
		pad(f, 0, 0, 7, 7)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.AutomaticSize = Enum.AutomaticSize.X
		l.Size = UDim2.fromScale(0, 1)
		l.Font = Enum.Font.GothamBold
		l.TextSize = 9
		l.TextColor3 = txtColor
		l.Text = text
		l.ZIndex = 6
		l.Parent = f
		return f, l
	end

	local function playerCountText()
		local count = #Players:GetPlayers()
		local maxP = getProp(Players, "MaxPlayers", "?")
		return ("%d / %s"):format(count, tostring(maxP))
	end

	local function fmtUptime(sec)
		sec = math.max(0, math.floor(sec))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		return ("%02d:%02d:%02d"):format(h, m, s)
	end

	local executorName = "Executor"
	pcall(function()
		if typeof(identifyexecutor) == "function" then
			local n, v = identifyexecutor()
			if n then executorName = v and (tostring(n) .. " " .. tostring(v)) or tostring(n) end
		elseif typeof(getexecutorname) == "function" then
			local n = getexecutorname()
			if n then executorName = tostring(n) end
		end
	end)

	local userId = tonumber(getProp(LocalPlayer, "UserId", 0)) or 0
	local placeId = tonumber(getProp(game, "PlaceId", 0)) or 0
	local gameId = tonumber(getProp(game, "GameId", 0)) or 0
	local placeVer = tonumber(getProp(game, "PlaceVersion", 0)) or 0
	local accountAge = tonumber(getProp(LocalPlayer, "AccountAge", 0)) or 0
	local createdEst = os.date("%Y-%m-%d", os.time() - accountAge * 86400)
	local membership = getProp(LocalPlayer, "MembershipType", nil)
	local membershipText = (membership and membership.Name) or "None"
	local hasVerified = getProp(LocalPlayer, "HasVerifiedBadge", false) == true
	local locale = tostring(getProp(LocalPlayer, "LocaleId", "Unknown"))
	local teamObj = getProp(LocalPlayer, "Team", nil)
	local teamText = (teamObj and teamObj.Name) or "None"
	local realAvatarUrl = ("rbxthumb://type=AvatarHeadShot&id=%d&w=420&h=420"):format(userId)
	local realDisplayName = tostring(getProp(LocalPlayer, "DisplayName", LocalPlayer.Name))
	local realUsername = tostring(LocalPlayer.Name)
	local bannerUrl = placeId > 0
		and ("rbxthumb://type=GameThumbnail&id=%d&w=768&h=432"):format(placeId)
		or (gameId > 0 and ("rbxthumb://type=GameIcon&id=%d&w=150&h=150"):format(gameId) or "")

	-- 1. HERO PROFILE CARD ---------------------------------------------------
	local heroCard = makeGlassCard(root, "HeroCard", UDim2.new(1, 0, 0, 148), 16, 0.94, 1)
	heroCard.ClipsDescendants = true

	-- Full-bleed single-pass soft map cover (256x144 bilinearly softened — zero ghosting/double vision)
	local heroBannerUrl = placeId > 0
		and ("rbxthumb://type=GameThumbnail&id=%d&w=256&h=144"):format(placeId)
		or (gameId > 0 and ("rbxthumb://type=GameIcon&id=%d&w=50&h=50"):format(gameId) or "")
	local heroBanner = Instance.new("ImageLabel")
	heroBanner.Name = "Banner"
	heroBanner.BackgroundColor3 = BlueSix.Theme.Background
	heroBanner.BackgroundTransparency = 0.22
	heroBanner.BorderSizePixel = 0
	heroBanner.Size = UDim2.fromScale(1, 1)
	heroBanner.Image = heroBannerUrl
	heroBanner.ImageTransparency = 0.28
	heroBanner.ScaleType = Enum.ScaleType.Crop
	heroBanner.ZIndex = 2
	heroBanner.Parent = heroCard
	corner(heroBanner, 16)
	table.insert(pUI.fadeBgs, heroBanner)

	-- Full-card frosted dark tint & soft sheen (no cutoff seam)
	local bannerFade = Instance.new("Frame")
	bannerFade.Name = "BannerFade"
	bannerFade.BackgroundColor3 = BlueSix.Theme.Background
	bannerFade.BackgroundTransparency = 0
	bannerFade.BorderSizePixel = 0
	bannerFade.Size = UDim2.fromScale(1, 1)
	bannerFade.ZIndex = 3
	bannerFade.Parent = heroCard
	corner(bannerFade, 16)
	local bfGrad = Instance.new("UIGradient")
	bfGrad.Rotation = 90
	bfGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.52),
		NumberSequenceKeypoint.new(0.5, 0.36),
		NumberSequenceKeypoint.new(1, 0.16),
	})
	bfGrad.Parent = bannerFade
	table.insert(pUI.fadeBgs, bannerFade)

	-- Live online pill (top-right)
	local onlinePill = Instance.new("Frame")
	onlinePill.Name = "OnlinePill"
	onlinePill.AnchorPoint = Vector2.new(1, 0)
	onlinePill.Position = UDim2.new(1, -12, 0, 10)
	onlinePill.AutomaticSize = Enum.AutomaticSize.X
	onlinePill.Size = UDim2.fromOffset(0, 22)
	onlinePill.BackgroundColor3 = BlueSix.Theme.Island
	onlinePill.BackgroundTransparency = 0.25
	onlinePill.BorderSizePixel = 0
	onlinePill.ZIndex = 5
	onlinePill.Parent = heroCard
	corner(onlinePill, UDim.new(1, 0))
	pad(onlinePill, 0, 0, 9, 10)
	local opLayout = Instance.new("UIListLayout")
	opLayout.FillDirection = Enum.FillDirection.Horizontal
	opLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	opLayout.Padding = UDim.new(0, 6)
	opLayout.Parent = onlinePill
	table.insert(pUI.islandBgs, onlinePill)

	local onlineDot = Instance.new("Frame")
	onlineDot.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
	onlineDot.Size = UDim2.fromOffset(7, 7)
	onlineDot.BorderSizePixel = 0
	onlineDot.LayoutOrder = 1
	onlineDot.ZIndex = 6
	onlineDot.Parent = onlinePill
	corner(onlineDot, UDim.new(1, 0))

	local onlineLbl = Instance.new("TextLabel")
	onlineLbl.BackgroundTransparency = 1
	onlineLbl.AutomaticSize = Enum.AutomaticSize.X
	onlineLbl.Size = UDim2.fromScale(0, 1)
	onlineLbl.Font = Enum.Font.RobotoMono
	onlineLbl.TextSize = 10
	onlineLbl.TextColor3 = Color3.fromRGB(235, 238, 245)
	onlineLbl.Text = "Online  •  00:00:00"
	onlineLbl.LayoutOrder = 2
	onlineLbl.ZIndex = 6
	onlineLbl.Parent = onlinePill

	-- Circular Avatar Portrait with soft frosted halo ring (no colored stroke)
	local avatarWrap = Instance.new("Frame")
	avatarWrap.Name = "AvatarWrap"
	avatarWrap.BackgroundTransparency = 1
	avatarWrap.Position = UDim2.fromOffset(16, 28)
	avatarWrap.Size = UDim2.fromOffset(92, 92)
	avatarWrap.ZIndex = 5
	avatarWrap.Parent = heroCard

	local avatarHalo = Instance.new("Frame")
	avatarHalo.AnchorPoint = Vector2.new(0.5, 0.5)
	avatarHalo.Position = UDim2.fromScale(0.5, 0.5)
	avatarHalo.Size = UDim2.fromOffset(90, 90)
	avatarHalo.BackgroundColor3 = BlueSix.Theme.Surface
	avatarHalo.BackgroundTransparency = 0.80
	avatarHalo.BorderSizePixel = 0
	avatarHalo.ZIndex = 5
	avatarHalo.Parent = avatarWrap
	corner(avatarHalo, UDim.new(1, 0))
	table.insert(pUI.surfaces, avatarHalo)

	local avatarImg = Instance.new("ImageLabel")
	avatarImg.Name = "Avatar"
	avatarImg.AnchorPoint = Vector2.new(0.5, 0.5)
	avatarImg.Position = UDim2.fromScale(0.5, 0.5)
	avatarImg.Size = UDim2.fromOffset(80, 80)
	avatarImg.BackgroundColor3 = BlueSix.Theme.Background
	avatarImg.BackgroundTransparency = 0.15
	avatarImg.Image = realAvatarUrl
	avatarImg.ScaleType = Enum.ScaleType.Crop
	avatarImg.ZIndex = 6
	avatarImg.Parent = avatarWrap
	corner(avatarImg, UDim.new(1, 0))
	table.insert(pUI.fadeBgs, avatarImg)

	local avatarStatus = Instance.new("Frame")
	avatarStatus.AnchorPoint = Vector2.new(1, 1)
	avatarStatus.Position = UDim2.new(1, -7, 1, -7)
	avatarStatus.Size = UDim2.fromOffset(14, 14)
	avatarStatus.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
	avatarStatus.BorderSizePixel = 0
	avatarStatus.ZIndex = 7
	avatarStatus.Parent = avatarWrap
	corner(avatarStatus, UDim.new(1, 0))

	task.spawn(function()
		local ok, url = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size420x420)
		end)
		if ok and url and url ~= "" and ProfileUI.SetRealAvatar then
			ProfileUI.SetRealAvatar(url)
		end
	end)

	-- Identity block (name + badges + @handle + quick pills)
	local idBlock = Instance.new("Frame")
	idBlock.Name = "Identity"
	idBlock.BackgroundTransparency = 1
	idBlock.Position = UDim2.fromOffset(122, 38)
	idBlock.Size = UDim2.new(1, -134, 0, 74)
	idBlock.ZIndex = 5
	idBlock.Parent = heroCard

	local nameRow = Instance.new("Frame")
	nameRow.BackgroundTransparency = 1
	nameRow.Size = UDim2.new(1, 0, 0, 24)
	nameRow.ZIndex = 5
	nameRow.Parent = idBlock
	local nrLayout = Instance.new("UIListLayout")
	nrLayout.FillDirection = Enum.FillDirection.Horizontal
	nrLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	nrLayout.Padding = UDim.new(0, 6)
	nrLayout.SortOrder = Enum.SortOrder.LayoutOrder
	nrLayout.Parent = nameRow

	local heroName = makeLabel(nameRow, realDisplayName, 17, Enum.Font.GothamBold, false, nil, UDim2.fromOffset(0, 22), Enum.TextXAlignment.Left, 6)
	heroName.AutomaticSize = Enum.AutomaticSize.X
	heroName.LayoutOrder = 1

	if hasVerified then
		makeBadge(nameRow, "VERIFIED", Color3.fromRGB(56, 189, 248), Color3.fromRGB(125, 211, 252), 2)
	end
	if membershipText == "Premium" then
		makeBadge(nameRow, "PREMIUM", Color3.fromRGB(251, 191, 36), Color3.fromRGB(253, 224, 71), 3)
	else
		local mb, ml = makeBadge(nameRow, "STANDARD", BlueSix.Theme.Surface, BlueSix.Theme.SubText, 3)
		table.insert(pUI.surfaces, mb)
		table.insert(pUI.subTexts, ml)
	end
	local eb, el = makeBadge(nameRow, executorName:upper(), BlueSix.Theme.Surface, BlueSix.Theme.Text, 4)
	table.insert(pUI.surfaces, eb)
	table.insert(pUI.texts, el)

	local heroSub = makeLabel(
		idBlock,
		("@%s  •  ID: %d"):format(realUsername, userId),
		11, Enum.Font.Gotham, true,
		UDim2.fromOffset(0, 24), UDim2.new(1, 0, 0, 16), Enum.TextXAlignment.Left, 6
	)

	local pillRow = Instance.new("Frame")
	pillRow.BackgroundTransparency = 1
	pillRow.Position = UDim2.fromOffset(0, 44)
	pillRow.Size = UDim2.new(1, 0, 0, 26)
	pillRow.ZIndex = 5
	pillRow.Parent = idBlock
	local prLayout = Instance.new("UIListLayout")
	prLayout.FillDirection = Enum.FillDirection.Horizontal
	prLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	prLayout.Padding = UDim.new(0, 6)
	prLayout.SortOrder = Enum.SortOrder.LayoutOrder
	prLayout.Parent = pillRow

	makeActionPill(pillRow, "Copy ID", function() copyValue(userId, "User ID") end, 1)
	makeActionPill(pillRow, "Copy @User", function() copyValue("@" .. realUsername, "Username") end, 2)
	makeActionPill(pillRow, "Copy Job", function() copyValue(getProp(game, "JobId", ""), "Job ID") end, 3)

	-- 2. STATS BENTO STRIP (4 KPI tiles) -------------------------------------
	local statsStrip = Instance.new("Frame")
	statsStrip.Name = "StatsStrip"
	statsStrip.BackgroundTransparency = 1
	statsStrip.Size = UDim2.new(1, 0, 0, 66)
	statsStrip.LayoutOrder = 2
	statsStrip.ZIndex = 2
	statsStrip.Parent = root

	local function makeKpiTile(idx, label, value, sub)
		local tile = makeGlassCard(statsStrip, "Tile_" .. label, UDim2.new(0.25, -6, 1, 0), 14, 0.935, idx)
		tile.Position = UDim2.new((idx - 1) * 0.25, (idx - 1) * 2, 0, 0)
		local hit = Instance.new("TextButton")
		hit.AutoButtonColor = false
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Size = UDim2.fromScale(1, 1)
		hit.ZIndex = 3
		hit.Parent = tile
		pad(tile, 9, 8, 12, 10)
		makeLabel(tile, string.upper(label), 9, Enum.Font.GothamBold, true, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 13), Enum.TextXAlignment.Left, 4)
		local vLbl = makeLabel(tile, value, 15, Enum.Font.GothamBold, false, UDim2.fromOffset(0, 16), UDim2.new(1, 0, 0, 20), Enum.TextXAlignment.Left, 4)
		local sLbl = makeLabel(tile, sub, 9.5, Enum.Font.Gotham, true, UDim2.fromOffset(0, 38), UDim2.new(1, 0, 0, 13), Enum.TextXAlignment.Left, 4)
		hit.MouseEnter:Connect(function()
			if TweenService then pcall(function() TweenService:Create(tile, TweenInfo.new(0.15), { BackgroundTransparency = 0.87 }):Play() end) end
		end)
		hit.MouseLeave:Connect(function()
			if TweenService then pcall(function() TweenService:Create(tile, TweenInfo.new(0.15), { BackgroundTransparency = 0.935 }):Play() end) end
		end)
		return vLbl, sLbl
	end

	makeKpiTile(1, "Account Age", ("%dd"):format(accountAge), "Est. " .. createdEst)
	local kpiPlayers = makeKpiTile(2, "Players", playerCountText(), "Current server")
	local kpiPing = makeKpiTile(3, "Latency", "-- ms", "Live ping")
	local kpiTeam, kpiLocale = makeKpiTile(4, "Team / Locale", teamText, locale)

	-- 3. 2-COLUMN BOTTOM BENTO GRID ------------------------------------------
	local bento = Instance.new("Frame")
	bento.Name = "BentoGrid"
	bento.BackgroundTransparency = 1
	bento.Size = UDim2.new(1, 0, 0, 0)
	bento.AutomaticSize = Enum.AutomaticSize.Y
	bento.LayoutOrder = 3
	bento.ZIndex = 2
	bento.Parent = root

	local leftCol = Instance.new("Frame")
	leftCol.Name = "LeftCol"
	leftCol.BackgroundTransparency = 1
	leftCol.Size = UDim2.new(0.5, -5, 0, 0)
	leftCol.AutomaticSize = Enum.AutomaticSize.Y
	leftCol.ZIndex = 2
	leftCol.Parent = bento

	local rightCol = Instance.new("Frame")
	rightCol.Name = "RightCol"
	rightCol.BackgroundTransparency = 1
	rightCol.Position = UDim2.new(0.5, 5, 0, 0)
	rightCol.Size = UDim2.new(0.5, -5, 0, 0)
	rightCol.AutomaticSize = Enum.AutomaticSize.Y
	rightCol.ZIndex = 2
	rightCol.Parent = bento

	-- LEFT: Current Experience Card ------------------------------------------
	local expCard = makeGlassCard(leftCol, "ExperienceCard", UDim2.new(1, 0, 0, 0), 14, 0.945, 1)
	expCard.AutomaticSize = Enum.AutomaticSize.Y
	pad(expCard, 10, 10, 10, 10)
	local ecLayout = Instance.new("UIListLayout")
	ecLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ecLayout.Padding = UDim.new(0, 8)
	ecLayout.Parent = expCard

	makeLabel(expCard, "CURRENT EXPERIENCE", 10, Enum.Font.GothamBold, true, nil, UDim2.new(1, 0, 0, 14), Enum.TextXAlignment.Left, 4).LayoutOrder = 1

	local artWrap = Instance.new("Frame")
	artWrap.BackgroundColor3 = BlueSix.Theme.Background
	artWrap.BackgroundTransparency = 0.35
	artWrap.Size = UDim2.new(1, 0, 0, 114)
	artWrap.ClipsDescendants = true
	artWrap.LayoutOrder = 2
	artWrap.ZIndex = 3
	artWrap.Parent = expCard
	corner(artWrap, 11)
	table.insert(pUI.fadeBgs, artWrap)

	local expThumb = Instance.new("ImageLabel")
	expThumb.BackgroundTransparency = 1
	expThumb.Size = UDim2.fromScale(1, 1)
	expThumb.Image = bannerUrl
	expThumb.ScaleType = Enum.ScaleType.Crop
	expThumb.ZIndex = 3
	expThumb.Parent = artWrap

	local artScrim = Instance.new("Frame")
	artScrim.AnchorPoint = Vector2.new(0, 1)
	artScrim.Position = UDim2.fromScale(0, 1)
	artScrim.Size = UDim2.new(1, 0, 0, 58)
	artScrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	artScrim.BackgroundTransparency = 0
	artScrim.BorderSizePixel = 0
	artScrim.ZIndex = 4
	artScrim.Parent = artWrap
	local asGrad = Instance.new("UIGradient")
	asGrad.Rotation = 90
	asGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.16),
	})
	asGrad.Parent = artScrim

	local expTitle = Instance.new("TextLabel")
	expTitle.BackgroundTransparency = 1
	expTitle.Position = UDim2.new(0, 10, 1, -36)
	expTitle.Size = UDim2.new(1, -20, 0, 18)
	expTitle.Font = Enum.Font.GothamBold
	expTitle.TextSize = 13
	expTitle.TextColor3 = Color3.fromRGB(250, 250, 255)
	expTitle.TextXAlignment = Enum.TextXAlignment.Left
	expTitle.TextTruncate = Enum.TextTruncate.AtEnd
	expTitle.Text = "Loading..."
	expTitle.ZIndex = 5
	expTitle.Parent = artWrap

	local expCreator = Instance.new("TextLabel")
	expCreator.BackgroundTransparency = 1
	expCreator.Position = UDim2.new(0, 10, 1, -19)
	expCreator.Size = UDim2.new(1, -20, 0, 14)
	expCreator.Font = Enum.Font.Gotham
	expCreator.TextSize = 10
	expCreator.TextColor3 = Color3.fromRGB(210, 214, 226)
	expCreator.TextXAlignment = Enum.TextXAlignment.Left
	expCreator.TextTruncate = Enum.TextTruncate.AtEnd
	expCreator.Text = "Fetching experience info..."
	expCreator.ZIndex = 5
	expCreator.Parent = artWrap

	-- 2x2 Metadata grid
	local metaGrid = Instance.new("Frame")
	metaGrid.BackgroundTransparency = 1
	metaGrid.Size = UDim2.new(1, 0, 0, 78)
	metaGrid.LayoutOrder = 3
	metaGrid.ZIndex = 3
	metaGrid.Parent = expCard

	local function makeMetaCell(rowIdx, colIdx, label, val)
		local cell = makeGlassCard(metaGrid, "Meta_" .. label, UDim2.new(0.5, -3, 0, 36), 10, 0.935, 0)
		cell.Position = UDim2.new((colIdx - 1) * 0.5, (colIdx - 1) * 3, 0, (rowIdx - 1) * 42)
		pad(cell, 5, 4, 9, 8)
		makeLabel(cell, label, 8.5, Enum.Font.GothamBold, true, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 11), Enum.TextXAlignment.Left, 4)
		return makeLabel(cell, val, 11, Enum.Font.RobotoMono, false, UDim2.fromOffset(0, 12), UDim2.new(1, 0, 0, 15), Enum.TextXAlignment.Left, 4)
	end

	makeMetaCell(1, 1, "PLACE ID", tostring(placeId))
	makeMetaCell(1, 2, "UNIVERSE", tostring(gameId))
	makeMetaCell(2, 1, "VERSION", "v" .. tostring(placeVer))
	local metaUpdated = makeMetaCell(2, 2, "UPDATED", "-")

	-- Clickable Job ID row
	local fullJobId = tostring(getProp(game, "JobId", ""))
	local shortJob = fullJobId ~= "" and (string.sub(fullJobId, 1, 18) .. (#fullJobId > 18 and "..." or "")) or "N/A"
	local jobBtn = Instance.new("TextButton")
	jobBtn.AutoButtonColor = false
	jobBtn.Text = ""
	jobBtn.BackgroundColor3 = BlueSix.Theme.Surface
	jobBtn.BackgroundTransparency = 0.935
	jobBtn.BorderSizePixel = 0
	jobBtn.Size = UDim2.new(1, 0, 0, 28)
	jobBtn.LayoutOrder = 4
	jobBtn.ZIndex = 3
	jobBtn.Parent = expCard
	corner(jobBtn, 9)
	pad(jobBtn, 0, 0, 9, 9)
	wireHover(jobBtn, 0.935, 0.85)
	makeLabel(jobBtn, "JOB ID", 9, Enum.Font.GothamBold, true, UDim2.fromOffset(0, 0), UDim2.new(0.32, 0, 1, 0), Enum.TextXAlignment.Left, 4)
	makeLabel(jobBtn, shortJob, 10, Enum.Font.RobotoMono, false, UDim2.fromScale(0.32, 0), UDim2.new(0.68, 0, 1, 0), Enum.TextXAlignment.Right, 4)
	jobBtn.Activated:Connect(function() copyValue(fullJobId, "Job ID") end)
	table.insert(pUI.surfaces, jobBtn)

	-- Experience description (hidden when empty)
	local expDesc = makeLabel(expCard, "", 10.5, Enum.Font.Gotham, true, nil, UDim2.new(1, 0, 0, 0), Enum.TextXAlignment.Left, 4)
	expDesc.AutomaticSize = Enum.AutomaticSize.Y
	expDesc.TextWrapped = true
	expDesc.TextTruncate = Enum.TextTruncate.None
	expDesc.Visible = false
	expDesc.LayoutOrder = 5

	-- Server quick action buttons
	local srvRow = Instance.new("Frame")
	srvRow.BackgroundTransparency = 1
	srvRow.Size = UDim2.new(1, 0, 0, 30)
	srvRow.LayoutOrder = 6
	srvRow.ZIndex = 3
	srvRow.Parent = expCard

	local function makeHalfBtn(text, xScale, xOff, onClick)
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.Name = text
		b.BackgroundColor3 = BlueSix.Theme.Surface
		b.BackgroundTransparency = 0.90
		b.BorderSizePixel = 0
		b.Position = UDim2.new(xScale, xOff, 0, 0)
		b.Size = UDim2.new(0.5, -3, 1, 0)
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 11
		b.TextColor3 = BlueSix.Theme.Text
		b.Text = text
		b.ZIndex = 4
		b.Parent = srvRow
		corner(b, 9)
		wireHover(b, 0.90, 0.80)
		b.Activated:Connect(function()
			pcall(function() BlueSix:PlaySFX("click") end)
			onClick()
		end)
		table.insert(pUI.surfaces, b)
		table.insert(pUI.texts, b)
		return b
	end
	makeHalfBtn("Server Hop", 0, 0, function()
		if CoreCleanup.ServerHop then CoreCleanup.ServerHop() end
	end)
	makeHalfBtn("Rejoin", 0.5, 3, function()
		if CoreCleanup.Rejoin then CoreCleanup.Rejoin() end
	end)

	-- RIGHT: Account Details Card --------------------------------------------
	local accCard = makeGlassCard(rightCol, "AccountCard", UDim2.new(1, 0, 0, 0), 14, 0.945, 1)
	accCard.AutomaticSize = Enum.AutomaticSize.Y
	pad(accCard, 10, 10, 10, 10)
	local acLayout = Instance.new("UIListLayout")
	acLayout.SortOrder = Enum.SortOrder.LayoutOrder
	acLayout.Padding = UDim.new(0, 5)
	acLayout.Parent = accCard

	makeLabel(accCard, "ACCOUNT DETAILS", 10, Enum.Font.GothamBold, true, nil, UDim2.new(1, 0, 0, 16), Enum.TextXAlignment.Left, 4).LayoutOrder = 0

	local detailRows = {}
	local function makeDetailRow(order, key, initialVal, copyLabel, copyRawFn)
		local r = Instance.new("TextButton")
		r.AutoButtonColor = false
		r.Text = ""
		r.Name = "Row_" .. key
		r.BackgroundColor3 = BlueSix.Theme.Surface
		r.BackgroundTransparency = 0.935
		r.BorderSizePixel = 0
		r.Size = UDim2.new(1, 0, 0, 30)
		r.LayoutOrder = order
		r.ZIndex = 3
		r.Parent = accCard
		corner(r, 9)
		pad(r, 0, 0, 10, 10)
		wireHover(r, 0.935, 0.85)
		makeLabel(r, key, 10.5, Enum.Font.Gotham, true, UDim2.fromOffset(0, 0), UDim2.new(0.42, 0, 1, 0), Enum.TextXAlignment.Left, 4)
		local vLbl = makeLabel(r, initialVal, 10.5, Enum.Font.GothamMedium, false, UDim2.fromScale(0.42, 0), UDim2.new(0.58, 0, 1, 0), Enum.TextXAlignment.Right, 4)
		table.insert(pUI.surfaces, r)
		r.Activated:Connect(function()
			local raw = copyRawFn and copyRawFn() or vLbl.Text
			if raw ~= "" and raw ~= "Hidden" and raw ~= "@hidden" then
				copyValue(raw, copyLabel or key)
			end
		end)
		detailRows[key] = vLbl
		return vLbl
	end

	local rowDisplay = makeDetailRow(1, "Display Name", realDisplayName, "Display Name", function() return BlueSix.Flags.Hide_Name and "Hidden" or realDisplayName end)
	local rowUser = makeDetailRow(2, "Username", "@" .. realUsername, "Username", function() return BlueSix.Flags.Hide_Name and "@hidden" or ("@" .. realUsername) end)
	local rowId = makeDetailRow(3, "User ID", tostring(userId), "User ID", function() return BlueSix.Flags.Hide_Name and "Hidden" or tostring(userId) end)
	makeDetailRow(4, "Membership", membershipText, "Membership")
	makeDetailRow(5, "Verified", hasVerified and "Yes" or "No", "Verified status")
	makeDetailRow(6, "Locale", locale, "Locale")
	makeDetailRow(7, "Created", "~" .. createdEst, "Account creation date")
	local rowUrl = makeDetailRow(8, "Profile URL", "roblox.com/users/" .. tostring(userId), "Profile URL", function()
		return BlueSix.Flags.Hide_Name and "Hidden" or ("https://www.roblox.com/users/" .. tostring(userId) .. "/profile")
	end)

	-- Fetch live game metadata asynchronously
	task.spawn(function()
		local ok, info = pcall(function()
			return game:GetService("MarketplaceService"):GetProductInfo(placeId)
		end)
		if ok and type(info) == "table" then
			expTitle.Text = tostring(info.Name or ("Place " .. tostring(placeId)))
			if type(info.Creator) == "table" then
				expCreator.Text = ("by %s (%s)"):format(tostring(info.Creator.Name or "Unknown"), tostring(info.Creator.CreatorType or "User"))
			else
				expCreator.Text = "Roblox Experience"
			end
			metaUpdated.Text = tostring(info.Updated or "-"):sub(1, 10)
			local desc = tostring(info.Description or ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
			if #desc > 120 then desc = string.sub(desc, 1, 117) .. "..." end
			if desc ~= "" then
				expDesc.Text = desc
				expDesc.Visible = true
			end
		else
			expTitle.Text = "Place " .. tostring(placeId)
			expCreator.Text = "Roblox Experience"
		end
	end)

	-- Live signals (all cleaned up via coreConnect on Unload)
	coreConnect(Players.PlayerAdded, function() kpiPlayers.Text = playerCountText() end)
	coreConnect(Players.PlayerRemoving, function() task.defer(function() kpiPlayers.Text = playerCountText() end) end)
	local okTeamSig, teamSig = pcall(function() return LocalPlayer:GetPropertyChangedSignal("Team") end)
	if okTeamSig and teamSig then
		coreConnect(teamSig, function()
			local t = getProp(LocalPlayer, "Team", nil)
			kpiTeam.Text = (t and t.Name) or "None"
		end)
	end

	-- Throttled 1 Hz live ticker for uptime & latency (safe for headless Luau)
	local lastTick = -1
	local function updateLiveStats()
		onlineLbl.Text = "Online  •  " .. fmtUptime(os.clock() - startClock)
		local okP, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
		if okP and type(ping) == "number" then
			kpiPing.Text = ("%d ms"):format(math.max(0, math.floor(ping * 1000 + 0.5)))
		else
			kpiPing.Text = "-- ms"
		end
	end
	updateLiveStats()
	if RunService and RunService.RenderStepped then
		coreConnect(RunService.RenderStepped, function()
			local now = os.clock()
			if now - lastTick >= 1 then
				lastTick = now
				updateLiveStats()
			end
		end)
	end

	-- Hide system integration hooks
	local function renderAccount(hideName, hideAvatar)
		avatarImg.Image = hideAvatar and "" or realAvatarUrl
		heroName.Text = hideName and "Hidden" or realDisplayName
		heroSub.Text = hideName and "@hidden  •  ID: Hidden" or ("@%s  •  ID: %d"):format(realUsername, userId)
		rowDisplay.Text = hideName and "Hidden" or realDisplayName
		rowUser.Text = hideName and "@hidden" or ("@" .. realUsername)
		rowId.Text = hideName and "Hidden" or tostring(userId)
		rowUrl.Text = hideName and "Hidden" or ("roblox.com/users/" .. tostring(userId))
	end
	renderAccount(false, false)

	ProfileUI.RenderAccount = renderAccount
	ProfileUI.SetRealAvatar = function(url)
		realAvatarUrl = url
		if not (BlueSix.Flags.Hide_Avatar == true) then avatarImg.Image = url end
	end

	-- Live theme refresh
	BlueSix:OnThemeChanged(function()
		pcall(function()
			for _, obj in ipairs(pUI.surfaces) do if obj and obj.Parent then obj.BackgroundColor3 = BlueSix.Theme.Surface end end
			for _, obj in ipairs(pUI.texts) do if obj and obj.Parent then obj.TextColor3 = BlueSix.Theme.Text end end
			for _, obj in ipairs(pUI.subTexts) do if obj and obj.Parent then obj.TextColor3 = BlueSix.Theme.SubText end end
			for _, obj in ipairs(pUI.fadeBgs) do if obj and obj.Parent then obj.BackgroundColor3 = BlueSix.Theme.Background end end
			for _, obj in ipairs(pUI.islandBgs) do if obj and obj.Parent then obj.BackgroundColor3 = BlueSix.Theme.Island end end
			kpiLocale.Text = locale
		end)
	end)
end

---------------------------------------------------------------------------
-- Home
---------------------------------------------------------------------------
do
	local Welcome = Tabs.Home:AddSection({ Name = "Welcome", Side = "Left" })
	local welcomeParagraph = Welcome:AddParagraph({ Title = "Hello, " .. LocalPlayer.DisplayName, Content = "Borderless frosted-glass UI with smooth motion, auto-save, dynamic island & extensible Lua API." })
	ProfileUI.RenderWelcome = function(hideName)
		welcomeParagraph:SetTitle("Hello, " .. (hideName and "Hidden" or LocalPlayer.DisplayName))
	end
	Welcome:AddButton({ Name = "Send a notification", Callback = function()
		BlueSix:Notify({ Title = "BlueSix", Content = "This is a glass toast notification.", Duration = 4 })
	end })
	Welcome:AddButton({ Name = "Hide to status bar", Description = "Morphs the window into the island", Callback = function()
		Window:Close()
	end })
	Welcome:AddButton({ Name = "Test island alert", Description = "Hides UI and sends a status alert", Callback = function()
		Window:Close()
		task.delay(1.6, function()
			BlueSix:Notify({ Title = "Island Alert", Content = "Dynamic status bar notification!", Duration = 3.5 })
		end)
	end })

	local HomeAutoRun = Tabs.Home:AddSection({ Name = "Auto Run", Side = "Left" })
	HomeAutoRun:AddToggle({
		Name = "Auto run on hop",
		Description = "Re-execute via queue_on_teleport",
		Default = true,
		Flag = "AutoRun_Hop",
		Callback = function(v)
			if not BlueSix._LoadingConfig and CoreCleanup.SyncAutoRunHop then
				CoreCleanup.SyncAutoRunHop(v)
			end
		end,
	})
	HomeAutoRun:AddButton({
		Name = "Copy AutoExec loader",
		Callback = function()
			if CoreCleanup.CopyAutoExec then CoreCleanup.CopyAutoExec() end
		end,
	})

	local Quick = Tabs.Home:AddSection({ Name = "Quick toggles", Side = "Right" })
	Quick:AddToggle({ Name = "Master switch", Default = true, Flag = "Master", Callback = function(v)
		logActivity("Master switch -> " .. (v and "ON" or "OFF"), v and "success" or "warn")
	end })
	Quick:AddToggle({ Name = "Anti AFK", Flag = "AntiAFK", Callback = function(v)
		logActivity("Anti AFK -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })

	-- Anti-AFK core
	local VirtualUser = getServiceSafe("VirtualUser")
	local okIdled, idledSig = pcall(function() return LocalPlayer.Idled end)
	if okIdled and idledSig then
		coreConnect(idledSig, function()
			if BlueSix.Flags.AntiAFK and VirtualUser then
				pcall(function()
					VirtualUser:CaptureController()
					VirtualUser:ClickButton2(Vector2.zero)
				end)
				logActivity("Anti AFK prevented idle kick", "info")
			end
		end)
	end

	-- Panic key disables active gameplay features immediately
	Quick:AddKeybind({ Name = "Panic key", Default = Enum.KeyCode.End, ShowMode = false, Flag = "PanicKey", OnPress = function()
		local resetFlags = {
			"Aim_Enabled", "ESP_Box", "ESP_Name", "ESP_Health", "ESP_Tracer",
			"Fullbright", "InfJump", "Noclip", "Fly", "HighlightTarget",
		}
		for _, f in ipairs(resetFlags) do
			if BlueSix.Options[f] then BlueSix.Options[f]:Set(false) end
		end
		if BlueSix.Options.WalkSpeed then BlueSix.Options.WalkSpeed:Set(16) end
		if BlueSix.Options.JumpPower then BlueSix.Options.JumpPower:Set(50) end
		if BlueSix.Options.CamFOV then BlueSix.Options.CamFOV:Set(70) end
		if CoreCleanup.StopMusic then CoreCleanup.StopMusic() end
		if CoreCleanup.StopSpectate then CoreCleanup.StopSpectate() end
		logActivity("PANIC KEY triggered - all features disabled", "error")
		BlueSix:Notify({ Title = "Panic", Content = "All features disabled", Duration = 2.5, Sound = "error" })
	end })

	Quick:AddKeybind({
		Name = "Toggle UI",
		Default = BlueSix.ToggleKey,
		ShowMode = false,
		Flag = "UI_ToggleKey",
		Callback = function(k)
			BlueSix.ToggleKey = k
		end,
	})

	local Preview = Tabs.Home:AddSection({ Name = "Controls preview", Side = "Right" })
	Preview:AddSlider({
		Name = "Glass opacity",
		Min = 0,
		Max = 100,
		Default = math.floor((1 - BlueSix.Theme.GlassTransparency) * 100),
		Suffix = "%",
		Flag = "UI_Opacity",
		Callback = function(v)
			BlueSix:SetTheme({ GlassTransparency = 1 - v / 100 })
		end,
	})
	Preview:AddToggle({
		Name = "Acrylic blur",
		Description = "Needs graphics quality 8+",
		Default = BlueSix.BlurEnabled,
		Flag = "UI_Blur",
		Callback = function(v)
			BlueSix:SetBlur(v)
		end,
	})
end

---------------------------------------------------------------------------
-- Aim
---------------------------------------------------------------------------
do
	local General = Tabs.Aim:AddSection({ Name = "General", Side = "Left" })
	General:AddToggle({ Name = "Enabled", Flag = "Aim_Enabled", Callback = function(v)
		logActivity("Aim -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })
	local AimKey = General:AddKeybind({ Name = "Aim key", Default = "E", Mode = "Hold", Flag = "Aim_Key" })
	General:AddDropdown({ Name = "Target part", Options = { "Head", "Torso", "Random" }, Default = "Head", Flag = "Aim_Part" })
	General:AddToggle({ Name = "Team check", Default = true, Flag = "Aim_Team" })

	local Tuning = Tabs.Aim:AddSection({ Name = "Tuning", Side = "Right" })
	Tuning:AddSlider({ Name = "FOV", Min = 10, Max = 500, Default = 120, Suffix = "px", Flag = "Aim_FOV" })
	Tuning:AddSlider({ Name = "Smoothness", Min = 0, Max = 1, Default = 0.35, Increment = 0.01, Flag = "Aim_Smooth" })
	Tuning:AddToggle({ Name = "Show FOV circle", Flag = "Aim_ShowFOV" })

	-- ScreenGui FOV Circle (works on every executor without Drawing API)
	local fovGui = Instance.new("ScreenGui")
	fovGui.Name = "BlueSixFOV"
	fovGui.IgnoreGuiInset = true
	fovGui.ResetOnSpawn = false
	fovGui.DisplayOrder = 9000
	local fovCircle = Instance.new("Frame")
	fovCircle.Name = "FOV"
	fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	fovCircle.BackgroundTransparency = 1
	fovCircle.Visible = false
	fovCircle.Parent = fovGui
	local fovCorner = Instance.new("UICorner")
	fovCorner.CornerRadius = UDim.new(1, 0)
	fovCorner.Parent = fovCircle
	local fovStroke = Instance.new("UIStroke")
	fovStroke.Thickness = 1.5
	fovStroke.Transparency = 0.35
	fovStroke.Color = Color3.fromRGB(255, 255, 255)
	fovStroke.Parent = fovCircle
	local rootGui = getGuiRoot()
	if rootGui then pcall(function() fovGui.Parent = rootGui end) end
	CoreCleanup.FovGui = fovGui

	local aimPartsRandom = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" }
	local currentRandPart = "Head"
	local lastRandTick = 0

	local function getAimPart(char)
		local choice = BlueSix.Flags.Aim_Part or "Head"
		if choice == "Random" then
			if os.clock() - lastRandTick > 0.35 then
				lastRandTick = os.clock()
				currentRandPart = aimPartsRandom[math.random(1, #aimPartsRandom)]
			end
			choice = currentRandPart
		elseif choice == "Torso" then
			local ok, p = pcall(function()
				return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
			end)
			return ok and p or nil
		end
		local ok, p = pcall(function()
			return char:FindFirstChild(choice) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
		end)
		return ok and p or nil
	end

	local function getClosestTarget(cam, fovRadius, mousePos)
		local bestPart, bestDist = nil, fovRadius
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and (not BlueSix.Flags.Aim_Team or not isTeammate(plr)) then
				local char, hum = getCharParts(plr)
				if char and hum and (hum.Health == nil or hum.Health > 0) then
					local part = getAimPart(char)
					if part then
						local okW, sp, onScreen = pcall(function() return cam:WorldToViewportPoint(part.Position) end)
						if okW and onScreen and sp.Z > 0 then
							local dist = (Vector2.new(sp.X, sp.Y) - mousePos).Magnitude
							if dist < bestDist then
								bestDist = dist
								bestPart = part
							end
						end
					end
				end
			end
		end
		return bestPart
	end

	if RunService then
		coreConnect(RunService.RenderStepped, function()
			if BlueSix.Unloaded then return end
			local cam = workspace.CurrentCamera
			local mouse = getMouseScreenPos()
			local fov = tonumber(BlueSix.Flags.Aim_FOV) or 120
			local master = isMasterOn()
			local show = master and BlueSix.Flags.Aim_ShowFOV == true
			fovCircle.Visible = show
			if show then
				fovCircle.Position = UDim2.fromOffset(mouse.X, mouse.Y)
				fovCircle.Size = UDim2.fromOffset(fov * 2, fov * 2)
				fovStroke.Color = (typeof(BlueSix.Flags.ESP_Color) == "Color3") and BlueSix.Flags.ESP_Color or BlueSix.Theme.Accent
			end
			if not (master and BlueSix.Flags.Aim_Enabled and cam) then return end
			if BlueSix._ListeningKey then return end
			if not AimKey:GetState() then return end
			local target = getClosestTarget(cam, fov, mouse)
			if target then
				local smooth = math.clamp(tonumber(BlueSix.Flags.Aim_Smooth) or 0.35, 0, 1)
				local alpha = math.clamp(1 - smooth * 0.92, 0.08, 1)
				pcall(function()
					local goal = CFrame.lookAt(cam.CFrame.Position, target.Position)
					cam.CFrame = cam.CFrame:Lerp(goal, alpha)
				end)
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Vision
---------------------------------------------------------------------------
do
	local Esp = Tabs.Vision:AddSection({ Name = "ESP", Side = "Left" })
	Esp:AddToggle({ Name = "Boxes", Flag = "ESP_Box" })
	Esp:AddToggle({ Name = "Names", Flag = "ESP_Name" })
	Esp:AddToggle({ Name = "Health bar", Flag = "ESP_Health" })
	Esp:AddToggle({ Name = "Tracers", Flag = "ESP_Tracer" })
	Esp:AddColorPicker({ Name = "ESP color", Default = Color3.fromRGB(120, 165, 255), Flag = "ESP_Color" })
	Esp:AddDropdown({ Name = "Box style", Options = { "Corner", "Full", "Rounded" }, Default = "Corner", Flag = "ESP_BoxStyle" })
	Esp:AddDropdown({ Name = "Elements", Multi = true, Options = { "Distance", "Weapon", "Chams", "Skeleton" }, Default = { "Distance" }, Flag = "ESP_Extra" })

	-- Save original Lighting / Camera FOV for clean restore
	local origLighting = {}
	local origAtmo = nil
	local origAtmoProps = nil
	local customAtmo = nil
	local savedSkies = {}
	local customSky = nil
	local weatherPart, weatherEmitter = nil, nil

	if Lighting then
		pcall(function()
			origLighting = {
				Brightness     = Lighting.Brightness,
				ClockTime      = Lighting.ClockTime,
				FogStart       = Lighting.FogStart,
				FogEnd         = Lighting.FogEnd,
				FogColor       = Lighting.FogColor,
				GlobalShadows  = Lighting.GlobalShadows,
				Ambient        = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
			}
		end)
		pcall(function()
			origAtmo = Lighting:FindFirstChildOfClass("Atmosphere")
			if origAtmo then
				origAtmoProps = {
					Density = origAtmo.Density,
					Offset  = origAtmo.Offset,
					Color   = origAtmo.Color,
					Decay   = origAtmo.Decay,
					Glare   = origAtmo.Glare,
					Haze    = origAtmo.Haze,
				}
			end
		end)
	end
	local origCamFOV = 70
	pcall(function()
		if workspace.CurrentCamera then origCamFOV = workspace.CurrentCamera.FieldOfView end
	end)

	local function ensureAtmo()
		if not Lighting then return nil end
		if origAtmo and origAtmo.Parent then return origAtmo end
		if customAtmo and customAtmo.Parent then return customAtmo end
		local ok, a = pcall(function()
			local inst = Instance.new("Atmosphere")
			inst.Name = "BlueSixAtmosphere"
			inst.Density = 0.25
			inst.Offset = 0
			inst.Glare = 0
			inst.Haze = 0
			inst.Parent = Lighting
			return inst
		end)
		if ok then customAtmo = a; return a end
		return nil
	end

	local function restoreSky()
		if customSky then pcall(function() customSky:Destroy() end); customSky = nil end
		for _, rec in ipairs(savedSkies) do
			pcall(function() if rec.inst and rec.parent then rec.inst.Parent = rec.parent end end)
		end
		table.clear(savedSkies)
	end

	local function stashExistingSkies()
		if not Lighting or #savedSkies > 0 then return end
		pcall(function()
			for _, ch in ipairs(Lighting:GetChildren()) do
				if ch:IsA("Sky") and ch ~= customSky then
					table.insert(savedSkies, { inst = ch, parent = ch.Parent })
					ch.Parent = nil
				end
			end
		end)
	end

	local SKY_PRESETS = {
		Sunset = { Time = 18.2, Color = Color3.fromRGB(255, 130, 88), Decay = Color3.fromRGB(90, 45, 95), Haze = 2.5, Glare = 0.6, Stars = 500 },
		Night  = { Time = 0.5,  Color = Color3.fromRGB(36, 48, 92),   Decay = Color3.fromRGB(12, 16, 36), Haze = 1.2, Glare = 0,   Stars = 5000 },
		Cyber  = { Time = 21.5, Color = Color3.fromRGB(130, 70, 255), Decay = Color3.fromRGB(20, 12, 55), Haze = 2.0, Glare = 0.4, Stars = 3000 },
		Galaxy = { Time = 23.0, Color = Color3.fromRGB(70, 110, 255), Decay = Color3.fromRGB(40, 15, 70), Haze = 1.5, Glare = 0.2, Stars = 8000 },
	}

	local function applyWorldRender()
		if not Lighting then return end
		local fullbright = BlueSix.Flags.Fullbright == true
		local customTimeOn = BlueSix.Flags.World_TimeEnabled == true
		local skyTintOn = BlueSix.Flags.World_SkyTint == true
		local skyCol = (typeof(BlueSix.Flags.World_SkyColor) == "Color3") and BlueSix.Flags.World_SkyColor or Color3.fromRGB(120, 165, 255)
		local skyStyle = BlueSix.Flags.World_SkyStyle or "Default"
		local customSkyId = tostring(BlueSix.Flags.World_SkyID or ""):gsub("%D", "")
		local fogOn = BlueSix.Flags.World_FogEnabled == true
		local fogCol = (typeof(BlueSix.Flags.World_FogColor) == "Color3") and BlueSix.Flags.World_FogColor or Color3.fromRGB(180, 195, 225)
		local fogDist = math.clamp(tonumber(BlueSix.Flags.World_FogDist) or 250, 20, 2000)

		pcall(function()
			-- Brightness / Ambient / Shadows
			if fullbright then
				Lighting.Brightness     = 2
				Lighting.GlobalShadows  = false
				Lighting.Ambient        = Color3.fromRGB(178, 178, 178)
				Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
			else
				Lighting.Brightness     = origLighting.Brightness
				Lighting.GlobalShadows  = origLighting.GlobalShadows
				Lighting.Ambient        = origLighting.Ambient
				Lighting.OutdoorAmbient = skyTintOn and skyCol or origLighting.OutdoorAmbient
			end

			-- Time changer
			local preset = SKY_PRESETS[skyStyle]
			if customTimeOn then
				Lighting.ClockTime = tonumber(BlueSix.Flags.World_Time) or 14
			elseif preset then
				Lighting.ClockTime = preset.Time
			elseif fullbright then
				Lighting.ClockTime = 14
			else
				Lighting.ClockTime = origLighting.ClockTime
			end

			-- Custom sky texture / preset
			if skyStyle == "Custom ID" and customSkyId ~= "" then
				stashExistingSkies()
				if not customSky or not customSky.Parent then
					customSky = Instance.new("Sky")
					customSky.Name = "BlueSixSky"
					customSky.Parent = Lighting
				end
				local uri = "rbxassetid://" .. customSkyId
				customSky.SkyboxBk = uri
				customSky.SkyboxDn = uri
				customSky.SkyboxFt = uri
				customSky.SkyboxLf = uri
				customSky.SkyboxRt = uri
				customSky.SkyboxUp = uri
			elseif preset then
				stashExistingSkies()
				if not customSky or not customSky.Parent then
					customSky = Instance.new("Sky")
					customSky.Name = "BlueSixSky"
					customSky.Parent = Lighting
				end
				customSky.StarCount = preset.Stars
				customSky.CelestialBodiesShown = true
			else
				restoreSky()
			end

			-- Atmosphere (drives sky color + modern fog cleanly)
			if skyTintOn or fogOn or preset then
				local atmo = ensureAtmo()
				if atmo then
					if fogOn then
						atmo.Color = fogCol
						atmo.Decay = skyTintOn and skyCol or fogCol
						atmo.Density = math.clamp(0.95 - (fogDist / 2000) * 0.72, 0.22, 0.92)
						atmo.Haze = math.clamp(2.5 - (fogDist / 1200), 0.8, 3.0)
					elseif skyTintOn then
						atmo.Color = skyCol
						atmo.Decay = Color3.new(skyCol.R * 0.45, skyCol.G * 0.45, skyCol.B * 0.45)
						atmo.Density = 0.38
						atmo.Haze = 2.0
					elseif preset then
						atmo.Color = preset.Color
						atmo.Decay = preset.Decay
						atmo.Density = 0.36
						atmo.Haze = preset.Haze
						atmo.Glare = preset.Glare
					end
				end
			else
				if customAtmo then pcall(function() customAtmo:Destroy() end); customAtmo = nil end
				if origAtmo and origAtmo.Parent and origAtmoProps then
					for k, v in pairs(origAtmoProps) do origAtmo[k] = v end
				end
			end

			-- Legacy fog
			if fogOn then
				Lighting.FogColor = fogCol
				Lighting.FogStart = 0
				Lighting.FogEnd   = fogDist
			elseif fullbright then
				Lighting.FogEnd   = 1e5
				Lighting.FogStart = origLighting.FogStart
				Lighting.FogColor = origLighting.FogColor
			else
				Lighting.FogStart = origLighting.FogStart
				Lighting.FogEnd   = origLighting.FogEnd
				Lighting.FogColor = origLighting.FogColor
			end
		end)
	end

	local function destroyWeather()
		if weatherPart then pcall(function() weatherPart:Destroy() end); weatherPart = nil end
		weatherEmitter = nil
	end

	local function resolveWeatherIcon(style)
		if style == "Snow 2" then return BlueSix:GetIcon("fx_snow2") end
		if style == "Snow 3" then return BlueSix:GetIcon("fx_snow3") end
		if style == "Leaves" then return BlueSix:GetIcon("fx_leaf") end
		if style == "Flowers" then return BlueSix:GetIcon("fx_flower") end
		if style == "Fireflies" then return BlueSix:GetIcon("fx_firefly") end
		return BlueSix:GetIcon("fx_snow1")
	end

	local function ensureWeather()
		local cam = workspace.CurrentCamera
		local parentTarget = cam or workspace
		if weatherPart and weatherPart.Parent == parentTarget and weatherEmitter then return end
		destroyWeather()
		local p = Instance.new("Part")
		p.Name = "BlueSixWeather"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.new(64, 1, 64)
		p.Parent = parentTarget
		local em = Instance.new("ParticleEmitter")
		em.EmissionDirection = Enum.NormalId.Bottom
		em.LightInfluence = 0
		em.LightEmission = 0.65
		em.Lifetime = NumberRange.new(3.5, 5.5)
		em.Speed = NumberRange.new(5, 11)
		em.SpreadAngle = Vector2.new(25, 25)
		em.Rotation = NumberRange.new(0, 360)
		em.RotSpeed = NumberRange.new(-55, 55)
		em.Size = NumberSequence.new(0.45)
		em.Rate = 45
		em.Parent = p
		weatherPart, weatherEmitter = p, em
	end

	local World = Tabs.Vision:AddSection({ Name = "World", Side = "Right" })
	World:AddToggle({ Name = "Fullbright", Flag = "Fullbright", Callback = function(v)
		applyWorldRender()
		logActivity("Fullbright -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })
	World:AddSlider({ Name = "Field of view", Min = 30, Max = 120, Default = 70, Suffix = "°", Flag = "CamFOV", Callback = function(v)
		pcall(function()
			if workspace.CurrentCamera then workspace.CurrentCamera.FieldOfView = v end
		end)
	end })
	World:AddSlider({ Name = "Max distance", Min = 50, Max = 5000, Default = 1500, Increment = 50, Suffix = " studs", Flag = "ESP_Dist" })

	local SkySec = Tabs.Vision:AddSection({ Name = "Sky & Time", Side = "Right" })
	SkySec:AddToggle({ Name = "Sky color tint", Flag = "World_SkyTint", Callback = applyWorldRender })
	SkySec:AddColorPicker({ Name = "Sky color", Default = Color3.fromRGB(120, 165, 255), Flag = "World_SkyColor", Callback = applyWorldRender })
	SkySec:AddDropdown({ Name = "Sky style", Options = { "Default", "Sunset", "Night", "Cyber", "Galaxy", "Custom ID" }, Default = "Default", Flag = "World_SkyStyle", Callback = applyWorldRender })
	SkySec:AddInput({ Name = "Custom Sky ID", Placeholder = "rbxassetid://", Numeric = true, Flag = "World_SkyID", Callback = applyWorldRender })
	SkySec:AddToggle({ Name = "Time changer", Flag = "World_TimeEnabled", Callback = applyWorldRender })
	SkySec:AddSlider({ Name = "Time", Min = 0, Max = 24, Default = 14, Increment = 0.25, Suffix = "h", Flag = "World_Time", Callback = applyWorldRender })

	local AtmoSec = Tabs.Vision:AddSection({ Name = "Fog & Snow", Side = "Left" })
	AtmoSec:AddToggle({ Name = "Fog", Flag = "World_FogEnabled", Callback = applyWorldRender })
	AtmoSec:AddColorPicker({ Name = "Fog color", Default = Color3.fromRGB(180, 195, 225), Flag = "World_FogColor", Callback = applyWorldRender })
	AtmoSec:AddSlider({ Name = "Fog distance", Min = 20, Max = 2000, Default = 250, Increment = 10, Suffix = " studs", Flag = "World_FogDist", Callback = applyWorldRender })
	AtmoSec:AddToggle({ Name = "Snow / Weather", Flag = "World_SnowEnabled" })
	AtmoSec:AddDropdown({ Name = "Weather style", Options = { "Snow 1", "Snow 2", "Snow 3", "Leaves", "Flowers", "Fireflies" }, Default = "Snow 1", Flag = "World_SnowStyle" })
	AtmoSec:AddColorPicker({ Name = "Snow color", Default = Color3.fromRGB(235, 245, 255), Flag = "World_SnowColor" })
	AtmoSec:AddSlider({ Name = "Snow density", Min = 10, Max = 160, Default = 50, Increment = 5, Flag = "World_SnowRate" })
	AtmoSec:AddToggle({ Name = "Snow neon", Description = "Additive HDR Neon glow", Default = true, Flag = "World_SnowNeon" })
	AtmoSec:AddSlider({ Name = "Snow glow", Min = 1.0, Max = 10.0, Default = 4.5, Increment = 0.1, Flag = "World_SnowGlow" })

	if RunService then
		coreConnect(RunService.RenderStepped, function()
			if BlueSix.Unloaded then return end
			-- Keep custom time locked if map script tries to overwrite ClockTime
			if BlueSix.Flags.World_TimeEnabled and Lighting then
				pcall(function()
					local want = tonumber(BlueSix.Flags.World_Time) or 14
					if math.abs(Lighting.ClockTime - want) > 0.05 then
						Lighting.ClockTime = want
					end
				end)
			end
			-- Snow / weather emitter follows above local avatar
			if BlueSix.Flags.World_SnowEnabled then
				local char, _, root = getCharParts(LocalPlayer)
				local anchorPos
				if root then
					anchorPos = root.Position
				elseif char then
					local head = char:FindFirstChild("Head")
					if head then anchorPos = head.Position end
				end
				if not anchorPos then
					local cam = workspace.CurrentCamera
					if cam then anchorPos = cam.CFrame.Position end
				end
				if anchorPos then
					ensureWeather()
					pcall(function()
						local col = (typeof(BlueSix.Flags.World_SnowColor) == "Color3") and BlueSix.Flags.World_SnowColor or Color3.new(1, 1, 1)
						weatherPart.CFrame = CFrame.new(anchorPos + Vector3.new(0, 22, 0))
						weatherEmitter.Texture = resolveWeatherIcon(BlueSix.Flags.World_SnowStyle or "Snow 1") or ""
						weatherEmitter.Color = ColorSequence.new(col)
						weatherEmitter.Rate = tonumber(BlueSix.Flags.World_SnowRate) or 50
						local snowNeon = BlueSix.Flags.World_SnowNeon ~= false
						weatherEmitter.LightEmission = snowNeon and 1 or 0
						weatherEmitter.Brightness = snowNeon and math.clamp(tonumber(BlueSix.Flags.World_SnowGlow) or 4.5, 1, 10) or 1
					end)
				end
			elseif weatherPart then
				destroyWeather()
			end
		end)
	end

	CoreCleanup.RestoreWorld = function()
		destroyWeather()
		restoreSky()
		if customAtmo then pcall(function() customAtmo:Destroy() end); customAtmo = nil end
		if Lighting then
			pcall(function()
				for k, v in pairs(origLighting) do Lighting[k] = v end
				if origAtmo and origAtmo.Parent and origAtmoProps then
					for k, v in pairs(origAtmoProps) do origAtmo[k] = v end
				end
			end)
		end
		pcall(function()
			if workspace.CurrentCamera then workspace.CurrentCamera.FieldOfView = origCamFOV end
		end)
	end

	-- ScreenGui-based ESP (Box, Name/Distance/Weapon, Health bar, Tracer, Skeleton) + Highlight Chams
	local espGui = Instance.new("ScreenGui")
	espGui.Name = "BlueSixESP"
	espGui.IgnoreGuiInset = true
	espGui.ResetOnSpawn = false
	espGui.DisplayOrder = 8999
	local rootGui = getGuiRoot()
	if rootGui then pcall(function() espGui.Parent = rootGui end) end
	CoreCleanup.EspGui = espGui

	local R15_BONES = {
		{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
		{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
		{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
		{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
		{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
	}
	local R6_BONES = {
		{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
		{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
	}
	local espCache = {}

	local function makeLine(parent)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.Visible = false
		f.Parent = parent
		return f
	end

	local function setLine(f, p1, p2, col, thickness, transparency)
		local dx, dy = p2.X - p1.X, p2.Y - p1.Y
		local len = math.sqrt(dx * dx + dy * dy)
		if len < 1 then f.Visible = false return end
		f.Visible = true
		f.Position = UDim2.fromOffset((p1.X + p2.X) * 0.5, (p1.Y + p2.Y) * 0.5)
		f.Size = UDim2.fromOffset(len, thickness or 1.3)
		f.Rotation = math.deg(math.atan2(dy, dx))
		f.BackgroundColor3 = col
		f.BackgroundTransparency = transparency or 0
	end

	local function setCornerBar(bar, x, y, w, h, col)
		bar.Shadow.Visible = true
		bar.Shadow.Position = UDim2.fromOffset(x - 1, y - 1)
		bar.Shadow.Size = UDim2.fromOffset(w + 2, h + 2)
		bar.Fill.Visible = true
		bar.Fill.Position = UDim2.fromOffset(x, y)
		bar.Fill.Size = UDim2.fromOffset(w, h)
		bar.Fill.BackgroundColor3 = col
	end

	local function makeDot(parent, sz)
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Size = UDim2.fromOffset(sz, sz)
		d.BorderSizePixel = 0
		d.Visible = false
		d.ZIndex = 4
		d.Parent = parent
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = d
		local s = Instance.new("UIStroke"); s.Thickness = 1; s.Color = Color3.fromRGB(10, 10, 14); s.Transparency = 0.35; s.Parent = d
		return d
	end

	local function getEntry(plr)
		local e = espCache[plr]
		if e then return e end

		-- Translucent interior gradient fill + outer dark shadow box + Full/Rounded stroke
		local boxShadow = Instance.new("Frame")
		boxShadow.BackgroundTransparency = 1
		boxShadow.BorderSizePixel = 0
		boxShadow.Visible = false
		boxShadow.ZIndex = 1
		boxShadow.Parent = espGui
		local boxShadowStroke = Instance.new("UIStroke")
		boxShadowStroke.Thickness = 2.8
		boxShadowStroke.Color = Color3.fromRGB(8, 10, 14)
		boxShadowStroke.Transparency = 0.55
		boxShadowStroke.Parent = boxShadow
		local boxShadowCorner = Instance.new("UICorner")
		boxShadowCorner.CornerRadius = UDim.new(0, 0)
		boxShadowCorner.Parent = boxShadow

		local boxFill = Instance.new("Frame")
		boxFill.BorderSizePixel = 0
		boxFill.BackgroundTransparency = 0.90
		boxFill.Visible = false
		boxFill.ZIndex = 2
		boxFill.Parent = espGui
		local fillGrad = Instance.new("UIGradient")
		fillGrad.Rotation = 90
		fillGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0.95),
		})
		fillGrad.Parent = boxFill
		local boxFillCorner = Instance.new("UICorner")
		boxFillCorner.CornerRadius = UDim.new(0, 0)
		boxFillCorner.Parent = boxFill
		local fullStroke = Instance.new("UIStroke")
		fullStroke.Thickness = 1.4
		fullStroke.Transparency = 0.05
		fullStroke.Parent = boxFill

		-- 8 tactical corner bracket bars (shadow + colored fill)
		local corners = {}
		for i = 1, 8 do
			local sh = Instance.new("Frame")
			sh.BorderSizePixel = 0
			sh.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
			sh.BackgroundTransparency = 0.45
			sh.Visible = false
			sh.ZIndex = 2
			sh.Parent = espGui
			local fl = Instance.new("Frame")
			fl.BorderSizePixel = 0
			fl.Visible = false
			fl.ZIndex = 3
			fl.Parent = espGui
			corners[i] = { Shadow = sh, Fill = fl }
		end

		-- Frosted mini glass name pill + subtle distance tag
		local namePill = Instance.new("Frame")
		namePill.AnchorPoint = Vector2.new(0.5, 1)
		namePill.BackgroundColor3 = Color3.fromRGB(11, 12, 16)
		namePill.BackgroundTransparency = 0.35
		namePill.BorderSizePixel = 0
		namePill.Size = UDim2.fromOffset(80, 18)
		namePill.AutomaticSize = Enum.AutomaticSize.X
		namePill.Visible = false
		namePill.ZIndex = 5
		namePill.Parent = espGui
		local npc = Instance.new("UICorner"); npc.CornerRadius = UDim.new(0, 6); npc.Parent = namePill
		local npp = Instance.new("UIPadding")
		npp.PaddingLeft = UDim.new(0, 6); npp.PaddingRight = UDim.new(0, 6)
		npp.Parent = namePill
		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Size = UDim2.fromOffset(0, 18)
		nameLbl.AutomaticSize = Enum.AutomaticSize.X
		nameLbl.TextSize = 11
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.RichText = true
		nameLbl.TextColor3 = Color3.fromRGB(245, 246, 250)
		nameLbl.TextStrokeTransparency = 0.65
		nameLbl.ZIndex = 6
		nameLbl.Parent = namePill

		-- Separate bottom weapon/tool badge
		local weaponLbl = Instance.new("TextLabel")
		weaponLbl.BackgroundTransparency = 1
		weaponLbl.AnchorPoint = Vector2.new(0.5, 0)
		weaponLbl.Size = UDim2.fromOffset(180, 14)
		weaponLbl.TextSize = 10
		weaponLbl.Font = Enum.Font.GothamMedium
		weaponLbl.TextStrokeTransparency = 0.45
		weaponLbl.Visible = false
		weaponLbl.ZIndex = 5
		weaponLbl.Parent = espGui

		-- Smooth rounded dark glass health bar + numeric HP label
		local hpBg = Instance.new("Frame")
		hpBg.BorderSizePixel = 0
		hpBg.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
		hpBg.BackgroundTransparency = 0.25
		hpBg.Visible = false
		hpBg.ZIndex = 4
		hpBg.Parent = espGui
		local hbc = Instance.new("UICorner"); hbc.CornerRadius = UDim.new(1, 0); hbc.Parent = hpBg
		local hbs = Instance.new("UIStroke"); hbs.Thickness = 1; hbs.Color = Color3.fromRGB(6, 7, 10); hbs.Transparency = 0.35; hbs.Parent = hpBg
		local hpFill = Instance.new("Frame")
		hpFill.BorderSizePixel = 0
		hpFill.AnchorPoint = Vector2.new(0, 1)
		hpFill.Position = UDim2.fromScale(0, 1)
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.ZIndex = 5
		hpFill.Parent = hpBg
		local hfc = Instance.new("UICorner"); hfc.CornerRadius = UDim.new(1, 0); hfc.Parent = hpFill

		local hpText = Instance.new("TextLabel")
		hpText.BackgroundTransparency = 1
		hpText.AnchorPoint = Vector2.new(1, 0.5)
		hpText.Size = UDim2.fromOffset(28, 12)
		hpText.TextSize = 9
		hpText.Font = Enum.Font.GothamBold
		hpText.TextXAlignment = Enum.TextXAlignment.Right
		hpText.TextColor3 = Color3.fromRGB(245, 246, 250)
		hpText.TextStrokeTransparency = 0.35
		hpText.Visible = false
		hpText.ZIndex = 6
		hpText.Parent = espGui

		local tracer = makeLine(espGui)
		local tracerDot = makeDot(espGui, 4)
		local headDot = makeDot(espGui, 5)
		local bones = {}
		for i = 1, 14 do bones[i] = makeLine(espGui) end

		e = {
			BoxShadow = boxShadow, BoxShadowStroke = boxShadowStroke, BoxShadowCorner = boxShadowCorner,
			BoxFill = boxFill, BoxFillCorner = boxFillCorner, FullStroke = fullStroke,
			Corners = corners, NamePill = namePill, Name = nameLbl, WeaponLbl = weaponLbl,
			HpBg = hpBg, HpFill = hpFill, HpText = hpText, SmoothHp = 1,
			Tracer = tracer, TracerDot = tracerDot, HeadDot = headDot,
			Bones = bones, Cham = nil,
		}
		espCache[plr] = e
		return e
	end

	local function hideEntry(e)
		e.BoxShadow.Visible = false
		e.BoxFill.Visible = false
		for _, c in ipairs(e.Corners) do c.Shadow.Visible = false; c.Fill.Visible = false end
		e.NamePill.Visible = false
		e.WeaponLbl.Visible = false
		e.HpBg.Visible = false
		e.HpText.Visible = false
		e.Tracer.Visible = false
		e.TracerDot.Visible = false
		e.HeadDot.Visible = false
		for _, ln in ipairs(e.Bones) do ln.Visible = false end
		if e.Cham then e.Cham.Enabled = false end
	end

	local function destroyEntry(plr)
		local e = espCache[plr]
		if not e then return end
		pcall(function() e.BoxShadow:Destroy() end)
		pcall(function() e.BoxFill:Destroy() end)
		for _, c in ipairs(e.Corners) do
			pcall(function() c.Shadow:Destroy() end)
			pcall(function() c.Fill:Destroy() end)
		end
		pcall(function() e.NamePill:Destroy() end)
		pcall(function() e.WeaponLbl:Destroy() end)
		pcall(function() e.HpBg:Destroy() end)
		pcall(function() e.HpText:Destroy() end)
		pcall(function() e.Tracer:Destroy() end)
		pcall(function() e.TracerDot:Destroy() end)
		pcall(function() e.HeadDot:Destroy() end)
		for _, ln in ipairs(e.Bones) do pcall(function() ln:Destroy() end) end
		if e.Cham then pcall(function() e.Cham:Destroy() end) end
		espCache[plr] = nil
	end

	coreConnect(Players.PlayerRemoving, destroyEntry)
	CoreCleanup.ClearESP = function()
		for plr in pairs(espCache) do destroyEntry(plr) end
	end

	local HP_GREEN = Color3.fromRGB(52, 211, 153)
	local HP_AMBER = Color3.fromRGB(251, 191, 36)
	local HP_RED = Color3.fromRGB(248, 113, 113)
	local function escEspText(s)
		return (tostring(s or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
	end

	if RunService then
		local espLastT = os.clock()
		coreConnect(RunService.RenderStepped, function()
			if BlueSix.Unloaded then return end
			local nowT = os.clock()
			local dt = math.clamp(nowT - espLastT, 1 / 240, 0.08)
			espLastT = nowT

			local cam = workspace.CurrentCamera
			local master = isMasterOn()
			local showBox = master and BlueSix.Flags.ESP_Box == true
			local showName = master and BlueSix.Flags.ESP_Name == true
			local showHP = master and BlueSix.Flags.ESP_Health == true
			local showTracer = master and BlueSix.Flags.ESP_Tracer == true
			local boxStyle = tostring(BlueSix.Flags.ESP_BoxStyle or "Corner")
			local extra = (type(BlueSix.Flags.ESP_Extra) == "table") and BlueSix.Flags.ESP_Extra or {}
			local showDist = extra.Distance == true
			local showWeapon = extra.Weapon == true
			local showChams = master and extra.Chams == true
			local showSkel = master and extra.Skeleton == true
			local anyESP = showBox or showName or showHP or showTracer or showChams or showSkel
			if not anyESP or not cam then
				for _, e in pairs(espCache) do hideEntry(e) end
				return
			end

			local col = (typeof(BlueSix.Flags.ESP_Color) == "Color3") and BlueSix.Flags.ESP_Color or Color3.fromRGB(120, 165, 255)
			local skelCol = col:Lerp(Color3.new(1, 1, 1), 0.22)
			local maxDist = tonumber(BlueSix.Flags.ESP_Dist) or 1500
			local vp = cam.ViewportSize or Vector2.new(1280, 720)
			local origin = Vector2.new(vp.X * 0.5, vp.Y - 4)
			local hpAlpha = 1 - math.exp(-12 * dt)

			-- Keep FOV slider active if game resets it
			if BlueSix.Flags.CamFOV then
				pcall(function()
					if math.abs(cam.FieldOfView - BlueSix.Flags.CamFOV) > 0.5 then
						cam.FieldOfView = BlueSix.Flags.CamFOV
					end
				end)
			end

			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer then
					local e = getEntry(plr)
					local char, hum, root = getCharParts(plr)
					if not (char and hum and root and (hum.Health == nil or hum.Health > 0)) then
						hideEntry(e)
					else
						local okD, dist = pcall(function() return (root.Position - cam.CFrame.Position).Magnitude end)
						dist = okD and dist or 0
						if dist > maxDist then
							hideEntry(e)
						else
							-- Chams: luminous glass rim
							if showChams then
								pcall(function()
									if not e.Cham or e.Cham.Parent ~= char then
										if e.Cham then e.Cham:Destroy() end
										local hl = Instance.new("Highlight")
										hl.Name = "BlueSixCham"
										hl.Parent = char
										e.Cham = hl
									end
									e.Cham.FillColor = col
									e.Cham.FillTransparency = 0.72
									e.Cham.OutlineColor = col:Lerp(Color3.new(1, 1, 1), 0.35)
									e.Cham.OutlineTransparency = 0.05
									e.Cham.Enabled = true
								end)
							elseif e.Cham then
								e.Cham.Enabled = false
							end

							-- Project top & bottom of character
							local okT, topP, onTop = pcall(function() return cam:WorldToViewportPoint(root.Position + Vector3.new(0, 2.8, 0)) end)
							local okB, botP, onBot = pcall(function() return cam:WorldToViewportPoint(root.Position - Vector3.new(0, 3.2, 0)) end)
							if okT and okB and (onTop or onBot) and topP.Z > 0 and botP.Z > 0 then
								local h = math.max(14, math.abs(botP.Y - topP.Y))
								local w = h * 0.58
								local cx = (topP.X + botP.X) * 0.5
								local yTop = math.min(topP.Y, botP.Y)
								local xL = cx - w * 0.5
								local xR = cx + w * 0.5
								local yBot = yTop + h

								if showBox then
									e.BoxFill.Visible = true
									e.BoxFill.Position = UDim2.fromOffset(xL, yTop)
									e.BoxFill.Size = UDim2.fromOffset(w, h)
									e.BoxFill.BackgroundColor3 = col
									local isCorner = (boxStyle == "Corner")
									local radius = (boxStyle == "Rounded") and math.clamp(math.floor(w * 0.14), 4, 10) or 0
									e.BoxFillCorner.CornerRadius = UDim.new(0, radius)
									e.BoxShadowCorner.CornerRadius = UDim.new(0, radius)
									e.FullStroke.Enabled = not isCorner
									e.FullStroke.Color = col
									e.BoxShadow.Visible = not isCorner
									e.BoxShadow.Position = UDim2.fromOffset(xL, yTop)
									e.BoxShadow.Size = UDim2.fromOffset(w, h)
									if isCorner then
										local cw = math.max(5, math.floor(w * 0.28))
										local ch = math.max(5, math.floor(h * 0.20))
										local tk = 1.6
										setCornerBar(e.Corners[1], xL, yTop, cw, tk, col)
										setCornerBar(e.Corners[2], xL, yTop, tk, ch, col)
										setCornerBar(e.Corners[3], xR - cw, yTop, cw, tk, col)
										setCornerBar(e.Corners[4], xR - tk, yTop, tk, ch, col)
										setCornerBar(e.Corners[5], xL, yBot - tk, cw, tk, col)
										setCornerBar(e.Corners[6], xL, yBot - ch, tk, ch, col)
										setCornerBar(e.Corners[7], xR - cw, yBot - tk, cw, tk, col)
										setCornerBar(e.Corners[8], xR - tk, yBot - ch, tk, ch, col)
									else
										for _, c in ipairs(e.Corners) do c.Shadow.Visible = false; c.Fill.Visible = false end
									end
								else
									e.BoxFill.Visible = false
									e.BoxShadow.Visible = false
									for _, c in ipairs(e.Corners) do c.Shadow.Visible = false; c.Fill.Visible = false end
								end

								if showName then
									local txt = escEspText(plr.DisplayName or plr.Name)
									if showDist then
										txt = txt .. ('  <font color="#9CA3AF">%dm</font>'):format(math.floor(dist))
									end
									e.NamePill.Visible = true
									e.NamePill.Position = UDim2.fromOffset(cx, yTop - 5)
									e.Name.Text = txt
								else
									e.NamePill.Visible = false
								end

								if showWeapon then
									local okTool, tool = pcall(function() return char:FindFirstChildOfClass("Tool") end)
									if okTool and tool then
										e.WeaponLbl.Visible = true
										e.WeaponLbl.Position = UDim2.fromOffset(cx, yBot + 4)
										e.WeaponLbl.Text = tool.Name
										e.WeaponLbl.TextColor3 = col:Lerp(Color3.new(1, 1, 1), 0.35)
									else
										e.WeaponLbl.Visible = false
									end
								else
									e.WeaponLbl.Visible = false
								end

								if showHP then
									local maxH = (hum.MaxHealth and hum.MaxHealth > 0) and hum.MaxHealth or 100
									local curH = hum.Health or maxH
									local pct = math.clamp(curH / maxH, 0, 1)
									e.SmoothHp = e.SmoothHp + (pct - e.SmoothHp) * hpAlpha
									local barCol = (e.SmoothHp >= 0.5)
										and HP_AMBER:Lerp(HP_GREEN, (e.SmoothHp - 0.5) * 2)
										or HP_RED:Lerp(HP_AMBER, e.SmoothHp * 2)
									e.HpBg.Visible = true
									e.HpBg.Position = UDim2.fromOffset(xL - 8, yTop)
									e.HpBg.Size = UDim2.fromOffset(4, h)
									e.HpFill.Size = UDim2.fromScale(1, math.max(0.02, e.SmoothHp))
									e.HpFill.BackgroundColor3 = barCol
									if pct < 0.99 then
										e.HpText.Visible = true
										e.HpText.Text = tostring(math.floor(curH + 0.5))
										e.HpText.Position = UDim2.fromOffset(xL - 11, yBot - h * e.SmoothHp)
									else
										e.HpText.Visible = false
									end
								else
									e.HpBg.Visible = false
									e.HpText.Visible = false
								end

								if showTracer then
									local trAlpha = math.clamp(0.22 + (dist / maxDist) * 0.45, 0.22, 0.65)
									setLine(e.Tracer, origin, Vector2.new(cx, yBot), col, 1.3, trAlpha)
									e.TracerDot.Visible = true
									e.TracerDot.Position = UDim2.fromOffset(cx, yBot)
									e.TracerDot.BackgroundColor3 = col
								else
									e.Tracer.Visible = false
									e.TracerDot.Visible = false
								end

								if showSkel then
									local headPart = char:FindFirstChild("Head")
									if headPart then
										local okH, sH, oH = pcall(function() return cam:WorldToViewportPoint(headPart.Position) end)
										if okH and oH and sH.Z > 0 then
											e.HeadDot.Visible = true
											e.HeadDot.Position = UDim2.fromOffset(sH.X, sH.Y)
											e.HeadDot.BackgroundColor3 = skelCol
										else
											e.HeadDot.Visible = false
										end
									else
										e.HeadDot.Visible = false
									end
									local bones = char:FindFirstChild("UpperTorso") and R15_BONES or R6_BONES
									for i = 1, 14 do
										local pair = bones[i]
										local ln = e.Bones[i]
										if pair then
											local pA, pB = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
											if pA and pB then
												local ok1, s1, o1 = pcall(function() return cam:WorldToViewportPoint(pA.Position) end)
												local ok2, s2, o2 = pcall(function() return cam:WorldToViewportPoint(pB.Position) end)
												if ok1 and ok2 and o1 and o2 and s1.Z > 0 and s2.Z > 0 then
													setLine(ln, Vector2.new(s1.X, s1.Y), Vector2.new(s2.X, s2.Y), skelCol, 1.5, 0.08)
												else
													ln.Visible = false
												end
											else
												ln.Visible = false
											end
										else
											ln.Visible = false
										end
									end
								else
									e.HeadDot.Visible = false
									for _, ln in ipairs(e.Bones) do ln.Visible = false end
								end
							else
								hideEntry(e)
							end
						end
					end
				end
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Movement
---------------------------------------------------------------------------
do
	local origWalk, origJump = 16, 50
	local savedCanCollide = setmetatable({}, { __mode = "k" })
	local flyBV, flyBG
	local flyVel = Vector3.zero
	local flyLookCF = nil
	local flyBank = 0
	local flyPitch = 0
	local flyLastTime = os.clock()

	local function stopFly()
		local char, hum, root = getCharParts(LocalPlayer)
		if root and flyVel.Magnitude > 1 then
			pcall(function() root.AssemblyLinearVelocity = flyVel * 0.35 end)
		end
		flyVel = Vector3.zero
		flyLookCF = nil
		flyBank = 0
		flyPitch = 0
		if flyBV then pcall(function() flyBV:Destroy() end); flyBV = nil end
		if flyBG then pcall(function() flyBG:Destroy() end); flyBG = nil end
		if hum then pcall(function() hum.PlatformStand = false end) end
		local _ = char
	end

	local function restoreCollisions()
		for part, orig in pairs(savedCanCollide) do
			pcall(function() if part and part.Parent then part.CanCollide = orig end end)
		end
		table.clear(savedCanCollide)
	end

	local function applySpeedJump()
		local _, hum = getCharParts(LocalPlayer)
		if not hum then return end
		pcall(function()
			local ws = tonumber(BlueSix.Flags.WalkSpeed)
			if ws then hum.WalkSpeed = ws end
			local jp = tonumber(BlueSix.Flags.JumpPower)
			if jp then
				hum.UseJumpPower = true
				hum.JumpPower = jp
			end
		end)
	end

	local Char = Tabs.Movement:AddSection({ Name = "Character", Side = "Left" })
	Char:AddSlider({ Name = "WalkSpeed", Min = 16, Max = 200, Default = 16, Flag = "WalkSpeed", Callback = function(v)
		local _, hum = getCharParts(LocalPlayer)
		if hum then pcall(function() hum.WalkSpeed = v end) end
	end })
	Char:AddSlider({ Name = "JumpPower", Min = 50, Max = 300, Default = 50, Flag = "JumpPower", Callback = function(v)
		local _, hum = getCharParts(LocalPlayer)
		if hum then pcall(function() hum.UseJumpPower = true; hum.JumpPower = v end) end
	end })
	Char:AddToggle({ Name = "Infinite jump", Flag = "InfJump", Callback = function(v)
		logActivity("Infinite jump -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })
	Char:AddToggle({ Name = "Noclip", Flag = "Noclip", Callback = function(v)
		if not v then restoreCollisions() end
		logActivity("Noclip -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })

	local Fly = Tabs.Movement:AddSection({ Name = "Fly", Side = "Right" })
	local FlyToggle = Fly:AddToggle({ Name = "Fly", Flag = "Fly", Callback = function(v)
		if not v then stopFly() end
		logActivity("Fly -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })
	Fly:AddKeybind({ Name = "Fly key", Default = "F", Mode = "Toggle", Flag = "FlyKey", OnState = function(on)
		if not BlueSix._ListeningKey then FlyToggle:Set(on) end
	end })
	Fly:AddSlider({ Name = "Fly speed", Min = 10, Max = 300, Default = 60, Flag = "FlySpeed" })
	Fly:AddSlider({ Name = "Fly smooth", Min = 2, Max = 20, Default = 8, Increment = 1, Flag = "FlySmooth" })
	Fly:AddButton({ Name = "Teleport to spawn", Callback = function()
		local _, _, root = getCharParts(LocalPlayer)
		if not root then
			BlueSix:Notify({ Title = "Teleport", Content = "Character not found", Duration = 2 })
			return
		end
		local spawnCF = CFrame.new(0, 10, 0)
		pcall(function()
			for _, inst in ipairs(workspace:GetDescendants()) do
				if inst:IsA("SpawnLocation") then
					spawnCF = inst.CFrame + Vector3.new(0, 4, 0)
					break
				end
			end
		end)
		pcall(function() root.CFrame = spawnCF end)
		logActivity("Teleported to spawn", "success")
		BlueSix:Notify({ Title = "Teleport", Content = "Teleported to spawn", Duration = 2 })
	end })

	-- Re-apply speed/jump on respawn
	local okCA, caSig = pcall(function() return LocalPlayer.CharacterAdded end)
	if okCA and caSig then
		coreConnect(caSig, function()
			stopFly()
			table.clear(savedCanCollide)
			task.wait(0.2)
			applySpeedJump()
		end)
	end

	-- Infinite jump
	if UserInputService then
		local okJR, jrSig = pcall(function() return UserInputService.JumpRequest end)
		if okJR and jrSig then
			coreConnect(jrSig, function()
				if isMasterOn() and BlueSix.Flags.InfJump then
					local _, hum = getCharParts(LocalPlayer)
					if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end) end
				end
			end)
		end
	end

	-- Noclip & Fly loop
	if RunService then
		local okSt, stSig = pcall(function() return RunService.Stepped end)
		if okSt and stSig then
			coreConnect(stSig, function()
				if BlueSix.Unloaded then return end
				local char, hum, root = getCharParts(LocalPlayer)
				if not (char and hum and root) then return end
				local master = isMasterOn()
				if master and BlueSix.Flags.Noclip then
					pcall(function()
						for _, part in ipairs(char:GetDescendants()) do
							if part:IsA("BasePart") then
								if savedCanCollide[part] == nil then savedCanCollide[part] = part.CanCollide end
								part.CanCollide = false
							end
						end
					end)
				end
				if master and BlueSix.Flags.Fly then
					local cam = workspace.CurrentCamera
					if cam then
						pcall(function()
							local now = os.clock()
							local dt = math.clamp(now - flyLastTime, 1 / 240, 0.05)
							flyLastTime = now

							if not flyBV or flyBV.Parent ~= root then
								if flyBV then flyBV:Destroy() end
								flyBV = Instance.new("BodyVelocity")
								flyBV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
								flyBV.P = 8000
								flyBV.Velocity = Vector3.zero
								flyBV.Parent = root
							end
							if not flyBG or flyBG.Parent ~= root then
								if flyBG then flyBG:Destroy() end
								flyBG = Instance.new("BodyGyro")
								flyBG.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
								flyBG.P = 18000
								flyBG.D = 900
								flyBG.Parent = root
							end
							hum.PlatformStand = true
							local dir = Vector3.zero
							local cf = cam.CFrame
							if isKeyHeld(Enum.KeyCode.W) then dir += cf.LookVector end
							if isKeyHeld(Enum.KeyCode.S) then dir -= cf.LookVector end
							if isKeyHeld(Enum.KeyCode.D) then dir += cf.RightVector end
							if isKeyHeld(Enum.KeyCode.A) then dir -= cf.RightVector end
							if isKeyHeld(Enum.KeyCode.Space) or isKeyHeld(Enum.KeyCode.E) then dir += Vector3.new(0, 1, 0) end
							if isKeyHeld(Enum.KeyCode.LeftControl) or isKeyHeld(Enum.KeyCode.Q) then dir -= Vector3.new(0, 1, 0) end

							local spd = tonumber(BlueSix.Flags.FlySpeed) or 60
							local targetVel = (dir.Magnitude > 0) and (dir.Unit * spd) or Vector3.zero
							local smooth = tonumber(BlueSix.Flags.FlySmooth) or 8
							local useRate = (targetVel.Magnitude > flyVel.Magnitude) and smooth or (smooth * 0.72)
							flyVel = flyVel:Lerp(targetVel, 1 - math.exp(-useRate * dt))

							local hoverBob = (targetVel.Magnitude < 0.1 and flyVel.Magnitude < 2)
								and Vector3.new(0, math.sin(now * 2.4) * 0.35, 0) or Vector3.zero
							flyBV.Velocity = flyVel + hoverBob

							local fwdRatio = math.clamp(flyVel:Dot(cf.LookVector) / math.max(spd, 1), -1, 1)
							local rightRatio = math.clamp(flyVel:Dot(cf.RightVector) / math.max(spd, 1), -1, 1)
							local tiltAlpha = 1 - math.exp(-10 * dt)
							flyPitch = flyPitch + (-fwdRatio * math.rad(13) - flyPitch) * tiltAlpha
							flyBank = flyBank + (-rightRatio * math.rad(15) - flyBank) * tiltAlpha
							local targetCF = CFrame.lookAt(Vector3.zero, cf.LookVector) * CFrame.Angles(flyPitch, 0, flyBank)
							flyLookCF = flyLookCF and flyLookCF:Lerp(targetCF, 1 - math.exp(-12 * dt)) or targetCF
							flyBG.CFrame = flyLookCF
						end)
					end
				elseif flyBV or flyBG then
					stopFly()
				end
			end)
		end
	end

	CoreCleanup.RestoreMovement = function()
		stopFly()
		restoreCollisions()
		local _, hum = getCharParts(LocalPlayer)
		if hum then
			pcall(function()
				hum.WalkSpeed = origWalk
				hum.JumpPower = origJump
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Music (Roblox Audio + YouTube Search & URL Support)
---------------------------------------------------------------------------
do (function()
	local musicSound = Instance.new("Sound")
	musicSound.Name = "BlueSixMusic"
	musicSound.Volume = 2
	musicSound.PlaybackSpeed = 1
	musicSound.Looped = true
	if SoundService then pcall(function() musicSound.Parent = SoundService end) end
	CoreCleanup.MusicSound = musicSound

	local MarketplaceService = getServiceSafe("MarketplaceService")
	local HttpServiceM = getServiceSafe("HttpService")
	local TweenServiceM = getServiceSafe("TweenService")

	local ytReqFn = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (typeof(syn) == "table" and typeof(syn.request) == "function" and syn.request)
		or (typeof(http) == "table" and typeof(http.request) == "function" and http.request)
	local ytGetAsset = (typeof(getcustomasset) == "function" and getcustomasset)
		or (typeof(getsynasset) == "function" and getsynasset)
	local ytHasFs = typeof(readfile) == "function"
		and typeof(writefile) == "function"
		and typeof(isfile) == "function"
		and typeof(isfolder) == "function"
		and typeof(makefolder) == "function"
	local ytDelFile = typeof(delfile) == "function" and delfile or nil
	local ytGenv = (typeof(getgenv) == "function" and getgenv()) or _G

	local YT_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
	local YT_CACHE_DIR = BlueSix.Folder .. "/yt_cache"
	local YT_IPC_DIR = BlueSix.Folder .. "/yt_bridge"
	local YT_CFG_PATH = BlueSix.Folder .. "/yt_config.json"
	local YT_DEFAULT_CLOUD_URL = "https://bluesix-yt-bridge.onrender.com"
	local YT_DEFAULT_API_KEY = ""
	local YT_LOCAL_URL = "http://127.0.0.1:17420"

	local function ensureYtDirs()
		if not ytHasFs then return false end
		pcall(function()
			if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
			if not isfolder(YT_CACHE_DIR) then makefolder(YT_CACHE_DIR) end
			if not isfolder(YT_IPC_DIR) then makefolder(YT_IPC_DIR) end
		end)
		return true
	end
	ensureYtDirs()

	local function ytUrlEncode(s)
		return (tostring(s or ""):gsub("([^%w%-_%.~])", function(c)
			return string.format("%%%02X", string.byte(c))
		end))
	end

	local function normalizeBridgeUrl(u)
		if type(u) ~= "string" then return nil end
		local s = u:match("^%s*(.-)%s*$")
		if s == "" or s:sub(1, 10) == "__BLUESIX_" then return nil end
		s = s:gsub("/+$", "")
		return (s ~= "") and s or nil
	end

	local function readYtConfig()
		if not (ytHasFs and HttpServiceM) then return nil end
		local ok, cfg = pcall(function()
			if isfile(YT_CFG_PATH) then
				return HttpServiceM:JSONDecode(readfile(YT_CFG_PATH))
			end
			return nil
		end)
		return (ok and type(cfg) == "table") and cfg or nil
	end

	local function getBridgeApiKey()
		if type(ytGenv) == "table" and type(ytGenv.BlueSix_YT_ApiKey) == "string" and ytGenv.BlueSix_YT_ApiKey ~= "" then
			return ytGenv.BlueSix_YT_ApiKey
		end
		local cfg = readYtConfig()
		if cfg and type(cfg.apiKey) == "string" and cfg.apiKey ~= "" then
			return cfg.apiKey
		end
		if type(YT_DEFAULT_API_KEY) == "string" and YT_DEFAULT_API_KEY ~= "" and YT_DEFAULT_API_KEY:sub(1, 10) ~= "__BLUESIX_" then
			return YT_DEFAULT_API_KEY
		end
		return ""
	end

	local function ytBridgeHeaders(acceptJson)
		local h = {}
		if acceptJson then
			h["Accept"] = "application/json"
		end
		local key = getBridgeApiKey()
		if key ~= "" then
			h["X-API-Key"] = key
		end
		return h
	end

	local ytActiveBaseUrl = nil
	local ytBridgeMode = "none" -- "http" | "ipc" | "none"
	local ytBridgeKind = "none" -- "local" | "cloud" | "ipc" | "none"
	local ytLastCheck = 0
	local ipcSeq = 0

	local function getBridgeCandidates()
		local list, seen = {}, {}
		local function add(u)
			local norm = normalizeBridgeUrl(u)
			if norm and not seen[norm] then
				seen[norm] = true
				table.insert(list, norm)
			end
		end
		local overrideUrl = (type(ytGenv) == "table") and normalizeBridgeUrl(ytGenv.BlueSix_YT_Bridge) or nil
		local cfg = readYtConfig()
		local cfgUrl = cfg and normalizeBridgeUrl(cfg.bridgeUrl) or nil
		local cloudUrl = normalizeBridgeUrl(YT_DEFAULT_CLOUD_URL)

		local ipcAliveNow = false
		if ytHasFs then
			local alivePath = YT_IPC_DIR .. "/bridge_alive.json"
			if isfile(alivePath) then
				local ok, raw = pcall(readfile, alivePath)
				if ok and HttpServiceM then
					local okD, d = pcall(function() return HttpServiceM:JSONDecode(raw) end)
					if okD and type(d) == "table" and d.ok and math.abs(os.time() - (tonumber(d.ts) or 0)) <= 15 then
						ipcAliveNow = true
					end
				end
			end
		end

		add(overrideUrl)
		add(cfgUrl)
		add(cloudUrl)
		add(YT_LOCAL_URL)
		return list
	end

	local function getBridgeBaseUrl()
		if ytActiveBaseUrl then return ytActiveBaseUrl end
		local cands = getBridgeCandidates()
		return cands[1] or YT_LOCAL_URL
	end

	local function ytHttp(opts)
		if ytReqFn then
			local ok, res = pcall(function() return ytReqFn(opts) end)
			if ok and type(res) == "table" then
				local code = tonumber(res.StatusCode or res.status_code or 0) or 0
				local body = res.Body or res.body
				if code >= 200 and code < 300 and type(body) == "string" then
					return body, code, nil
				end
				return body, code, "HTTP " .. tostring(code)
			end
			return nil, 0, tostring(res)
		end
		if (opts.Method or "GET") == "GET" then
			local ok, body = pcall(function() return game:HttpGet(opts.Url) end)
			if ok and type(body) == "string" then
				return body, 200, nil
			end
			return nil, 0, tostring(body)
		end
		return nil, 0, "Executor lacks request()"
	end

	local function ytJsonDecode(str)
		if not HttpServiceM or type(str) ~= "string" or str == "" then return nil end
		local ok, d = pcall(function() return HttpServiceM:JSONDecode(str) end)
		return ok and d or nil
	end

	local function ytJsonEncode(tbl)
		if not HttpServiceM then return nil end
		local ok, s = pcall(function() return HttpServiceM:JSONEncode(tbl) end)
		return ok and s or nil
	end

	local function isValidYtId(id)
		return type(id) == "string" and #id == 11 and id:match("^[%w%-_]+$") ~= nil
	end

	local function parseYouTubeUrl(raw)
		local s = tostring(raw or ""):match("^%s*(.-)%s*$")
		if s == "" then return nil end
		local explicit = s:match("^yt:([%w%-_]+)$")
		if isValidYtId(explicit) then return explicit end
		local lower = s:lower()
		if not (lower:find("youtube%.com", 1, false) or lower:find("youtu%.be/", 1, false)) then
			return nil
		end
		local patterns = {
			"[%?&]v=([%w%-_]+)",
			"youtu%.be/([%w%-_]+)",
			"youtube%.com/shorts/([%w%-_]+)",
			"youtube%.com/embed/([%w%-_]+)",
			"youtube%.com/live/([%w%-_]+)",
		}
		for _, pat in ipairs(patterns) do
			local m = s:match(pat)
			if m and #m >= 11 then
				local cand = m:sub(1, 11)
				if isValidYtId(cand) then return cand end
			end
		end
		return nil
	end

	local function parseYouTubeIdOrUrl(raw)
		local s = tostring(raw or ""):match("^%s*(.-)%s*$")
		if isValidYtId(s) then return s end
		return parseYouTubeUrl(s)
	end

	local function parseRobloxSoundId(raw)
		local s = tostring(raw or ""):match("^%s*(.-)%s*$")
		if s == "" then return nil end
		local pure = s:match("^(%d+)$")
		if pure and #pure >= 4 then return pure end
		local rbx = s:match("rbxassetid://(%d+)")
			or s:match("roblox%.com/library/(%d+)")
			or s:match("roblox%.com/catalog/(%d+)")
			or s:match("create%.roblox%.com/store/asset/(%d+)")
		if rbx and #rbx >= 4 then return rbx end
		return nil
	end

	local function isIpcAlive()
		if not ytHasFs then return false end
		local alivePath = YT_IPC_DIR .. "/bridge_alive.json"
		if not isfile(alivePath) then return false end
		local ok, raw = pcall(readfile, alivePath)
		if not ok then return false end
		local d = ytJsonDecode(raw)
		if type(d) ~= "table" or not d.ok then return false end
		local ts = tonumber(d.ts) or 0
		return math.abs(os.time() - ts) <= 15
	end

	local function checkYTBridge(force)
		local now = os.clock()
		if not force and (now - ytLastCheck) < 4 and ytBridgeMode ~= "none" then
			return ytBridgeMode ~= "none", ytBridgeKind
		end
		ytLastCheck = now
		local hdrs = ytBridgeHeaders(true)
		for _, base in ipairs(getBridgeCandidates()) do
			local body, code = ytHttp({
				Url = base .. "/health",
				Method = "GET",
				Headers = hdrs,
			})
			if code == 200 and type(body) == "string" then
				local d = ytJsonDecode(body)
				if type(d) == "table" and d.ok then
					ytBridgeMode = "http"
					ytActiveBaseUrl = base
					if d.mode == "cloud" or not base:find("127%.0%.0%.1", 1, false) then
						ytBridgeKind = "cloud"
					else
						ytBridgeKind = "local"
					end
					return true, ytBridgeKind, d
				end
			end
		end
		if isIpcAlive() then
			ytBridgeMode = "ipc"
			ytActiveBaseUrl = nil
			ytBridgeKind = "ipc"
			return true, "ipc"
		end
		ytBridgeMode = "none"
		ytActiveBaseUrl = nil
		ytBridgeKind = "none"
		return false, "none"
	end

	local function ipcCall(payload, timeoutSec)
		if not ytHasFs then return nil, "Filesystem unavailable" end
		ensureYtDirs()
		ipcSeq += 1
		local uid = string.format("%d_%d_%d", os.time(), math.floor(os.clock() * 1000) % 100000, ipcSeq)
		local reqPath = YT_IPC_DIR .. "/req_" .. uid .. ".json"
		local resPath = YT_IPC_DIR .. "/res_" .. uid .. ".json"
		local encoded = ytJsonEncode(payload)
		if not encoded then return nil, "JSON encode failed" end
		local okW = pcall(writefile, reqPath, encoded)
		if not okW then return nil, "Failed to write IPC request" end
		local deadline = os.clock() + (timeoutSec or 60)
		while os.clock() < deadline and not BlueSix.Unloaded do
			if isfile(resPath) then
				task.wait(0.05)
				local okR, raw = pcall(readfile, resPath)
				if ytDelFile then pcall(ytDelFile, resPath) end
				if okR and type(raw) == "string" and #raw > 0 then
					local d = ytJsonDecode(raw)
					if type(d) == "table" then
						return d, nil
					end
				end
				return nil, "Invalid IPC response"
			end
			task.wait(0.15)
		end
		if ytDelFile then pcall(ytDelFile, reqPath) end
		return nil, "Bridge request timed out"
	end

	local function bridgeHttpGetRaw(base, endpoint, queryStr)
		local url = base .. endpoint .. (queryStr and ("?" .. queryStr) or "")
		local body, code, err = ytHttp({
			Url = url,
			Method = "GET",
			Headers = ytBridgeHeaders(true),
		})
		local d = (type(body) == "string" and #body > 0) and ytJsonDecode(body) or nil
		if type(d) ~= "table" then d = nil end
		return d, tonumber(code) or 0, tostring(err or "Bridge HTTP error")
	end

	local function bridgeHttpGet(base, endpoint, queryStr)
		local d, code, err = bridgeHttpGetRaw(base, endpoint, queryStr)
		if d then
			if d.ok then return d, nil, true end
			return nil, tostring(d.error or err or ("HTTP " .. tostring(code))), true
		end
		return nil, err, false
	end

	local function bridgeRequest(endpoint, queryStr, ipcPayload, timeoutSec)
		local okB = checkYTBridge(false)
		if not okB then
			okB = checkYTBridge(true)
		end
		if not okB then
			return nil, "YT Bridge offline"
		end
		if ytBridgeMode == "http" and ytActiveBaseUrl then
			local res, err, gotJson = bridgeHttpGet(ytActiveBaseUrl, endpoint, queryStr)
			if res or gotJson then
				return res, err
			end
			-- Active HTTP bridge stopped responding: re-check once and failover (local <-> cloud <-> IPC)
			local prevBase = ytActiveBaseUrl
			local okRetry = checkYTBridge(true)
			if okRetry then
				if ytBridgeMode == "http" and ytActiveBaseUrl and ytActiveBaseUrl ~= prevBase then
					local r2, e2 = bridgeHttpGet(ytActiveBaseUrl, endpoint, queryStr)
					return r2, e2
				elseif ytBridgeMode == "ipc" and ipcPayload then
					return ipcCall(ipcPayload, timeoutSec)
				end
			end
			return nil, err
		elseif ytBridgeMode == "ipc" and ipcPayload then
			return ipcCall(ipcPayload, timeoutSec)
		end
		return nil, "YT Bridge offline"
	end

	local thumbAssetCache = {}
	local thumbInFlight = {}
	local function getYTThumbAsset(videoId, onReady)
		if not isValidYtId(videoId) or not ytHasFs or not ytGetAsset then return nil end
		if thumbAssetCache[videoId] then
			if onReady then task.defer(onReady, thumbAssetCache[videoId]) end
			return thumbAssetCache[videoId]
		end
		ensureYtDirs()
		local rel = YT_CACHE_DIR .. "/" .. videoId .. ".jpg"
		if isfile(rel) then
			local okA, asset = pcall(ytGetAsset, rel)
			if okA and type(asset) == "string" and asset ~= "" then
				thumbAssetCache[videoId] = asset
				if onReady then task.defer(onReady, asset) end
				return asset
			end
		end
		if onReady then
			thumbInFlight[videoId] = thumbInFlight[videoId] or {}
			table.insert(thumbInFlight[videoId], onReady)
			if #thumbInFlight[videoId] > 1 then return nil end
			task.spawn(function()
				local raw, code = ytHttp({
					Url = "https://i.ytimg.com/vi/" .. videoId .. "/mqdefault.jpg",
					Method = "GET",
					Headers = { ["User-Agent"] = YT_UA },
				})
				local asset = nil
				if code == 200 and type(raw) == "string" and #raw > 512 then
					pcall(writefile, rel, raw)
					local okA, id = pcall(ytGetAsset, rel)
					if okA and type(id) == "string" and id ~= "" then
						asset = id
						thumbAssetCache[videoId] = id
					end
				end
				local cbs = thumbInFlight[videoId]
				thumbInFlight[videoId] = nil
				if asset and cbs then
					for _, cb in ipairs(cbs) do pcall(cb, asset) end
				end
			end)
		end
		return nil
	end

	local function fetchYTOEmbed(videoId)
		local url = "https://www.youtube.com/oembed?url=" .. ytUrlEncode("https://www.youtube.com/watch?v=" .. videoId) .. "&format=json"
		local body, code = ytHttp({
			Url = url,
			Method = "GET",
			Headers = { ["User-Agent"] = YT_UA, ["Accept"] = "application/json" },
		})
		if code == 200 and type(body) == "string" then
			local d = ytJsonDecode(body)
			if type(d) == "table" and type(d.title) == "string" then
				return d.title, tostring(d.author_name or "YouTube")
			end
		end
		return nil, nil
	end

	local function collectRunsText(obj)
		if type(obj) ~= "table" then return "" end
		if type(obj.simpleText) == "string" then return obj.simpleText end
		if type(obj.runs) == "table" then
			local out = {}
			for _, r in ipairs(obj.runs) do
				if type(r) == "table" and type(r.text) == "string" then
					table.insert(out, r.text)
				end
			end
			return table.concat(out)
		end
		return ""
	end

	local function searchYouTubeDirect(query, limit)
		local bodyStr = ytJsonEncode({
			context = {
				client = {
					clientName = "WEB",
					clientVersion = "2.20240529.01.00",
					hl = "en",
					gl = "US",
				},
			},
			query = query,
		})
		if not bodyStr then return nil, "JSON encode failed" end
		local raw, code, err = ytHttp({
			Url = "https://www.youtube.com/youtubei/v1/search",
			Method = "POST",
			Headers = {
				["Content-Type"] = "application/json; charset=utf-8",
				["User-Agent"] = YT_UA,
				["Accept-Language"] = "en-US,en;q=0.9,th;q=0.8",
			},
			Body = bodyStr,
		})
		if code ~= 200 or type(raw) ~= "string" then
			return nil, tostring(err or ("HTTP " .. tostring(code)))
		end
		local data = ytJsonDecode(raw)
		if type(data) ~= "table" then return nil, "Invalid YouTube response" end
		local okNav, sections = pcall(function()
			return data.contents.twoColumnSearchResultsRenderer.primaryContents.sectionListRenderer.contents
		end)
		if not okNav or type(sections) ~= "table" then
			return nil, "Unexpected YouTube search layout"
		end
		local results, seen = {}, {}
		local maxN = math.clamp(tonumber(limit) or 10, 1, 15)
		for _, sec in ipairs(sections) do
			local items = type(sec) == "table" and sec.itemSectionRenderer and sec.itemSectionRenderer.contents
			if type(items) == "table" then
				for _, it in ipairs(items) do
					local vr = type(it) == "table" and it.videoRenderer
					if type(vr) == "table" then
						local vid = vr.videoId
						local dur = collectRunsText(vr.lengthText)
						if isValidYtId(vid) and not seen[vid] and dur ~= "" then
							seen[vid] = true
							local title = collectRunsText(vr.title)
							local artist = collectRunsText(vr.ownerText)
							if artist == "" then artist = collectRunsText(vr.longBylineText) end
							table.insert(results, {
								id = vid,
								source = "youtube",
								title = (title ~= "" and title) or ("YouTube (" .. vid .. ")"),
								artist = (artist ~= "" and artist) or "YouTube",
								duration = dur,
							})
							if #results >= maxN then return results, nil end
						end
					end
				end
			end
		end
		return results, nil
	end

	CoreCleanup.SearchYouTube = function(query, limit)
		local q = tostring(query or ""):match("^%s*(.-)%s*$")
		if q == "" then return {}, "Empty query" end
		local lim = math.clamp(tonumber(limit) or 10, 1, 15)
		local res, err = searchYouTubeDirect(q, lim)
		if type(res) == "table" and #res > 0 then
			return res, nil
		end
		local bRes, bErr = bridgeRequest(
			"/search",
			"q=" .. ytUrlEncode(q) .. "&limit=" .. tostring(lim),
			{ action = "search", query = q, limit = lim },
			20
		)
		if type(bRes) == "table" and type(bRes.results) == "table" then
			local out = {}
			for _, it in ipairs(bRes.results) do
				if type(it) == "table" and isValidYtId(it.id) then
					table.insert(out, {
						id = it.id,
						source = "youtube",
						title = tostring(it.title or ("YouTube (" .. it.id .. ")")),
						artist = tostring(it.artist or "YouTube"),
						duration = tostring(it.duration or ""),
					})
				end
			end
			return out, nil
		end
		return {}, tostring(err or bErr or "Search failed")
	end

	CoreCleanup.ParseYouTubeUrl = parseYouTubeUrl
	CoreCleanup.ParseYouTubeId = parseYouTubeIdOrUrl
	CoreCleanup.ParseRobloxSoundId = parseRobloxSoundId
	CoreCleanup.CheckYTBridge = checkYTBridge
	CoreCleanup.GetYTThumb = getYTThumbAsset
	CoreCleanup.IsYTCached = function(videoId)
		return isValidYtId(videoId) and ytHasFs and isfile(YT_CACHE_DIR .. "/" .. videoId .. ".mp3")
	end

	CoreCleanup.MusicState = {
		Id = "",
		Source = "roblox",
		Title = "No track playing",
		Artist = "Search YouTube, paste URL, or Sound ID",
		Duration = "",
		Loading = false,
	}

	local musicPlayToken = 0

	CoreCleanup.StopMusic = function()
		musicPlayToken += 1
		CoreCleanup.MusicState.Loading = false
		pcall(function() musicSound:Stop() end)
		if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
	end

	CoreCleanup.PlayMusicId = function(rawId, customTitle, customArtist)
		local raw = parseRobloxSoundId(rawId) or tostring(rawId or ""):gsub("%D", "")
		if raw == "" then
			BlueSix:Notify({ Title = "Music", Content = "Enter a valid Sound ID first", Duration = 2.5, Sound = "error" })
			return false
		end
		musicPlayToken += 1
		CoreCleanup.MusicState = {
			Id = raw,
			Source = "roblox",
			Title = customTitle or ("Audio #" .. raw),
			Artist = customArtist or "Loading track info...",
			Duration = "",
			Loading = false,
		}
		pcall(function()
			musicSound:Stop()
			musicSound.SoundId = "rbxassetid://" .. raw
			musicSound.Volume = tonumber(BlueSix.Flags.Music_Volume) or 2
			musicSound.PlaybackSpeed = tonumber(BlueSix.Flags.Music_Pitch) or 1
			musicSound.Looped = BlueSix.Flags.Music_Loop ~= false
			musicSound:Play()
		end)
		if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
		if MarketplaceService and not customTitle then
			task.spawn(function()
				local numId = tonumber(raw)
				if not numId then return end
				local okI, info = pcall(function() return MarketplaceService:GetProductInfo(numId) end)
				if okI and type(info) == "table" and CoreCleanup.MusicState.Source == "roblox" and CoreCleanup.MusicState.Id == raw then
					CoreCleanup.MusicState.Title = tostring(info.Name or CoreCleanup.MusicState.Title)
					CoreCleanup.MusicState.Artist = tostring(info.Creator and info.Creator.Name or "Roblox Audio")
					if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
				end
			end)
		end
		logActivity("Music playing: rbxassetid://" .. raw, "success")
		BlueSix:Notify({ Title = "Music", Content = "Playing ID " .. raw, Duration = 2.5 })
		return true
	end

	local function isValidMp3Bytes(raw, minSize)
		if type(raw) ~= "string" or #raw < (minSize or 4096) then return false end
		if raw:sub(1, 3) == "ID3" then return true end
		local b1, b2 = string.byte(raw, 1, 2)
		return b1 == 0xFF and b2 ~= nil and bit32.band(b2, 0xE0) == 0xE0
	end

	local function isValidLocalMp3(path)
		if not ytHasFs or type(path) ~= "string" or path == "" then return false end
		if not isfile(path) then return false end
		local okR, raw = pcall(readfile, path)
		if okR and isValidMp3Bytes(raw, 4096) then return true end
		if ytDelFile then pcall(ytDelFile, path) end
		return false
	end

	local b64Lut = nil
	local function ytBase64Decode(data)
		if type(data) ~= "string" or #data == 0 then return nil end
		if not b64Lut then
			b64Lut = {}
			local alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
			for i = 1, 64 do b64Lut[string.byte(alpha, i)] = i - 1 end
		end
		local cleaned = data:gsub("%s+", "")
		local len = #cleaned
		if len == 0 then return nil end
		local out = (table.create and table.create(math.floor(len * 0.25) + 4)) or {}
		local n = 0
		local band, rshift, lshift = bit32.band, bit32.rshift, bit32.lshift
		local sbyte, schar = string.byte, string.char
		local i = 1
		while i <= len do
			local c1 = b64Lut[sbyte(cleaned, i)]
			local c2 = b64Lut[sbyte(cleaned, i + 1)]
			if not c1 or not c2 then break end
			local b3, b4 = sbyte(cleaned, i + 2), sbyte(cleaned, i + 3)
			local c3 = b3 and b64Lut[b3] or nil
			local c4 = b4 and b64Lut[b4] or nil
			local x = band(lshift(c1, 2) + rshift(c2, 4), 0xFF)
			n += 1
			if c3 and c4 then
				out[n] = schar(x, band(lshift(c2, 4) + rshift(c3, 2), 0xFF), band(lshift(c3, 6) + c4, 0xFF))
			elseif c3 then
				out[n] = schar(x, band(lshift(c2, 4) + rshift(c3, 2), 0xFF))
			else
				out[n] = schar(x)
			end
			i += 4
		end
		return table.concat(out)
	end

	local function playLocalMp3File(relPath, vid, title, artist, duration, token)
		if token ~= musicPlayToken or BlueSix.Unloaded then return false end
		if not ytGetAsset then
			BlueSix:Notify({ Title = "YouTube Music", Content = "Executor does not support getcustomasset()", Duration = 4, Sound = "error" })
			return false
		end
		local okA, customAsset = pcall(ytGetAsset, relPath)
		if not okA or type(customAsset) ~= "string" or customAsset == "" then
			BlueSix:Notify({ Title = "YouTube Music", Content = "Failed to load cached audio asset", Duration = 3.5, Sound = "error" })
			return false
		end
		CoreCleanup.MusicState = {
			Id = vid,
			Source = "youtube",
			Title = title or ("YouTube (" .. vid .. ")"),
			Artist = artist or "YouTube",
			Duration = duration or "",
			Loading = false,
		}
		pcall(function()
			musicSound:Stop()
			musicSound.SoundId = customAsset
			musicSound.TimePosition = 0
			musicSound.Volume = tonumber(BlueSix.Flags.Music_Volume) or 2
			musicSound.PlaybackSpeed = tonumber(BlueSix.Flags.Music_Pitch) or 1
			musicSound.Looped = BlueSix.Flags.Music_Loop ~= false
			musicSound:Play()
		end)
		if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
		logActivity("YouTube playing: " .. tostring(CoreCleanup.MusicState.Title) .. " (" .. vid .. ")", "success")
		BlueSix:Notify({ Title = "YouTube Music", Content = "Playing: " .. tostring(CoreCleanup.MusicState.Title), Duration = 2.8 })
		return true
	end

	CoreCleanup.PlayYouTube = function(videoIdOrUrl, customTitle, customArtist, customDuration)
		local vid = parseYouTubeIdOrUrl(videoIdOrUrl)
		if not vid then
			-- If caller passed a song title instead of a URL/ID, search YouTube and play top match
			local q = tostring(videoIdOrUrl or ""):match("^%s*(.-)%s*$")
			if q == "" then
				BlueSix:Notify({ Title = "YouTube Music", Content = "Enter a YouTube URL or video title", Duration = 3, Sound = "error" })
				return false
			end
			task.spawn(function()
				local results = CoreCleanup.SearchYouTube(q, 1)
				if type(results) == "table" and results[1] and results[1].id then
					local top = results[1]
					CoreCleanup.PlayYouTube(top.id, top.title, top.artist, top.duration)
				else
					BlueSix:Notify({ Title = "YouTube Music", Content = "No YouTube video found for: " .. q:sub(1, 40), Duration = 3, Sound = "error" })
				end
			end)
			return true
		end
		if not (ytHasFs and ytGetAsset) then
			BlueSix:Notify({ Title = "YouTube Music", Content = "Requires writefile & getcustomasset support", Duration = 4, Sound = "error" })
			return false
		end

		ensureYtDirs()
		musicPlayToken += 1
		local myToken = musicPlayToken
		local relMp3 = YT_CACHE_DIR .. "/" .. vid .. ".mp3"

		-- Kick off thumbnail fetch right away
		getYTThumbAsset(vid, function()
			if CoreCleanup.MusicState.Source == "youtube" and CoreCleanup.MusicState.Id == vid and CoreCleanup.OnMusicChanged then
				pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState)
			end
		end)

		-- Instant playback if valid MP3 already cached locally
		if isValidLocalMp3(relMp3) then
			local initTitle = customTitle or ("YouTube (" .. vid .. ")")
			local initArtist = customArtist or "YouTube"
			playLocalMp3File(relMp3, vid, initTitle, initArtist, customDuration, myToken)
			if not customTitle or customTitle == ("YouTube (" .. vid .. ")") then
				task.spawn(function()
					local t, a = fetchYTOEmbed(vid)
					if t and myToken == musicPlayToken and CoreCleanup.MusicState.Id == vid then
						CoreCleanup.MusicState.Title = t
						CoreCleanup.MusicState.Artist = a or CoreCleanup.MusicState.Artist
						if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
					end
				end)
			end
			return true
		end

		-- Not cached yet: show loading state and fetch via local YouTube Audio Bridge
		CoreCleanup.MusicState = {
			Id = vid,
			Source = "youtube",
			Title = customTitle or ("YouTube (" .. vid .. ")"),
			Artist = "Preparing YouTube audio...",
			Duration = customDuration or "",
			Loading = true,
		}
		pcall(function() musicSound:Stop() end)
		if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
		BlueSix:Notify({ Title = "YouTube Music", Content = "Loading audio: " .. tostring(CoreCleanup.MusicState.Title), Duration = 2.5 })

		task.spawn(function()
			local function setStatusText(txt)
				if myToken ~= musicPlayToken or BlueSix.Unloaded then return end
				CoreCleanup.MusicState.Artist = txt
				if CoreCleanup.OnMusicChanged then
					pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState, true)
				end
			end

			-- Resolve oEmbed title quickly if user pasted a raw URL
			if not customTitle or customTitle == ("YouTube (" .. vid .. ")") then
				local t, a = fetchYTOEmbed(vid)
				if t and myToken == musicPlayToken then
					customTitle = t
					customArtist = customArtist or a
					CoreCleanup.MusicState.Title = t
					if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState, true) end
				end
			end

			local function runPreparePoll(base, kindLbl)
				setStatusText(kindLbl .. ": preparing...")
				local d, code, rawErr = bridgeHttpGetRaw(base, "/prepare", "id=" .. ytUrlEncode(vid))
				if code == 404 then
					return bridgeRequest("/audio", "id=" .. ytUrlEncode(vid), { action = "audio", id = vid }, 90)
				end
				if not d then
					return nil, tostring(rawErr or "Bridge HTTP error"), true
				end
				if d.ok and d.status ~= "processing" then
					return d, nil
				end
				if d.status == "error" or (d.ok == false) then
					return nil, tostring(d.error or rawErr or "YouTube conversion failed")
				end

				local pollDeadline = os.clock() + 120
				local glitches = 0
				local startedAt = os.clock()
				while os.clock() < pollDeadline do
					if myToken ~= musicPlayToken or BlueSix.Unloaded then
						return nil, "cancelled"
					end
					local el = math.max(0, math.floor(os.clock() - startedAt))
					local stLabel = tostring(d.stage or "downloading")
					setStatusText(string.format("%s: %s... (%ds)", kindLbl, stLabel, el))
					task.wait(1.5)
					if myToken ~= musicPlayToken or BlueSix.Unloaded then
						return nil, "cancelled"
					end
					local st, _, stErr = bridgeHttpGetRaw(base, "/status", "id=" .. ytUrlEncode(vid))
					if type(st) == "table" then
						glitches = 0
						d = st
						if st.status == "ready" and st.ok then
							return st, nil
						elseif st.status == "error" or st.ok == false then
							return nil, tostring(st.error or stErr or "YouTube conversion failed")
						elseif st.status == "idle" then
							return nil, "Bridge restarted while loading"
						end
					else
						glitches += 1
						if glitches >= 3 then
							return nil, tostring(stErr or "Lost connection to bridge"), true
						end
					end
				end
				return nil, "Timed out loading YouTube audio (120s)"
			end

			local function fetchAudioAsync()
				local okB = checkYTBridge(false)
				if not okB then okB = checkYTBridge(true) end
				if not okB then return nil, "YT Bridge offline" end

				if ytBridgeMode == "http" and ytActiveBaseUrl then
					local base = ytActiveBaseUrl
					local isCloud = (ytBridgeKind == "cloud")
					local kindLbl = isCloud and "Cloud" or "Local"
					local r, e, connFailed = runPreparePoll(base, kindLbl)
					if r or e == "cancelled" then
						return r, e
					end
					if connFailed then
						local okRetry = checkYTBridge(true)
						if okRetry then
							if ytBridgeMode == "http" and ytActiveBaseUrl and ytActiveBaseUrl ~= base then
								local r2, e2 = runPreparePoll(ytActiveBaseUrl, (ytBridgeKind == "cloud") and "Cloud" or "Local")
								if r2 or e2 == "cancelled" then return r2, e2 end
								e = e2 or e
							elseif ytBridgeMode == "ipc" then
								setStatusText("Local IPC: downloading...")
								return ipcCall({ action = "audio", id = vid }, 90)
							end
						end
					end
					if isCloud and base ~= YT_LOCAL_URL then
						local hBody, hCode = ytHttp({
							Url = YT_LOCAL_URL .. "/health",
							Method = "GET",
							Headers = ytBridgeHeaders(true),
						})
						local hData = (hCode == 200 and type(hBody) == "string") and ytJsonDecode(hBody) or nil
						if type(hData) == "table" and hData.ok then
							ytBridgeMode = "http"
							ytActiveBaseUrl = YT_LOCAL_URL
							ytBridgeKind = "local"
							setStatusText("Cloud blocked, trying Local...")
							local rLoc, eLoc = runPreparePoll(YT_LOCAL_URL, "Local")
							if rLoc or eLoc == "cancelled" then return rLoc, eLoc end
							return nil, eLoc or e
						elseif isIpcAlive() then
							ytBridgeMode = "ipc"
							ytActiveBaseUrl = nil
							ytBridgeKind = "ipc"
							setStatusText("Cloud blocked, trying Local IPC...")
							return ipcCall({ action = "audio", id = vid }, 90)
						end
					end
					return nil, e
				elseif ytBridgeMode == "ipc" then
					setStatusText("Local IPC: downloading...")
					return ipcCall({ action = "audio", id = vid }, 90)
				end
				return nil, "YT Bridge offline"
			end

			local res, err = fetchAudioAsync()
			if myToken ~= musicPlayToken or BlueSix.Unloaded or err == "cancelled" then return end

			if type(res) ~= "table" or not res.ok then
				CoreCleanup.MusicState.Loading = false
				local errMsg = tostring(err or (res and res.error) or "Bridge offline")
				if errMsg:find("offline", 1, true) then
					CoreCleanup.MusicState.Artist = "Set CLOUD_BRIDGE_URL or run Start_YT_Bridge.bat"
					BlueSix:Notify({
						Title = "YouTube Bridge Offline",
						Content = "Set CLOUD_BRIDGE_URL or run Start_YT_Bridge.bat first!",
						Duration = 5,
						Sound = "error",
					})
				elseif errMsg:find("Sign in to confirm", 1, true) then
					local hint = "YouTube requires YT_COOKIES_B64 on Render (or Local Bridge)"
					CoreCleanup.MusicState.Artist = hint
					BlueSix:Notify({ Title = "YouTube Music", Content = hint, Duration = 5, Sound = "error" })
				else
					CoreCleanup.MusicState.Artist = "YouTube error: " .. errMsg:sub(1, 48)
					BlueSix:Notify({ Title = "YouTube Music", Content = errMsg:sub(1, 90), Duration = 4, Sound = "error" })
				end
				if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
				logActivity("YouTube error (" .. vid .. "): " .. errMsg, "error")
				return
			end

			local finalTitle = (res.title and res.title ~= "" and res.title) or customTitle or ("YouTube (" .. vid .. ")")
			local finalArtist = (res.artist and res.artist ~= "" and res.artist) or customArtist or "YouTube"
			local finalDur = (res.duration and res.duration ~= "" and res.duration) or customDuration or ""
			local targetRel = (type(res.relPath) == "string" and res.relPath ~= "" and res.relPath) or relMp3

			-- Always download MP3 into the script runner's local cache when using cloud API or file missing locally
			if ytBridgeKind == "cloud" or not isValidLocalMp3(targetRel) then
				if ytBridgeMode == "http" and ytActiveBaseUrl then
					local dlBase = ytActiveBaseUrl
					local expMin = math.max(4096, math.floor((tonumber(res.size) or 0) * 0.85))
					local savedOk = false
					setStatusText("Downloading MP3 to device...")
					for tryN = 1, 2 do
						local rawMp3, code = ytHttp({
							Url = dlBase .. "/audio?id=" .. ytUrlEncode(vid) .. "&raw=1",
							Method = "GET",
							Headers = ytBridgeHeaders(false),
						})
						if myToken ~= musicPlayToken or BlueSix.Unloaded then return end
						if code == 200 and isValidMp3Bytes(rawMp3, expMin) then
							local okW = pcall(writefile, relMp3, rawMp3)
							if okW and isValidLocalMp3(relMp3) then
								targetRel = relMp3
								savedOk = true
								break
							end
						end
						if tryN == 1 then task.wait(0.8) end
					end
					if not savedOk then
						setStatusText("Downloading MP3 (safe mode)...")
						local b64Body, code = ytHttp({
							Url = dlBase .. "/audio?id=" .. ytUrlEncode(vid) .. "&raw=b64",
							Method = "GET",
							Headers = ytBridgeHeaders(false),
						})
						if myToken ~= musicPlayToken or BlueSix.Unloaded then return end
						if code == 200 and type(b64Body) == "string" and #b64Body > 5000 then
							local decoded = ytBase64Decode(b64Body)
							if isValidMp3Bytes(decoded, expMin) then
								local okW = pcall(writefile, relMp3, decoded)
								if okW and isValidLocalMp3(relMp3) then
									targetRel = relMp3
									savedOk = true
								end
							end
						end
					end
					if savedOk and ytBridgeKind == "cloud" then
						task.spawn(function()
							ytHttp({
								Url = dlBase .. "/ack?id=" .. ytUrlEncode(vid),
								Method = "GET",
								Headers = ytBridgeHeaders(true),
							})
						end)
					end
				end
			end

			if not isValidLocalMp3(targetRel) then
				CoreCleanup.MusicState.Loading = false
				CoreCleanup.MusicState.Artist = "Failed to save MP3 to device"
				BlueSix:Notify({ Title = "YouTube Music", Content = "Failed to save MP3 to device", Duration = 4, Sound = "error" })
				if CoreCleanup.OnMusicChanged then pcall(CoreCleanup.OnMusicChanged, CoreCleanup.MusicState) end
				return
			end

			playLocalMp3File(targetRel, vid, finalTitle, finalArtist, finalDur, myToken)
		end)
		return true
	end

	pcall(function()
		musicSound.Ended:Connect(function()
			if not musicSound.Looped and not CoreCleanup.MusicState.Loading and CoreCleanup.OnMusicEnded then
				pcall(CoreCleanup.OnMusicEnded)
			end
		end)
	end)

	local musicDockHost = Instance.new("Frame")
	musicDockHost.Name = "MusicDockHost"
	musicDockHost.BackgroundTransparency = 1
	musicDockHost.Size = UDim2.new(1, 0, 0, 438)
	musicDockHost.LayoutOrder = 1
	musicDockHost.ZIndex = 2
	musicDockHost.Parent = Tabs.Music.Left

	local detachedOverlay = Instance.new("Frame")
	detachedOverlay.Name = "DetachedOverlay"
	detachedOverlay.Size = UDim2.fromScale(1, 1)
	detachedOverlay.Visible = false
	detachedOverlay.BackgroundColor3 = Color3.fromRGB(7, 9, 14)
	detachedOverlay.BackgroundTransparency = 0.32
	detachedOverlay.BorderSizePixel = 0
	detachedOverlay.ClipsDescendants = true
	detachedOverlay.ZIndex = 3
	detachedOverlay.Parent = musicDockHost
	local doCorner = Instance.new("UICorner"); doCorner.CornerRadius = UDim.new(0, 18); doCorner.Parent = detachedOverlay

	local doSheen = Instance.new("Frame")
	doSheen.Size = UDim2.fromScale(1, 1)
	doSheen.BackgroundColor3 = Color3.new(1, 1, 1)
	doSheen.BackgroundTransparency = 0.945
	doSheen.BorderSizePixel = 0
	doSheen.ZIndex = 3
	doSheen.Parent = detachedOverlay
	local dshCorner = Instance.new("UICorner"); dshCorner.CornerRadius = UDim.new(0, 18); dshCorner.Parent = doSheen
	local dsGrad = Instance.new("UIGradient")
	dsGrad.Rotation = 125
	dsGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.45, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	dsGrad.Parent = doSheen

	local doCenter = Instance.new("Frame")
	doCenter.AnchorPoint = Vector2.new(0.5, 0.5)
	doCenter.Position = UDim2.fromScale(0.5, 0.5)
	doCenter.Size = UDim2.new(1, -32, 0, 168)
	doCenter.BackgroundTransparency = 1
	doCenter.ZIndex = 4
	doCenter.Parent = detachedOverlay
	local dcLayout = Instance.new("UIListLayout")
	dcLayout.FillDirection = Enum.FillDirection.Vertical
	dcLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dcLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dcLayout.Padding = UDim.new(0, 8)
	dcLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dcLayout.Parent = doCenter

	local doBadge = Instance.new("Frame")
	doBadge.Size = UDim2.fromOffset(54, 54)
	doBadge.BackgroundColor3 = BlueSix.Theme.Surface
	doBadge.BackgroundTransparency = 0.88
	doBadge.BorderSizePixel = 0
	doBadge.LayoutOrder = 1
	doBadge.ZIndex = 5
	doBadge.Parent = doCenter
	local dbCorner = Instance.new("UICorner"); dbCorner.CornerRadius = UDim.new(1, 0); dbCorner.Parent = doBadge

	local doIcon = Instance.new("ImageLabel")
	doIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	doIcon.Position = UDim2.fromScale(0.5, 0.5)
	doIcon.Size = UDim2.fromOffset(24, 24)
	doIcon.BackgroundTransparency = 1
	doIcon.Image = BlueSix:GetIcon("music") or ""
	doIcon.ImageColor3 = BlueSix.Theme.Text
	doIcon.ImageTransparency = 0.1
	doIcon.ScaleType = Enum.ScaleType.Fit
	doIcon.ZIndex = 6
	doIcon.Parent = doBadge

	local detachedTitle = Instance.new("TextLabel")
	detachedTitle.BackgroundTransparency = 1
	detachedTitle.Size = UDim2.new(1, 0, 0, 22)
	detachedTitle.Font = Enum.Font.GothamBold
	detachedTitle.TextSize = 16
	detachedTitle.TextColor3 = BlueSix.Theme.Text
	detachedTitle.Text = "Music HUD is outside"
	detachedTitle.LayoutOrder = 2
	detachedTitle.ZIndex = 5
	detachedTitle.Parent = doCenter

	local detachedSub = Instance.new("TextLabel")
	detachedSub.BackgroundTransparency = 1
	detachedSub.Size = UDim2.new(1, 0, 0, 18)
	detachedSub.Font = Enum.Font.Gotham
	detachedSub.TextSize = 11.5
	detachedSub.TextColor3 = BlueSix.Theme.SubText
	detachedSub.Text = "Drag the Music HUD back here to dock"
	detachedSub.LayoutOrder = 3
	detachedSub.ZIndex = 5
	detachedSub.Parent = doCenter

	local dockBackBtn = Instance.new("TextButton")
	dockBackBtn.Name = "DockBackBtn"
	dockBackBtn.AutoButtonColor = false
	dockBackBtn.BackgroundColor3 = BlueSix.Theme.Surface
	dockBackBtn.BackgroundTransparency = 0.88
	dockBackBtn.BorderSizePixel = 0
	dockBackBtn.AutomaticSize = Enum.AutomaticSize.X
	dockBackBtn.Size = UDim2.fromOffset(0, 28)
	dockBackBtn.Font = Enum.Font.GothamMedium
	dockBackBtn.TextSize = 11
	dockBackBtn.TextColor3 = BlueSix.Theme.Text
	dockBackBtn.Text = "Dock back here"
	dockBackBtn.LayoutOrder = 4
	dockBackBtn.ZIndex = 5
	dockBackBtn.Parent = doCenter
	local dbbCorner = Instance.new("UICorner"); dbbCorner.CornerRadius = UDim.new(1, 0); dbbCorner.Parent = dockBackBtn
	local dbbPad = Instance.new("UIPadding"); dbbPad.PaddingLeft = UDim.new(0, 14); dbbPad.PaddingRight = UDim.new(0, 14); dbbPad.Parent = dockBackBtn
	dockBackBtn.MouseEnter:Connect(function()
		if TweenServiceM then pcall(function() TweenServiceM:Create(dockBackBtn, TweenInfo.new(0.15), { BackgroundTransparency = 0.78 }):Play() end) end
	end)
	dockBackBtn.MouseLeave:Connect(function()
		if TweenServiceM then pcall(function() TweenServiceM:Create(dockBackBtn, TweenInfo.new(0.15), { BackgroundTransparency = 0.88 }):Play() end) end
	end)
	dockBackBtn.Activated:Connect(function()
		pcall(function() BlueSix:PlaySFX("toggle_on", 1.05, 0.75) end)
		if CoreCleanup.DockMusicHud then CoreCleanup.DockMusicHud() end
	end)

	CoreCleanup.MusicDockHost = musicDockHost
	CoreCleanup.MusicDetachedPanel = detachedOverlay
	CoreCleanup.SetMusicDockHighlight = function(active)
		local targetT = active and 0.18 or 0.32
		if TweenServiceM then
			pcall(function() TweenServiceM:Create(detachedOverlay, TweenInfo.new(0.16), { BackgroundTransparency = targetT }):Play() end)
		else
			detachedOverlay.BackgroundTransparency = targetT
		end
		detachedSub.Text = active and "Release to dock Music HUD" or "Drag the Music HUD back here to dock"
	end

	BlueSix:OnThemeChanged(function()
		pcall(function()
			doBadge.BackgroundColor3 = BlueSix.Theme.Surface
			doIcon.ImageColor3 = BlueSix.Theme.Text
			detachedTitle.TextColor3 = BlueSix.Theme.Text
			detachedSub.TextColor3 = BlueSix.Theme.SubText
			dockBackBtn.BackgroundColor3 = BlueSix.Theme.Surface
			dockBackBtn.TextColor3 = BlueSix.Theme.Text
		end)
	end)
end)() end

---------------------------------------------------------------------------
-- Players
---------------------------------------------------------------------------
do
	local function names()
		local t = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LocalPlayer then table.insert(t, p.Name) end
		end
		table.sort(t)
		return t
	end

	local function getSelectedPlayer()
		local name = BlueSix.Flags.Target
		if type(name) ~= "string" or name == "" then return nil end
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Name == name then return p end
		end
		return nil
	end

	local targetHL
	local function updateTargetHighlight()
		local on = BlueSix.Flags.HighlightTarget == true
		local plr = on and getSelectedPlayer() or nil
		local char = plr and getCharParts(plr) or nil
		if not (on and char) then
			if targetHL then pcall(function() targetHL:Destroy() end); targetHL = nil end
			return
		end
		pcall(function()
			if not targetHL or targetHL.Parent ~= char then
				if targetHL then targetHL:Destroy() end
				targetHL = Instance.new("Highlight")
				targetHL.Name = "BlueSixTarget"
				targetHL.FillColor = Color3.fromRGB(78, 120, 255)
				targetHL.OutlineColor = Color3.fromRGB(255, 255, 255)
				targetHL.FillTransparency = 0.55
				targetHL.Parent = char
			end
		end)
	end

	local spectating = false
	local spectateBtn
	local GLIDE_BIND = "BlueSixSpectateGlide"
	local glideSeq = 0
	local glideBound = false
	local savedCamType = nil
	local savedCamFov = nil

	local function cancelSpectateGlide(restoreDefaults)
		glideSeq += 1
		if glideBound and RunService then
			pcall(function() RunService:UnbindFromRenderStep(GLIDE_BIND) end)
			glideBound = false
		end
		if restoreDefaults and workspace.CurrentCamera then
			local cam = workspace.CurrentCamera
			pcall(function()
				cam.CameraType = savedCamType or Enum.CameraType.Custom
				if savedCamFov then cam.FieldOfView = savedCamFov end
			end)
			savedCamType = nil
			savedCamFov = nil
		end
	end

	local function glideCameraTo(targetPlr, instant)
		local _, targetHum, targetRoot = getCharParts(targetPlr)
		local cam = workspace.CurrentCamera
		if not (cam and targetHum) then
			cancelSpectateGlide(true)
			return false
		end
		if instant or BlueSix.Unloaded or not (RunService and targetRoot) then
			cancelSpectateGlide(true)
			pcall(function() cam.CameraSubject = targetHum end)
			return true
		end

		local prevType = savedCamType
		if not prevType then
			local okT, ct = pcall(function() return cam.CameraType end)
			prevType = (okT and ct and ct ~= Enum.CameraType.Scriptable) and ct or Enum.CameraType.Custom
		end
		local baseFov = savedCamFov
		if not baseFov then
			local okF, fv = pcall(function() return cam.FieldOfView end)
			baseFov = (okF and tonumber(fv)) or 70
		end

		cancelSpectateGlide(false)
		savedCamType = prevType
		savedCamFov = baseFov
		glideSeq += 1
		local mySeq = glideSeq

		local startCF, startPos, startFocus, orbitOff
		local okStart = pcall(function()
			startCF = cam.CFrame
			startPos = startCF.Position
			startFocus = cam.Focus and cam.Focus.Position or (startPos + startCF.LookVector * 12)
			-- Preserve exact user zoom distance & look angle so Custom camera handoff never snaps
			orbitOff = startPos - startFocus
			if orbitOff.Magnitude < 0.5 then
				orbitOff = -startCF.LookVector * 0.5
			end
		end)
		if not (okStart and startPos and startFocus and orbitOff) then
			cancelSpectateGlide(true)
			pcall(function() cam.CameraSubject = targetHum end)
			return true
		end

		local function getTargetFocus(hum, root)
			local off = Vector3.new(0, 1.5, 0)
			if hum then
				pcall(function()
					if typeof(hum.CameraOffset) == "Vector3" then off += hum.CameraOffset end
				end)
			end
			return root.Position + off
		end

		local lastFocus = getTargetFocus(targetHum, targetRoot)
		local dist = (lastFocus - startFocus).Magnitude
		local dur = math.clamp(0.45 + math.log10(math.max(dist, 1)) * 0.22, 0.50, 1.15)
		local arcH = math.clamp(dist * 0.09, 0.6, 16)
		local fovBoost = math.clamp(dist * 0.04, 2, 7)
		local t0 = os.clock()

		pcall(function() cam.CameraType = Enum.CameraType.Scriptable end)
		local okBind = pcall(function()
			RunService:BindToRenderStep(GLIDE_BIND, Enum.RenderPriority.Camera.Value + 1, function()
				local curCam = workspace.CurrentCamera
				if mySeq ~= glideSeq or BlueSix.Unloaded or not curCam then
					cancelSpectateGlide(true)
					return
				end
				local t = math.clamp((os.clock() - t0) / dur, 0, 1)
				local ease = (t < 0.5) and (16 * t * t * t * t * t) or (1 - ((-2 * t + 2) ^ 5) / 2)

				local _, lHum, lRoot = getCharParts(targetPlr)
				if lHum then targetHum = lHum end
				if lRoot then lastFocus = getTargetFocus(targetHum, lRoot) end

				pcall(function()
					local curFocus = startFocus:Lerp(lastFocus, ease)
					local goalPos = lastFocus + orbitOff
					local curPos = startPos:Lerp(goalPos, ease) + Vector3.new(0, math.sin(math.pi * ease) * arcH, 0)
					curCam.CFrame = CFrame.lookAt(curPos, curFocus)
					curCam.Focus = CFrame.new(curFocus)
					curCam.FieldOfView = baseFov + math.sin(math.pi * t) * fovBoost
				end)

				if t >= 1 then
					local finalType = savedCamType or Enum.CameraType.Custom
					cancelSpectateGlide(false)
					pcall(function()
						curCam.CFrame = CFrame.lookAt(lastFocus + orbitOff, lastFocus)
						curCam.Focus = CFrame.new(lastFocus)
						curCam.FieldOfView = baseFov
						curCam.CameraSubject = targetHum
						curCam.CameraType = finalType
					end)
					savedCamType = nil
					savedCamFov = nil
				end
			end)
		end)
		if okBind then
			glideBound = true
		else
			cancelSpectateGlide(true)
			pcall(function() cam.CameraSubject = targetHum end)
		end
		return true
	end

	local function stopSpectate(instant)
		spectating = false
		if spectateBtn then spectateBtn:SetText("Spectate") end
		if not glideCameraTo(LocalPlayer, instant or BlueSix.Unloaded) then
			cancelSpectateGlide(true)
		end
	end
	CoreCleanup.StopSpectate = stopSpectate
	CoreCleanup.ClearTargetHL = function()
		if targetHL then pcall(function() targetHL:Destroy() end); targetHL = nil end
	end

	local List = Tabs.Players:AddSection({ Name = "Server", Side = "Left" })
	local Target = List:AddDropdown({ Name = "Player", Options = names(), Flag = "Target", Callback = function()
		updateTargetHighlight()
		if spectating then
			local plr = getSelectedPlayer()
			if plr and glideCameraTo(plr, false) then
				return
			end
			stopSpectate()
		end
	end })
	List:AddButton({ Name = "Refresh list", Callback = function()
		Target:Refresh(names(), true)
		logActivity("Player list refreshed", "info")
	end })

	local Actions = Tabs.Players:AddSection({ Name = "Actions", Side = "Right" })
	spectateBtn = Actions:AddButton({ Name = "Spectate", Callback = function()
		if spectating then
			stopSpectate()
			logActivity("Stopped spectating", "info")
			return
		end
		local plr = getSelectedPlayer()
		if not plr then
			BlueSix:Notify({ Title = "Spectate", Content = "Select a player first", Duration = 2.5 })
			return
		end
		local _, hum = getCharParts(plr)
		if not (hum and workspace.CurrentCamera) then
			BlueSix:Notify({ Title = "Spectate", Content = plr.Name .. " has no active character", Duration = 2.5 })
			return
		end
		spectating = true
		spectateBtn:SetText("Stop spectating")
		glideCameraTo(plr, false)
		BlueSix:PlaySFX("open", 1.15, 0.7)
		logActivity("Spectating " .. plr.Name, "info")
	end })
	Actions:AddButton({ Name = "Teleport to", Callback = function()
		local plr = getSelectedPlayer()
		if not plr then
			BlueSix:Notify({ Title = "Teleport", Content = "Select a player first", Duration = 2.5 })
			return
		end
		local _, _, tRoot = getCharParts(plr)
		local _, _, myRoot = getCharParts(LocalPlayer)
		if not (tRoot and myRoot) then
			BlueSix:Notify({ Title = "Teleport", Content = "Active character not found", Duration = 2.5 })
			return
		end
		pcall(function() myRoot.CFrame = tRoot.CFrame * CFrame.new(0, 2, 3) end)
		logActivity("Teleported to " .. plr.Name, "success")
		BlueSix:Notify({ Title = "Teleport", Content = "Teleported to " .. plr.Name, Duration = 2 })
	end })
	Actions:AddToggle({ Name = "Highlight target", Flag = "HighlightTarget", Callback = function()
		updateTargetHighlight()
	end })

	coreConnect(Players.PlayerAdded, function() Target:Refresh(names(), true) end)
	coreConnect(Players.PlayerRemoving, function(p)
		if spectating and p.Name == BlueSix.Flags.Target then stopSpectate() end
		if targetHL and p.Name == BlueSix.Flags.Target then CoreCleanup.ClearTargetHL() end
		task.defer(function() Target:Refresh(names(), true) end)
	end)
end

---------------------------------------------------------------------------
-- Custom Fashion (Dynamic bending Bézier Beam HDR Neon Wings)
---------------------------------------------------------------------------
do
	local WingsSec = Tabs.Fashion:AddSection({ Name = "Wings", Side = "Left" })
	WingsSec:AddToggle({ Name = "Enabled", Description = "Dynamic animated wings on your back", Default = false, Flag = "Wing_Enabled", Callback = function(v)
		logActivity("Wings -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })
	WingsSec:AddDropdown({ Name = "Style", Options = { "Angel", "Dragon", "Bat" }, Default = "Angel", Flag = "Wing_Style" })
	WingsSec:AddColorPicker({ Name = "Wing color", Default = Color3.fromRGB(139, 92, 246), Flag = "Wing_Color" })

	local DynSec = Tabs.Fashion:AddSection({ Name = "Dynamics", Side = "Right" })
	DynSec:AddSlider({ Name = "Scale", Min = 0.5, Max = 2.2, Default = 1.05, Increment = 0.05, Flag = "Wing_Scale" })
	DynSec:AddSlider({ Name = "Flap speed", Min = 0, Max = 6, Default = 1.8, Increment = 0.1, Flag = "Wing_FlapSpeed" })
	DynSec:AddSlider({ Name = "Flap amount", Min = 0, Max = 2, Default = 1.0, Increment = 0.05, Flag = "Wing_FlapAmount" })
	DynSec:AddSlider({ Name = "Opacity", Min = 0.15, Max = 1.0, Default = 0.95, Increment = 0.02, Flag = "Wing_Opacity" })
	DynSec:AddSlider({ Name = "Neon glow", Min = 1.0, Max = 10.0, Default = 5.0, Increment = 0.1, Flag = "Wing_Brightness" })
	DynSec:AddSlider({ Name = "Y offset", Min = -1.5, Max = 1.5, Default = 0.35, Increment = 0.05, Flag = "Wing_YOffset" })
	DynSec:AddSlider({ Name = "Back offset", Min = -0.5, Max = 2.0, Default = 0.02, Increment = 0.02, Flag = "Wing_BackOffset" })

	-- Continuous 16-segment cubic Bézier Beam ribbon per wing:
	-- zero strip seams, zero z-fighting, real dynamic bending & HDR additive Neon!
	local SEGMENTS = 16
	local WING_SPAN = 3.7
	local WING_HEIGHT = 3.45

	local wingAnchorPart
	local wingData = {} -- [1..2] = { Side, Att0, Att1, DarkBeam, NeonBeam }
	local flapPhase = 0
	local lastFrameTime = os.clock()

	local function resolveWingImage(style)
		if style == "Dragon" then return BlueSix:GetIcon("wing_dragon") end
		if style == "Bat" then return BlueSix:GetIcon("wing_bat") end
		return BlueSix:GetIcon("wing_angel")
	end

	local function destroyWings()
		if wingAnchorPart then
			pcall(function() wingAnchorPart:Destroy() end)
			wingAnchorPart = nil
		end
		table.clear(wingData)
	end
	CoreCleanup.DestroyWings = destroyWings

	local function makeBeam(parent, att0, att1, lightEmission, zOff)
		local b = Instance.new("Beam")
		b.Attachment0 = att0
		b.Attachment1 = att1
		b.Segments = SEGMENTS
		b.FaceCamera = false
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength = 1
		b.TextureSpeed = 0 -- CRITICAL: default is 1.0 which scrolls & wraps the wing texture!
		b.LightInfluence = 0
		b.LightEmission = lightEmission
		b.ZOffset = zOff
		b.Parent = parent
		return b
	end

	local function ensureWings()
		local cam = workspace.CurrentCamera
		local parentTarget = cam or workspace
		if wingAnchorPart and wingAnchorPart.Parent == parentTarget and #wingData == 2 then
			return
		end
		destroyWings()
		local part = Instance.new("Part")
		part.Name = "BlueSixWings"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.Transparency = 1
		part.Size = Vector3.new(0.05, 0.05, 0.05)
		part.CFrame = CFrame.new()
		part.Parent = parentTarget
		wingAnchorPart = part

		for _, side in ipairs({ -1, 1 }) do
			local att0 = Instance.new("Attachment")
			att0.Name = "Root_" .. (side == -1 and "L" or "R")
			att0.Parent = part
			local att1 = Instance.new("Attachment")
			att1.Name = "Tip_" .. (side == -1 and "L" or "R")
			att1.Parent = part
			local darkBeam = makeBeam(part, att0, att1, 0, -0.02)
			local neonBeam = makeBeam(part, att0, att1, 1, 0)
			table.insert(wingData, {
				Side = side,
				Att0 = att0,
				Att1 = att1,
				DarkBeam = darkBeam,
				NeonBeam = neonBeam,
			})
		end
	end

	if RunService then
		coreConnect(RunService.RenderStepped, function()
			if BlueSix.Unloaded then return end
			local now = os.clock()
			local dt = math.min(0.08, math.max(0, now - lastFrameTime))
			lastFrameTime = now

			if not (isMasterOn() and BlueSix.Flags.Wing_Enabled == true) then
				if wingAnchorPart then destroyWings() end
				return
			end

			local char, hum, root = getCharParts(LocalPlayer)
			if not (char and hum and root) or isFirstPerson(char) then
				if wingAnchorPart then destroyWings() end
				return
			end

			local torso
			pcall(function()
				torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or root
			end)
			if not torso then return end

			ensureWings()

			-- Dynamic flap speed multiplier matching BlueSix-Client NeonWings
			local mult = 1.0
			pcall(function()
				local vel = root.AssemblyLinearVelocity
				local horizSpd = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
				if BlueSix.Flags.Fly then
					mult = 2.1
				elseif hum.FloorMaterial == Enum.Material.Air then
					mult = 1.75
				elseif horizSpd > 18 then
					mult = 1.40
				end
			end)
			local flapSpeed = tonumber(BlueSix.Flags.Wing_FlapSpeed) or 1.8
			local flapAmt = tonumber(BlueSix.Flags.Wing_FlapAmount) or 1.0
			local sc = tonumber(BlueSix.Flags.Wing_Scale) or 1.05
			local op = math.clamp(tonumber(BlueSix.Flags.Wing_Opacity) or 0.95, 0.15, 1)
			local bright = math.clamp(tonumber(BlueSix.Flags.Wing_Brightness) or 5.0, 1, 10)
			local yOff = tonumber(BlueSix.Flags.Wing_YOffset) or 0.35
			flapPhase += dt * flapSpeed * mult

			local img = resolveWingImage(BlueSix.Flags.Wing_Style or "Angel") or ""
			local col = (typeof(BlueSix.Flags.Wing_Color) == "Color3") and BlueSix.Flags.Wing_Color or Color3.fromRGB(139, 92, 246)
			local darkCol = Color3.new(col.R * 0.45, col.G * 0.45, col.B * 0.45)
			local darkSeq = ColorSequence.new(darkCol)
			local neonSeq = ColorSequence.new(col)
			local darkTr = NumberSequence.new(1 - op * 0.50)
			local neonTr = NumberSequence.new(1 - op)

			-- Root sweeps smoothly; tip trails with phase lag + Bézier flex so the wing visibly bends in 3D
			local rootAngle = 0.24 + math.sin(flapPhase) * 0.26 * flapAmt
			local tipAngle = 0.48 + math.sin(flapPhase - 0.85) * 0.42 * flapAmt
			local tipLift = math.sin(flapPhase - 0.55) * 0.28 * flapAmt * sc
			local bendFlex = math.sin(flapPhase - 0.70) * 0.55 * flapAmt * sc

			pcall(function()
				local cf = torso.CFrame
				local rightV = cf.RightVector
				local upV = cf.UpVector
				local backV = -cf.LookVector
				local backOff = tonumber(BlueSix.Flags.Wing_BackOffset)
				if backOff == nil then backOff = 0.02 end
				local backDist = (torso.Size and torso.Size.Z or 1) * 0.5 + backOff
				local anchor = cf.Position + backV * backDist + upV * yOff
				local span = WING_SPAN * sc
				local h = WING_HEIGHT * sc
				local cosR, sinR = math.cos(rootAngle), math.sin(rootAngle)
				local cosT, sinT = math.cos(tipAngle), math.sin(tipAngle)

				wingAnchorPart.CFrame = CFrame.new(anchor)

				for _, wd in ipairs(wingData) do
					local side = wd.Side
					local dirRoot = (rightV * (side * cosR) + backV * sinR).Unit
					local dirTip = (rightV * (side * cosT) + backV * sinT).Unit
					local tipPos = anchor + dirTip * span + upV * (0.35 * sc + tipLift)

					-- WorldAxis (X) controls Bézier tangent; WorldSecondaryAxis (Y) stays straight UP (+upV)
					local z0 = dirRoot:Cross(upV)
					z0 = z0.Magnitude > 0.001 and z0.Unit or backV
					local z1 = dirTip:Cross(upV)
					z1 = z1.Magnitude > 0.001 and z1.Unit or backV

					wd.Att0.WorldCFrame = CFrame.fromMatrix(anchor, dirRoot, upV, z0)
					wd.Att1.WorldCFrame = CFrame.fromMatrix(tipPos, dirTip, upV, z1)

					local c0 = span * 0.40 + bendFlex * 0.35
					local c1 = span * 0.36 + bendFlex * 0.55

					local db, nb = wd.DarkBeam, wd.NeonBeam
					db.Texture = img
					db.Color = darkSeq
					db.Transparency = darkTr
					db.Brightness = 1.2
					db.Width0 = h
					db.Width1 = h
					db.CurveSize0 = c0
					db.CurveSize1 = c1

					nb.Texture = img
					nb.Color = neonSeq
					nb.Transparency = neonTr
					nb.Brightness = bright
					nb.Width0 = h
					nb.Width1 = h
					nb.CurveSize0 = c0
					nb.CurveSize1 = c1
				end
			end)
		end)
	end

	-- Halo God (double-sided HDR Neon spinning sacred rings above Head) -----
	local HaloSec = Tabs.Fashion:AddSection({ Name = "Halo God", Side = "Left" })
	HaloSec:AddToggle({ Name = "Enabled", Description = "Sacred glowing halo above your head", Default = false, Flag = "Halo_Enabled", Callback = function(v)
		logActivity("Halo God -> " .. (v and "ON" or "OFF"), v and "success" or "info")
	end })
	HaloSec:AddDropdown({ Name = "Style", Options = { "God", "Celestial", "Sigil", "Aura", "Ring" }, Default = "God", Flag = "Halo_Style" })
	HaloSec:AddDropdown({ Name = "Location", Options = { "Head", "Back" }, Default = "Head", Flag = "Halo_Location" })
	HaloSec:AddColorPicker({ Name = "Halo color", Default = Color3.fromRGB(255, 220, 110), Flag = "Halo_Color" })
	HaloSec:AddToggle({ Name = "Double ring", Description = "Counter-rotating inner sacred ring", Default = true, Flag = "Halo_Double" })

	local HaloDyn = Tabs.Fashion:AddSection({ Name = "Halo Dynamics", Side = "Right" })
	HaloDyn:AddSlider({ Name = "Scale", Min = 0.5, Max = 2.5, Default = 1.0, Increment = 0.05, Flag = "Halo_Scale" })
	HaloDyn:AddSlider({ Name = "Offset X", Min = -3.0, Max = 3.0, Default = 0, Increment = 0.05, Flag = "Halo_OffsetX" })
	HaloDyn:AddSlider({ Name = "Height (Y)", Min = -3.0, Max = 4.0, Default = 1.15, Increment = 0.05, Flag = "Halo_Height" })
	HaloDyn:AddSlider({ Name = "Offset Z", Min = -3.0, Max = 3.0, Default = 0, Increment = 0.05, Flag = "Halo_OffsetZ" })
	HaloDyn:AddSlider({ Name = "Spin speed", Min = -4.0, Max = 4.0, Default = 0.9, Increment = 0.1, Flag = "Halo_Spin" })
	HaloDyn:AddSlider({ Name = "Tilt", Min = -180, Max = 180, Default = 0, Increment = 1, Suffix = "°", Flag = "Halo_Tilt" })
	HaloDyn:AddSlider({ Name = "Roll", Min = -180, Max = 180, Default = 0, Increment = 1, Suffix = "°", Flag = "Halo_Roll" })
	HaloDyn:AddSlider({ Name = "Rotation", Min = -180, Max = 180, Default = 0, Increment = 1, Suffix = "°", Flag = "Halo_Rotation" })
	HaloDyn:AddSlider({ Name = "Neon glow", Min = 1.0, Max = 10.0, Default = 5.5, Increment = 0.1, Flag = "Halo_Brightness" })
	HaloDyn:AddSlider({ Name = "Opacity", Min = 0.15, Max = 1.0, Default = 0.95, Increment = 0.02, Flag = "Halo_Opacity" })

	local haloFolder
	local haloLayers = {} -- [1] = Outer, [2] = Inner
	local haloSpin = 0
	local haloBobPhase = 0
	local haloLastTime = os.clock()

	local function resolveHaloImage(style)
		if style == "Celestial" then return BlueSix:GetIcon("halo_celestial") end
		if style == "Sigil" then return BlueSix:GetIcon("halo_sigil") end
		if style == "Aura" then return BlueSix:GetIcon("halo_aura") end
		if style == "Ring" then return BlueSix:GetIcon("halo_ring") end
		return BlueSix:GetIcon("halo_god")
	end

	local function destroyHalo()
		if haloFolder then
			pcall(function() haloFolder:Destroy() end)
			haloFolder = nil
		end
		table.clear(haloLayers)
	end
	CoreCleanup.DestroyHalo = destroyHalo

	local function makeHaloGui(part, face)
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.LightInfluence = 0
		sg.Brightness = 5.5
		sg.AlwaysOnTop = false
		sg.ClipsDescendants = true
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 64
		sg.Parent = part

		local function layer(name, scale, z)
			local img = Instance.new("ImageLabel")
			img.Name = name
			img.BackgroundTransparency = 1
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.5)
			img.Size = UDim2.fromScale(scale, scale)
			img.ScaleType = Enum.ScaleType.Fit
			img.ZIndex = z
			img.Parent = sg
			return img
		end
		local halo = layer("Glow", 1.0, 1)
		local core = layer("Core", 0.99, 2)
		return sg, halo, core
	end

	local function ensureHalo()
		local cam = workspace.CurrentCamera
		local parentTarget = cam or workspace
		if haloFolder and haloFolder.Parent == parentTarget and #haloLayers == 2 then
			return
		end
		destroyHalo()
		haloFolder = Instance.new("Folder")
		haloFolder.Name = "BlueSixHalo"
		haloFolder.Parent = parentTarget
		for i = 1, 2 do
			local p = Instance.new("Part")
			p.Name = (i == 1) and "HaloOuter" or "HaloInner"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Massless = true
			p.Transparency = 1
			p.Size = Vector3.new(2.8, 0.02, 2.8)
			p.Parent = haloFolder
			local tGui, tGlow, tCore = makeHaloGui(p, Enum.NormalId.Top)
			local bGui, bGlow, bCore = makeHaloGui(p, Enum.NormalId.Bottom)
			table.insert(haloLayers, {
				Part = p,
				TopGui = tGui, BotGui = bGui,
				TopGlow = tGlow, BotGlow = bGlow,
				TopCore = tCore, BotCore = bCore,
			})
		end
	end

	if RunService then
		coreConnect(RunService.RenderStepped, function()
			if BlueSix.Unloaded then return end
			local now = os.clock()
			local dt = math.min(0.08, math.max(0, now - haloLastTime))
			haloLastTime = now

			if not (isMasterOn() and BlueSix.Flags.Halo_Enabled == true) then
				if haloFolder then destroyHalo() end
				return
			end

			local char, hum, root = getCharParts(LocalPlayer)
			if not (char and hum and root) or isFirstPerson(char) then
				if haloFolder then destroyHalo() end
				return
			end

			local loc = BlueSix.Flags.Halo_Location or "Head"
			local anchorPart
			pcall(function()
				if loc == "Back" then
					anchorPart = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or root
				else
					anchorPart = char:FindFirstChild("Head") or root
				end
			end)
			if not anchorPart then return end

			ensureHalo()

			local sc = tonumber(BlueSix.Flags.Halo_Scale) or 1.0
			local offX = tonumber(BlueSix.Flags.Halo_OffsetX) or 0
			local height = tonumber(BlueSix.Flags.Halo_Height) or 1.15
			local offZ = tonumber(BlueSix.Flags.Halo_OffsetZ) or 0
			local spinSpd = tonumber(BlueSix.Flags.Halo_Spin) or 0.9
			local tiltDeg = tonumber(BlueSix.Flags.Halo_Tilt) or 0
			local rollDeg = tonumber(BlueSix.Flags.Halo_Roll) or 0
			local rotDeg = tonumber(BlueSix.Flags.Halo_Rotation) or 0
			local bright = math.clamp(tonumber(BlueSix.Flags.Halo_Brightness) or 5.5, 1, 10)
			local op = math.clamp(tonumber(BlueSix.Flags.Halo_Opacity) or 0.95, 0.15, 1)
			local doubleOn = BlueSix.Flags.Halo_Double ~= false

			haloSpin += dt * spinSpd
			haloBobPhase += dt * 1.8
			local bob = math.sin(haloBobPhase) * 0.10 * sc

			local style = BlueSix.Flags.Halo_Style or "God"
			local outerImg = resolveHaloImage(style) or ""
			local innerImg = (style == "God") and (BlueSix:GetIcon("halo_aura") or outerImg) or (BlueSix:GetIcon("halo_ring") or outerImg)
			local col = (typeof(BlueSix.Flags.Halo_Color) == "Color3") and BlueSix.Flags.Halo_Color or Color3.fromRGB(255, 220, 110)
			local coreCol = Color3.new(col.R * 0.32 + 0.68, col.G * 0.32 + 0.68, col.B * 0.32 + 0.68)

			pcall(function()
				local cf = anchorPart.CFrame
				local rightV, upV, backV = cf.RightVector, cf.UpVector, -cf.LookVector
				local basePos = cf.Position + rightV * offX + upV * (height + bob) + backV * offZ
				local localBasis = cf - cf.Position
				local baseRot = localBasis * CFrame.Angles(math.rad(tiltDeg), math.rad(rotDeg), math.rad(rollDeg))
				local headYaw = CFrame.new(basePos) * baseRot

				-- Layer 1: Outer sacred halo
				local o = haloLayers[1]
				local outerSize = 3.0 * sc
				o.Part.Size = Vector3.new(outerSize, 0.02, outerSize)
				o.Part.CFrame = headYaw * CFrame.Angles(0, haloSpin, 0)
				o.TopGui.Brightness = bright
				o.BotGui.Brightness = bright
				o.TopGlow.Image = outerImg; o.BotGlow.Image = outerImg
				o.TopGlow.ImageColor3 = col; o.BotGlow.ImageColor3 = col
				o.TopGlow.ImageTransparency = 1 - op; o.BotGlow.ImageTransparency = 1 - op
				o.TopCore.Image = outerImg; o.BotCore.Image = outerImg
				o.TopCore.ImageColor3 = coreCol; o.BotCore.ImageColor3 = coreCol
				o.TopCore.ImageTransparency = 1 - op * 0.58; o.BotCore.ImageTransparency = 1 - op * 0.58

				-- Layer 2: Counter-rotating inner ring (subtle god depth)
				local inn = haloLayers[2]
				inn.TopGui.Enabled = doubleOn
				inn.BotGui.Enabled = doubleOn
				if doubleOn then
					local innerSize = 3.55 * sc
					inn.Part.Size = Vector3.new(innerSize, 0.02, innerSize)
					inn.Part.CFrame = headYaw * CFrame.new(0, 0.14 * sc, 0) * CFrame.Angles(0, -haloSpin * 1.35, 0)
					inn.TopGui.Brightness = bright * 0.9
					inn.BotGui.Brightness = bright * 0.9
					inn.TopGlow.Image = innerImg; inn.BotGlow.Image = innerImg
					inn.TopGlow.ImageColor3 = col; inn.BotGlow.ImageColor3 = col
					inn.TopGlow.ImageTransparency = 1 - op * 0.72; inn.BotGlow.ImageTransparency = 1 - op * 0.72
					inn.TopCore.Image = innerImg; inn.BotCore.Image = innerImg
					inn.TopCore.ImageColor3 = coreCol; inn.BotCore.ImageColor3 = coreCol
					inn.TopCore.ImageTransparency = 1 - op * 0.40; inn.BotCore.ImageTransparency = 1 - op * 0.40
				end
			end)
		end)
	end
end

---------------------------------------------------------------------------
-- Avatar (Free client Marketplace dresser + Outfits) & Floating Emote/Market HUDs
---------------------------------------------------------------------------
do
	local HttpService = getServiceSafe("HttpService")
	local AvatarEditorService = getServiceSafe("AvatarEditorService")
	local InsertService = getServiceSafe("InsertService")
	local AssetService = getServiceSafe("AssetService")

	local lastCatalogErr = nil
	local BROWSER_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
	local function isJsonBody(body)
		if type(body) ~= "string" then return false end
		local first = body:match("^%s*(.)")
		return first == "{" or first == "["
	end
	local function httpGetRaw(url, expectJson)
		local lastErr = nil
		local reqFn = (typeof(request) == "function" and request)
			or (typeof(http_request) == "function" and http_request)
			or (typeof(syn) == "table" and typeof(syn.request) == "function" and syn.request)
			or (typeof(http) == "table" and typeof(http.request) == "function" and http.request)
		if reqFn then
			local okR, res = pcall(function()
				return reqFn({
					Url = url,
					Method = "GET",
					Headers = {
						["User-Agent"] = BROWSER_UA,
						["Accept"] = expectJson and "application/json, */*" or "*/*",
						["Accept-Language"] = "en-US,en;q=0.9",
					},
				})
			end)
			if okR and type(res) == "table" then
				local code = tonumber(res.StatusCode or res.status_code or 200) or 200
				local b = res.Body or res.body
				if code >= 200 and code < 300 and type(b) == "string" and #b > 0 then
					if not expectJson or isJsonBody(b) then
						return b, nil
					end
					lastErr = "Non-JSON response"
				else
					lastErr = "HTTP " .. tostring(code)
				end
			elseif not okR then
				lastErr = tostring(res)
			end
		end
		local okG, bodyG = pcall(function() return game:HttpGet(url) end)
		if okG and type(bodyG) == "string" and #bodyG > 0 then
			if not expectJson or isJsonBody(bodyG) then
				return bodyG, nil
			end
			lastErr = lastErr or "Non-JSON response"
		elseif not okG then
			lastErr = lastErr or tostring(bodyG)
		end
		return nil, lastErr or "Empty response"
	end

	local function loadAssetObjects(id)
		local lastErr = nil
		local okG, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
		if okG then
			if typeof(objs) == "Instance" then objs = { objs } end
			if type(objs) == "table" and #objs > 0 then return objs, nil end
		else
			lastErr = tostring(objs)
		end
		if InsertService then
			local okI, model = pcall(function() return InsertService:LoadAsset(id) end)
			if okI and typeof(model) == "Instance" then
				local kids = model:GetChildren()
				if #kids > 0 then return { model }, nil end
				pcall(function() model:Destroy() end)
			elseif not okI then
				lastErr = lastErr or tostring(model)
			end
		end
		return nil, lastErr or "Load failed"
	end

	local function extractRobloxAssetId(text)
		if type(text) ~= "string" then return nil end
		return text:match("rbxassetid://(%d+)") or text:match("roblox%.com/asset/%?id=(%d+)")
	end

	local function loadAssetFromDelivery(id)
		local hosts = {
			("https://assetdelivery.roproxy.com/v1/asset/?id=%d"):format(id),
			("https://assetdelivery.roblox.com/v1/asset/?id=%d"):format(id),
		}
		for _, url in ipairs(hosts) do
			local body = httpGetRaw(url)
			if type(body) == "string" and #body > 0 then
				if body:find('class="Shirt"', 1, true) then
					local tid = extractRobloxAssetId(body)
					if tid then
						local s = Instance.new("Shirt")
						s.ShirtTemplate = "rbxassetid://" .. tid
						return { s }
					end
				elseif body:find('class="Pants"', 1, true) then
					local tid = extractRobloxAssetId(body)
					if tid then
						local p = Instance.new("Pants")
						p.PantsTemplate = "rbxassetid://" .. tid
						return { p }
					end
				elseif body:find('class="ShirtGraphic"', 1, true) then
					local tid = extractRobloxAssetId(body)
					if tid then
						local g = Instance.new("ShirtGraphic")
						g.Graphic = "rbxassetid://" .. tid
						return { g }
					end
				elseif body:find('class="Decal"', 1, true) then
					local tid = extractRobloxAssetId(body)
					if tid then
						local d = Instance.new("Decal")
						d.Texture = "rbxassetid://" .. tid
						return { d }
					end
				end
			end
		end
		return nil
	end

	-- Outfit persistence (BlueSix/outfits.json)
	local OUTFITS_PATH = BlueSix.Folder .. "/outfits.json"
	local hasFs = typeof(readfile) == "function" and typeof(writefile) == "function"
		and typeof(isfile) == "function" and typeof(isfolder) == "function" and typeof(makefolder) == "function"
	local savedOutfits = {}
	local function loadOutfits()
		if not hasFs then return savedOutfits end
		pcall(function()
			if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
			if isfile(OUTFITS_PATH) then
				local decoded = HttpService:JSONDecode(readfile(OUTFITS_PATH))
				if type(decoded) == "table" then savedOutfits = decoded end
			end
		end)
		return savedOutfits
	end
	local function persistOutfits()
		if not hasFs then return end
		pcall(function()
			if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
			writefile(OUTFITS_PATH, HttpService:JSONEncode(savedOutfits))
		end)
	end
	local function outfitNames()
		local t = {}
		for k in pairs(savedOutfits) do table.insert(t, k) end
		table.sort(t)
		return t
	end
	loadOutfits()

	-- Avatar state & free client-side clothing/accessory engine
	local origChar = nil
	local origStashed = {}     -- [inst] = origParent (non-destructive stash for clothes/accessories/BodyColors)
	local origTemplates = { Shirt = nil, Pants = nil, ShirtGraphic = nil, Face = nil }
	local addedInstances = {}  -- [assetId] = { inst, ... }
	local wornAssets = {}      -- [assetId] = { id = number, name = string }
	local wornBundles = {}     -- [bundleId] = { id = number, name = string, kind = "Body" | "Anim" }
	local bundleInstances = {} -- [bundleId] = { inst, ... }
	local origMeshBackups = {} -- [MeshPart] = MeshPart clone
	local origPartTrans = {}   -- [BasePart] = number
	local origFaceTrans = nil  -- number?
	local origAnimIds = {}     -- [Animation] = original AnimationId string
	local activeAnimBundleId = nil
	local pendingWear = {}     -- [id] = true while downloading/applying async
	local emoteAnimCache = {}  -- [emoteId] = animId string (instant repeat playback)
	local pendingEmoteId = nil
	local emoteLoadSeq = 0
	local marketRefreshGrid    -- forward-declared
	local emoteRefreshGrid     -- forward-declared
	local fetchMarket          -- forward-declared
	local activeEmoteTrack = nil
	local wearingRefresh       -- forward-declared
	local schedulePreviewRefresh -- forward-declared
	local refreshAvatarPreview -- forward-declared
	local marketStatusRef, emoteStatusRef

	local function clearOrigSnapshot()
		table.clear(origStashed)
		for _, cl in pairs(origMeshBackups) do pcall(function() cl:Destroy() end) end
		table.clear(origMeshBackups)
		table.clear(origPartTrans)
		table.clear(origAnimIds)
		origFaceTrans = nil
		origTemplates.Shirt = nil
		origTemplates.Pants = nil
		origTemplates.ShirtGraphic = nil
		origTemplates.Face = nil
		origChar = nil
	end

	local function rebakeCharacter(char)
		if not char then return end
		pcall(function()
			local bc = char:FindFirstChildOfClass("BodyColors")
			if bc then
				bc.Parent = nil
				bc.Parent = char
			else
				local ref = char:FindFirstChildOfClass("Shirt") or char:FindFirstChildOfClass("Pants")
				if ref then
					ref.Parent = nil
					ref.Parent = char
				end
			end
		end)
	end

	local function snapshotOriginal(char)
		if not char or origChar == char then return end
		clearOrigSnapshot()
		origChar = char
		pcall(function()
			local s = char:FindFirstChildOfClass("Shirt")
			if s and not s:GetAttribute("BlueSixAssetId") and s.ShirtTemplate ~= "" then
				origTemplates.Shirt = s.ShirtTemplate
			end
			local p = char:FindFirstChildOfClass("Pants")
			if p and not p:GetAttribute("BlueSixAssetId") and p.PantsTemplate ~= "" then
				origTemplates.Pants = p.PantsTemplate
			end
			local g = char:FindFirstChildOfClass("ShirtGraphic")
			if g and not g:GetAttribute("BlueSixAssetId") and g.Graphic ~= "" then
				origTemplates.ShirtGraphic = g.Graphic
			end
			local head = char:FindFirstChild("Head")
			if head then
				local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
				if face and face.Texture ~= "" then origTemplates.Face = face.Texture end
			end
		end)
	end

	-- Eagerly snapshot current character so Reset Avatar works even if only original items are removed
	do
		local initChar = getCharParts(LocalPlayer)
		if initChar then snapshotOriginal(initChar) end
	end

	local function removeWornById(assetId, skipUi)
		local list = addedInstances[assetId]
		if list then
			for _, inst in ipairs(list) do pcall(function() inst:Destroy() end) end
			addedInstances[assetId] = nil
		end
		wornAssets[assetId] = nil
		if not skipUi then
			local char = getCharParts(LocalPlayer)
			if char then rebakeCharacter(char) end
			if marketRefreshGrid then marketRefreshGrid() end
			if wearingRefresh then wearingRefresh() end
			if schedulePreviewRefresh then schedulePreviewRefresh() end
		end
	end

	local function stashOrigInstance(inst, char)
		if not inst then return end
		if inst:GetAttribute("BlueSixAssetId") ~= nil then
			pcall(function() inst:Destroy() end)
			return
		end
		if origStashed[inst] == nil then
			origStashed[inst] = inst.Parent or char
		end
		pcall(function() inst.Parent = nil end)
	end

	local function removeOrigItem(inst, label)
		if not inst then return end
		local char = getCharParts(LocalPlayer)
		if char then snapshotOriginal(char) end
		stashOrigInstance(inst, char)
		if char then rebakeCharacter(char) end
		BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
		logActivity(("Removed original item: %s"):format(tostring(label or inst.Name)), "info")
		if wearingRefresh then wearingRefresh() end
		if schedulePreviewRefresh then schedulePreviewRefresh() end
	end

	local function attachAccessoryClient(char, acc)
		local attached = false
		pcall(function()
			local handle = acc:FindFirstChild("Handle") or acc:FindFirstChildWhichIsA("BasePart")
			if not handle then return end
			for _, d in ipairs(acc:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
					d.CanCollide = false
					d.CanTouch = false
					d.CanQuery = false
					d.Massless = true
				end
			end
			for _, d in ipairs(handle:GetChildren()) do
				if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D") or d:IsA("RigidConstraint") then
					d:Destroy()
				end
			end
			local hAtt, targetAtt, targetPart
			for _, att in ipairs(handle:GetChildren()) do
				if att:IsA("Attachment") then
					for _, d in ipairs(char:GetDescendants()) do
						if d:IsA("Attachment") and d.Name == att.Name and not d:IsDescendantOf(acc) then
							hAtt, targetAtt, targetPart = att, d, d.Parent
							break
						end
					end
					if targetPart then break end
				end
			end
			if not targetPart then
				targetPart = char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
			end
			acc.Parent = char
			if targetPart and targetPart:IsA("BasePart") then
				local w = Instance.new("Weld")
				w.Name = "BlueSixAccessoryWeld"
				w.Part0 = targetPart
				w.Part1 = handle
				if targetAtt and hAtt then
					w.C0 = targetAtt.CFrame
					w.C1 = hAtt.CFrame
				else
					local okAP, ap = pcall(function() return acc.AttachmentPoint end)
					w.C0 = CFrame.new(0, 0.6, 0)
					w.C1 = (okAP and typeof(ap) == "CFrame") and ap or CFrame.new()
				end
				w.Parent = handle
				pcall(function() handle.CFrame = targetPart.CFrame * w.C0 * w.C1:Inverse() end)
				attached = true
			end
		end)
		return attached
	end

	local function applyObject(char, hum, obj, assetId, bucket)
		local ok = false
		pcall(function()
			if obj:IsA("Accessory") or obj:IsA("Hat") or obj:IsA("Accoutrement") then
				obj:SetAttribute("BlueSixAssetId", assetId)
				if attachAccessoryClient(char, obj) then
					table.insert(bucket, obj)
					ok = true
				else
					local added = pcall(function() hum:AddAccessory(obj) end)
					if added and obj.Parent == char then
						table.insert(bucket, obj)
						ok = true
					end
				end
			elseif obj:IsA("Shirt") then
				local cur = char:FindFirstChildOfClass("Shirt")
				if cur then stashOrigInstance(cur, char) end
				obj:SetAttribute("BlueSixAssetId", assetId)
				obj.Parent = char
				rebakeCharacter(char)
				table.insert(bucket, obj)
				ok = true
			elseif obj:IsA("Pants") then
				local cur = char:FindFirstChildOfClass("Pants")
				if cur then stashOrigInstance(cur, char) end
				obj:SetAttribute("BlueSixAssetId", assetId)
				obj.Parent = char
				rebakeCharacter(char)
				table.insert(bucket, obj)
				ok = true
			elseif obj:IsA("ShirtGraphic") then
				local cur = char:FindFirstChildOfClass("ShirtGraphic")
				if cur then stashOrigInstance(cur, char) end
				obj:SetAttribute("BlueSixAssetId", assetId)
				obj.Parent = char
				rebakeCharacter(char)
				table.insert(bucket, obj)
				ok = true
			elseif obj:IsA("BodyColors") then
				local cur = char:FindFirstChildOfClass("BodyColors")
				if cur then stashOrigInstance(cur, char) end
				obj:SetAttribute("BlueSixAssetId", assetId)
				obj.Parent = char
				rebakeCharacter(char)
				table.insert(bucket, obj)
				ok = true
			elseif obj:IsA("Decal") then
				local head = char:FindFirstChild("Head")
				if head then
					local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
					if face then
						face.Texture = obj.Texture
						ok = true
					else
						obj.Name = "face"
						obj.Face = Enum.NormalId.Front
						obj:SetAttribute("BlueSixAssetId", assetId)
						obj.Parent = head
						table.insert(bucket, obj)
						ok = true
					end
				end
			elseif obj:IsA("Model") or obj:IsA("Folder") then
				local kids = obj:GetChildren()
				for _, ch in ipairs(kids) do
					if applyObject(char, hum, ch, assetId, bucket) then ok = true end
				end
			end
		end)
		return ok
	end

	local function wearAssetSync(assetId, name, toggle)
		local id = tonumber((tostring(assetId or ""):gsub("%D", "")))
		if not id or id <= 0 then
			BlueSix:Notify({ Title = "Avatar", Content = "Invalid Asset ID", Duration = 2, Sound = "error" })
			return false
		end
		if toggle and wornAssets[id] then
			removeWornById(id)
			BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
			logActivity(("Removed item #%d"):format(id), "info")
			return false
		end
		local char, hum = getCharParts(LocalPlayer)
		if not (char and hum) then
			BlueSix:Notify({ Title = "Avatar", Content = "Character not loaded", Duration = 2, Sound = "error" })
			return false
		end
		snapshotOriginal(char)
		removeWornById(id, true)
		local objs, loadErr = loadAssetObjects(id)
		if not objs then
			objs = loadAssetFromDelivery(id)
		end
		if not objs or #objs == 0 then
			local msg = ("Failed to load #%d (%s)"):format(id, tostring(loadErr or "blocked"))
			logActivity(msg, "error")
			BlueSix:Notify({ Title = "Avatar", Content = msg, Duration = 3, Sound = "error" })
			return false
		end
		local bucket = {}
		local applied = false
		for _, o in ipairs(objs) do
			if applyObject(char, hum, o, id, bucket) then applied = true end
		end
		if applied then
			addedInstances[id] = bucket
			wornAssets[id] = { id = id, name = tostring(name or ("Item #" .. id)) }
			BlueSix:PlaySFX("toggle_on")
			logActivity(("Equipped %s (#%d)"):format(wornAssets[id].name, id), "success")
			for _, o in ipairs(objs) do
				if o.Parent == nil then pcall(function() o:Destroy() end) end
			end
			if marketRefreshGrid then marketRefreshGrid() end
			if wearingRefresh then wearingRefresh() end
			if schedulePreviewRefresh then schedulePreviewRefresh() end
			return true
		end
		for _, o in ipairs(objs) do pcall(function() o:Destroy() end) end
		logActivity(("Unsupported item type #%d"):format(id), "error")
		BlueSix:Notify({ Title = "Avatar", Content = ("Unsupported item #%d (try hat/hair/shirt/pants/face)"):format(id), Duration = 3, Sound = "error" })
		return false
	end

	-- Non-blocking wrapper: prevents UI freeze when downloading a new item for the first time
	local function wearAsset(assetId, name, toggle)
		local id = tonumber((tostring(assetId or ""):gsub("%D", "")))
		if not id or id <= 0 then
			BlueSix:Notify({ Title = "Avatar", Content = "Invalid Asset ID", Duration = 2, Sound = "error" })
			return false
		end
		if toggle and wornAssets[id] then
			removeWornById(id)
			BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
			logActivity(("Removed item #%d"):format(id), "info")
			return false
		end
		if pendingWear[id] then return false end
		pendingWear[id] = true
		if marketStatusRef then marketStatusRef.Text = ("Loading %s..."):format(tostring(name or ("#" .. id))) end
		if marketRefreshGrid then marketRefreshGrid() end
		task.spawn(function()
			local ok = wearAssetSync(id, name, false)
			pendingWear[id] = nil
			if marketRefreshGrid then marketRefreshGrid() end
			if not ok and marketStatusRef then marketStatusRef.Text = "Load failed — see Logs" end
		end)
		return true
	end

	local function fetchBundleDetails(bundleId)
		-- 1) Native Roblox AssetService (zero HTTP 403)
		if AssetService then
			local ok, info = pcall(function() return AssetService:GetBundleDetailsAsync(bundleId) end)
			if ok and type(info) == "table" and type(info.Items) == "table" then
				local items = {}
				for _, it in ipairs(info.Items) do
					if it.Id and (it.Type == "Asset" or it.Type == nil) then
						table.insert(items, { id = it.Id, name = tostring(it.Name or "") })
					end
				end
				if #items > 0 then
					return items, info.BundleType, tostring(info.Name or ("Bundle #" .. bundleId))
				end
			end
		end
		-- 2) HTTP Fallback: catalog.roblox.com -> catalog.roproxy.com
		for _, host in ipairs({ "https://catalog.roblox.com", "https://catalog.roproxy.com" }) do
			local body = httpGetRaw(("%s/v1/bundles/%d/details"):format(host, bundleId), true)
			if body then
				local okJ, data = pcall(function() return HttpService:JSONDecode(body) end)
				if okJ and type(data) == "table" and type(data.items) == "table" then
					local items = {}
					for _, it in ipairs(data.items) do
						if it.id and (it.type == "Asset" or it.type == nil) then
							table.insert(items, { id = it.id, name = tostring(it.name or "") })
						end
					end
					if #items > 0 then
						return items, data.bundleType, tostring(data.name or ("Bundle #" .. bundleId))
					end
				end
			end
		end
		return nil, nil, nil
	end

	local function reloadAnimateScript(char, hum)
		if not char then return end
		pcall(function()
			local anim = char:FindFirstChild("Animate")
			if hum then
				local animator = hum:FindFirstChildOfClass("Animator")
				if animator then
					for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
						if tr ~= activeEmoteTrack then
							pcall(function() tr:Stop(0.05) end)
						end
					end
				end
			end
			if anim and anim:IsA("LocalScript") then
				anim.Disabled = true
				task.wait()
				anim.Disabled = false
			end
		end)
	end

	local function restoreAnimBundle(char, hum)
		for animObj, oldId in pairs(origAnimIds) do
			pcall(function()
				if animObj and animObj.Parent then animObj.AnimationId = oldId end
			end)
		end
		table.clear(origAnimIds)
		if activeAnimBundleId then
			wornBundles[activeAnimBundleId] = nil
			activeAnimBundleId = nil
		end
		if char then reloadAnimateScript(char, hum) end
	end

	local function restoreBodyParts(char)
		for target, backup in pairs(origMeshBackups) do
			pcall(function()
				if target and target.Parent and backup then
					target:ApplyMesh(backup)
				end
			end)
		end
		for part, oldTrans in pairs(origPartTrans) do
			pcall(function()
				if part and part.Parent then part.Transparency = oldTrans end
			end)
		end
		table.clear(origPartTrans)
		if origFaceTrans ~= nil and char then
			pcall(function()
				local head = char:FindFirstChild("Head")
				local face = head and (head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal"))
				if face then face.Transparency = origFaceTrans end
			end)
			origFaceTrans = nil
		end
	end

	local function removeBundleById(bundleId, skipUi)
		local rec = wornBundles[bundleId]
		local char, hum = getCharParts(LocalPlayer)
		local list = bundleInstances[bundleId]
		if list then
			for _, inst in ipairs(list) do pcall(function() inst:Destroy() end) end
			bundleInstances[bundleId] = nil
		end
		wornBundles[bundleId] = nil
		if rec and rec.kind == "Anim" then
			if activeAnimBundleId == bundleId then restoreAnimBundle(char, hum) end
		elseif rec and rec.kind == "Body" then
			restoreBodyParts(char)
			if char then rebakeCharacter(char) end
		end
		if not skipUi then
			if marketRefreshGrid then marketRefreshGrid() end
			if emoteRefreshGrid then emoteRefreshGrid() end
			if wearingRefresh then wearingRefresh() end
			if schedulePreviewRefresh then schedulePreviewRefresh() end
		end
	end

	local function applyBodyPart(char, mp, bundleId, bucket)
		local ok = false
		local target = char:FindFirstChild(mp.Name)
		if not target or not target:IsA("BasePart") then return false end
		pcall(function()
			-- Special case: Headless / invisible head
			if mp.Name == "Head" and mp.Transparency >= 0.99 then
				if origPartTrans[target] == nil then origPartTrans[target] = target.Transparency end
				target.Transparency = 1
				local face = target:FindFirstChild("face") or target:FindFirstChildOfClass("Decal")
				if face then
					if origFaceTrans == nil then origFaceTrans = face.Transparency end
					face.Transparency = 1
				end
				ok = true
				return
			end
			if target:IsA("MeshPart") and mp:IsA("MeshPart") then
				if origMeshBackups[target] == nil then
					local prevArch = target.Archivable
					target.Archivable = true
					local clone = target:Clone()
					target.Archivable = prevArch
					if clone then origMeshBackups[target] = clone end
				end
				local applied = pcall(function() target:ApplyMesh(mp) end)
				if applied then
					ok = true
					return
				end
			end
			-- Fallback overlay weld if ApplyMesh is blocked by security context
			local vis = mp:Clone()
			for _, d in ipairs(vis:GetDescendants()) do
				if d:IsA("Motor6D") or d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Script") or d:IsA("LocalScript") then
					d:Destroy()
				end
			end
			vis.Anchored = false
			vis.CanCollide = false
			vis.CanTouch = false
			vis.CanQuery = false
			vis.Massless = true
			vis:SetAttribute("BlueSixAssetId", bundleId)
			vis.CFrame = target.CFrame
			vis.Parent = char
			local w = Instance.new("Weld")
			w.Name = "BlueSixBodyWeld"
			w.Part0 = target
			w.Part1 = vis
			w.Parent = vis
			if origPartTrans[target] == nil then origPartTrans[target] = target.Transparency end
			target.Transparency = 1
			table.insert(bucket, vis)
			ok = true
		end)
		return ok
	end

	local function wearBundleSync(bundleId, name, kindHint)
		local id = tonumber((tostring(bundleId or ""):gsub("%D", "")))
		if not id or id <= 0 then return false end
		local char, hum = getCharParts(LocalPlayer)
		if not (char and hum) then
			BlueSix:Notify({ Title = "Bundle", Content = "Character not loaded", Duration = 2, Sound = "error" })
			return false
		end
		snapshotOriginal(char)
		local items, bType, bName = fetchBundleDetails(id)
		if not items or #items == 0 then
			local msg = ("Failed to load bundle #%d"):format(id)
			logActivity(msg, "error")
			BlueSix:Notify({ Title = "Bundle", Content = msg, Duration = 3, Sound = "error" })
			return false
		end
		local finalName = tostring(name or bName or ("Bundle #" .. id))
		local isAnim = (kindHint == "Anim") or (bType == Enum.BundleType.Animations) or (bType == 2) or (bType == "Animations")

		if isAnim then
			local animate = char:FindFirstChild("Animate")
			if not animate then
				BlueSix:Notify({ Title = "Animation Bundle", Content = "No Animate script on character", Duration = 2.5, Sound = "error" })
				return false
			end
			if activeAnimBundleId and activeAnimBundleId ~= id then
				restoreAnimBundle(char, hum)
			end
			local replaced = 0
			for _, it in ipairs(items) do
				local objs = loadAssetObjects(it.id)
				if objs then
					for _, rootObj in ipairs(objs) do
						local animRoot = rootObj:FindFirstChild("R15Anim") or rootObj
						for _, catFolder in ipairs(animRoot:GetChildren()) do
							local destFolder = animate:FindFirstChild(catFolder.Name)
							if destFolder then
								for _, srcAnim in ipairs(catFolder:GetChildren()) do
									if srcAnim:IsA("Animation") and srcAnim.AnimationId ~= "" then
										local destAnim = destFolder:FindFirstChild(srcAnim.Name) or destFolder:FindFirstChildOfClass("Animation")
										if destAnim and destAnim:IsA("Animation") then
											if origAnimIds[destAnim] == nil then origAnimIds[destAnim] = destAnim.AnimationId end
											destAnim.AnimationId = srcAnim.AnimationId
											replaced += 1
										end
									end
								end
							end
						end
					end
					for _, rootObj in ipairs(objs) do pcall(function() rootObj:Destroy() end) end
				end
			end
			if replaced > 0 then
				activeAnimBundleId = id
				wornBundles[id] = { id = id, name = finalName, kind = "Anim" }
				reloadAnimateScript(char, hum)
				BlueSix:PlaySFX("toggle_on")
				logActivity(("Applied animation bundle: %s (%d tracks)"):format(finalName, replaced), "success")
				if emoteRefreshGrid then emoteRefreshGrid() end
				if wearingRefresh then wearingRefresh() end
				return true
			end
			BlueSix:Notify({ Title = "Animation Bundle", Content = "No R15 animation tracks found", Duration = 2.5, Sound = "error" })
			return false
		else
			-- Full Body bundle
			removeBundleById(id, true)
			local bucket = {}
			local applied = 0
			for _, it in ipairs(items) do
				local objs = loadAssetObjects(it.id)
				if objs then
					for _, rootObj in ipairs(objs) do
						local r15 = rootObj:FindFirstChild("R15ArtistIntent") or rootObj:FindFirstChild("R15Fixed")
						if r15 then
							for _, mp in ipairs(r15:GetChildren()) do
								if mp:IsA("BasePart") and applyBodyPart(char, mp, id, bucket) then applied += 1 end
							end
						elseif rootObj:IsA("CharacterMesh") then
							rootObj:SetAttribute("BlueSixAssetId", id)
							rootObj.Parent = char
							table.insert(bucket, rootObj)
							applied += 1
						elseif rootObj:IsA("Accessory") or rootObj:IsA("Hat") or rootObj:IsA("Accoutrement")
							or rootObj:IsA("Shirt") or rootObj:IsA("Pants") or rootObj:IsA("ShirtGraphic")
							or rootObj:IsA("Decal") or rootObj:IsA("BodyColors") or rootObj:IsA("Model") or rootObj:IsA("Folder") then
							if applyObject(char, hum, rootObj, id, bucket) then applied += 1 end
						end
					end
					for _, rootObj in ipairs(objs) do
						if rootObj.Parent == nil then pcall(function() rootObj:Destroy() end) end
					end
				end
			end
			if applied > 0 then
				bundleInstances[id] = bucket
				wornBundles[id] = { id = id, name = finalName, kind = "Body" }
				rebakeCharacter(char)
				BlueSix:PlaySFX("toggle_on")
				logActivity(("Equipped body bundle: %s (%d parts)"):format(finalName, applied), "success")
				if marketRefreshGrid then marketRefreshGrid() end
				if wearingRefresh then wearingRefresh() end
				if schedulePreviewRefresh then schedulePreviewRefresh() end
				return true
			end
			for _, inst in ipairs(bucket) do pcall(function() inst:Destroy() end) end
			BlueSix:Notify({ Title = "Body Bundle", Content = "Could not apply bundle parts", Duration = 2.5, Sound = "error" })
			return false
		end
	end

	local function wearBundle(bundleId, name, kindHint, toggle)
		local id = tonumber((tostring(bundleId or ""):gsub("%D", "")))
		if not id or id <= 0 then return false end
		if toggle and wornBundles[id] then
			removeBundleById(id)
			BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
			logActivity(("Removed bundle #%d"):format(id), "info")
			return false
		end
		local key = "B" .. id
		if pendingWear[key] then return false end
		pendingWear[key] = true
		local statusTarget = (kindHint == "Anim") and emoteStatusRef or marketStatusRef
		if statusTarget then statusTarget.Text = ("Loading bundle %s..."):format(tostring(name or ("#" .. id))) end
		if marketRefreshGrid then marketRefreshGrid() end
		if emoteRefreshGrid then emoteRefreshGrid() end
		task.spawn(function()
			local ok = wearBundleSync(id, name, kindHint)
			pendingWear[key] = nil
			if marketRefreshGrid then marketRefreshGrid() end
			if emoteRefreshGrid then emoteRefreshGrid() end
			if not ok and statusTarget then statusTarget.Text = "Bundle load failed — see Logs" end
		end)
		return true
	end

	local function resetAvatar(silent)
		local ids = {}
		for id in pairs(addedInstances) do table.insert(ids, id) end
		for _, id in ipairs(ids) do removeWornById(id, true) end
		local bIds = {}
		for id in pairs(wornBundles) do table.insert(bIds, id) end
		for _, id in ipairs(bIds) do removeBundleById(id, true) end
		table.clear(addedInstances)
		table.clear(wornAssets)
		table.clear(wornBundles)
		table.clear(bundleInstances)
		table.clear(pendingWear)
		local char, hum = getCharParts(LocalPlayer)
		if char then
			restoreBodyParts(char)
			restoreAnimBundle(char, hum)
			-- 1) Remove any remaining BlueSix-equipped instances on character or Head
			pcall(function()
				for _, ch in ipairs(char:GetChildren()) do
					if ch:GetAttribute("BlueSixAssetId") ~= nil then
						ch:Destroy()
					end
				end
				local head = char:FindFirstChild("Head")
				if head then
					for _, ch in ipairs(head:GetChildren()) do
						if ch:GetAttribute("BlueSixAssetId") ~= nil then
							ch:Destroy()
						end
					end
				end
			end)
			-- 2) Restore all non-destructively stashed original clothes & accessories
			for inst, origParent in pairs(origStashed) do
				pcall(function()
					inst.Parent = origParent or char
				end)
			end
			table.clear(origStashed)
			-- 3) Fallback template restore if original clothes are missing
			if origChar == char then
				pcall(function()
					if origTemplates.Shirt and not char:FindFirstChildOfClass("Shirt") then
						local s = Instance.new("Shirt")
						s.ShirtTemplate = origTemplates.Shirt
						s.Parent = char
					end
					if origTemplates.Pants and not char:FindFirstChildOfClass("Pants") then
						local p = Instance.new("Pants")
						p.PantsTemplate = origTemplates.Pants
						p.Parent = char
					end
					if origTemplates.ShirtGraphic and not char:FindFirstChildOfClass("ShirtGraphic") then
						local g = Instance.new("ShirtGraphic")
						g.Graphic = origTemplates.ShirtGraphic
						g.Parent = char
					end
					if origTemplates.Face then
						local head = char:FindFirstChild("Head")
						if head then
							local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
							if face then face.Texture = origTemplates.Face end
						end
					end
				end)
			end
			rebakeCharacter(char)
		else
			table.clear(origStashed)
		end
		if marketRefreshGrid then marketRefreshGrid() end
		if emoteRefreshGrid then emoteRefreshGrid() end
		if wearingRefresh then wearingRefresh() end
		if refreshAvatarPreview then refreshAvatarPreview() end
		if not silent then
			BlueSix:PlaySFX("toggle_off")
			logActivity("Avatar reset to original", "info")
			BlueSix:Notify({ Title = "Avatar", Content = "Restored original avatar", Duration = 2 })
		end
	end

	-- Re-apply currently worn client items on respawn
	local okCA2, caSig2 = pcall(function() return LocalPlayer.CharacterAdded end)
	if okCA2 and caSig2 then
		coreConnect(caSig2, function(newChar)
			clearOrigSnapshot()
			table.clear(addedInstances)
			pcall(function() newChar:WaitForChild("Humanoid", 3) end)
			pcall(function() newChar:WaitForChild("Head", 3) end)
			task.wait(0.25)
			snapshotOriginal(newChar)
			local copy = {}
			for _, rec in pairs(wornAssets) do table.insert(copy, rec) end
			local bCopy = {}
			for _, rec in pairs(wornBundles) do table.insert(bCopy, rec) end
			if #copy > 0 or #bCopy > 0 then
				for _, rec in ipairs(bCopy) do
					wearBundleSync(rec.id, rec.name, rec.kind)
				end
				for _, rec in ipairs(copy) do
					wearAssetSync(rec.id, rec.name, false)
				end
			elseif schedulePreviewRefresh then
				task.defer(schedulePreviewRefresh)
			end
		end)
	end

	-- Emote engine (free client playback of any Roblox Emote Animation)
	local activeEmoteId = nil

	local function stopEmote()
		if activeEmoteTrack then
			pcall(function() activeEmoteTrack:Stop(0.15) end)
			pcall(function() activeEmoteTrack:Destroy() end)
			activeEmoteTrack = nil
		end
		activeEmoteId = nil
		if emoteRefreshGrid then emoteRefreshGrid() end
	end

	local function resolveEmoteAnimId(id)
		if emoteAnimCache[id] then return emoteAnimCache[id] end
		local animId = nil
		local objs = loadAssetObjects(id)
		if objs then
			for _, o in ipairs(objs) do
				if o:IsA("Animation") and o.AnimationId ~= "" then
					animId = o.AnimationId
					break
				end
				for _, d in ipairs(o:GetDescendants()) do
					if d:IsA("Animation") and d.AnimationId ~= "" then
						animId = d.AnimationId
						break
					end
				end
				if animId then break end
			end
			for _, o in ipairs(objs) do pcall(function() o:Destroy() end) end
		end
		if animId and animId ~= "" then
			emoteAnimCache[id] = animId
			return animId
		end
		-- Fallback: extract real AnimationId directly from assetdelivery binary/XML
		for _, url in ipairs({
			("https://assetdelivery.roproxy.com/v1/asset/?id=%d"):format(id),
			("https://assetdelivery.roblox.com/v1/asset/?id=%d"):format(id),
		}) do
			local body = httpGetRaw(url)
			local realId = extractRobloxAssetId(body)
			if realId then
				animId = "rbxassetid://" .. realId
				emoteAnimCache[id] = animId
				return animId
			end
		end
		return "rbxassetid://" .. id
	end

	-- Non-blocking emote loader: instant click feedback, zero freeze on first-time download
	local function playEmote(assetId, name)
		local id = tonumber((tostring(assetId or ""):gsub("%D", "")))
		if not id or id <= 0 then
			BlueSix:Notify({ Title = "Emote", Content = "Invalid Emote ID", Duration = 2, Sound = "error" })
			return
		end
		if activeEmoteId == id then
			stopEmote()
			BlueSix:PlaySFX("toggle_off", 1.0, 0.8)
			return
		end
		local _, hum = getCharParts(LocalPlayer)
		if not hum then
			BlueSix:Notify({ Title = "Emote", Content = "Character not loaded", Duration = 2, Sound = "error" })
			return
		end
		emoteLoadSeq += 1
		local mySeq = emoteLoadSeq
		pendingEmoteId = id
		stopEmote()
		if emoteStatusRef then emoteStatusRef.Text = ("Loading %s..."):format(tostring(name or ("#" .. id))) end
		if emoteRefreshGrid then emoteRefreshGrid() end
		task.spawn(function()
			local animId = resolveEmoteAnimId(id)
			if mySeq ~= emoteLoadSeq then return end
			local _, curHum = getCharParts(LocalPlayer)
			if not curHum then pendingEmoteId = nil; return end
			local okPlay, playErr = pcall(function()
				local animator = curHum:FindFirstChildOfClass("Animator")
				if not animator then
					animator = Instance.new("Animator")
					animator.Parent = curHum
				end
				local anim = Instance.new("Animation")
				anim.AnimationId = animId
				local track = animator:LoadAnimation(anim)
				pcall(function() track.Priority = Enum.AnimationPriority.Action4 end)
				track.Looped = true
				track:Play(0.15)
				activeEmoteTrack = track
				activeEmoteId = id
			end)
			pendingEmoteId = nil
			if okPlay then
				BlueSix:PlaySFX("click", 1.1)
				logActivity(("Playing emote: %s (#%d)"):format(tostring(name or id), id), "success")
			else
				local msg = ("Emote failed: %s"):format(tostring(playErr or "unknown"))
				logActivity(msg, "error")
				BlueSix:Notify({ Title = "Emote", Content = msg, Duration = 3, Sound = "error" })
			end
			if emoteRefreshGrid then emoteRefreshGrid() end
		end)
	end

	-- Realtime Catalog fetcher (verified HTTP v1 roproxy -> roblox -> AvatarEditorService)
	local function urlEncode(s)
		return (tostring(s or ""):gsub("([^%w%-_%.~])", function(c)
			return string.format("%%%02X", string.byte(c))
		end))
	end

	local CATALOG_TYPES = {
		Hat    = { "Hat" },
		Hair   = { "HairAccessory" },
		Face   = { "FaceAccessory", "Face" },
		Back   = { "BackAccessory" },
		Shirt  = { "Shirt" },
		Pants  = { "Pants" },
		Emote  = { "EmoteAnimation" },
	}

	local CATALOG_BUNDLE_TYPES = {
		Bodies = { "BodyParts" },
		Anims  = { "Animations" },
	}

	-- Verified live against Roblox catalog v1 categories/subcategories
	local CATALOG_HTTP = {
		All    = "Category=1",
		Hat    = "Category=11&Subcategory=54",
		Hair   = "Category=18&Subcategory=20",
		Face   = "Category=11&Subcategory=21",
		Back   = "Category=11&Subcategory=25",
		Shirt  = "Category=3&Subcategory=56",
		Pants  = "Category=3&Subcategory=57",
		Emote  = "Category=12&Subcategory=39",
		Bodies = "Category=18&Subcategory=37",
		Anims  = "Category=12&Subcategory=38",
	}

	local function searchRobloxCatalog(keyword, category, sortMode)
		local results = {}
		local errNotes = {}
		local kw = tostring(keyword or "")

		-- 1) Primary: native Roblox AvatarEditorService (authenticated client — avoids HTTP 403)
		if AvatarEditorService then
			local ok, aesErr = pcall(function()
				local params = CatalogSearchParams.new()
				params.SearchKeyword = kw
				pcall(function() params.Limit = 30 end)
				params.IncludeOffSale = false
				if sortMode == "New" then
					local okS = pcall(function() params.SortType = Enum.CatalogSortType.RecentlyCreated end)
					if not okS then pcall(function() params.SortType = Enum.CatalogSortType.Relevance end) end
				else
					local okS = pcall(function() params.SortType = Enum.CatalogSortType.Bestselling end)
					if not okS then pcall(function() params.SortType = Enum.CatalogSortType.Relevance end) end
				end
				if category and CATALOG_BUNDLE_TYPES[category] then
					local bList = {}
					for _, bName in ipairs(CATALOG_BUNDLE_TYPES[category]) do
						local okE, e = pcall(function() return Enum.BundleType[bName] end)
						if okE and e then table.insert(bList, e) end
					end
					if #bList > 0 then params.BundleTypes = bList end
				elseif category and category ~= "All" and CATALOG_TYPES[category] then
					local list = {}
					for _, tName in ipairs(CATALOG_TYPES[category]) do
						local okE, e = pcall(function() return Enum.AvatarAssetType[tName] end)
						if okE and e then table.insert(list, e) end
					end
					if #list > 0 then params.AssetTypes = list end
				end
				local pages = AvatarEditorService:SearchCatalog(params)
				local page = pages:GetCurrentPage()
				for _, item in ipairs(page) do
					if item.Id then
						local itype = (tostring(item.ItemType or ""):find("Bundle") or (category and CATALOG_BUNDLE_TYPES[category])) and "Bundle" or "Asset"
						table.insert(results, {
							id = item.Id,
							name = tostring(item.Name or ("Item " .. tostring(item.Id))),
							price = item.Price,
							itemType = itype,
						})
					end
				end
			end)
			if ok and #results > 0 then
				lastCatalogErr = nil
				return results, nil
			elseif not ok and aesErr then
				table.insert(errNotes, "AES: " .. tostring(aesErr))
			end
		end

		-- 2) HTTP Fallback: catalog.roblox.com first, then catalog.roproxy.com (JSON-validated, browser UA)
		local catParam = CATALOG_HTTP[category or "All"] or CATALOG_HTTP.All
		local sortParam = (sortMode == "New") and "SortType=3" or "SortType=2"
		local kwParam = (kw ~= "") and ("&Keyword=" .. urlEncode(kw)) or ""
		local query = ("%s&%s&Limit=30%s"):format(catParam, sortParam, kwParam)

		for _, host in ipairs({ "https://catalog.roblox.com", "https://catalog.roproxy.com" }) do
			local url = host .. "/v1/search/items/details?" .. query
			local body, httpErr = httpGetRaw(url, true)
			if body then
				local okJ, data = pcall(function() return HttpService:JSONDecode(body) end)
				if okJ and type(data) == "table" and type(data.data) == "table" then
					for _, item in ipairs(data.data) do
						if item.id then
							local itype = (item.itemType == "Bundle" or (category and CATALOG_BUNDLE_TYPES[category])) and "Bundle" or "Asset"
							table.insert(results, {
								id = item.id,
								name = tostring(item.name or ("Item " .. tostring(item.id))),
								price = item.price,
								itemType = itype,
							})
						end
					end
					if #results > 0 or kw ~= "" then
						lastCatalogErr = nil
						return results, nil
					end
				else
					table.insert(errNotes, host .. ": JSON parse failed")
				end
			elseif httpErr then
				table.insert(errNotes, host .. ": " .. httpErr)
			end
		end

		lastCatalogErr = (#errNotes > 0) and errNotes[#errNotes] or "No results"
		if #errNotes > 0 then
			logActivity("Catalog fallback errors: " .. table.concat(errNotes, " | "), "error")
		end
		return results, lastCatalogErr
	end

	-- Shared BlueSix-styled borderless frosted-glass HUD helpers (dynamic SFX + spring animations)
	local TweenService = getServiceSafe("TweenService")
	local function uiTween(obj, info, props)
		if not (TweenService and obj) then
			pcall(function() for k, v in pairs(props) do obj[k] = v end end)
			return
		end
		pcall(function()
			if type(info) == "number" then
				info = TweenInfo.new(info, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			end
			TweenService:Create(obj, info, props):Play()
		end)
	end

	local function getHudGlassAlpha()
		local okG, a = pcall(function() return BlueSix:GetGlassTransparency() end)
		return (okG and type(a) == "number") and a or (BlueSix.Theme.GlassTransparency or 0.24)
	end

	local function attachDynamicFx(obj, idleTrans, hoverTrans, pressScale)
		local sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = obj
		local hovering, pressing = false, false
		local function paintFx()
			local isAct = obj:GetAttribute("BSActive") == true
			local targetT = pressing and 0.78 or (isAct and 0.76 or (hovering and hoverTrans or idleTrans))
			uiTween(obj, 0.18, { BackgroundTransparency = targetT })
			uiTween(sc, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = pressing and (pressScale or 0.96) or (hovering and 1.02 or 1) })
		end
		obj.MouseEnter:Connect(function()
			hovering = true
			BlueSix:PlaySFX("hover", 1.04, 0.45)
			paintFx()
		end)
		obj.MouseLeave:Connect(function()
			hovering, pressing = false, false
			paintFx()
		end)
		obj.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				pressing = true; paintFx()
			end
		end)
		obj.InputEnded:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				pressing = false; paintFx()
			end
		end)
		return paintFx
	end

	local function makeFloatingHUD(guiName, titleText, w, h, pos, onClose, opts)
		local gui = Instance.new("ScreenGui")
		gui.Name = guiName
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 9500
		gui.Enabled = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		local root = getGuiRoot()
		if root then pcall(function() gui.Parent = root end) end

		-- Invisible outer container matching Base UI (Window.Main)
		local main = Instance.new("Frame")
		main.Name = "Main"
		main.Active = true
		main.AnchorPoint = Vector2.new(0.5, 0.5)
		main.Position = pos
		main.Size = UDim2.fromOffset(w, h)
		main.BackgroundTransparency = 1
		main.Visible = false
		main.Parent = gui
		local mScale = Instance.new("UIScale"); mScale.Scale = 1; mScale.Parent = main

		-- BlueSix 9-slice soft outer shadow (exact match to Base UI Shadow: Pad=96, spread=44)
		local shadowImg = nil
		pcall(function()
			local img = BlueSix:GetIcon("shadow")
			if img and img ~= "" then
				local spread = 44
				shadowImg = Instance.new("ImageLabel")
				shadowImg.Name = "Shadow"
				shadowImg.AnchorPoint = Vector2.new(0.5, 0.5)
				shadowImg.Position = UDim2.fromScale(0.5, 0.5)
				shadowImg.Size = UDim2.new(1, spread * 2, 1, spread * 2)
				shadowImg.BackgroundTransparency = 1
				shadowImg.Image = img
				shadowImg.ScaleType = Enum.ScaleType.Slice
				shadowImg.SliceCenter = Rect.new(140, 140, 372, 372)
				shadowImg.SliceScale = spread / 96
				shadowImg.ImageColor3 = BlueSix.Theme.Shadow or Color3.new(0, 0, 0)
				shadowImg.ImageTransparency = BlueSix.Theme.ShadowTransparency or 0.30
				shadowImg.ZIndex = 0
				shadowImg.Parent = main
			end
		end)

		-- CanvasGroup body matching Base UI (Window.Body) so all 2D controls fade cleanly together
		local body = Instance.new("CanvasGroup")
		body.Name = "Body"
		body.Size = UDim2.fromScale(1, 1)
		body.BackgroundColor3 = BlueSix.Theme.Background
		body.BackgroundTransparency = getHudGlassAlpha()
		body.ClipsDescendants = true
		body.GroupTransparency = 0
		body.ZIndex = 1
		body.Parent = main
		local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 18); bc.Parent = body

		-- Subtle frosted-glass sheen matching Base UI
		local sheen = Instance.new("Frame")
		sheen.Name = "Sheen"
		sheen.Size = UDim2.fromScale(1, 1)
		sheen.BackgroundColor3 = BlueSix.Theme.Glow or Color3.new(1, 1, 1)
		sheen.BackgroundTransparency = 0.955
		sheen.ZIndex = 0
		sheen.Parent = body
		local sGrad = Instance.new("UIGradient")
		sGrad.Rotation = 120
		sGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0.8),
			NumberSequenceKeypoint.new(1, 1),
		})
		sGrad.Parent = sheen

		-- Dark morph blob matching Base UI (Window.Blob)
		local blob = Instance.new("Frame")
		blob.Name = "MorphBlob"
		blob.AnchorPoint = Vector2.new(0.5, 0.5)
		blob.Position = pos
		blob.Size = UDim2.fromOffset(0, 0)
		blob.BackgroundColor3 = BlueSix.Theme.Island or BlueSix.Theme.Background
		blob.BackgroundTransparency = 0
		blob.Visible = false
		blob.ZIndex = 60
		blob.Parent = gui
		local blobCorner = Instance.new("UICorner"); blobCorner.CornerRadius = UDim.new(0, 9); blobCorner.Parent = blob

		-- Header (draggable)
		local head = Instance.new("Frame")
		head.Name = "Header"
		head.Active = true
		head.Size = UDim2.new(1, 0, 0, 44)
		head.BackgroundTransparency = 1
		head.ZIndex = 2
		head.Parent = body
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = UDim2.new(0, 14, 0.5, 0)
		dot.Size = UDim2.fromOffset(6, 6)
		dot.BackgroundColor3 = BlueSix.Theme.Accent
		dot.BorderSizePixel = 0
		dot.ZIndex = 3
		dot.Parent = head
		local dc = Instance.new("UICorner"); dc.CornerRadius = UDim.new(1, 0); dc.Parent = dot

		local tLbl = Instance.new("TextLabel")
		tLbl.BackgroundTransparency = 1
		tLbl.Position = UDim2.fromOffset(26, 0)
		tLbl.Size = UDim2.new(1, -72, 1, 0)
		tLbl.Font = Enum.Font.GothamBold
		tLbl.TextSize = 14
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.TextColor3 = BlueSix.Theme.Text
		tLbl.Text = titleText
		tLbl.ZIndex = 3
		tLbl.Parent = head

		-- Base UI style crossed-bar close button
		local closeBtn = Instance.new("TextButton")
		closeBtn.Name = "CloseBtn"
		closeBtn.AutoButtonColor = false
		closeBtn.Text = ""
		closeBtn.BackgroundColor3 = BlueSix.Theme.Surface
		closeBtn.BackgroundTransparency = 0.925
		closeBtn.AnchorPoint = Vector2.new(1, 0.5)
		closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
		closeBtn.Size = UDim2.fromOffset(30, 30)
		closeBtn.ZIndex = 3
		closeBtn.Parent = head
		local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 9); cc.Parent = closeBtn
		local closeBars = {}
		for _, rot in ipairs({ 45, -45 }) do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = UDim2.fromOffset(12, 2)
			bar.Rotation = rot
			bar.BackgroundColor3 = BlueSix.Theme.SubText
			bar.BorderSizePixel = 0
			bar.ZIndex = 4
			bar.Parent = closeBtn
			local brc = Instance.new("UICorner"); brc.CornerRadius = UDim.new(1, 0); brc.Parent = bar
			table.insert(closeBars, bar)
		end
		attachDynamicFx(closeBtn, 0.925, 0.85, 0.90)
		closeBtn.Activated:Connect(function()
			BlueSix:PlaySFX("click", 0.95)
			if onClose then onClose() end
		end)

		local animSeq = 0
		local function setOpen(open, instant, extraFadeCb)
			animSeq += 1
			local mySeq = animSeq
			local targetGlass = getHudGlassAlpha()
			local targetShadow = BlueSix.Theme.ShadowTransparency or 0.30
			local islandCol = BlueSix.Theme.Island or BlueSix.Theme.Background
			if open then
				gui.Enabled = true
				body.BackgroundColor3 = BlueSix.Theme.Background
				body.BackgroundTransparency = targetGlass
				if instant then
					blob.Visible = false
					mScale.Scale = 1
					body.GroupTransparency = 0
					if shadowImg then shadowImg.ImageTransparency = targetShadow end
					if extraFadeCb then extraFadeCb(0, 0) end
					main.Visible = true
				else
					BlueSix:PlaySFX("open", 1.0, 0.85)
					main.Visible = false
					if extraFadeCb then extraFadeCb(1, 0) end
					blob.Position = main.Position
					blob.Size = UDim2.fromOffset(18, 18)
					blobCorner.CornerRadius = UDim.new(0, 9)
					blob.BackgroundColor3 = islandCol
					blob.BackgroundTransparency = 0
					blob.Visible = true
					task.spawn(function()
						-- Phase 1: pop dark orb
						uiTween(blob, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(54, 54) })
						uiTween(blobCorner, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CornerRadius = UDim.new(0, 27) })
						task.wait(0.14)
						if animSeq ~= mySeq then return end
						-- Phase 2: morph & expand into glass HUD
						uiTween(blob, TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
							Size = UDim2.fromOffset(w, h),
							BackgroundColor3 = BlueSix.Theme.Background,
							BackgroundTransparency = targetGlass,
						})
						uiTween(blobCorner, TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { CornerRadius = UDim.new(0, 18) })
						task.wait(0.17)
						if animSeq ~= mySeq then return end
						-- Phase 3: reveal CanvasGroup body + shadow + optional ViewportFrame
						body.GroupTransparency = 1
						mScale.Scale = 0.97
						if shadowImg then shadowImg.ImageTransparency = 1 end
						main.Visible = true
						uiTween(body, 0.24, { GroupTransparency = 0 })
						uiTween(mScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
						if shadowImg then uiTween(shadowImg, 0.26, { ImageTransparency = targetShadow }) end
						if extraFadeCb then extraFadeCb(0, 0.24) end
						task.wait(0.18)
						if animSeq ~= mySeq then return end
						-- Phase 4: fade out morph blob
						uiTween(blob, 0.16, { BackgroundTransparency = 1 })
						task.wait(0.16)
						if animSeq == mySeq then blob.Visible = false end
					end)
				end
			else
				if not gui.Enabled then return end
				if instant then
					blob.Visible = false
					main.Visible = false
					gui.Enabled = false
				else
					BlueSix:PlaySFX("close", 1.0, 0.85)
					blob.Position = main.Position
					blob.Size = UDim2.fromOffset(w, h)
					blobCorner.CornerRadius = UDim.new(0, 18)
					blob.BackgroundColor3 = BlueSix.Theme.Background
					blob.BackgroundTransparency = targetGlass
					blob.Visible = true
					uiTween(body, 0.16, { GroupTransparency = 1 })
					if shadowImg then uiTween(shadowImg, 0.16, { ImageTransparency = 1 }) end
					if extraFadeCb then extraFadeCb(1, 0.16) end
					task.spawn(function()
						-- Phase 1: collapse into dark orb
						uiTween(blob, TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut), {
							Size = UDim2.fromOffset(48, 48),
							BackgroundColor3 = islandCol,
							BackgroundTransparency = 0,
						})
						uiTween(blobCorner, TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut), { CornerRadius = UDim.new(0, 24) })
						task.wait(0.14)
						if animSeq ~= mySeq then return end
						main.Visible = false
						task.wait(0.12)
						if animSeq ~= mySeq then return end
						-- Phase 2: shrink orb away
						uiTween(blob, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
							Size = UDim2.fromOffset(0, 0),
							BackgroundTransparency = 1,
						})
						task.wait(0.16)
						if animSeq == mySeq then
							blob.Visible = false
							gui.Enabled = false
						end
					end)
				end
			end
		end

		if UserInputService and not (opts and opts.CustomDrag) then
			local drag, dStart, pStart
			head.InputBegan:Connect(function(i)
				if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
					drag, dStart, pStart = true, i.Position, main.Position
				end
			end)
			coreConnect(UserInputService.InputChanged, function(i)
				if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
					local d = i.Position - dStart
					main.Position = UDim2.new(pStart.X.Scale, pStart.X.Offset + d.X, pStart.Y.Scale, pStart.Y.Offset + d.Y)
				end
			end)
			coreConnect(UserInputService.InputEnded, function(i)
				if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
					drag = false
				end
			end)
		end

		BlueSix:OnThemeChanged(function()
			pcall(function()
				body.BackgroundColor3 = BlueSix.Theme.Background
				if gui.Enabled and main.Visible then body.BackgroundTransparency = getHudGlassAlpha() end
				sheen.BackgroundColor3 = BlueSix.Theme.Glow or Color3.new(1, 1, 1)
				if shadowImg then
					shadowImg.ImageColor3 = BlueSix.Theme.Shadow or Color3.new(0, 0, 0)
					if gui.Enabled and main.Visible then shadowImg.ImageTransparency = BlueSix.Theme.ShadowTransparency or 0.30 end
				end
				dot.BackgroundColor3 = BlueSix.Theme.Accent
				tLbl.TextColor3 = BlueSix.Theme.Text
				closeBtn.BackgroundColor3 = BlueSix.Theme.Surface
				for _, bar in ipairs(closeBars) do bar.BackgroundColor3 = BlueSix.Theme.SubText end
			end)
		end)

		return gui, body, setOpen, main, head, shadowImg, closeBtn
	end

	local function makePillButton(parent, text, pos, size, onClick)
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.Text = text
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 11
		b.TextColor3 = BlueSix.Theme.Text
		b.BackgroundColor3 = BlueSix.Theme.Surface
		b.BackgroundTransparency = 0.925
		b.Position = pos
		b.Size = size
		b.ZIndex = 3
		b.Parent = parent
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 9); c.Parent = b
		attachDynamicFx(b, 0.925, 0.85, 0.95)
		b.Activated:Connect(function()
			BlueSix:PlaySFX("click", 1.05, 0.75)
			if onClick then onClick(b) end
		end)
		BlueSix:OnThemeChanged(function()
			pcall(function()
				b.BackgroundColor3 = BlueSix.Theme.Surface
				b.TextColor3 = (b:GetAttribute("BSActive") == true) and BlueSix.Theme.Accent or BlueSix.Theme.Text
			end)
		end)
		return b
	end

	local function setPillActive(btn, active)
		if not btn then return end
		btn:SetAttribute("BSActive", active and true or false)
		uiTween(btn, 0.18, { BackgroundTransparency = active and 0.76 or 0.925 })
		btn.TextColor3 = active and BlueSix.Theme.Accent or BlueSix.Theme.Text
	end

	local function makeSearchBox(parent, placeholder, pos, size)
		local wrap = Instance.new("Frame")
		wrap.BackgroundColor3 = BlueSix.Theme.Surface
		wrap.BackgroundTransparency = 0.925
		wrap.Position = pos
		wrap.Size = size
		wrap.ZIndex = 3
		wrap.Parent = parent
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = wrap
		local tb = Instance.new("TextBox")
		tb.BackgroundTransparency = 1
		tb.Position = UDim2.fromOffset(10, 0)
		tb.Size = UDim2.new(1, -20, 1, 0)
		tb.Font = Enum.Font.Gotham
		tb.TextSize = 12
		tb.TextColor3 = BlueSix.Theme.Text
		tb.PlaceholderColor3 = BlueSix.Theme.SubText
		tb.PlaceholderText = placeholder
		tb.ClearTextOnFocus = false
		tb.Text = ""
		tb.TextXAlignment = Enum.TextXAlignment.Left
		tb.ZIndex = 4
		tb.Parent = wrap
		tb.Focused:Connect(function() uiTween(wrap, 0.18, { BackgroundTransparency = 0.85 }) end)
		tb.FocusLost:Connect(function() uiTween(wrap, 0.22, { BackgroundTransparency = 0.925 }) end)
		BlueSix:OnThemeChanged(function()
			pcall(function()
				wrap.BackgroundColor3 = BlueSix.Theme.Surface
				tb.TextColor3 = BlueSix.Theme.Text
				tb.PlaceholderColor3 = BlueSix.Theme.SubText
			end)
		end)
		return tb
	end

	local function makeCardGrid(parent, pos, size, cellW, cellH)
		local sc = Instance.new("ScrollingFrame")
		sc.Active = true
		sc.BackgroundTransparency = 1
		sc.BorderSizePixel = 0
		sc.Position = pos
		sc.Size = size
		sc.ScrollBarThickness = 3
		sc.ScrollBarImageColor3 = BlueSix.Theme.SubText
		sc.ScrollBarImageTransparency = 0.5
		sc.CanvasSize = UDim2.new()
		sc.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sc.ZIndex = 3
		sc.Parent = parent
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(cellW, cellH)
		gl.CellPadding = UDim2.fromOffset(6, 6)
		gl.SortOrder = Enum.SortOrder.LayoutOrder
		gl.Parent = sc
		local pd = Instance.new("UIPadding")
		pd.PaddingLeft = UDim.new(0, 2); pd.PaddingRight = UDim.new(0, 6); pd.PaddingBottom = UDim.new(0, 6)
		pd.Parent = sc
		return sc
	end

	-- === Emote Floating HUD ===
	local emoteItems, emoteSort, emoteQuery, emoteItemsQuery, emoteNewestId = {}, "Top", "", "", nil
	local emoteSeq = 0
	local emoteGui, emoteMain, setEmoteOpen = makeFloatingHUD("BlueSixEmoteHUD", "Emotes", 326, 404, UDim2.new(0.18, 0, 0.5, 0), function()
		if BlueSix.Options.HUD_Emote then BlueSix.Options.HUD_Emote:Set(false) end
	end)
	local emoteSearch = makeSearchBox(emoteMain, "Search emotes or paste ID...", UDim2.fromOffset(10, 46), UDim2.new(1, -20, 0, 30))
	local emoteStatus = Instance.new("TextLabel")
	emoteStatus.BackgroundTransparency = 1
	emoteStatus.Position = UDim2.fromOffset(12, 110)
	emoteStatus.Size = UDim2.new(1, -24, 0, 16)
	emoteStatus.Font = Enum.Font.Gotham
	emoteStatus.TextSize = 10
	emoteStatus.TextTruncate = Enum.TextTruncate.AtEnd
	emoteStatus.TextColor3 = BlueSix.Theme.SubText
	emoteStatus.TextXAlignment = Enum.TextXAlignment.Left
	emoteStatus.Text = "Ready"
	emoteStatus.ZIndex = 3
	emoteStatus.Parent = emoteMain
	emoteStatusRef = emoteStatus
	local emoteGrid = makeCardGrid(emoteMain, UDim2.fromOffset(10, 128), UDim2.new(1, -20, 1, -138), 92, 116)

	emoteRefreshGrid = function(errMsg)
		for _, ch in ipairs(emoteGrid:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		local q = string.lower(emoteQuery)
		local serverMatched = (q == string.lower(emoteItemsQuery))
		local shown = 0
		for i, item in ipairs(emoteItems) do
			if serverMatched or q == "" or string.find(string.lower(item.name), q, 1, true) or tostring(item.id) == q then
				shown += 1
				local isBundle = (emoteSort == "Anims") or (item.itemType == "Bundle")
				local active = isBundle and (activeAnimBundleId == item.id) or (activeEmoteId == item.id)
				local loading = isBundle and (pendingWear["B" .. item.id] == true) or (pendingEmoteId == item.id)
				local card = Instance.new("TextButton")
				card.AutoButtonColor = false
				card.Text = ""
				card.LayoutOrder = i
				card.BackgroundColor3 = BlueSix.Theme.Surface
				card.BackgroundTransparency = (active or loading) and 0.78 or 0.93
				card.ZIndex = 3
				card:SetAttribute("BSActive", active or loading)
				card.Parent = emoteGrid
				local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 11); cc.Parent = card
				attachDynamicFx(card, 0.93, 0.86, 0.95)
				local img = Instance.new("ImageLabel")
				img.BackgroundTransparency = 1
				img.Position = UDim2.fromOffset(10, 6)
				img.Size = UDim2.new(1, -20, 0, 64)
				img.ScaleType = Enum.ScaleType.Fit
				img.Image = (isBundle and "rbxthumb://type=BundleThumbnail&id=%d&w=150&h=150" or "rbxthumb://type=Asset&id=%d&w=150&h=150"):format(item.id)
				img.ZIndex = 4
				img.Parent = card
				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromOffset(4, 72)
				lbl.Size = UDim2.new(1, -8, 0, 26)
				lbl.Font = Enum.Font.GothamMedium
				lbl.TextSize = 10
				lbl.TextWrapped = true
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.TextColor3 = active and BlueSix.Theme.Accent or BlueSix.Theme.Text
				lbl.Text = item.name
				lbl.ZIndex = 4
				lbl.Parent = card
				local tag = Instance.new("TextLabel")
				tag.BackgroundTransparency = 1
				tag.Position = UDim2.fromOffset(4, 98)
				tag.Size = UDim2.new(1, -8, 0, 14)
				tag.Font = Enum.Font.GothamBold
				tag.TextSize = 9
				tag.TextColor3 = loading and Color3.fromRGB(251, 191, 36) or (active and Color3.fromRGB(52, 211, 153) or BlueSix.Theme.SubText)
				tag.Text = loading and "LOADING..." or (active and (isBundle and "ACTIVE" or "PLAYING") or (isBundle and "ANIM PACK" or "PLAY"))
				tag.ZIndex = 4
				tag.Parent = card
				card.Activated:Connect(function()
					if isBundle then
						wearBundle(item.id, item.name, "Anim", true)
					else
						playEmote(item.id, item.name)
					end
				end)
			end
		end
		if errMsg then
			emoteStatus.Text = "Error: " .. tostring(errMsg)
		elseif not pendingEmoteId then
			emoteStatus.Text = ("%d %s  •  %s  •  Realtime"):format(shown, emoteSort == "Anims" and "bundles" or "emotes", emoteSort)
		end
	end

	local emoteSortBtns = {}
	local function updateEmotePills()
		for k, b in pairs(emoteSortBtns) do setPillActive(b, k == emoteSort) end
	end

	local function fetchEmotes(notifyNew)
		emoteSeq += 1
		local mySeq = emoteSeq
		local reqQuery = emoteQuery
		local reqSort = emoteSort
		local reqCat = (reqSort == "Anims") and "Anims" or "Emote"
		emoteStatus.Text = (reqSort == "Anims") and "Loading animation bundles..." or "Loading emotes..."
		task.spawn(function()
			local list, err = searchRobloxCatalog(reqQuery, reqCat, reqSort)
			if mySeq ~= emoteSeq then return end
			if #list > 0 or not err then
				if notifyNew and reqSort == "New" and #list > 0 and emoteNewestId and list[1].id ~= emoteNewestId then
					BlueSix:Notify({ Title = "New Emote", Content = list[1].name, Duration = 3.5 })
				end
				if reqSort == "New" and #list > 0 then emoteNewestId = list[1].id end
				emoteItems = list
				emoteItemsQuery = reqQuery
			elseif err then
				logActivity("Emote catalog: " .. tostring(err), "error")
			end
			emoteRefreshGrid(err)
		end)
	end

	emoteSortBtns.Top = makePillButton(emoteMain, "Top", UDim2.fromOffset(10, 82), UDim2.fromOffset(54, 24), function()
		emoteSort = "Top"; updateEmotePills(); fetchEmotes(false)
	end)
	emoteSortBtns.New = makePillButton(emoteMain, "New", UDim2.fromOffset(68, 82), UDim2.fromOffset(54, 24), function()
		emoteSort = "New"; updateEmotePills(); fetchEmotes(false)
	end)
	emoteSortBtns.Anims = makePillButton(emoteMain, "Anims", UDim2.fromOffset(126, 82), UDim2.fromOffset(62, 24), function()
		emoteSort = "Anims"; updateEmotePills(); fetchEmotes(false)
	end)
	updateEmotePills()
	makePillButton(emoteMain, "Refresh", UDim2.fromOffset(192, 82), UDim2.fromOffset(66, 24), function() fetchEmotes(false) end)
	makePillButton(emoteMain, "Stop",    UDim2.fromOffset(262, 82), UDim2.fromOffset(54, 24), function()
		stopEmote()
		if activeAnimBundleId then removeBundleById(activeAnimBundleId) end
	end)
	emoteSearch.FocusLost:Connect(function()
		local txt = emoteSearch.Text
		local bId = txt:match("bundles/(%d+)")
		if bId then
			wearBundle(bId, "Anim Bundle " .. bId, "Anim", false)
			return
		end
		local onlyDigits = txt:match("^%s*(%d+)%s*$")
		if onlyDigits and #onlyDigits >= 5 then
			if emoteSort == "Anims" then
				wearBundle(onlyDigits, "Anim Bundle " .. onlyDigits, "Anim", false)
			else
				playEmote(onlyDigits, "Emote " .. onlyDigits)
			end
			return
		end
		if txt == emoteQuery and #emoteItems > 0 then return end
		emoteQuery = txt
		emoteRefreshGrid()
		fetchEmotes(false)
	end)

	-- === Marketplace Floating HUD ===
	local marketItems, marketCat, marketSort, marketQuery, marketItemsQuery, marketNewestId = {}, "All", "Top", "", "", nil
	local marketSeq = 0
	local marketGui, marketMain, setMarketOpen = makeFloatingHUD("BlueSixMarketHUD", "Marketplace (Free Client)", 476, 434, UDim2.new(0.76, 0, 0.5, 0), function()
		if BlueSix.Options.HUD_Marketplace then BlueSix.Options.HUD_Marketplace:Set(false) end
	end)
	local marketSearch = makeSearchBox(marketMain, "Search or paste Asset/Bundle ID...", UDim2.fromOffset(10, 46), UDim2.new(1, -86, 0, 30))
	makePillButton(marketMain, "Wear ID", UDim2.new(1, -70, 0, 46), UDim2.fromOffset(60, 30), function()
		local txt = marketSearch.Text
		local bId = txt:match("bundles/(%d+)")
		if bId then
			wearBundle(bId, "Bundle " .. bId, nil, false)
			return
		end
		local id = txt:match("catalog/(%d+)") or txt:match("^%s*(%d+)%s*$")
		if id then
			wearAsset(id, "Item " .. id, false)
		elseif txt ~= "" then
			marketQuery = txt
			marketRefreshGrid()
			fetchMarket(false)
		else
			BlueSix:Notify({ Title = "Marketplace", Content = "Enter an Asset/Bundle ID or URL", Duration = 2, Sound = "error" })
		end
	end)
	local catBar = Instance.new("Frame")
	catBar.BackgroundTransparency = 1
	catBar.Position = UDim2.fromOffset(10, 82)
	catBar.Size = UDim2.new(1, -20, 0, 24)
	catBar.ZIndex = 3
	catBar.Parent = marketMain
	local catLayout = Instance.new("UIListLayout")
	catLayout.FillDirection = Enum.FillDirection.Horizontal
	catLayout.Padding = UDim.new(0, 4)
	catLayout.Parent = catBar

	local marketStatus = Instance.new("TextLabel")
	marketStatus.BackgroundTransparency = 1
	marketStatus.Position = UDim2.fromOffset(12, 110)
	marketStatus.Size = UDim2.new(1, -24, 0, 16)
	marketStatus.Font = Enum.Font.Gotham
	marketStatus.TextSize = 10
	marketStatus.TextTruncate = Enum.TextTruncate.AtEnd
	marketStatus.TextColor3 = BlueSix.Theme.SubText
	marketStatus.TextXAlignment = Enum.TextXAlignment.Left
	marketStatus.Text = "Ready"
	marketStatus.ZIndex = 3
	marketStatus.Parent = marketMain
	marketStatusRef = marketStatus
	local marketGrid = makeCardGrid(marketMain, UDim2.fromOffset(10, 128), UDim2.new(1, -20, 1, -168), 106, 118)

	marketRefreshGrid = function(errMsg)
		for _, ch in ipairs(marketGrid:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		local q = string.lower(marketQuery)
		local serverMatched = (q == string.lower(marketItemsQuery))
		local shown = 0
		for i, item in ipairs(marketItems) do
			if serverMatched or q == "" or string.find(string.lower(item.name), q, 1, true) or tostring(item.id) == q then
				shown += 1
				local isBundle = (marketCat == "Bodies") or (item.itemType == "Bundle")
				local worn = isBundle and (wornBundles[item.id] ~= nil) or (wornAssets[item.id] ~= nil)
				local loading = isBundle and (pendingWear["B" .. item.id] == true) or (pendingWear[item.id] == true)
				local card = Instance.new("TextButton")
				card.AutoButtonColor = false
				card.Text = ""
				card.LayoutOrder = i
				card.BackgroundColor3 = BlueSix.Theme.Surface
				card.BackgroundTransparency = (worn or loading) and 0.78 or 0.93
				card.ZIndex = 3
				card:SetAttribute("BSActive", worn or loading)
				card.Parent = marketGrid
				local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 11); cc.Parent = card
				attachDynamicFx(card, 0.93, 0.86, 0.95)
				local img = Instance.new("ImageLabel")
				img.BackgroundTransparency = 1
				img.Position = UDim2.fromOffset(10, 6)
				img.Size = UDim2.new(1, -20, 0, 66)
				img.ScaleType = Enum.ScaleType.Fit
				img.Image = (isBundle and "rbxthumb://type=BundleThumbnail&id=%d&w=150&h=150" or "rbxthumb://type=Asset&id=%d&w=150&h=150"):format(item.id)
				img.ZIndex = 4
				img.Parent = card
				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromOffset(4, 74)
				lbl.Size = UDim2.new(1, -8, 0, 26)
				lbl.Font = Enum.Font.GothamMedium
				lbl.TextSize = 10
				lbl.TextWrapped = true
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.TextColor3 = worn and BlueSix.Theme.Accent or BlueSix.Theme.Text
				lbl.Text = item.name
				lbl.ZIndex = 4
				lbl.Parent = card
				local tag = Instance.new("TextLabel")
				tag.BackgroundTransparency = 1
				tag.Position = UDim2.fromOffset(4, 100)
				tag.Size = UDim2.new(1, -8, 0, 14)
				tag.Font = Enum.Font.GothamBold
				tag.TextSize = 9
				tag.TextColor3 = loading and Color3.fromRGB(251, 191, 36) or (worn and Color3.fromRGB(52, 211, 153) or BlueSix.Theme.SubText)
				tag.Text = loading and "LOADING..." or (worn and "WORN" or (isBundle and "FULL BODY" or "FREE CLIENT"))
				tag.ZIndex = 4
				tag.Parent = card
				card.Activated:Connect(function()
					if isBundle then
						wearBundle(item.id, item.name, "Body", true)
					else
						wearAsset(item.id, item.name, true)
					end
				end)
			end
		end
		if errMsg then
			marketStatus.Text = "Error: " .. tostring(errMsg)
		else
			local anyPending = false
			for _ in pairs(pendingWear) do anyPending = true break end
			if not anyPending then
				marketStatus.Text = ("%d items  •  %s  •  Realtime"):format(shown, marketCat == "All" and marketSort or marketCat)
			end
		end
	end

	local marketCatBtns = {}
	local function updateMarketPills()
		for k, b in pairs(marketCatBtns) do setPillActive(b, k == marketCat) end
	end

	fetchMarket = function(notifyNew)
		marketSeq += 1
		local mySeq = marketSeq
		local reqQuery = marketQuery
		local reqCat = (marketCat == "All" or marketCat == "New") and "All" or marketCat
		local reqSort = (marketCat == "New") and "New" or marketSort
		marketStatus.Text = "Loading catalog..."
		task.spawn(function()
			local list, err = searchRobloxCatalog(reqQuery, reqCat, reqSort)
			if mySeq ~= marketSeq then return end
			if #list > 0 or not err then
				if notifyNew and reqSort == "New" and #list > 0 and marketNewestId and list[1].id ~= marketNewestId then
					BlueSix:Notify({ Title = "New Catalog Item", Content = list[1].name, Duration = 3.5 })
				end
				if reqSort == "New" and #list > 0 then marketNewestId = list[1].id end
				marketItems = list
				marketItemsQuery = reqQuery
			elseif err then
				logActivity("Marketplace catalog: " .. tostring(err), "error")
			end
			marketRefreshGrid(err)
		end)
	end

	for _, cName in ipairs({ "All", "New", "Hat", "Hair", "Face", "Back", "Shirt", "Pants", "Bodies" }) do
		local bw = (cName == "Bodies") and 54 or 46
		marketCatBtns[cName] = makePillButton(catBar, cName, UDim2.new(), UDim2.fromOffset(bw, 24), function()
			marketCat = cName
			updateMarketPills()
			fetchMarket(false)
		end)
	end
	updateMarketPills()
	makePillButton(marketMain, "Refresh", UDim2.fromOffset(10, 398), UDim2.fromOffset(92, 26), function() fetchMarket(false) end)
	makePillButton(marketMain, "Reset Avatar", UDim2.fromOffset(108, 398), UDim2.fromOffset(104, 26), function() resetAvatar(false) end)
	makePillButton(marketMain, "3D Wearing", UDim2.fromOffset(218, 398), UDim2.fromOffset(124, 26), function()
		if BlueSix.Options.HUD_Wearing then BlueSix.Options.HUD_Wearing:Set(true) end
		if CoreCleanup.SetWearingHud then CoreCleanup.SetWearingHud(true) end
	end)
	makePillButton(marketMain, "Emotes", UDim2.fromOffset(348, 398), UDim2.fromOffset(118, 26), function()
		if BlueSix.Options.HUD_Emote then BlueSix.Options.HUD_Emote:Set(true) end
		if CoreCleanup.SetEmoteHud then CoreCleanup.SetEmoteHud(true) end
	end)
	marketSearch.FocusLost:Connect(function()
		local txt = marketSearch.Text
		local bId = txt:match("bundles/(%d+)")
		if bId then
			wearBundle(bId, "Bundle " .. bId, nil, false)
			return
		end
		local onlyDigits = txt:match("^%s*(%d+)%s*$") or txt:match("catalog/(%d+)")
		if onlyDigits then
			wearAsset(onlyDigits, "Item " .. onlyDigits, false)
			return
		end
		if txt == marketQuery and #marketItems > 0 then return end
		marketQuery = txt
		marketRefreshGrid()
		fetchMarket(false)
	end)

	-- === 3D Avatar & Currently Wearing HUD (Catalog Avatar Creator style) ===
	local wearGui, wearMain, setWearOpen, wearOuter = makeFloatingHUD("BlueSixWearingHUD", "Wearing & 3D Preview", 564, 424, UDim2.new(0.50, 0, 0.52, 0), function()
		if BlueSix.Options.HUD_Wearing then BlueSix.Options.HUD_Wearing:Set(false) end
	end)

	-- Left: Interactive 3D ViewportFrame preview (sibling on wearOuter so CanvasGroup never clips 3D render)
	local vpCard = Instance.new("Frame")
	vpCard.BackgroundColor3 = BlueSix.Theme.Surface
	vpCard.BackgroundTransparency = 0.94
	vpCard.Position = UDim2.fromOffset(12, 46)
	vpCard.Size = UDim2.fromOffset(244, 330)
	vpCard.ZIndex = 3
	vpCard.Parent = wearMain
	local vpc = Instance.new("UICorner"); vpc.CornerRadius = UDim.new(0, 14); vpc.Parent = vpCard

	local vpFrame = Instance.new("ViewportFrame")
	vpFrame.Active = true
	vpFrame.BackgroundTransparency = 1
	vpFrame.Position = UDim2.fromOffset(12, 46)
	vpFrame.Size = UDim2.fromOffset(244, 330)
	vpFrame.Ambient = Color3.fromRGB(205, 210, 225)
	vpFrame.LightColor = Color3.fromRGB(255, 255, 255)
	vpFrame.LightDirection = Vector3.new(-1, -1, -1)
	vpFrame.ZIndex = 4
	vpFrame.Parent = wearOuter
	local vpCorner = Instance.new("UICorner"); vpCorner.CornerRadius = UDim.new(0, 14); vpCorner.Parent = vpFrame

	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 34
	vpCam.Parent = vpFrame
	vpFrame.CurrentCamera = vpCam

	local vpWorld = nil
	pcall(function()
		vpWorld = Instance.new("WorldModel")
		vpWorld.Parent = vpFrame
	end)
	local vpHint = Instance.new("TextLabel")
	vpHint.BackgroundTransparency = 1
	vpHint.Position = UDim2.new(0, 8, 1, -20)
	vpHint.Size = UDim2.new(1, -16, 0, 16)
	vpHint.Font = Enum.Font.Gotham
	vpHint.TextSize = 10
	vpHint.TextColor3 = BlueSix.Theme.SubText
	vpHint.Text = "Drag to rotate  •  Scroll to zoom"
	vpHint.ZIndex = 5
	vpHint.Parent = vpCard

	local vpModel = nil
	local vpCenter = Vector3.new(0, 2.5, 0)
	local vpYaw = math.pi
	local vpPitch = 0.08
	local vpDist = 7.4
	local vpAutoSpin = true
	local vpDragging = false
	local vpLastPos = Vector2.zero

	local function updateVpCamera()
		pcall(function()
			local offset = Vector3.new(
				math.sin(vpYaw) * math.cos(vpPitch) * vpDist,
				math.sin(vpPitch) * vpDist,
				math.cos(vpYaw) * math.cos(vpPitch) * vpDist
			)
			vpCam.CFrame = CFrame.lookAt(vpCenter + offset, vpCenter)
		end)
	end

	refreshAvatarPreview = function()
		local container = vpWorld or vpFrame
		if vpModel then pcall(function() vpModel:Destroy() end); vpModel = nil end
		local char = getCharParts(LocalPlayer)
		if not char then return end
		pcall(function()
			local prevArch = char.Archivable
			char.Archivable = true
			local clone = char:Clone()
			char.Archivable = prevArch
			if not clone then return end
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") or d:IsA("Sound") or d:IsA("ForceField") or d:IsA("Highlight") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.Anchored = true
				elseif d:IsA("Humanoid") then
					pcall(function() d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
					pcall(function() d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff end)
				end
			end
			clone.Parent = container
			vpModel = clone
			local hrp = clone:FindFirstChild("HumanoidRootPart") or clone:FindFirstChild("UpperTorso") or clone:FindFirstChild("Torso") or clone.PrimaryPart
			if hrp then
				vpCenter = hrp.Position + Vector3.new(0, 0.3, 0)
			else
				local okBB, cf = pcall(function() return clone:GetBoundingBox() end)
				if okBB and cf then vpCenter = cf.Position end
			end
			updateVpCamera()
		end)
	end

	local previewQueued = false
	schedulePreviewRefresh = function()
		if not wearGui.Enabled or previewQueued then return end
		previewQueued = true
		task.delay(0.12, function()
			previewQueued = false
			if wearGui.Enabled then refreshAvatarPreview() end
		end)
	end

	vpFrame.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			vpDragging = true
			vpAutoSpin = false
			vpLastPos = i.Position
		end
	end)
	if UserInputService then
		coreConnect(UserInputService.InputChanged, function(i)
			if vpDragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
				local d = i.Position - vpLastPos
				vpLastPos = i.Position
				vpYaw -= d.X * 0.011
				vpPitch = math.clamp(vpPitch + d.Y * 0.008, -0.55, 0.65)
				updateVpCamera()
			elseif wearGui.Enabled and i.UserInputType == Enum.UserInputType.MouseWheel then
				-- Zoom only when pointer is over ViewportFrame
				local m, ap, as = getMouseScreenPos(), vpFrame.AbsolutePosition, vpFrame.AbsoluteSize
				if m.X >= ap.X and m.X <= ap.X + as.X and m.Y >= ap.Y and m.Y <= ap.Y + as.Y then
					vpDist = math.clamp(vpDist - i.Position.Z * 0.65, 3.8, 13.0)
					updateVpCamera()
				end
			end
		end)
		coreConnect(UserInputService.InputEnded, function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				vpDragging = false
			end
		end)
	end

	local spinBtn
	spinBtn = makePillButton(wearMain, "Spin: ON", UDim2.fromOffset(12, 384), UDim2.fromOffset(78, 28), function()
		vpAutoSpin = not vpAutoSpin
		spinBtn.Text = vpAutoSpin and "Spin: ON" or "Spin: OFF"
		setPillActive(spinBtn, vpAutoSpin)
	end)
	setPillActive(spinBtn, true)
	makePillButton(wearMain, "Reset Cam", UDim2.fromOffset(95, 384), UDim2.fromOffset(78, 28), function()
		vpYaw, vpPitch, vpDist = math.pi, 0.08, 7.4
		updateVpCamera()
	end)
	makePillButton(wearMain, "Refresh 3D", UDim2.fromOffset(178, 384), UDim2.fromOffset(78, 28), function()
		refreshAvatarPreview()
	end)

	-- Right: Tabbed Wearing / Outfits panel
	local rightMode = "Wearing"
	local wearTabBtn, outfitTabBtn
	local outfitPanel, outfitList, outfitNameBox, refreshOutfitList

	local wearTitle = Instance.new("TextLabel")
	wearTitle.BackgroundTransparency = 1
	wearTitle.Position = UDim2.fromOffset(428, 46)
	wearTitle.Size = UDim2.new(1, -440, 0, 24)
	wearTitle.Font = Enum.Font.GothamMedium
	wearTitle.TextSize = 11
	wearTitle.TextXAlignment = Enum.TextXAlignment.Right
	wearTitle.TextColor3 = BlueSix.Theme.SubText
	wearTitle.Text = "0 items"
	wearTitle.ZIndex = 3
	wearTitle.Parent = wearMain

	local wearList = Instance.new("ScrollingFrame")
	wearList.Active = true
	wearList.BackgroundColor3 = BlueSix.Theme.Surface
	wearList.BackgroundTransparency = 0.955
	wearList.BorderSizePixel = 0
	wearList.Position = UDim2.fromOffset(266, 76)
	wearList.Size = UDim2.new(1, -278, 0, 300)
	wearList.ScrollBarThickness = 3
	wearList.ScrollBarImageColor3 = BlueSix.Theme.SubText
	wearList.ScrollBarImageTransparency = 0.5
	wearList.CanvasSize = UDim2.new()
	wearList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	wearList.ZIndex = 3
	wearList.Parent = wearMain
	local wlc = Instance.new("UICorner"); wlc.CornerRadius = UDim.new(0, 12); wlc.Parent = wearList
	local wll = Instance.new("UIListLayout")
	wll.SortOrder = Enum.SortOrder.LayoutOrder
	wll.Padding = UDim.new(0, 6)
	wll.Parent = wearList
	local wlp = Instance.new("UIPadding")
	wlp.PaddingTop = UDim.new(0, 6); wlp.PaddingBottom = UDim.new(0, 6)
	wlp.PaddingLeft = UDim.new(0, 6); wlp.PaddingRight = UDim.new(0, 8)
	wlp.Parent = wearList

	outfitPanel = Instance.new("Frame")
	outfitPanel.BackgroundTransparency = 1
	outfitPanel.Position = UDim2.fromOffset(266, 76)
	outfitPanel.Size = UDim2.new(1, -278, 0, 300)
	outfitPanel.Visible = false
	outfitPanel.ZIndex = 3
	outfitPanel.Parent = wearMain

	outfitNameBox = makeSearchBox(outfitPanel, "Outfit name...", UDim2.fromOffset(0, 0), UDim2.new(1, -68, 0, 30))
	outfitNameBox.Text = "outfit_1"
	makePillButton(outfitPanel, "Save", UDim2.new(1, -62, 0, 0), UDim2.fromOffset(62, 30), function()
		local nm = (outfitNameBox.Text ~= "" and outfitNameBox.Text or "outfit_1")
		local list = {}
		for _, rec in pairs(wornBundles) do
			table.insert(list, { id = rec.id, name = rec.name, kind = "Bundle", bKind = rec.kind })
		end
		for _, rec in pairs(wornAssets) do
			table.insert(list, { id = rec.id, name = rec.name, kind = "Asset" })
		end
		if #list == 0 then
			BlueSix:Notify({ Title = "Outfit", Content = "Equip at least 1 item first", Duration = 2.5, Sound = "error" })
			return
		end
		savedOutfits[nm] = list
		persistOutfits()
		refreshOutfitList()
		BlueSix:Notify({ Title = "Outfit saved", Content = nm .. (" (%d items)"):format(#list), Duration = 2.5 })
	end)

	outfitList = Instance.new("ScrollingFrame")
	outfitList.Active = true
	outfitList.BackgroundColor3 = BlueSix.Theme.Surface
	outfitList.BackgroundTransparency = 0.955
	outfitList.BorderSizePixel = 0
	outfitList.Position = UDim2.fromOffset(0, 36)
	outfitList.Size = UDim2.new(1, 0, 1, -36)
	outfitList.ScrollBarThickness = 3
	outfitList.ScrollBarImageColor3 = BlueSix.Theme.SubText
	outfitList.ScrollBarImageTransparency = 0.5
	outfitList.CanvasSize = UDim2.new()
	outfitList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	outfitList.ZIndex = 3
	outfitList.Parent = outfitPanel
	local olc = Instance.new("UICorner"); olc.CornerRadius = UDim.new(0, 12); olc.Parent = outfitList
	local oll = Instance.new("UIListLayout")
	oll.SortOrder = Enum.SortOrder.LayoutOrder
	oll.Padding = UDim.new(0, 6)
	oll.Parent = outfitList
	local olp = Instance.new("UIPadding")
	olp.PaddingTop = UDim.new(0, 6); olp.PaddingBottom = UDim.new(0, 6)
	olp.PaddingLeft = UDim.new(0, 6); olp.PaddingRight = UDim.new(0, 8)
	olp.Parent = outfitList

	refreshOutfitList = function()
		for _, ch in ipairs(outfitList:GetChildren()) do
			if ch:IsA("Frame") or ch:IsA("TextLabel") then ch:Destroy() end
		end
		local names = outfitNames()
		for idx, nm in ipairs(names) do
			local items = savedOutfits[nm] or {}
			local row = Instance.new("Frame")
			row.BackgroundColor3 = BlueSix.Theme.Surface
			row.BackgroundTransparency = 0.925
			row.Size = UDim2.new(1, 0, 0, 44)
			row.LayoutOrder = idx
			row.ZIndex = 4
			row.Parent = outfitList
			local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 10); rc.Parent = row
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Position = UDim2.fromOffset(10, 5)
			t.Size = UDim2.new(1, -112, 0, 18)
			t.Font = Enum.Font.GothamMedium
			t.TextSize = 11
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextTruncate = Enum.TextTruncate.AtEnd
			t.TextColor3 = BlueSix.Theme.Text
			t.Text = nm
			t.ZIndex = 5
			t.Parent = row
			local sub = Instance.new("TextLabel")
			sub.BackgroundTransparency = 1
			sub.Position = UDim2.fromOffset(10, 23)
			sub.Size = UDim2.new(1, -112, 0, 14)
			sub.Font = Enum.Font.Gotham
			sub.TextSize = 9
			sub.TextXAlignment = Enum.TextXAlignment.Left
			sub.TextColor3 = BlueSix.Theme.SubText
			sub.Text = ("%d saved items"):format(#items)
			sub.ZIndex = 5
			sub.Parent = row
			makePillButton(row, "Load", UDim2.new(1, -98, 0.5, -12), UDim2.fromOffset(48, 24), function()
				local list = savedOutfits[nm]
				if not list then return end
				resetAvatar(true)
				task.spawn(function()
					local okCount = 0
					for _, rec in ipairs(list) do
						if rec.kind == "Bundle" then
							if wearBundleSync(rec.id, rec.name, rec.bKind) then okCount += 1 end
						else
							if wearAssetSync(rec.id, rec.name, false) then okCount += 1 end
						end
					end
					BlueSix:Notify({ Title = "Outfit loaded", Content = ("%s (%d/%d)"):format(nm, okCount, #list), Duration = 2.5 })
				end)
			end)
			local delBtn = makePillButton(row, "Del", UDim2.new(1, -46, 0.5, -12), UDim2.fromOffset(40, 24), function()
				savedOutfits[nm] = nil
				persistOutfits()
				refreshOutfitList()
				BlueSix:Notify({ Title = "Outfit deleted", Content = nm, Duration = 2 })
			end)
			delBtn.TextColor3 = Color3.fromRGB(248, 113, 113)
		end
		if #names == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency = 1
			empty.Size = UDim2.new(1, 0, 0, 48)
			empty.Font = Enum.Font.Gotham
			empty.TextSize = 11
			empty.TextColor3 = BlueSix.Theme.SubText
			empty.Text = "No saved outfits yet"
			empty.ZIndex = 4
			empty.Parent = outfitList
		end
		if rightMode == "Outfits" then
			wearTitle.Text = ("%d saved"):format(#names)
		end
	end

	local function setRightMode(mode)
		rightMode = mode
		wearList.Visible = (mode == "Wearing")
		outfitPanel.Visible = (mode == "Outfits")
		setPillActive(wearTabBtn, mode == "Wearing")
		setPillActive(outfitTabBtn, mode == "Outfits")
		if mode == "Outfits" then refreshOutfitList() else wearingRefresh() end
	end

	wearTabBtn = makePillButton(wearMain, "Wearing", UDim2.fromOffset(266, 46), UDim2.fromOffset(76, 24), function() setRightMode("Wearing") end)
	outfitTabBtn = makePillButton(wearMain, "Outfits", UDim2.fromOffset(346, 46), UDim2.fromOffset(74, 24), function() setRightMode("Outfits") end)
	setPillActive(wearTabBtn, true)

	local function makeWornRow(order, labelText, tagText, thumbUrl, isClient, onRemove)
		local row = Instance.new("Frame")
		row.BackgroundColor3 = BlueSix.Theme.Surface
		row.BackgroundTransparency = 0.925
		row.Size = UDim2.new(1, 0, 0, 46)
		row.LayoutOrder = order
		row.ZIndex = 4
		row.Parent = wearList
		local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 10); rc.Parent = row
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Position = UDim2.fromOffset(6, 5)
		img.Size = UDim2.fromOffset(36, 36)
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = thumbUrl or ""
		img.ZIndex = 5
		img.Parent = row
		local nm = Instance.new("TextLabel")
		nm.BackgroundTransparency = 1
		nm.Position = UDim2.fromOffset(48, 6)
		nm.Size = UDim2.new(1, -124, 0, 18)
		nm.Font = Enum.Font.GothamMedium
		nm.TextSize = 11
		nm.TextXAlignment = Enum.TextXAlignment.Left
		nm.TextTruncate = Enum.TextTruncate.AtEnd
		nm.TextColor3 = BlueSix.Theme.Text
		nm.Text = labelText
		nm.ZIndex = 5
		nm.Parent = row
		local tg = Instance.new("TextLabel")
		tg.BackgroundTransparency = 1
		tg.Position = UDim2.fromOffset(48, 24)
		tg.Size = UDim2.new(1, -124, 0, 14)
		tg.Font = Enum.Font.GothamBold
		tg.TextSize = 9
		tg.TextXAlignment = Enum.TextXAlignment.Left
		tg.TextColor3 = isClient and Color3.fromRGB(52, 211, 153) or BlueSix.Theme.SubText
		tg.Text = tagText
		tg.ZIndex = 5
		tg.Parent = row
		local rem = makePillButton(row, "Remove", UDim2.new(1, -68, 0.5, -13), UDim2.fromOffset(62, 26), function()
			if onRemove then onRemove() end
		end)
		rem.TextColor3 = Color3.fromRGB(248, 113, 113)
	end

	wearingRefresh = function()
		for _, ch in ipairs(wearList:GetChildren()) do
			if ch:IsA("Frame") or ch:IsA("TextLabel") then ch:Destroy() end
		end
		local count = 0
		-- 0) BlueSix Full Body / Animation Bundles
		for id, rec in pairs(wornBundles) do
			count += 1
			local tag = (rec.kind == "Anim") and ("ANIM BUNDLE  •  #%d"):format(id) or ("BODY BUNDLE  •  #%d"):format(id)
			makeWornRow(count, rec.name, tag,
				("rbxthumb://type=BundleThumbnail&id=%d&w=150&h=150"):format(id), true, function()
					removeBundleById(id)
					BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
					logActivity(("Removed bundle #%d"):format(id), "info")
				end)
		end
		-- 1) BlueSix client-equipped items
		for id, rec in pairs(wornAssets) do
			count += 1
			makeWornRow(count, rec.name, ("CLIENT  •  #%d"):format(id),
				("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(id), true, function()
					removeWornById(id)
					BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
					logActivity(("Removed item #%d"):format(id), "info")
				end)
		end
		-- 2) Original character classic clothing & accessories (allows removing/hiding them client-side)
		local char = getCharParts(LocalPlayer)
		if char then
			local classicIcon = BlueSix:GetIcon("avatar") or ""
			for _, ch in ipairs(char:GetChildren()) do
				if ch:GetAttribute("BlueSixAssetId") == nil then
					if ch:IsA("Shirt") then
						count += 1
						local ref = ch
						makeWornRow(count, "Classic Shirt", "ORIGINAL CLOTHING", classicIcon, false, function()
							removeOrigItem(ref, "Classic Shirt")
						end)
					elseif ch:IsA("Pants") then
						count += 1
						local ref = ch
						makeWornRow(count, "Classic Pants", "ORIGINAL CLOTHING", classicIcon, false, function()
							removeOrigItem(ref, "Classic Pants")
						end)
					elseif ch:IsA("ShirtGraphic") then
						count += 1
						local ref = ch
						makeWornRow(count, "Classic T-Shirt", "ORIGINAL CLOTHING", classicIcon, false, function()
							removeOrigItem(ref, "Classic T-Shirt")
						end)
					elseif ch:IsA("Accessory") or ch:IsA("Hat") or ch:IsA("Accoutrement") then
						count += 1
						local accRef = ch
						makeWornRow(count, tostring(accRef.Name), "ORIGINAL ACCESSORY", classicIcon, false, function()
							removeOrigItem(accRef, accRef.Name)
						end)
					end
				end
			end
		end
		if rightMode == "Wearing" then
			wearTitle.Text = ("%d items"):format(count)
		end
		if count == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency = 1
			empty.Size = UDim2.new(1, 0, 0, 48)
			empty.Font = Enum.Font.Gotham
			empty.TextSize = 11
			empty.TextColor3 = BlueSix.Theme.SubText
			empty.Text = "No removable items worn"
			empty.ZIndex = 4
			empty.Parent = wearList
		end
	end

	makePillButton(wearMain, "Reset Avatar", UDim2.fromOffset(266, 384), UDim2.fromOffset(94, 28), function() resetAvatar(false) end)
	makePillButton(wearMain, "Market", UDim2.fromOffset(366, 384), UDim2.fromOffset(90, 28), function()
		if BlueSix.Options.HUD_Marketplace then BlueSix.Options.HUD_Marketplace:Set(true) end
		if CoreCleanup.SetMarketHud then CoreCleanup.SetMarketHud(true) end
	end)
	makePillButton(wearMain, "Emotes", UDim2.fromOffset(462, 384), UDim2.fromOffset(90, 28), function()
		if BlueSix.Options.HUD_Emote then BlueSix.Options.HUD_Emote:Set(true) end
		if CoreCleanup.SetEmoteHud then CoreCleanup.SetEmoteHud(true) end
	end)

	BlueSix:OnThemeChanged(function()
		pcall(function()
			vpCard.BackgroundColor3 = BlueSix.Theme.Surface
			vpHint.TextColor3 = BlueSix.Theme.SubText
			wearTitle.TextColor3 = BlueSix.Theme.SubText
			wearList.BackgroundColor3 = BlueSix.Theme.Surface
			outfitList.BackgroundColor3 = BlueSix.Theme.Surface
		end)
	end)

	CoreCleanup.SetEmoteHud = function(on)
		setEmoteOpen(on and true or false)
		if on and #emoteItems == 0 then fetchEmotes(false) end
	end
	CoreCleanup.SetMarketHud = function(on)
		setMarketOpen(on and true or false)
		if on and #marketItems == 0 then fetchMarket(false) end
	end
	CoreCleanup.SetWearingHud = function(on)
		setWearOpen(on and true or false, false, function(alpha, dur)
			if dur <= 0 then
				pcall(function() vpFrame.ImageTransparency = alpha end)
			else
				uiTween(vpFrame, dur, { ImageTransparency = alpha })
			end
		end)
		if on then
			wearingRefresh()
			refreshOutfitList()
			refreshAvatarPreview()
		end
	end

	-- =====================================================================
	-- Music HUD (Roblox Audio + YouTube Search & URL Support)
	-- =====================================================================
	local MusicHudRef = {}
	local WebHudRef = {}
	do (function()
	local PLAYLIST_PATH = BlueSix.Folder .. "/playlist.json"
	local playlist = {}
	local playlistIdx = 0
	local ytResults = {}
	local ytSearching = false
	local ytLastQuery = ""
	local ytSearchSeq = 0
	local HUD_OPEN_H = 438
	local HUD_COLLAPSED_H = 250

	local function loadPlaylist()
		if not hasFs then return playlist end
		pcall(function()
			if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
			if isfile(PLAYLIST_PATH) then
				local d = HttpService:JSONDecode(readfile(PLAYLIST_PATH))
				if type(d) == "table" then
					if type(d.tracks) == "table" then
						playlist = d.tracks
						if type(d.mix) == "table" then
							if tonumber(d.mix.volume) then BlueSix.Flags.Music_Volume = math.clamp(tonumber(d.mix.volume), 0, 10) end
							if tonumber(d.mix.pitch) then BlueSix.Flags.Music_Pitch = math.clamp(tonumber(d.mix.pitch), 0.5, 2) end
							if d.mix.loop ~= nil then BlueSix.Flags.Music_Loop = d.mix.loop and true or false end
						end
					else
						playlist = d
					end
				end
			end
		end)
		for _, tr in ipairs(playlist) do
			if type(tr) == "table" and not tr.source then
				tr.source = "roblox"
			end
		end
		if CoreCleanup.MusicSound then
			pcall(function()
				CoreCleanup.MusicSound.Volume = tonumber(BlueSix.Flags.Music_Volume) or 2
				CoreCleanup.MusicSound.PlaybackSpeed = tonumber(BlueSix.Flags.Music_Pitch) or 1
				CoreCleanup.MusicSound.Looped = BlueSix.Flags.Music_Loop ~= false
			end)
		end
		return playlist
	end
	local function savePlaylist()
		if not hasFs then return end
		pcall(function()
			if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
			writefile(PLAYLIST_PATH, HttpService:JSONEncode({
				tracks = playlist,
				mix = {
					volume = tonumber(BlueSix.Flags.Music_Volume) or 2,
					pitch = tonumber(BlueSix.Flags.Music_Pitch) or 1,
					loop = BlueSix.Flags.Music_Loop ~= false,
				},
			}))
		end)
	end
	loadPlaylist()

	local function fmtClock(sec)
		sec = math.max(0, math.floor(tonumber(sec) or 0))
		return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
	end

	local mUI = {
		docked = true,
		dragging = false,
		iconBtns = {},
		sliders = {},
		playIco = BlueSix:GetIcon("m_play") or "",
		pauseIco = BlueSix:GetIcon("m_pause") or "",
	}
	local musicHudGui, musicHudMain, setMusicHudOpen, musicHudOuter = makeFloatingHUD("BlueSixMusicHUD", "Music Player", 344, HUD_OPEN_H, UDim2.new(0.20, 0, 0.70, 0), function()
		if mUI.dockMusic then mUI.dockMusic() end
		if BlueSix.Options.HUD_Music then BlueSix.Options.HUD_Music:Set(false, true) end
	end, { CustomDrag = true })
	mUI.head = musicHudMain:FindFirstChild("Header")
	mUI.shadow = musicHudOuter:FindFirstChild("Shadow")
	mUI.closeBtn = mUI.head and mUI.head:FindFirstChild("CloseBtn")
	if mUI.head then
		mUI.dragHint = Instance.new("TextLabel")
		mUI.dragHint.Name = "DragHint"
		mUI.dragHint.BackgroundTransparency = 1
		mUI.dragHint.AnchorPoint = Vector2.new(1, 0.5)
		mUI.dragHint.Position = UDim2.new(1, -14, 0.5, 0)
		mUI.dragHint.Size = UDim2.fromOffset(120, 18)
		mUI.dragHint.Font = Enum.Font.GothamMedium
		mUI.dragHint.TextSize = 10
		mUI.dragHint.TextXAlignment = Enum.TextXAlignment.Right
		mUI.dragHint.TextColor3 = BlueSix.Theme.SubText
		mUI.dragHint.Text = "Drag out to float"
		mUI.dragHint.ZIndex = 3
		mUI.dragHint.Parent = mUI.head
	end

	local coverWrap = Instance.new("Frame")
	coverWrap.BackgroundColor3 = BlueSix.Theme.Surface
	coverWrap.BackgroundTransparency = 0.88
	coverWrap.Position = UDim2.fromOffset(12, 48)
	coverWrap.Size = UDim2.fromOffset(56, 56)
	coverWrap.ZIndex = 3
	coverWrap.Parent = musicHudMain
	local cwCorner = Instance.new("UICorner"); cwCorner.CornerRadius = UDim.new(0, 12); cwCorner.Parent = coverWrap
	local coverImg = Instance.new("ImageLabel")
	coverImg.BackgroundTransparency = 1
	coverImg.Size = UDim2.fromScale(1, 1)
	coverImg.ScaleType = Enum.ScaleType.Crop
	coverImg.Image = BlueSix:GetIcon("music") or ""
	coverImg.ZIndex = 4
	coverImg.Parent = coverWrap
	local ciCorner = Instance.new("UICorner"); ciCorner.CornerRadius = UDim.new(0, 12); ciCorner.Parent = coverImg

	local infoClip = Instance.new("Frame")
	infoClip.BackgroundTransparency = 1
	infoClip.ClipsDescendants = true
	infoClip.Position = UDim2.fromOffset(78, 52)
	infoClip.Size = UDim2.new(1, -158, 0, 44)
	infoClip.ZIndex = 3
	infoClip.Parent = musicHudMain

	local mTitle = Instance.new("TextLabel")
	mTitle.BackgroundTransparency = 1
	mTitle.Position = UDim2.fromOffset(0, 0)
	mTitle.Size = UDim2.new(0, 800, 0, 22)
	mTitle.Font = Enum.Font.GothamBold
	mTitle.TextSize = 13
	mTitle.TextXAlignment = Enum.TextXAlignment.Left
	mTitle.TextColor3 = BlueSix.Theme.Text
	mTitle.Text = "No track playing"
	mTitle.ZIndex = 4
	mTitle.Parent = infoClip

	local mArtist = Instance.new("TextLabel")
	mArtist.BackgroundTransparency = 1
	mArtist.Position = UDim2.fromOffset(0, 22)
	mArtist.Size = UDim2.new(1, 0, 0, 18)
	mArtist.Font = Enum.Font.Gotham
	mArtist.TextSize = 11
	mArtist.TextXAlignment = Enum.TextXAlignment.Left
	mArtist.TextTruncate = Enum.TextTruncate.AtEnd
	mArtist.TextColor3 = BlueSix.Theme.SubText
	mArtist.Text = "Search YouTube, paste URL, or Sound ID"
	mArtist.ZIndex = 4
	mArtist.Parent = infoClip

	local vizWrap = Instance.new("Frame")
	vizWrap.BackgroundTransparency = 1
	vizWrap.Position = UDim2.new(1, -72, 0, 56)
	vizWrap.Size = UDim2.fromOffset(60, 36)
	vizWrap.ZIndex = 3
	vizWrap.Parent = musicHudMain
	local vizBars = {}
	for i = 1, 8 do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.new(0, (i - 1) * 7.5, 1, 0)
		bar.Size = UDim2.fromOffset(4, 4)
		bar.BackgroundColor3 = BlueSix.Theme.Accent
		bar.BorderSizePixel = 0
		bar.ZIndex = 4
		bar.Parent = vizWrap
		local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(1, 0); bc.Parent = bar
		vizBars[i] = bar
	end

	local scrubBtn = Instance.new("TextButton")
	scrubBtn.AutoButtonColor = false
	scrubBtn.Text = ""
	scrubBtn.BackgroundColor3 = BlueSix.Theme.Surface
	scrubBtn.BackgroundTransparency = 0.86
	scrubBtn.Position = UDim2.fromOffset(12, 114)
	scrubBtn.Size = UDim2.new(1, -24, 0, 8)
	scrubBtn.ZIndex = 3
	scrubBtn.Parent = musicHudMain
	local sbCorner = Instance.new("UICorner"); sbCorner.CornerRadius = UDim.new(1, 0); sbCorner.Parent = scrubBtn
	local scrubFill = Instance.new("Frame")
	scrubFill.BackgroundColor3 = BlueSix.Theme.Accent
	scrubFill.Size = UDim2.fromScale(0, 1)
	scrubFill.BorderSizePixel = 0
	scrubFill.ZIndex = 4
	scrubFill.Parent = scrubBtn
	local sfCorner = Instance.new("UICorner"); sfCorner.CornerRadius = UDim.new(1, 0); sfCorner.Parent = scrubFill

	scrubBtn.Activated:Connect(function()
		local snd = CoreCleanup.MusicSound
		if not snd then return end
		pcall(function()
			local len = tonumber(snd.TimeLength) or 0
			if len > 0 then
				local mx = getMouseScreenPos().X
				local ax, aw = scrubBtn.AbsolutePosition.X, math.max(scrubBtn.AbsoluteSize.X, 1)
				local pct = math.clamp((mx - ax) / aw, 0, 1)
				snd.TimePosition = len * pct
			end
		end)
	end)

	local timeL = Instance.new("TextLabel")
	timeL.BackgroundTransparency = 1
	timeL.Position = UDim2.fromOffset(12, 125)
	timeL.Size = UDim2.fromOffset(60, 14)
	timeL.Font = Enum.Font.RobotoMono
	timeL.TextSize = 10
	timeL.TextXAlignment = Enum.TextXAlignment.Left
	timeL.TextColor3 = BlueSix.Theme.SubText
	timeL.Text = "0:00"
	timeL.ZIndex = 3
	timeL.Parent = musicHudMain

	local timeR = Instance.new("TextLabel")
	timeR.BackgroundTransparency = 1
	timeR.Position = UDim2.new(1, -72, 0, 125)
	timeR.Size = UDim2.fromOffset(60, 14)
	timeR.Font = Enum.Font.RobotoMono
	timeR.TextSize = 10
	timeR.TextXAlignment = Enum.TextXAlignment.Right
	timeR.TextColor3 = BlueSix.Theme.SubText
	timeR.Text = "0:00"
	timeR.ZIndex = 3
	timeR.Parent = musicHudMain

	local listOpen = true
	local listFilter = "All" -- "All" | "Fav" | "YT"
	local refreshPlaylist
	local updateFilterButtons

	local function makeIconButton(parent, name, iconName, pos, size, onClick, iconSz, tint)
		local btn = makePillButton(parent, "", pos, size, onClick)
		btn.Name = name
		local sz = iconSz or 14
		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.BackgroundTransparency = 1
		ico.AnchorPoint = Vector2.new(0.5, 0.5)
		ico.Position = UDim2.fromScale(0.5, 0.5)
		ico.Size = UDim2.fromOffset(sz, sz)
		ico.ScaleType = Enum.ScaleType.Fit
		ico.Image = BlueSix:GetIcon(iconName) or ""
		ico.ImageColor3 = tint or BlueSix.Theme.Text
		ico.ImageTransparency = 0.08
		ico.ZIndex = btn.ZIndex + 1
		ico.Parent = btn
		table.insert(mUI.iconBtns, { ico = ico, customTint = tint ~= nil })
		return btn, ico
	end
	local function setPlayIcon(playing)
		if mUI.playPauseIcon then
			mUI.playPauseIcon.Image = playing and mUI.pauseIco or mUI.playIco
		end
	end

	local function findPlaylistIndex(source, id)
		local s = source or "roblox"
		local idStr = tostring(id or "")
		for i, tr in ipairs(playlist) do
			if (tr.source or "roblox") == s and tostring(tr.id) == idStr then
				return i
			end
		end
		return nil
	end

	local function playAtIndex(idx)
		if #playlist == 0 then return end
		playlistIdx = ((idx - 1) % #playlist) + 1
		local tr = playlist[playlistIdx]
		if not tr or not tr.id then return end
		if tr.source == "youtube" then
			if CoreCleanup.PlayYouTube then
				CoreCleanup.PlayYouTube(tr.id, tr.title, tr.artist, tr.duration)
			end
		else
			if CoreCleanup.PlayMusicId then
				CoreCleanup.PlayMusicId(tr.id, tr.title, tr.artist)
			end
		end
	end

	CoreCleanup.OnMusicEnded = function()
		if #playlist > 1 then
			playAtIndex(playlistIdx + 1)
		end
	end

	makeIconButton(musicHudMain, "Prev", "m_prev", UDim2.new(0 / 6, 12, 0, 144), UDim2.new(1 / 6, -8, 0, 26), function()
		if #playlist > 0 then playAtIndex(playlistIdx - 1) end
	end, 14)
	mUI.playPauseBtn, mUI.playPauseIcon = makeIconButton(musicHudMain, "Play", "m_play", UDim2.new(1 / 6, 9, 0, 144), UDim2.new(1 / 6, -8, 0, 26), function()
		local snd = CoreCleanup.MusicSound
		if not snd then return end
		pcall(function()
			if snd.IsPlaying then
				snd:Pause()
				setPlayIcon(false)
			else
				if snd.SoundId == "" and #playlist > 0 then
					playAtIndex(1)
				else
					snd:Resume()
					if not snd.IsPlaying then snd:Play() end
				end
				setPlayIcon(true)
			end
		end)
	end, 14)
	mUI.stopBtn = makeIconButton(musicHudMain, "Stop", "m_stop", UDim2.new(2 / 6, 6, 0, 144), UDim2.new(1 / 6, -8, 0, 26), function()
		if CoreCleanup.StopMusic then CoreCleanup.StopMusic() end
		setPlayIcon(false)
		logActivity("Music stopped", "info")
		BlueSix:Notify({ Title = "Music", Content = "Stopped", Duration = 2 })
	end, 13, Color3.fromRGB(248, 113, 113))
	makeIconButton(musicHudMain, "Next", "m_next", UDim2.new(3 / 6, 2, 0, 144), UDim2.new(1 / 6, -8, 0, 26), function()
		if #playlist > 0 then playAtIndex(playlistIdx + 1) end
	end, 14)
	mUI.loopBtn = makeIconButton(musicHudMain, "Loop", "m_repeat", UDim2.new(4 / 6, -1, 0, 144), UDim2.new(1 / 6, -8, 0, 26), function()
		local nextLoop = not (BlueSix.Flags.Music_Loop ~= false)
		BlueSix.Flags.Music_Loop = nextLoop
		if CoreCleanup.MusicSound then pcall(function() CoreCleanup.MusicSound.Looped = nextLoop end) end
		setPillActive(mUI.loopBtn, nextLoop)
		savePlaylist()
	end, 15)
	setPillActive(mUI.loopBtn, BlueSix.Flags.Music_Loop ~= false)

	local function makeHudSlider(title, pos, size, minV, maxV, step, defaultV, fmt, onChange)
		local box = Instance.new("Frame")
		box.BackgroundColor3 = BlueSix.Theme.Surface
		box.BackgroundTransparency = 0.925
		box.Position = pos
		box.Size = size
		box.ZIndex = 3
		box.Parent = musicHudMain
		local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 9); bc.Parent = box

		local nameL = Instance.new("TextLabel")
		nameL.BackgroundTransparency = 1
		nameL.Position = UDim2.fromOffset(8, 3)
		nameL.Size = UDim2.fromOffset(58, 14)
		nameL.Font = Enum.Font.GothamMedium
		nameL.TextSize = 10
		nameL.TextXAlignment = Enum.TextXAlignment.Left
		nameL.TextColor3 = BlueSix.Theme.SubText
		nameL.Text = title
		nameL.ZIndex = 4
		nameL.Parent = box

		local valL = Instance.new("TextLabel")
		valL.BackgroundTransparency = 1
		valL.AnchorPoint = Vector2.new(1, 0)
		valL.Position = UDim2.new(1, -8, 0, 3)
		valL.Size = UDim2.fromOffset(52, 14)
		valL.Font = Enum.Font.RobotoMono
		valL.TextSize = 10
		valL.TextXAlignment = Enum.TextXAlignment.Right
		valL.TextColor3 = BlueSix.Theme.Text
		valL.ZIndex = 4
		valL.Parent = box

		local track = Instance.new("TextButton")
		track.AutoButtonColor = false
		track.Text = ""
		track.BackgroundColor3 = BlueSix.Theme.Surface
		track.BackgroundTransparency = 0.84
		track.Position = UDim2.fromOffset(8, 22)
		track.Size = UDim2.new(1, -16, 0, 6)
		track.ZIndex = 4
		track.Parent = box
		local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(1, 0); tc.Parent = track

		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = BlueSix.Theme.Accent
		fill.BorderSizePixel = 0
		fill.Size = UDim2.fromScale(0, 1)
		fill.ZIndex = 5
		fill.Parent = track
		local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(1, 0); fc.Parent = fill

		local function apply(val, persist)
			local snapped = math.floor(val / step + 0.5) * step
			snapped = math.clamp(snapped, minV, maxV)
			local pct = (snapped - minV) / math.max(maxV - minV, 0.0001)
			fill.Size = UDim2.fromScale(pct, 1)
			valL.Text = string.format(fmt, snapped)
			onChange(snapped, persist)
		end

		local function updateFromMouse(persist)
			local mx = getMouseScreenPos().X
			local ax, aw = track.AbsolutePosition.X, math.max(track.AbsoluteSize.X, 1)
			local pct = math.clamp((mx - ax) / aw, 0, 1)
			apply(minV + (maxV - minV) * pct, persist)
		end

		local dragging = false
		track.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				updateFromMouse(false)
			end
		end)
		track.Activated:Connect(function() updateFromMouse(true) end)
		coreConnect(UserInputService.InputChanged, function(inp)
			if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
				updateFromMouse(false)
			end
		end)
		coreConnect(UserInputService.InputEnded, function(inp)
			if dragging and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				updateFromMouse(true)
			end
		end)

		apply(defaultV, false)
		table.insert(mUI.sliders, { box = box, nameL = nameL, valL = valL, track = track, fill = fill })
		return { Set = apply }
	end

	makeHudSlider("Volume", UDim2.fromOffset(12, 174), UDim2.new(0.5, -16, 0, 34), 0, 10, 0.1, tonumber(BlueSix.Flags.Music_Volume) or 2, "%.1f", function(v, persist)
		BlueSix.Flags.Music_Volume = v
		if CoreCleanup.MusicSound then pcall(function() CoreCleanup.MusicSound.Volume = v end) end
		if persist then savePlaylist() end
	end)
	makeHudSlider("Pitch", UDim2.new(0.5, 4, 0, 174), UDim2.new(0.5, -16, 0, 34), 0.5, 2, 0.05, tonumber(BlueSix.Flags.Music_Pitch) or 1, "%.2f", function(v, persist)
		BlueSix.Flags.Music_Pitch = v
		if CoreCleanup.MusicSound then pcall(function() CoreCleanup.MusicSound.PlaybackSpeed = v end) end
		if persist then savePlaylist() end
	end)

	local mInput = makeSearchBox(musicHudMain, "YouTube URL, search title, or Sound ID...", UDim2.fromOffset(12, 214), UDim2.new(1, -82, 0, 26))

	local listPanel = Instance.new("Frame")
	listPanel.BackgroundTransparency = 1
	listPanel.Position = UDim2.fromOffset(12, 248)
	listPanel.Size = UDim2.new(1, -24, 1, -258)
	listPanel.Visible = listOpen
	listPanel.ZIndex = 3
	listPanel.Parent = musicHudMain

	updateFilterButtons = function()
		setPillActive(mUI.allFilterBtn, listFilter == "All")
		setPillActive(mUI.favFilterBtn, listFilter == "Fav")
		setPillActive(mUI.ytFilterBtn, listFilter == "YT")
	end

	mUI.allFilterBtn = makePillButton(listPanel, "All", UDim2.fromOffset(0, 0), UDim2.fromOffset(40, 22), function()
		listFilter = "All"
		updateFilterButtons()
		refreshPlaylist()
	end)
	mUI.favFilterBtn = makePillButton(listPanel, "★ Fav", UDim2.fromOffset(44, 0), UDim2.fromOffset(52, 22), function()
		listFilter = "Fav"
		updateFilterButtons()
		refreshPlaylist()
	end)
	mUI.ytFilterBtn = makePillButton(listPanel, "YT", UDim2.fromOffset(100, 0), UDim2.fromOffset(38, 22), function()
		listFilter = "YT"
		updateFilterButtons()
		refreshPlaylist()
	end)

	mUI.bridgeOnline = false
	mUI.bridgeMode = "none"
	local function applyBridgeStatusVisual(online, mode)
		mUI.bridgeOnline = online and true or false
		mUI.bridgeMode = mode or (mUI.bridgeOnline and mUI.bridgeMode or "none")
		pcall(function()
			if mUI.bridgeOnline then
				mUI.bridgeBtn.Text = (mUI.bridgeMode == "cloud") and "● YT Cloud" or "● YT OK"
				mUI.bridgeBtn.TextColor3 = Color3.fromRGB(74, 222, 128)
			else
				mUI.bridgeBtn.Text = "○ YT Off"
				mUI.bridgeBtn.TextColor3 = Color3.fromRGB(251, 191, 36)
			end
		end)
	end

	mUI.bridgeBtn = makePillButton(listPanel, "○ YT", UDim2.fromOffset(142, 0), UDim2.fromOffset(78, 22), function()
		mUI.bridgeBtn.Text = "... YT"
		task.spawn(function()
			local ok, mode = false, "none"
			if CoreCleanup.CheckYTBridge then
				ok, mode = CoreCleanup.CheckYTBridge(true)
			end
			applyBridgeStatusVisual(ok, mode)
			if ok then
				BlueSix:Notify({ Title = "YouTube Bridge", Content = "Connected (" .. tostring(mode):upper() .. ")", Duration = 2.5 })
			else
				BlueSix:Notify({ Title = "YouTube Bridge Offline", Content = "Set CLOUD_BRIDGE_URL or run Start_YT_Bridge.bat", Duration = 4.5, Sound = "error" })
			end
		end)
	end)
	mUI.bridgeBtn.TextSize = 10

	local function refreshBridgeIndicator(force)
		task.spawn(function()
			if BlueSix.Unloaded then return end
			local ok, mode = false, "none"
			if CoreCleanup.CheckYTBridge then
				ok, mode = CoreCleanup.CheckYTBridge(force == true)
			end
			applyBridgeStatusVisual(ok, mode)
		end)
	end
	refreshBridgeIndicator(true)
	updateFilterButtons()

	mUI.listCountLbl = Instance.new("TextLabel")
	mUI.listCountLbl.BackgroundTransparency = 1
	mUI.listCountLbl.AnchorPoint = Vector2.new(1, 0)
	mUI.listCountLbl.Position = UDim2.new(1, 0, 0, 0)
	mUI.listCountLbl.Size = UDim2.fromOffset(92, 22)
	mUI.listCountLbl.Font = Enum.Font.GothamMedium
	mUI.listCountLbl.TextSize = 10
	mUI.listCountLbl.TextXAlignment = Enum.TextXAlignment.Right
	mUI.listCountLbl.TextColor3 = BlueSix.Theme.SubText
	mUI.listCountLbl.Text = "0 tracks"
	mUI.listCountLbl.ZIndex = 3
	mUI.listCountLbl.Parent = listPanel

	local playlistScroll = Instance.new("ScrollingFrame")
	playlistScroll.Active = true
	playlistScroll.BackgroundColor3 = BlueSix.Theme.Surface
	playlistScroll.BackgroundTransparency = 0.955
	playlistScroll.BorderSizePixel = 0
	playlistScroll.Position = UDim2.fromOffset(0, 28)
	playlistScroll.Size = UDim2.new(1, 0, 1, -28)
	playlistScroll.ScrollBarThickness = 3
	playlistScroll.ScrollBarImageColor3 = BlueSix.Theme.SubText
	playlistScroll.ScrollBarImageTransparency = 0.5
	playlistScroll.CanvasSize = UDim2.new()
	playlistScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	playlistScroll.ZIndex = 3
	playlistScroll.Parent = listPanel
	local psc = Instance.new("UICorner"); psc.CornerRadius = UDim.new(0, 11); psc.Parent = playlistScroll
	local psl = Instance.new("UIListLayout")
	psl.SortOrder = Enum.SortOrder.LayoutOrder
	psl.Padding = UDim.new(0, 5)
	psl.Parent = playlistScroll
	local psp = Instance.new("UIPadding")
	psp.PaddingTop = UDim.new(0, 5); psp.PaddingBottom = UDim.new(0, 5)
	psp.PaddingLeft = UDim.new(0, 5); psp.PaddingRight = UDim.new(0, 7)
	psp.Parent = playlistScroll

	local function addTrackToPlaylist(track, shouldPlay)
		local src = track.source or "roblox"
		local idStr = tostring(track.id or "")
		if idStr == "" then return end
		local existingIdx = findPlaylistIndex(src, idStr)
		if existingIdx then
			local existing = playlist[existingIdx]
			if track.title and track.title ~= "" and (existing.title == nil or existing.title:match("^YouTube %(") or existing.title:match("^Audio #%d+$")) then
				existing.title = track.title
			end
			if track.artist and track.artist ~= "" and (existing.artist == nil or existing.artist == "YouTube" or existing.artist == "Roblox Audio") then
				existing.artist = track.artist
			end
			if track.duration and track.duration ~= "" then
				existing.duration = track.duration
			end
			savePlaylist()
			if shouldPlay then
				playlistIdx = existingIdx
				playAtIndex(existingIdx)
			end
		else
			table.insert(playlist, {
				source = src,
				id = idStr,
				title = track.title or (src == "youtube" and ("YouTube (" .. idStr .. ")") or ("Audio #" .. idStr)),
				artist = track.artist or (src == "youtube" and "YouTube" or "Roblox Audio"),
				duration = track.duration or "",
				fav = false,
			})
			savePlaylist()
			if shouldPlay then
				playlistIdx = #playlist
				playAtIndex(playlistIdx)
			end
		end
		refreshPlaylist()
	end

	local function setRowThumb(imgLabel, source, idStr)
		local fallback = BlueSix:GetIcon("music") or ""
		if source == "youtube" then
			local cached = CoreCleanup.GetYTThumb and CoreCleanup.GetYTThumb(idStr, function(asset)
				if imgLabel and imgLabel.Parent then
					pcall(function() imgLabel.Image = asset end)
				end
			end)
			imgLabel.Image = cached or fallback
		else
			local rNum = tonumber(idStr)
			imgLabel.Image = rNum and ("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(rNum) or fallback
		end
	end

	refreshPlaylist = function()
		for _, ch in ipairs(playlistScroll:GetChildren()) do
			if ch:IsA("Frame") or ch:IsA("TextLabel") then ch:Destroy() end
		end
		local curId = CoreCleanup.MusicState and tostring(CoreCleanup.MusicState.Id or "") or ""
		local curSrc = CoreCleanup.MusicState and tostring(CoreCleanup.MusicState.Source or "roblox") or "roblox"

		if listFilter == "YT" then
			if ytSearching then
				mUI.listCountLbl.Text = "Searching..."
				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Size = UDim2.new(1, 0, 0, 48)
				lbl.Font = Enum.Font.Gotham
				lbl.TextSize = 11
				lbl.TextColor3 = BlueSix.Theme.SubText
				lbl.Text = "Searching YouTube for \"" .. tostring(ytLastQuery) .. "\"..."
				lbl.ZIndex = 4
				lbl.Parent = playlistScroll
				return
			end
			local count = #ytResults
			mUI.listCountLbl.Text = (count == 1) and "1 video" or ("%d videos"):format(count)
			if count == 0 then
				local empty = Instance.new("TextLabel")
				empty.BackgroundTransparency = 1
				empty.Size = UDim2.new(1, 0, 0, 56)
				empty.Font = Enum.Font.Gotham
				empty.TextSize = 11
				empty.TextWrapped = true
				empty.TextColor3 = BlueSix.Theme.SubText
				empty.Text = (ytLastQuery ~= "") and ("No YouTube results for \"" .. ytLastQuery .. "\"") or "Type a song title above & press Enter to search YouTube"
				empty.ZIndex = 4
				empty.Parent = playlistScroll
				return
			end
			for idx, item in ipairs(ytResults) do
				local isPlayingCur = (curSrc == "youtube" and curId ~= "" and tostring(item.id) == curId)
				local inQueue = findPlaylistIndex("youtube", item.id) ~= nil
				local row = Instance.new("Frame")
				row.BackgroundColor3 = BlueSix.Theme.Surface
				row.BackgroundTransparency = isPlayingCur and 0.80 or 0.925
				row.Size = UDim2.new(1, 0, 0, 44)
				row.LayoutOrder = idx
				row.ZIndex = 4
				row.Parent = playlistScroll
				local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 9); rc.Parent = row

				local playHit = Instance.new("TextButton")
				playHit.AutoButtonColor = false
				playHit.BackgroundTransparency = 1
				playHit.Text = ""
				playHit.Size = UDim2.new(1, -38, 1, 0)
				playHit.ZIndex = 5
				playHit.Parent = row

				local rImg = Instance.new("ImageLabel")
				rImg.BackgroundTransparency = 1
				rImg.Position = UDim2.fromOffset(5, 6)
				rImg.Size = UDim2.fromOffset(32, 32)
				rImg.ScaleType = Enum.ScaleType.Crop
				rImg.ZIndex = 6
				rImg.Parent = playHit
				local rIc = Instance.new("UICorner"); rIc.CornerRadius = UDim.new(0, 7); rIc.Parent = rImg
				setRowThumb(rImg, "youtube", item.id)

				local rTitle = Instance.new("TextLabel")
				rTitle.BackgroundTransparency = 1
				rTitle.Position = UDim2.fromOffset(42, 5)
				rTitle.Size = UDim2.new(1, -46, 0, 16)
				rTitle.Font = Enum.Font.GothamMedium
				rTitle.TextSize = 11
				rTitle.TextXAlignment = Enum.TextXAlignment.Left
				rTitle.TextTruncate = Enum.TextTruncate.AtEnd
				rTitle.TextColor3 = isPlayingCur and BlueSix.Theme.Accent or BlueSix.Theme.Text
				rTitle.Text = tostring(item.title or item.id)
				rTitle.ZIndex = 6
				rTitle.Parent = playHit

				local rSub = Instance.new("TextLabel")
				rSub.BackgroundTransparency = 1
				rSub.Position = UDim2.fromOffset(42, 23)
				rSub.Size = UDim2.new(1, -46, 0, 14)
				rSub.Font = Enum.Font.Gotham
				rSub.TextSize = 9.5
				rSub.TextXAlignment = Enum.TextXAlignment.Left
				rSub.TextTruncate = Enum.TextTruncate.AtEnd
				rSub.TextColor3 = BlueSix.Theme.SubText
				local durPart = (item.duration and item.duration ~= "") and ("  •  " .. tostring(item.duration)) or ""
				rSub.Text = tostring(item.artist or "YouTube") .. durPart
				rSub.ZIndex = 6
				rSub.Parent = playHit

				playHit.Activated:Connect(function()
					BlueSix:PlaySFX("click", 1.05, 0.75)
					addTrackToPlaylist(item, true)
				end)

				local qBtn = makePillButton(row, inQueue and "✓" or "+", UDim2.new(1, -33, 0.5, -12), UDim2.fromOffset(26, 24), function()
					if findPlaylistIndex("youtube", item.id) then
						BlueSix:Notify({ Title = "Playlist", Content = "Already in playlist", Duration = 2 })
					else
						addTrackToPlaylist(item, false)
						BlueSix:Notify({ Title = "Playlist", Content = "Added: " .. tostring(item.title):sub(1, 42), Duration = 2.2 })
					end
				end)
				if inQueue then
					qBtn.TextColor3 = Color3.fromRGB(74, 222, 128)
					setPillActive(qBtn, true)
				end
			end
			return
		end

		local shown = 0
		for realIdx, tr in ipairs(playlist) do
			if listFilter == "All" or tr.fav == true then
				shown += 1
				local trSrc = tr.source or "roblox"
				local isPlayingCur = (curId ~= "" and tostring(tr.id) == curId and curSrc == trSrc)
				local row = Instance.new("Frame")
				row.BackgroundColor3 = BlueSix.Theme.Surface
				row.BackgroundTransparency = isPlayingCur and 0.80 or 0.925
				row.Size = UDim2.new(1, 0, 0, 42)
				row.LayoutOrder = shown
				row.ZIndex = 4
				row.Parent = playlistScroll
				local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 9); rc.Parent = row

				local playHit = Instance.new("TextButton")
				playHit.AutoButtonColor = false
				playHit.BackgroundTransparency = 1
				playHit.Text = ""
				playHit.Size = UDim2.new(1, -74, 1, 0)
				playHit.ZIndex = 5
				playHit.Parent = row

				local rImg = Instance.new("ImageLabel")
				rImg.BackgroundTransparency = 1
				rImg.Position = UDim2.fromOffset(5, 5)
				rImg.Size = UDim2.fromOffset(32, 32)
				rImg.ScaleType = Enum.ScaleType.Crop
				rImg.ZIndex = 6
				rImg.Parent = playHit
				local rIc = Instance.new("UICorner"); rIc.CornerRadius = UDim.new(0, 7); rIc.Parent = rImg
				setRowThumb(rImg, trSrc, tostring(tr.id))

				local rTitle = Instance.new("TextLabel")
				rTitle.BackgroundTransparency = 1
				rTitle.Position = UDim2.fromOffset(42, 5)
				rTitle.Size = UDim2.new(1, -46, 0, 16)
				rTitle.Font = Enum.Font.GothamMedium
				rTitle.TextSize = 11
				rTitle.TextXAlignment = Enum.TextXAlignment.Left
				rTitle.TextTruncate = Enum.TextTruncate.AtEnd
				rTitle.TextColor3 = isPlayingCur and BlueSix.Theme.Accent or BlueSix.Theme.Text
				rTitle.Text = tostring(tr.title or (trSrc == "youtube" and ("YouTube (" .. tostring(tr.id) .. ")") or ("Audio #" .. tostring(tr.id))))
				rTitle.ZIndex = 6
				rTitle.Parent = playHit

				local rSub = Instance.new("TextLabel")
				rSub.BackgroundTransparency = 1
				rSub.Position = UDim2.fromOffset(42, 22)
				rSub.Size = UDim2.new(1, -46, 0, 14)
				rSub.Font = Enum.Font.Gotham
				rSub.TextSize = 9
				rSub.TextXAlignment = Enum.TextXAlignment.Left
				rSub.TextTruncate = Enum.TextTruncate.AtEnd
				rSub.TextColor3 = BlueSix.Theme.SubText
				if trSrc == "youtube" then
					local durPart = (tr.duration and tr.duration ~= "") and ("  •  " .. tostring(tr.duration)) or ""
					rSub.Text = ("YT  •  %s%s"):format(tostring(tr.artist or "YouTube"), durPart)
				else
					rSub.Text = ("%s  •  #%s"):format(tostring(tr.artist or "Roblox Audio"), tostring(tr.id))
				end
				rSub.ZIndex = 6
				rSub.Parent = playHit

				playHit.Activated:Connect(function()
					BlueSix:PlaySFX("click", 1.05, 0.75)
					playAtIndex(realIdx)
				end)

				local favBtn = makePillButton(row, tr.fav and "★" or "☆", UDim2.new(1, -68, 0.5, -12), UDim2.fromOffset(26, 24), function()
					tr.fav = not tr.fav
					savePlaylist()
					refreshPlaylist()
				end)
				if tr.fav then
					favBtn.TextColor3 = Color3.fromRGB(251, 191, 36)
					setPillActive(favBtn, true)
				end

				local delBtn = makeIconButton(row, "Del", "m_trash", UDim2.new(1, -36, 0.5, -12), UDim2.fromOffset(28, 24), function()
					table.remove(playlist, realIdx)
					if playlistIdx > #playlist then playlistIdx = #playlist end
					if playlistIdx < 1 and #playlist > 0 then playlistIdx = 1 end
					savePlaylist()
					BlueSix:PlaySFX("toggle_off", 1.0, 0.85)
					refreshPlaylist()
				end, 13, Color3.fromRGB(248, 113, 113))
				delBtn.Name = "Del"
			end
		end
		mUI.listCountLbl.Text = (shown == 1) and "1 track" or ("%d tracks"):format(shown)
		if shown == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency = 1
			empty.Size = UDim2.new(1, 0, 0, 48)
			empty.Font = Enum.Font.Gotham
			empty.TextSize = 11
			empty.TextColor3 = BlueSix.Theme.SubText
			empty.Text = (listFilter == "Fav") and "No favorite songs yet" or "No songs added yet — search YouTube or paste a URL"
			empty.TextWrapped = true
			empty.ZIndex = 4
			empty.Parent = playlistScroll
		end
	end

	local function ensureListOpen()
		if not listOpen then
			listOpen = true
			listPanel.Visible = true
			setPillActive(mUI.listBtn, true)
			if mUI.docked then
				uiTween(musicHudOuter, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, HUD_OPEN_H) })
				if CoreCleanup.MusicDockHost then
					uiTween(CoreCleanup.MusicDockHost, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, HUD_OPEN_H) })
				end
			else
				uiTween(musicHudOuter, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(344, HUD_OPEN_H) })
			end
		end
	end

	mUI.listBtn = makeIconButton(musicHudMain, "List", "m_list", UDim2.new(5 / 6, -4, 0, 144), UDim2.new(1 / 6, -8, 0, 26), function()
		listOpen = not listOpen
		listPanel.Visible = listOpen
		setPillActive(mUI.listBtn, listOpen)
		local targetH = listOpen and HUD_OPEN_H or HUD_COLLAPSED_H
		if mUI.docked then
			uiTween(musicHudOuter, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, targetH) })
			if CoreCleanup.MusicDockHost then
				uiTween(CoreCleanup.MusicDockHost, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, targetH) })
			end
		else
			uiTween(musicHudOuter, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(344, targetH) })
		end
	end, 15)
	setPillActive(mUI.listBtn, listOpen)

	local function handleSmartInput(rawText)
		local txt = tostring(rawText or ""):match("^%s*(.-)%s*$")
		if txt == "" then return end

		-- 1. Check for YouTube URL (or yt:<id>)
		local ytId = CoreCleanup.ParseYouTubeUrl and CoreCleanup.ParseYouTubeUrl(txt)
		if ytId then
			mInput.Text = ""
			addTrackToPlaylist({
				source = "youtube",
				id = ytId,
				title = "YouTube (" .. ytId .. ")",
				artist = "YouTube",
				duration = "",
			}, true)
			return
		end

		-- 2. Check for pure Roblox Sound ID / rbxassetid URL
		local rbxId = CoreCleanup.ParseRobloxSoundId and CoreCleanup.ParseRobloxSoundId(txt)
		if rbxId then
			mInput.Text = ""
			addTrackToPlaylist({
				source = "roblox",
				id = rbxId,
				title = "Audio #" .. rbxId,
				artist = "Roblox Audio",
			}, true)
			return
		end

		-- 3. Otherwise treat as YouTube search query
		ytSearchSeq += 1
		local mySeq = ytSearchSeq
		ytLastQuery = txt
		ytSearching = true
		ytResults = {}
		listFilter = "YT"
		ensureListOpen()
		updateFilterButtons()
		refreshPlaylist()

		task.spawn(function()
			local res, err = {}, "Unavailable"
			if CoreCleanup.SearchYouTube then
				res, err = CoreCleanup.SearchYouTube(txt, 10)
			end
			if mySeq ~= ytSearchSeq or BlueSix.Unloaded then return end
			ytSearching = false
			ytResults = type(res) == "table" and res or {}
			if #ytResults == 0 and err then
				BlueSix:Notify({ Title = "YouTube Search", Content = tostring(err):sub(1, 80), Duration = 3.5, Sound = "error" })
			end
			refreshPlaylist()
		end)
	end

	makePillButton(musicHudMain, "Go", UDim2.new(1, -64, 0, 214), UDim2.fromOffset(52, 26), function()
		handleSmartInput(mInput.Text)
	end)
	mInput.FocusLost:Connect(function(enter)
		if enter then handleSmartInput(mInput.Text) end
	end)

	CoreCleanup.OnMusicChanged = function(st, statusOnly)
		if not st then return end
		local idStr = tostring(st.Id or "")
		local src = tostring(st.Source or "roblox")
		mTitle.Text = tostring(st.Title or "No track playing")
		mArtist.Text = tostring(st.Artist or "")
		if statusOnly then return end
		if src == "youtube" and idStr ~= "" then
			local cached = CoreCleanup.GetYTThumb and CoreCleanup.GetYTThumb(idStr, function(asset)
				if CoreCleanup.MusicState and CoreCleanup.MusicState.Source == "youtube" and tostring(CoreCleanup.MusicState.Id) == idStr then
					pcall(function() coverImg.Image = asset end)
				end
			end)
			coverImg.Image = cached or (BlueSix:GetIcon("music") or "")
		else
			local numId = tonumber(idStr)
			coverImg.Image = numId and ("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(numId) or (BlueSix:GetIcon("music") or "")
		end
		if CoreCleanup.MusicSound then
			local playing = false
			pcall(function() playing = CoreCleanup.MusicSound.IsPlaying end)
			setPlayIcon(playing)
		end
		if idStr ~= "" and st.Title and not st.Title:match("^Audio #%d+$") and not st.Title:match("^YouTube %(") then
			local dirty = false
			for _, tr in ipairs(playlist) do
				if (tr.source or "roblox") == src and tostring(tr.id) == idStr then
					if tr.title ~= st.Title then
						tr.title = tostring(st.Title)
						dirty = true
					end
					if not st.Loading and st.Artist and st.Artist ~= ""
						and not st.Artist:find("Preparing", 1, true)
						and not st.Artist:find("Run Start_YT_Bridge", 1, true)
						and not st.Artist:find("YouTube error", 1, true)
						and tr.artist ~= st.Artist then
						tr.artist = tostring(st.Artist)
						dirty = true
					end
					if st.Duration and st.Duration ~= "" and tr.duration ~= st.Duration then
						tr.duration = tostring(st.Duration)
						dirty = true
					end
				end
			end
			if dirty then savePlaylist() end
		end
		if src == "youtube" and not st.Loading then
			refreshBridgeIndicator(false)
		end
		refreshPlaylist()
	end

	refreshPlaylist()

	BlueSix:OnThemeChanged(function()
		pcall(function()
			coverWrap.BackgroundColor3 = BlueSix.Theme.Surface
			mTitle.TextColor3 = BlueSix.Theme.Text
			mArtist.TextColor3 = BlueSix.Theme.SubText
			scrubBtn.BackgroundColor3 = BlueSix.Theme.Surface
			scrubFill.BackgroundColor3 = BlueSix.Theme.Accent
			playlistScroll.BackgroundColor3 = BlueSix.Theme.Surface
			mUI.listCountLbl.TextColor3 = BlueSix.Theme.SubText
			for _, s in ipairs(mUI.sliders) do
				s.box.BackgroundColor3 = BlueSix.Theme.Surface
				s.nameL.TextColor3 = BlueSix.Theme.SubText
				s.valL.TextColor3 = BlueSix.Theme.Text
				s.track.BackgroundColor3 = BlueSix.Theme.Surface
				s.fill.BackgroundColor3 = BlueSix.Theme.Accent
			end
			for _, it in ipairs(mUI.iconBtns) do
				if not it.customTint and it.ico and it.ico.Parent then it.ico.ImageColor3 = BlueSix.Theme.Text end
			end
			if mUI.dragHint then mUI.dragHint.TextColor3 = BlueSix.Theme.SubText end
			for _, bar in ipairs(vizBars) do bar.BackgroundColor3 = BlueSix.Theme.Accent end
			applyBridgeStatusVisual(mUI.bridgeOnline, mUI.bridgeMode)
		end)
	end)

	mUI.isOverDock = function(pt)
		if not (Window.Opened and Window.Main and Window.Main.Visible and Tabs.Music.Active and CoreCleanup.MusicDockHost) then
			return false
		end
		local tgt = (CoreCleanup.MusicDetachedPanel and CoreCleanup.MusicDetachedPanel.Visible) and CoreCleanup.MusicDetachedPanel or CoreCleanup.MusicDockHost
		local ap, as = tgt.AbsolutePosition, tgt.AbsoluteSize
		if as.X <= 0 or as.Y <= 0 then
			local fallback = Window.Content
			if fallback then ap, as = fallback.AbsolutePosition, fallback.AbsoluteSize end
		end
		return as.X > 0 and as.Y > 0 and pt.X >= ap.X and pt.X <= ap.X + as.X and pt.Y >= ap.Y and pt.Y <= ap.Y + as.Y
	end

	mUI.dockMusic = function()
		mUI.docked = true
		local h = listOpen and HUD_OPEN_H or HUD_COLLAPSED_H
		musicHudGui.Enabled = false
		if CoreCleanup.MusicDockHost then
			CoreCleanup.MusicDockHost.Size = UDim2.new(1, 0, 0, h)
			musicHudOuter.Parent = CoreCleanup.MusicDockHost
		end
		musicHudOuter.AnchorPoint = Vector2.new(0.5, 0)
		musicHudOuter.Position = UDim2.new(0.5, 0, 0, 0)
		musicHudOuter.Size = UDim2.new(1, 0, 0, h)
		musicHudOuter.Visible = true
		musicHudMain.GroupTransparency = 0
		musicHudMain.BackgroundTransparency = getHudGlassAlpha()
		if mUI.shadow then mUI.shadow.Visible = false end
		if mUI.closeBtn then mUI.closeBtn.Visible = false end
		if mUI.dragHint then mUI.dragHint.Visible = true end
		if CoreCleanup.MusicDetachedPanel then CoreCleanup.MusicDetachedPanel.Visible = false end
		if CoreCleanup.SetMusicDockHighlight then CoreCleanup.SetMusicDockHighlight(false) end
		refreshPlaylist()
		if CoreCleanup.OnMusicChanged then CoreCleanup.OnMusicChanged(CoreCleanup.MusicState) end
	end

	mUI.detachMusic = function(animated, screenPos)
		mUI.docked = false
		local h = listOpen and HUD_OPEN_H or HUD_COLLAPSED_H
		musicHudOuter.Parent = musicHudGui
		musicHudOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		if mUI.shadow then mUI.shadow.Visible = true end
		if mUI.closeBtn then mUI.closeBtn.Visible = true end
		if mUI.dragHint then mUI.dragHint.Visible = false end
		if CoreCleanup.MusicDetachedPanel then CoreCleanup.MusicDetachedPanel.Visible = true end
		if CoreCleanup.MusicDockHost then CoreCleanup.MusicDockHost.Size = UDim2.new(1, 0, 0, 320) end
		if screenPos then
			musicHudGui.Enabled = true
			musicHudOuter.Visible = true
			musicHudMain.GroupTransparency = 0
			musicHudMain.BackgroundTransparency = getHudGlassAlpha()
			musicHudOuter.Position = UDim2.fromOffset(screenPos.X, screenPos.Y + h * 0.5 - 22)
			uiTween(musicHudOuter, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(344, h) })
			pcall(function() BlueSix:PlaySFX("open", 1.08, 0.7) end)
		else
			musicHudOuter.Size = UDim2.fromOffset(344, h)
			setMusicHudOpen(true, not animated)
		end
		refreshPlaylist()
		if CoreCleanup.OnMusicChanged then CoreCleanup.OnMusicChanged(CoreCleanup.MusicState) end
	end

	if mUI.head and UserInputService then
		mUI.head.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				mUI.dragging = true
				mUI.dStart = i.Position
				mUI.pStart = musicHudOuter.Position
			end
		end)
		coreConnect(UserInputService.InputChanged, function(i)
			if not mUI.dragging then return end
			if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
			if mUI.docked then
				if (i.Position - mUI.dStart).Magnitude >= 16 then
					local mp = getMouseScreenPos()
					mUI.detachMusic(false, mp)
					if BlueSix.Options.HUD_Music then BlueSix.Options.HUD_Music:Set(true, true) end
					mUI.dStart = i.Position
					mUI.pStart = musicHudOuter.Position
				end
			else
				local d = i.Position - mUI.dStart
				musicHudOuter.Position = UDim2.new(mUI.pStart.X.Scale, mUI.pStart.X.Offset + d.X, mUI.pStart.Y.Scale, mUI.pStart.Y.Offset + d.Y)
				if CoreCleanup.SetMusicDockHighlight then
					CoreCleanup.SetMusicDockHighlight(mUI.isOverDock(getMouseScreenPos()))
				end
			end
		end)
		coreConnect(UserInputService.InputEnded, function(i)
			if not mUI.dragging then return end
			if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then return end
			mUI.dragging = false
			if not mUI.docked and mUI.isOverDock(getMouseScreenPos()) then
				mUI.dockMusic()
				pcall(function() BlueSix:PlaySFX("toggle_on", 1.05, 0.75) end)
				if BlueSix.Options.HUD_Music then BlueSix.Options.HUD_Music:Set(false, true) end
			elseif CoreCleanup.SetMusicDockHighlight then
				CoreCleanup.SetMusicDockHighlight(false)
			end
		end)
	end

	CoreCleanup.DockMusicHud = function()
		mUI.dockMusic()
		if BlueSix.Options.HUD_Music then BlueSix.Options.HUD_Music:Set(false, true) end
	end
	CoreCleanup.SetMusicHud = function(on)
		if on then
			mUI.detachMusic(true)
		else
			mUI.dockMusic()
		end
	end
	MusicHudRef.Gui = musicHudGui
	MusicHudRef.Outer = musicHudOuter
	MusicHudRef.IsActive = function()
		return musicHudOuter and musicHudOuter.Parent ~= nil and (mUI.docked or (musicHudGui and musicHudGui.Enabled))
	end
	MusicHudRef.Head = mUI.head
	MusicHudRef.IsDocked = function() return mUI.docked end
	mUI.dockMusic()
	MusicHudRef.PlayPauseBtn = mUI.playPauseBtn
	MusicHudRef.SetPlaying = setPlayIcon
	MusicHudRef.TimeL = timeL
	MusicHudRef.TimeR = timeR
	MusicHudRef.ScrubFill = scrubFill
	MusicHudRef.VizBars = vizBars
	MusicHudRef.Title = mTitle
	MusicHudRef.Artist = mArtist
	MusicHudRef.InfoClip = infoClip
	MusicHudRef.FmtClock = fmtClock
	end)() end

	-- =====================================================================
	-- Web HUD (Real Interactive Chromium CDP WebView + Reader fallback)
	-- =====================================================================
	do (function()
	local BOOKMARKS_PATH = BlueSix.Folder .. "/browser_bookmarks.json"
	local WEB_CACHE_DIR = BlueSix.Folder .. "/web_cache"
	local WEB_LOCAL_URL = "http://127.0.0.1:17420"
	local WEB_CLOUD_URL = "https://bluesix-yt-bridge.onrender.com"
	local webActiveBridgeUrl = WEB_LOCAL_URL
	local webBridgeKind = "none" -- "local" | "cloud" | "none"
	local webAdGuard = false
	local DEFAULT_BOOKMARKS = {
		{ name = "Google", url = "https://www.google.com" },
		{ name = "YouTube", url = "https://www.youtube.com" },
		{ name = "Wikipedia", url = "https://en.wikipedia.org/wiki/Roblox" },
		{ name = "GitHub", url = "https://github.com/EQWTQWSd/BlueSix-Library" },
		{ name = "Roblox Docs", url = "https://create.roblox.com/docs" },
	}
	local webReqFn = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (typeof(syn) == "table" and typeof(syn.request) == "function" and syn.request)
		or (typeof(http) == "table" and typeof(http.request) == "function" and http.request)
	local webGetAsset = (typeof(getcustomasset) == "function" and getcustomasset)
		or (typeof(getsynasset) == "function" and getsynasset)

	local webBookmarks = {}
	local function loadWebBookmarks()
		local loaded = false
		if hasFs then
			pcall(function()
				if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
				if isfile(BOOKMARKS_PATH) then
					local d = HttpService:JSONDecode(readfile(BOOKMARKS_PATH))
					if type(d) == "table" and #d > 0 then webBookmarks = d; loaded = true end
				end
			end)
		end
		if not loaded then
			for _, b in ipairs(DEFAULT_BOOKMARKS) do table.insert(webBookmarks, { name = b.name, url = b.url }) end
		end
	end
	local function saveWebBookmarks()
		if not hasFs then return end
		pcall(function()
			if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
			writefile(BOOKMARKS_PATH, HttpService:JSONEncode(webBookmarks))
		end)
	end
	loadWebBookmarks()

	local function webHttpRaw(pathAndQuery, baseOverride)
		local url = (baseOverride or webActiveBridgeUrl) .. pathAndQuery
		if webReqFn then
			local ok, res = pcall(function()
				return webReqFn({ Url = url, Method = "GET", Headers = { ["Accept"] = "application/json" } })
			end)
			if ok and type(res) == "table" then
				local code = tonumber(res.StatusCode or res.status_code or 0) or 0
				return res.Body or res.body, code, ""
			end
			return nil, 0, tostring(res)
		end
		local ok, body = pcall(function() return game:HttpGet(url) end)
		return (ok and type(body) == "string") and body or nil, ok and 200 or 0, (not ok and tostring(body) or "")
	end

	local function webHttpJson(pathAndQuery, baseOverride)
		local body, code, errStr = webHttpRaw(pathAndQuery, baseOverride)
		if type(body) == "string" and #body > 0 then
			local ok, d = pcall(function() return HttpService:JSONDecode(body) end)
			if ok and type(d) == "table" then return d end
		end
		return {
			ok = false,
			_netErr = true,
			error = (code and code > 0) and ("HTTP " .. tostring(code)) or tostring((errStr and errStr ~= "") and errStr or "Connection failed"),
		}
	end

	local function checkWebBridgeCaps()
		local dl = webHttpJson("/health", WEB_LOCAL_URL)
		if type(dl) == "table" and dl.ok == true and (dl.native_webview == true or dl.webview == true) then
			webActiveBridgeUrl = WEB_LOCAL_URL
			webBridgeKind = "local"
			webAdGuard = dl.adguard == true
			return dl.native_webview == true, dl.webview == true, "local", webAdGuard
		end
		local dc = webHttpJson("/health", WEB_CLOUD_URL)
		if type(dc) == "table" and dc.ok == true and dc.webview == true then
			webActiveBridgeUrl = WEB_CLOUD_URL
			webBridgeKind = "cloud"
			webAdGuard = dc.adguard == true
			return false, true, "cloud", webAdGuard
		end
		webBridgeKind = "none"
		webAdGuard = false
		return false, false, "none", false
	end

	local function decodeHtmlEntities(s)
		return (tostring(s or "")
			:gsub("&amp;", "&")
			:gsub("&lt;", "<")
			:gsub("&gt;", ">")
			:gsub("&quot;", '"')
			:gsub("&#39;", "'")
			:gsub("&nbsp;", " ")
			:gsub("&#(%d+);", function(n)
				local code = tonumber(n)
				return (code and code >= 32 and code < 127) and string.char(code) or " "
			end))
	end

	local function normalizeWebInput(raw, useWebView)
		local s = tostring(raw or ""):match("^%s*(.-)%s*$")
		if s == "" then return nil end
		if s:match("^https?://") then return s end
		if not s:find("%s") and s:find("%.") then return "https://" .. s end
		if useWebView then
			return "https://www.google.com/search?q=" .. urlEncode(s)
		end
		return "https://lite.duckduckgo.com/lite/?q=" .. urlEncode(s)
	end

	local function resolveHref(baseUrl, href)
		if type(href) ~= "string" or href == "" or href:match("^javascript:") or href:match("^#") then return nil end
		if href:match("^https?://") then return href end
		local origin = baseUrl:match("^(https?://[^/]+)") or ""
		if href:sub(1, 2) == "//" then return "https:" .. href end
		if href:sub(1, 1) == "/" then return origin .. href end
		return origin .. "/" .. href
	end

	local webSizePresets = {
		{ label = "S", w = 460, h = 376 },
		{ label = "M", w = 620, h = 456 },
		{ label = "L", w = 780, h = 548 },
		{ label = "XL", w = 940, h = 640 },
	}
	local webSizeIdx = 2
	local webHistory, webHistPos = {}, 0
	local webCurUrl = ""
	local webNavSeq = 0
	local webMode = "text" -- "native" (60fps OS overlay) | "stream" (in-game CDP JPEG) | "text" (HTML reader)
	local webLiveMode = false
	local webLastSeq = 0
	local webPollActive = false
	local webBoostUntil = 0
	local webCloseToken = 0
	local webClosing = false
	local webNativeUsed = false
	local webStreamUsed = false
	local webNativeOpenAfter = 0
	local webNativeSyncInFlight = false
	local webNativeSyncPending = nil
	local webNativeLastKey = ""
	local webNativeLastSent = 0
	local webScrollAccum = 0
	local webScrollFlushScheduled = false
	local webSessionId = tostring(os.time()) .. "_" .. tostring(math.random(10000, 99999))

	local function getViewportTargetSize()
		local p = webSizePresets[webSizeIdx] or webSizePresets[2]
		local cw, ch = math.max(p.w - 20, 100), math.max(p.h - 168, 80)
		local scale = math.min(1.25, 1120 / cw, 720 / ch)
		return math.floor(cw * scale + 0.5), math.floor(ch * scale + 0.5)
	end

	local webGui, webMain, setWebOpen, webOuter = makeFloatingHUD("BlueSixWebHUD", "Web Browser", 620, 456, UDim2.new(0.50, 0, 0.48, 0), function()
		if BlueSix.Options.HUD_Web then BlueSix.Options.HUD_Web:Set(false) end
	end)

	local webNavigate -- forward-declared
	local refreshWebBookmarks -- forward-declared
	local applyWebModeUI -- forward-declared
	local startWebPoll -- forward-declared
	local applyWebState -- forward-declared
	local webGoBtn -- forward-declared
	local webStarBtn, webSizeBtn, webLiveBtn, webModeBtn
	local getWebNormRect -- forward-declared
	local sendNativeSync -- forward-declared
	local webStarIcon = nil
	local webIconBtns = {}
	local function makeWebIconBtn(parent, iconName, pos, size, onClick, iconSz)
		local btn = makePillButton(parent, "", pos, size, onClick)
		local sz = iconSz or 14
		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.BackgroundTransparency = 1
		ico.AnchorPoint = Vector2.new(0.5, 0.5)
		ico.Position = UDim2.fromScale(0.5, 0.5)
		ico.Size = UDim2.fromOffset(sz, sz)
		ico.ScaleType = Enum.ScaleType.Fit
		ico.Image = BlueSix:GetIcon(iconName) or ""
		ico.ImageColor3 = BlueSix.Theme.Text
		ico.ImageTransparency = 0.08
		ico.ZIndex = btn.ZIndex + 1
		ico.Parent = btn
		table.insert(webIconBtns, { ico = ico, isStar = (iconName == "w_star") })
		return btn, ico
	end

	-- Toolbar row
	local webBackBtn = makeWebIconBtn(webMain, "w_back", UDim2.fromOffset(10, 46), UDim2.fromOffset(26, 28), function()
		if webMode == "native" then
			task.spawn(function() applyWebState(webHttpJson("/web/native/back")) end)
		elseif webMode == "stream" then
			webBoostUntil = os.clock() + 3.5
			task.spawn(function() applyWebState(webHttpJson("/web/back")) end)
		elseif webHistPos > 1 then
			webHistPos -= 1
			webNavigate(webHistory[webHistPos], true)
		end
	end, 14)
	local webFwdBtn = makeWebIconBtn(webMain, "w_fwd", UDim2.fromOffset(40, 46), UDim2.fromOffset(26, 28), function()
		if webMode == "native" then
			task.spawn(function() applyWebState(webHttpJson("/web/native/fwd")) end)
		elseif webMode == "stream" then
			webBoostUntil = os.clock() + 3.5
			task.spawn(function() applyWebState(webHttpJson("/web/fwd")) end)
		elseif webHistPos < #webHistory then
			webHistPos += 1
			webNavigate(webHistory[webHistPos], true)
		end
	end, 14)
	makeWebIconBtn(webMain, "w_reload", UDim2.fromOffset(70, 46), UDim2.fromOffset(26, 28), function()
		if webMode == "native" then
			task.spawn(function() applyWebState(webHttpJson("/web/native/reload")) end)
		elseif webMode == "stream" then
			webBoostUntil = os.clock() + 4.0
			task.spawn(function() applyWebState(webHttpJson("/web/reload")) end)
		elseif webCurUrl ~= "" then
			webNavigate(webCurUrl, true)
		end
	end, 13)
	local webUrlBox = makeSearchBox(webMain, "Enter URL or search Google...", UDim2.fromOffset(100, 46), UDim2.new(1, -262, 0, 28))
	webGoBtn = makePillButton(webMain, "Go", UDim2.new(1, -158, 0, 46), UDim2.fromOffset(36, 28), function()
		local u = normalizeWebInput(webUrlBox.Text, webMode ~= "text")
		if u then webNavigate(u, false) end
	end)
	webLiveBtn = makePillButton(webMain, "Live", UDim2.new(1, -162, 0, 46), UDim2.fromOffset(40, 28), function()
		webLiveMode = not webLiveMode
		setPillActive(webLiveBtn, webLiveMode)
	end)
	webModeBtn = makePillButton(webMain, "Text", UDim2.new(1, -118, 0, 46), UDim2.fromOffset(48, 28), function()
		if webMode == "native" then
			webNativeLastKey = "0"
			sendNativeSync(0, 0, 0, 0, false)
			local sid = urlEncode(webSessionId)
			task.spawn(function()
				webHttpJson("/web/native/close?sid=" .. sid)
				local _, hasStream = checkWebBridgeCaps()
				if hasStream then
					webMode = "stream"
				else
					webMode = "text"
				end
				applyWebModeUI()
				webNavigate(webCurUrl ~= "" and webCurUrl or DEFAULT_BOOKMARKS[1].url, webMode == "text")
				if webMode == "stream" then startWebPoll() end
			end)
		elseif webMode == "stream" then
			local sid = urlEncode(webSessionId)
			task.spawn(function() webHttpJson("/web/close?sid=" .. sid) end)
			webMode = "text"
			applyWebModeUI()
			if webCurUrl ~= "" then webNavigate(webCurUrl, true) end
		else
			task.spawn(function()
				local hasNative, hasStream = checkWebBridgeCaps()
				if hasNative then
					webMode = "native"
					webNativeLastKey = ""
					webNativeOpenAfter = os.clock() + 0.05
					applyWebModeUI()
					webNavigate(webCurUrl ~= "" and webCurUrl or DEFAULT_BOOKMARKS[1].url, false)
					startWebPoll()
				elseif hasStream then
					webMode = "stream"
					applyWebModeUI()
					webNavigate(webCurUrl ~= "" and webCurUrl or DEFAULT_BOOKMARKS[1].url, false)
					startWebPoll()
				else
					BlueSix:Notify({ Title = "WebView Offline", Content = "Start Local Bridge (v1.4.0) with Edge/Chrome", Duration = 3.5, Sound = "error" })
				end
			end)
		end
	end)
	webStarBtn, webStarIcon = makeWebIconBtn(webMain, "w_star", UDim2.new(1, -66, 0, 46), UDim2.fromOffset(26, 28), function()
		if webCurUrl == "" then return end
		local found = nil
		for i, b in ipairs(webBookmarks) do
			if b.url == webCurUrl then found = i; break end
		end
		if found then
			table.remove(webBookmarks, found)
			BlueSix:Notify({ Title = "Bookmark", Content = "Removed bookmark", Duration = 2 })
		else
			local host = webCurUrl:match("^https?://([^/]+)") or "Page"
			host = host:gsub("^www%.", "")
			table.insert(webBookmarks, { name = host:sub(1, 16), url = webCurUrl })
			BlueSix:Notify({ Title = "Bookmark", Content = "Saved " .. host, Duration = 2 })
		end
		saveWebBookmarks()
		refreshWebBookmarks()
	end)
	webSizeBtn = makePillButton(webMain, "M", UDim2.new(1, -36, 0, 46), UDim2.fromOffset(26, 28), function()
		webSizeIdx = (webSizeIdx % #webSizePresets) + 1
		local p = webSizePresets[webSizeIdx]
		webSizeBtn.Text = p.label
		uiTween(webOuter, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(p.w, p.h) })
		if webMode == "stream" then
			local vw, vh = getViewportTargetSize()
			webBoostUntil = os.clock() + 3.0
			task.delay(0.15, function()
				task.spawn(function()
					applyWebState(webHttpJson(string.format("/web/resize?w=%d&h=%d", vw, vh)))
				end)
			end)
		end
	end)
	webUrlBox.FocusLost:Connect(function(enter)
		if enter then
			local u = normalizeWebInput(webUrlBox.Text, webMode ~= "text")
			if u then webNavigate(u, false) end
		end
	end)

	-- Persistent Bookmarks bar
	local webBmBar = Instance.new("ScrollingFrame")
	webBmBar.Active = true
	webBmBar.BackgroundTransparency = 1
	webBmBar.BorderSizePixel = 0
	webBmBar.Position = UDim2.fromOffset(10, 79)
	webBmBar.Size = UDim2.new(1, -20, 0, 24)
	webBmBar.ScrollBarThickness = 0
	webBmBar.ScrollingDirection = Enum.ScrollingDirection.X
	webBmBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	webBmBar.CanvasSize = UDim2.new()
	webBmBar.ZIndex = 3
	webBmBar.Parent = webMain
	local wbmLayout = Instance.new("UIListLayout")
	wbmLayout.FillDirection = Enum.FillDirection.Horizontal
	wbmLayout.Padding = UDim.new(0, 5)
	wbmLayout.Parent = webBmBar

	refreshWebBookmarks = function()
		for _, ch in ipairs(webBmBar:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		local isBookmarked = false
		for idx, bm in ipairs(webBookmarks) do
			if bm.url == webCurUrl then isBookmarked = true end
			local w = math.max(58, #bm.name * 7 + 16)
			local btn = makePillButton(webBmBar, bm.name, UDim2.new(), UDim2.fromOffset(w, 22), function()
				webNavigate(bm.url, false)
			end)
			btn.LayoutOrder = idx
			setPillActive(btn, bm.url == webCurUrl)
		end
		setPillActive(webStarBtn, isBookmarked)
		if webStarIcon then
			webStarIcon.ImageColor3 = isBookmarked and Color3.fromRGB(251, 191, 36) or BlueSix.Theme.Text
		end
	end

	-- Real Chromium WebView Viewport
	local webViewWrap = Instance.new("Frame")
	webViewWrap.Name = "WebViewWrap"
	webViewWrap.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
	webViewWrap.BorderSizePixel = 0
	webViewWrap.ClipsDescendants = true
	webViewWrap.Position = UDim2.fromOffset(10, 108)
	webViewWrap.Size = UDim2.new(1, -20, 1, -168)
	webViewWrap.Visible = false
	webViewWrap.ZIndex = 3
	webViewWrap.Parent = webMain
	local wvwCorner = Instance.new("UICorner"); wvwCorner.CornerRadius = UDim.new(0, 11); wvwCorner.Parent = webViewWrap

	local webViewHit = Instance.new("ImageButton")
	webViewHit.Name = "WebViewHit"
	webViewHit.AutoButtonColor = false
	webViewHit.BackgroundTransparency = 1
	webViewHit.Size = UDim2.fromScale(1, 1)
	webViewHit.ScaleType = Enum.ScaleType.Stretch
	webViewHit.ImageColor3 = Color3.new(1, 1, 1)
	webViewHit.ImageTransparency = 0
	webViewHit.Image = ""
	webViewHit.ZIndex = 4
	webViewHit.Parent = webViewWrap
	local wvhCorner = Instance.new("UICorner"); wvhCorner.CornerRadius = UDim.new(0, 11); wvhCorner.Parent = webViewHit

	local clickDot = Instance.new("Frame")
	clickDot.AnchorPoint = Vector2.new(0.5, 0.5)
	clickDot.BackgroundColor3 = BlueSix.Theme.Accent
	clickDot.BackgroundTransparency = 1
	clickDot.Size = UDim2.fromOffset(16, 16)
	clickDot.BorderSizePixel = 0
	clickDot.ZIndex = 6
	clickDot.Parent = webViewWrap
	local cdCorner = Instance.new("UICorner"); cdCorner.CornerRadius = UDim.new(1, 0); cdCorner.Parent = clickDot

	local webLoadingLbl = Instance.new("TextLabel")
	webLoadingLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	webLoadingLbl.Position = UDim2.fromScale(0.5, 0.5)
	webLoadingLbl.Size = UDim2.fromOffset(180, 32)
	webLoadingLbl.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
	webLoadingLbl.BackgroundTransparency = 0.25
	webLoadingLbl.Font = Enum.Font.GothamMedium
	webLoadingLbl.TextSize = 12
	webLoadingLbl.TextColor3 = BlueSix.Theme.Text
	webLoadingLbl.Text = "Loading WebView..."
	webLoadingLbl.ZIndex = 5
	webLoadingLbl.Parent = webViewWrap
	local wllCorner = Instance.new("UICorner"); wllCorner.CornerRadius = UDim.new(1, 0); wllCorner.Parent = webLoadingLbl

	-- Bottom Interaction Bar (WebView mode only: type text safely without triggering Roblox WASD)
	local webInputBar = Instance.new("Frame")
	webInputBar.Name = "WebInputBar"
	webInputBar.BackgroundTransparency = 1
	webInputBar.Position = UDim2.new(0, 10, 1, -54)
	webInputBar.Size = UDim2.new(1, -20, 0, 26)
	webInputBar.Visible = false
	webInputBar.ZIndex = 3
	webInputBar.Parent = webMain

	local webTypeBox = makeSearchBox(webInputBar, "Type into webpage & press Enter...", UDim2.fromOffset(0, 0), UDim2.new(1, -124, 1, 0))
	local function sendWebType(withEnter)
		local txt = webTypeBox.Text
		if txt == "" and not withEnter then return end
		webTypeBox.Text = ""
		webBoostUntil = os.clock() + 3.5
		task.spawn(function()
			if txt == "" and withEnter then
				applyWebState(webHttpJson("/web/key?key=Enter"))
			else
				applyWebState(webHttpJson("/web/type?text=" .. urlEncode(txt) .. "&enter=" .. (withEnter and "1" or "0")))
			end
		end)
	end
	webTypeBox.FocusLost:Connect(function(enter)
		if enter then sendWebType(true) end
	end)
	makeWebIconBtn(webInputBar, "w_enter", UDim2.new(1, -120, 0, 0), UDim2.fromOffset(26, 26), function() sendWebType(true) end, 14)
	makeWebIconBtn(webInputBar, "w_backspace", UDim2.new(1, -90, 0, 0), UDim2.fromOffset(26, 26), function()
		webBoostUntil = os.clock() + 3.0
		task.spawn(function() applyWebState(webHttpJson("/web/key?key=Backspace")) end)
	end, 14)
	makeWebIconBtn(webInputBar, "w_up", UDim2.new(1, -60, 0, 0), UDim2.fromOffset(26, 26), function()
		webBoostUntil = os.clock() + 2.5
		task.spawn(function() applyWebState(webHttpJson("/web/scroll?x=0.5&y=0.5&dy=-340")) end)
	end, 14)
	makeWebIconBtn(webInputBar, "w_down", UDim2.new(1, -30, 0, 0), UDim2.fromOffset(26, 26), function()
		webBoostUntil = os.clock() + 2.5
		task.spawn(function() applyWebState(webHttpJson("/web/scroll?x=0.5&y=0.5&dy=340")) end)
	end, 14)

	-- Content Reader ScrollingFrame (fallback when Local Bridge offline or user picks Text mode)
	local webScroll = Instance.new("ScrollingFrame")
	webScroll.Active = true
	webScroll.BackgroundColor3 = BlueSix.Theme.Surface
	webScroll.BackgroundTransparency = 0.955
	webScroll.BorderSizePixel = 0
	webScroll.Position = UDim2.fromOffset(10, 108)
	webScroll.Size = UDim2.new(1, -20, 1, -138)
	webScroll.ScrollBarThickness = 3
	webScroll.ScrollBarImageColor3 = BlueSix.Theme.SubText
	webScroll.ScrollBarImageTransparency = 0.5
	webScroll.CanvasSize = UDim2.new()
	webScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	webScroll.ZIndex = 3
	webScroll.Parent = webMain
	local wsc = Instance.new("UICorner"); wsc.CornerRadius = UDim.new(0, 11); wsc.Parent = webScroll
	local wsl = Instance.new("UIListLayout"); wsl.SortOrder = Enum.SortOrder.LayoutOrder; wsl.Padding = UDim.new(0, 6); wsl.Parent = webScroll
	local wsp = Instance.new("UIPadding")
	wsp.PaddingTop = UDim.new(0, 10); wsp.PaddingBottom = UDim.new(0, 10)
	wsp.PaddingLeft = UDim.new(0, 12); wsp.PaddingRight = UDim.new(0, 12)
	wsp.Parent = webScroll

	local webStatusLbl = Instance.new("TextLabel")
	webStatusLbl.BackgroundTransparency = 1
	webStatusLbl.Position = UDim2.new(0, 12, 1, -24)
	webStatusLbl.Size = UDim2.new(1, -104, 0, 18)
	webStatusLbl.Font = Enum.Font.Gotham
	webStatusLbl.TextSize = 10
	webStatusLbl.TextTruncate = Enum.TextTruncate.AtEnd
	webStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	webStatusLbl.TextColor3 = BlueSix.Theme.SubText
	webStatusLbl.Text = "Ready — pick a bookmark or enter a URL"
	webStatusLbl.ZIndex = 3
	webStatusLbl.Parent = webMain

	makePillButton(webMain, "Copy URL", UDim2.new(1, -84, 1, -26), UDim2.fromOffset(74, 20), function()
		if webCurUrl ~= "" and typeof(setclipboard) == "function" then
			pcall(setclipboard, webCurUrl)
			BlueSix:Notify({ Title = "Web Browser", Content = "Copied URL to clipboard", Duration = 2 })
		end
	end)

	applyWebModeUI = function()
		local isNative = (webMode == "native")
		local isStream = (webMode == "stream")
		webViewWrap.Visible = isNative or isStream
		webViewWrap.Size = isNative and UDim2.new(1, -20, 1, -138) or UDim2.new(1, -20, 1, -168)
		webViewHit.Visible = isStream
		webInputBar.Visible = isStream
		webLiveBtn.Visible = isStream
		webScroll.Visible = (webMode == "text")
		if isStream then
			webUrlBox.Size = UDim2.new(1, -306, 0, 28)
			if webGoBtn then webGoBtn.Position = UDim2.new(1, -202, 0, 46) end
			webLoadingLbl.Text = "Loading WebView..."
			webLoadingLbl.Visible = (webLastSeq == 0)
		else
			webUrlBox.Size = UDim2.new(1, -262, 0, 28)
			if webGoBtn then webGoBtn.Position = UDim2.new(1, -158, 0, 46) end
			if isNative then
				webLoadingLbl.Text = "60 FPS Native WebView"
				webLoadingLbl.Visible = true
			end
		end
		webModeBtn.Text = isNative and "60fps" or (isStream and "Stream" or "Text")
		setPillActive(webModeBtn, isNative or isStream)
		setPillActive(webLiveBtn, webLiveMode)
	end

	local function loadFrameAsset(relPath, seq)
		if not webGetAsset then return nil end
		if hasFs and relPath and relPath ~= "" and isfile(relPath) then
			local okA, id = pcall(webGetAsset, relPath)
			if okA and type(id) == "string" and id ~= "" then return id end
		end
		if hasFs and seq and seq > 0 then
			local raw, code = webHttpRaw("/web/frame?seq=" .. tostring(seq))
			if code == 200 and type(raw) == "string" and #raw > 256 then
				pcall(function()
					if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
					if not isfolder(WEB_CACHE_DIR) then makefolder(WEB_CACHE_DIR) end
					local rel = WEB_CACHE_DIR .. "/f_" .. tostring(seq) .. ".jpg"
					writefile(rel, raw)
					relPath = rel
				end)
				local okA, id = pcall(webGetAsset, relPath)
				if okA and type(id) == "string" and id ~= "" then return id end
			end
		end
		return nil
	end

	applyWebState = function(st)
		if type(st) ~= "table" then return end
		if not st.ok then
			if st.error and st.error ~= "" then
				webLoadingLbl.Visible = false
				webStatusLbl.Text = "WebView error: " .. tostring(st.error)
			end
			return
		end
		if type(st.error) == "string" and st.error ~= "" then
			webLoadingLbl.Visible = false
			webStatusLbl.Text = "WebView error: " .. st.error
			return
		end
		if st.starting == true then
			if webMode == "native" then
				webLoadingLbl.Visible = true
				webLoadingLbl.Text = "Starting 60 FPS WebView..."
				webStatusLbl.Text = "○ Starting 60 FPS WebView..."
			else
				webLoadingLbl.Visible = (webLastSeq == 0)
				webLoadingLbl.Text = "Starting Edge WebView..."
				webStatusLbl.Text = "○ Starting Edge WebView..."
			end
			return
		end
		if st.active == false then
			if type(st.error) == "string" and st.error ~= "" then
				webLoadingLbl.Visible = false
				webStatusLbl.Text = "WebView error: " .. st.error
			end
			return
		end
		if webMode == "stream" then
			local seq = tonumber(st.seq) or 0
			if seq > 0 and seq ~= webLastSeq then
				local asset = loadFrameAsset(st.relPath, seq)
				if asset then
					webLastSeq = seq
					webViewHit.Image = asset
					webLoadingLbl.Visible = false
				end
			end
		elseif webMode == "native" then
			webLoadingLbl.Text = "60 FPS Native WebView"
			webLoadingLbl.Visible = true
		end
		if type(st.url) == "string" and st.url ~= "" and st.url ~= "about:blank" then
			if st.url ~= webCurUrl then
				webCurUrl = st.url
				if not webUrlBox:IsFocused() then
					webUrlBox.Text = st.url
				end
				refreshWebBookmarks()
			end
		end
		setPillActive(webBackBtn, st.canBack == true)
		setPillActive(webFwdBtn, st.canFwd == true)
		local titleTxt = (type(st.title) == "string" and st.title ~= "") and st.title or webCurUrl
		local modeTag = (webMode == "native") and "60 FPS" or ((webBridgeKind == "cloud") and "Cloud WebView" or "Local WebView")
		local agTag = webAdGuard and " • AdGuard" or ""
		webStatusLbl.Text = (st.loading and "○ Loading • " or ("● " .. modeTag .. agTag .. " • ")) .. tostring(titleTxt)
	end

	startWebPoll = function()
		if webPollActive then return end
		webPollActive = true
		task.spawn(function()
			local netFails = 0
			while webGui.Enabled and webMode ~= "text" and not BlueSix.Unloaded do
				local curMode = webMode
				local ep = (curMode == "native") and "/web/native/state" or (webLiveMode and "/web/state?live=1" or "/web/state")
				local st = webHttpJson(ep)
				if st and not st._netErr then
					netFails = 0
					if webMode == curMode then applyWebState(st) end
				else
					netFails += 1
					if netFails >= 3 then
						webStatusLbl.Text = "WebView error: " .. tostring(st and st.error or "bridge offline") .. " — switching to Text mode"
						webMode = "text"
						applyWebModeUI()
						break
					end
				end
				if curMode == "native" then
					task.wait(1.2)
				else
					local fast = webLiveMode or os.clock() < webBoostUntil
					task.wait(fast and 0.28 or 1.2)
				end
			end
			webPollActive = false
		end)
	end

	getWebNormRect = function()
		local gAp = webGui.AbsolutePosition
		local ap = webViewWrap.AbsolutePosition - gAp
		if not webGui.IgnoreGuiInset then
			ap = ap + getGuiInsetVec()
		end
		local as = webViewWrap.AbsoluteSize
		local vp = webGui.AbsoluteSize
		if (vp.X <= 0 or vp.Y <= 0) and Workspace and Workspace.CurrentCamera then
			vp = Workspace.CurrentCamera.ViewportSize
		end
		if vp.X <= 0 or vp.Y <= 0 or as.X <= 0 or as.Y <= 0 then
			return 0.15, 0.20, 0.50, 0.50, false
		end
		local rx = math.clamp(ap.X / vp.X, 0, 0.95)
		local ry = math.clamp(ap.Y / vp.Y, 0, 0.95)
		local rw = math.clamp(as.X / vp.X, 0.08, 1)
		local rh = math.clamp(as.Y / vp.Y, 0.08, 1)
		return rx, ry, rw, rh, true
	end

	sendNativeSync = function(rx, ry, rw, rh, vis)
		webNativeSyncPending = { rx = rx, ry = ry, rw = rw, rh = rh, vis = vis and 1 or 0 }
		if webNativeSyncInFlight then return end
		webNativeSyncInFlight = true
		task.spawn(function()
			while webNativeSyncPending do
				local p = webNativeSyncPending
				webNativeSyncPending = nil
				local q = string.format(
					"/web/native/sync?rx=%.4f&ry=%.4f&rw=%.4f&rh=%.4f&vis=%d&sid=%s",
					p.rx, p.ry, p.rw, p.rh, p.vis, urlEncode(webSessionId)
				)
				webHttpJson(q)
			end
			webNativeSyncInFlight = false
		end)
	end

	if RunService then
		coreConnect(RunService.RenderStepped, function()
			if BlueSix.Unloaded or webMode ~= "native" then return end
			local now = os.clock()
			local wantVis = (not webClosing) and webGui.Enabled and webOuter.Visible and (now >= webNativeOpenAfter)
			if wantVis then
				local rx, ry, rw, rh, ok = getWebNormRect()
				if not ok then return end
				local key = string.format("%.4f,%.4f,%.4f,%.4f,1", rx, ry, rw, rh)
				if key ~= webNativeLastKey then
					local visChanged = (webNativeLastKey == "0" or webNativeLastKey == "")
					if visChanged or (now - webNativeLastSent) >= 0.03 then
						webNativeLastKey = key
						webNativeLastSent = now
						sendNativeSync(rx, ry, rw, rh, true)
					end
				end
			else
				if webNativeLastKey ~= "0" then
					webNativeLastKey = "0"
					webNativeLastSent = now
					sendNativeSync(0, 0, 0, 0, false)
				end
			end
		end)
	end

	-- Align GetMouseLocation() with webViewHit even when parented under CoreGui/RobloxGui (guiAbsPos = 0, -58)
	local function getWebNormPos()
		local mp = getMouseScreenPos()
		local gAp = webGui.AbsolutePosition
		local ap = webViewHit.AbsolutePosition - gAp
		if not webGui.IgnoreGuiInset then
			local inset = getGuiInsetVec()
			ap = ap + inset
		end
		local as = webViewHit.AbsoluteSize
		if as.X <= 0 or as.Y <= 0 then return nil, nil, false end
		local inside = mp.X >= ap.X and mp.X <= ap.X + as.X and mp.Y >= ap.Y and mp.Y <= ap.Y + as.Y
		local nx = math.clamp((mp.X - ap.X) / as.X, 0, 1)
		local ny = math.clamp((mp.Y - ap.Y) / as.Y, 0, 1)
		return nx, ny, inside
	end

	-- Pointer clicks (left & right) directly on the live webpage (Stream mode only)
	webViewHit.InputBegan:Connect(function(inp)
		if webMode ~= "stream" then return end
		local btn = nil
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then btn = "left"
		elseif inp.UserInputType == Enum.UserInputType.MouseButton2 then btn = "right" end
		if not btn then return end
		local nx, ny = getWebNormPos()
		if not nx then return end
		clickDot.Position = UDim2.fromScale(nx, ny)
		clickDot.Size = UDim2.fromOffset(8, 8)
		clickDot.BackgroundTransparency = 0.25
		uiTween(clickDot, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1 })
		webBoostUntil = os.clock() + 3.5
		task.spawn(function()
			applyWebState(webHttpJson(string.format("/web/click?x=%.4f&y=%.4f&btn=%s", nx, ny, btn)))
		end)
	end)

	-- Debounced mouse wheel scrolling when hovering the live webpage (Stream mode only)
	if UserInputService then
		coreConnect(UserInputService.InputChanged, function(inp)
			if inp.UserInputType ~= Enum.UserInputType.MouseWheel then return end
			if not (webGui.Enabled and webMode == "stream") then return end
			local nx, ny, inside = getWebNormPos()
			if not nx or not inside then return end
			webScrollAccum += (-inp.Position.Z) * 180
			webBoostUntil = os.clock() + 2.5
			if not webScrollFlushScheduled then
				webScrollFlushScheduled = true
				task.delay(0.09, function()
					local dy = webScrollAccum
					webScrollAccum = 0
					webScrollFlushScheduled = false
					if dy ~= 0 and webMode == "stream" then
						task.spawn(function()
							applyWebState(webHttpJson(string.format("/web/scroll?x=%.4f&y=%.4f&dy=%.0f", nx, ny, dy)))
						end)
					end
				end)
			end
		end)
	end

	local function clearWebContent()
		for _, ch in ipairs(webScroll:GetChildren()) do
			if ch:IsA("TextLabel") or ch:IsA("TextButton") then ch:Destroy() end
		end
	end

	local function addWebText(order, text, size, bold, col)
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.new(1, 0, 0, 0)
		lbl.AutomaticSize = Enum.AutomaticSize.Y
		lbl.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
		lbl.TextSize = size or 12
		lbl.TextWrapped = true
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = col or BlueSix.Theme.Text
		lbl.Text = text
		lbl.LayoutOrder = order
		lbl.ZIndex = 4
		lbl.Parent = webScroll
	end

	local function addWebLink(order, label, targetUrl)
		local b = makePillButton(webScroll, "->  " .. label, UDim2.new(), UDim2.new(1, 0, 0, 26), function()
			webNavigate(targetUrl, false)
		end)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextTruncate = Enum.TextTruncate.AtEnd
		b.LayoutOrder = order
		local pad = Instance.new("UIPadding"); pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8); pad.Parent = b
	end

	webNavigate = function(url, fromHistory)
		if not url or url == "" then return end
		webNavSeq += 1
		local mySeq = webNavSeq
		webCurUrl = url
		webUrlBox.Text = url
		if webMode == "native" then
			webNativeUsed = true
			webLoadingLbl.Text = "60 FPS Native WebView"
			webLoadingLbl.Visible = true
			webStatusLbl.Text = "○ Loading " .. url .. " ..."
			refreshWebBookmarks()
			task.spawn(function()
				local rx, ry, rw, rh = getWebNormRect()
				local vis = ((not webClosing) and webGui.Enabled and webOuter.Visible and os.clock() >= webNativeOpenAfter) and 1 or 0
				local q = string.format(
					"/web/native/nav?url=%s&rx=%.4f&ry=%.4f&rw=%.4f&rh=%.4f&vis=%d&sid=%s",
					urlEncode(url), rx, ry, rw, rh, vis, urlEncode(webSessionId)
				)
				local st = webHttpJson(q)
				if mySeq ~= webNavSeq then return end
				if st and st.ok then
					applyWebState(st)
					startWebPoll()
				else
					webStatusLbl.Text = "Native WebView error: " .. tostring(st and st.error or "Connection failed")
				end
			end)
			return
		end
		if webMode == "stream" then
			webStreamUsed = true
			webLoadingLbl.Visible = (webLastSeq == 0)
			webStatusLbl.Text = "○ Loading " .. url .. " ..."
			webBoostUntil = os.clock() + 5.0
			refreshWebBookmarks()
			task.spawn(function()
				local vw, vh = getViewportTargetSize()
				local st = webHttpJson(string.format("/web/nav?url=%s&w=%d&h=%d&sid=%s", urlEncode(url), vw, vh, urlEncode(webSessionId)))
				if mySeq ~= webNavSeq then return end
				if st and st.ok then
					applyWebState(st)
					startWebPoll()
				else
					webLoadingLbl.Visible = false
					webStatusLbl.Text = "WebView error: " .. tostring(st and st.error or "Connection failed")
				end
			end)
			return
		end

		if not fromHistory then
			while #webHistory > webHistPos do table.remove(webHistory) end
			table.insert(webHistory, url)
			webHistPos = #webHistory
		end
		setPillActive(webBackBtn, webHistPos > 1)
		setPillActive(webFwdBtn, webHistPos < #webHistory)
		refreshWebBookmarks()
		clearWebContent()
		webStatusLbl.Text = "Loading " .. url .. " ..."
		addWebText(1, "Loading page...", 12, false, BlueSix.Theme.SubText)

		task.spawn(function()
			local wikiTitle = url:match("^https?://en%.wikipedia%.org/wiki/([^#?]+)")
			if wikiTitle then
				local body, err = httpGetRaw("https://en.wikipedia.org/api/rest_v1/page/summary/" .. wikiTitle, true)
				if mySeq ~= webNavSeq then return end
				if body then
					local okJ, data = pcall(function() return HttpService:JSONDecode(body) end)
					if okJ and type(data) == "table" and data.extract then
						clearWebContent()
						addWebText(1, tostring(data.title or wikiTitle), 16, true, BlueSix.Theme.Text)
						if data.description then addWebText(2, tostring(data.description), 11, false, BlueSix.Theme.Accent) end
						addWebText(3, tostring(data.extract), 12, false, BlueSix.Theme.Text)
						webStatusLbl.Text = ("Loaded Wikipedia summary • %d bytes"):format(#body)
						return
					end
				end
				if err then webStatusLbl.Text = "Wiki fallback: " .. tostring(err) end
			end

			local body, err = httpGetRaw(url, false)
			if mySeq ~= webNavSeq then return end
			clearWebContent()
			if not body then
				addWebText(1, "Failed to load page", 14, true, Color3.fromRGB(248, 113, 113))
				addWebText(2, tostring(err or "Blocked or empty response"), 11, false, BlueSix.Theme.SubText)
				webStatusLbl.Text = "Error: " .. tostring(err or "load failed")
				return
			end

			local title = body:match("<[Tt][Ii][Tt][Ll][Ee][^>]*>(.-)</[Tt][Ii][Tt][Ll][Ee]>") or url
			title = decodeHtmlEntities(title:gsub("%s+", " ")):match("^%s*(.-)%s*$")
			addWebText(1, (title ~= "" and title or url), 15, true, BlueSix.Theme.Text)

			local stripped = body
				:gsub("<[Ss][Cc][Rr][Ii][Pp][Tt][^>]*>.-</[Ss][Cc][Rr][Ii][Pp][Tt]>", " ")
				:gsub("<[Ss][Tt][Yy][Ll][Ee][^>]*>.-</[Ss][Tt][Yy][Ll][Ee]>", " ")
				:gsub("<!--.--->", " ")
				:gsub("<[Bb][Rr][^>]*>", "\n")
				:gsub("</[PpDdHhLlTt][^>]*>", "\n")
				:gsub("<[^>]+>", " ")
			local ord = 2
			local charsShown = 0
			for line in (stripped .. "\n"):gmatch("([^\r\n]+)") do
				local clean = decodeHtmlEntities(line:gsub("%s+", " ")):match("^%s*(.-)%s*$")
				if #clean >= 4 and charsShown < 3500 then
					addWebText(ord, clean, 12, false, BlueSix.Theme.Text)
					ord += 1
					charsShown += #clean
					if ord >= 28 then break end
				end
			end

			local seenLinks = {}
			local linkCount = 0
			for href, inner in body:gmatch('<[Aa][^>]-href="([^"]+)"[^>]*>(.-)</a>') do
				if linkCount >= 10 then break end
				local full = resolveHref(url, href)
				local lbl = decodeHtmlEntities((inner:gsub("<[^>]+>", " ")):gsub("%s+", " ")):match("^%s*(.-)%s*$")
				if full and not seenLinks[full] and #lbl >= 2 then
					seenLinks[full] = true
					if linkCount == 0 then
						addWebText(ord, "Links", 11, true, BlueSix.Theme.Accent)
						ord += 1
					end
					addWebLink(ord, lbl:sub(1, 48), full)
					ord += 1
					linkCount += 1
				end
			end

			webStatusLbl.Text = ("Loaded • %.1f KB • %d links"):format(#body / 1024, linkCount)
		end)
	end
	refreshWebBookmarks()
	applyWebModeUI()

	BlueSix:OnThemeChanged(function()
		pcall(function()
			webScroll.BackgroundColor3 = BlueSix.Theme.Surface
			webStatusLbl.TextColor3 = BlueSix.Theme.SubText
			clickDot.BackgroundColor3 = BlueSix.Theme.Accent
			for _, it in ipairs(webIconBtns) do
				if it.ico and it.ico.Parent then
					it.ico.ImageColor3 = (it.isStar and webStarBtn and webStarBtn:GetAttribute("Active")) and Color3.fromRGB(251, 191, 36) or BlueSix.Theme.Text
				end
			end
		end)
	end)

	webGui.Destroying:Connect(function()
		local sid = urlEncode(webSessionId)
		if webNativeUsed then
			task.spawn(function() webHttpJson("/web/native/close?sid=" .. sid) end)
		end
		if webStreamUsed or webLastSeq > 0 then
			task.spawn(function() webHttpJson("/web/close?sid=" .. sid) end)
		end
	end)

	CoreCleanup.SetWebHud = function(on)
		webCloseToken += 1
		local myCloseTok = webCloseToken
		if on then
			webClosing = false
			webNativeOpenAfter = os.clock() + 0.38
			webNativeLastKey = ""
			setWebOpen(true)
			webLastSeq = 0
			task.spawn(function()
				local hasNative, hasStream = checkWebBridgeCaps()
				if not webGui.Enabled or webClosing then return end
				if hasNative then
					webMode = "native"
				elseif hasStream then
					webMode = "stream"
				else
					webMode = "text"
				end
				applyWebModeUI()
				if webCurUrl == "" then
					webNavigate(DEFAULT_BOOKMARKS[1].url, false)
				elseif webMode ~= "text" then
					webNavigate(webCurUrl, false)
				end
			end)
		else
			webClosing = true
			webNativeLastKey = "0"
			if webNativeUsed or webMode == "native" then
				sendNativeSync(0, 0, 0, 0, false)
			end
			setWebOpen(false)
			task.delay(15, function()
				if myCloseTok == webCloseToken and not webGui.Enabled then
					local sid = urlEncode(webSessionId)
					if webNativeUsed then
						task.spawn(function() webHttpJson("/web/native/close?sid=" .. sid) end)
					end
					if webStreamUsed or webLastSeq > 0 then
						task.spawn(function() webHttpJson("/web/close?sid=" .. sid) end)
					end
				end
			end)
		end
	end
	WebHudRef.Gui = webGui
	end)() end

	-- Realtime polling every 90s + smooth 3D auto-spin + Music visualizer/lyrics/marquee sync
	local lastPoll = os.clock()
	if RunService then
		coreConnect(RunService.RenderStepped, function(dt)
			if BlueSix.Unloaded then return end
			local frameDt = tonumber(dt) or 0.016
			if wearGui.Enabled and vpAutoSpin and not vpDragging and vpModel then
				vpYaw += frameDt * 0.55
				updateVpCamera()
			end
			if MusicHudRef.IsActive and MusicHudRef.IsActive() then
				local snd = CoreCleanup.MusicSound
				local now = os.clock()
				local playing = false
				local pos, len, loud = 0, 0, 0
				if snd then
					pcall(function()
						playing = snd.IsPlaying
						pos = tonumber(snd.TimePosition) or 0
						len = tonumber(snd.TimeLength) or 0
						loud = tonumber(snd.PlaybackLoudness) or 0
					end)
				end
				if MusicHudRef.SetPlaying then MusicHudRef.SetPlaying(playing) end
				MusicHudRef.TimeL.Text = MusicHudRef.FmtClock(pos)
				MusicHudRef.TimeR.Text = MusicHudRef.FmtClock(len)
				MusicHudRef.ScrubFill.Size = UDim2.fromScale((len > 0) and math.clamp(pos / len, 0, 1) or 0, 1)
				-- Spectrum visualizer bars
				local norm = math.clamp(loud / 450, 0, 1)
				for i, bar in ipairs(MusicHudRef.VizBars) do
					local wave = playing and (0.28 + 0.72 * math.abs(math.sin(now * 6.5 + i * 0.85))) or 0.1
					local targetH = playing and math.max(4, math.floor(4 + (norm * 28 + 4) * wave)) or 4
					bar.Size = UDim2.fromOffset(4, targetH)
				end
				-- Smooth marquee scroll for long titles
				local overflow = math.max(0, (#MusicHudRef.Title.Text * 7.2) - math.max(MusicHudRef.InfoClip.AbsoluteSize.X, 120))
				if overflow > 4 then
					local off = (math.sin(now * 0.9) * 0.5 + 0.5) * overflow
					MusicHudRef.Title.Position = UDim2.fromOffset(-off, 0)
				else
					MusicHudRef.Title.Position = UDim2.fromOffset(0, 0)
				end
			end
			if os.clock() - lastPoll >= 90 then
				lastPoll = os.clock()
				if emoteGui.Enabled then fetchEmotes(true) end
				if marketGui.Enabled then fetchMarket(true) end
			end
		end)
	end

	CoreCleanup.DestroyAvatarSys = function()
		stopEmote()
		resetAvatar(true)
		clearOrigSnapshot()
		if vpModel then pcall(function() vpModel:Destroy() end) end
		if emoteGui then pcall(function() emoteGui:Destroy() end) end
		if marketGui then pcall(function() marketGui:Destroy() end) end
		if wearGui then pcall(function() wearGui:Destroy() end) end
		if MusicHudRef.Outer then pcall(function() MusicHudRef.Outer:Destroy() end) end
		if MusicHudRef.Gui then pcall(function() MusicHudRef.Gui:Destroy() end) end
		if WebHudRef.Gui then pcall(function() WebHudRef.Gui:Destroy() end) end
	end
end

---------------------------------------------------------------------------
-- Logs / Server logs
---------------------------------------------------------------------------
do
	local HttpService = game:GetService("HttpService")
	local genv = (typeof(getgenv) == "function" and getgenv()) or _G
	local startTime = os.clock()

	local function recordRun()
		local statsPath = BlueSix.Folder .. "/stats.json"
		local placeKey = tostring(game.PlaceId)
		local stats = { TotalRuns = 0, Places = {}, LastRun = "Never" }
		local hasFs = typeof(readfile) == "function" and typeof(writefile) == "function"
			and typeof(isfile) == "function" and typeof(isfolder) == "function" and typeof(makefolder) == "function"
		if hasFs then
			pcall(function()
				if not isfolder(BlueSix.Folder) then makefolder(BlueSix.Folder) end
				if isfile(statsPath) then
					local decoded = HttpService:JSONDecode(readfile(statsPath))
					if type(decoded) == "table" then stats = decoded end
				end
			end)
		elseif type(genv.BlueSixRunStats) == "table" then
			stats = genv.BlueSixRunStats
		end
		stats.TotalRuns = (tonumber(stats.TotalRuns) or 0) + 1
		if type(stats.Places) ~= "table" then stats.Places = {} end
		stats.Places[placeKey] = (tonumber(stats.Places[placeKey]) or 0) + 1
		local previousRun = stats.LastRun or "First run"
		stats.LastRun = os.date("%Y-%m-%d %H:%M:%S")
		if hasFs then
			pcall(writefile, statsPath, HttpService:JSONEncode(stats))
		end
		genv.BlueSixRunStats = stats
		return stats.TotalRuns, stats.Places[placeKey], previousRun, stats.LastRun
	end

	local totalRuns, placeRuns, previousRun, currentRun = recordRun()
	local executorName = "Unknown"
	pcall(function()
		if typeof(identifyexecutor) == "function" then
			local n, v = identifyexecutor()
			executorName = n and (v and (n .. " " .. v) or tostring(n)) or executorName
		elseif typeof(getexecutorname) == "function" then
			executorName = tostring(getexecutorname())
		end
	end)

	local function fmtUptime(sec)
		sec = math.max(0, math.floor(sec))
		local h, m, s = math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60
		return string.format("%02d:%02d:%02d", h, m, s)
	end

	local Runs = Tabs.Logs:AddSection({ Name = "Executions" })
	local runParagraph = Runs:AddParagraph({
		Title = ("Executed %d time%s"):format(totalRuns, totalRuns == 1 and "" or "s"),
		Content = (
			"Total runs: %d\n" ..
			"Runs in this game: %d\n" ..
			"Current run: %s\n" ..
			"Previous run: %s\n" ..
			"Executor: %s\n" ..
			"Session uptime: %s"
		):format(totalRuns, placeRuns, currentRun, previousRun, escapeRich(executorName), "00:00:00"),
	})

	local lastUptime = 0
	local uptimeConn
	uptimeConn = game:GetService("RunService").RenderStepped:Connect(function()
		if BlueSix.Unloaded then
			uptimeConn:Disconnect()
			return
		end
		local now = os.clock()
		if now - lastUptime >= 1 then
			lastUptime = now
			runParagraph:SetContent((
				"Total runs: %d\n" ..
				"Runs in this game: %d\n" ..
				"Current run: %s\n" ..
				"Previous run: %s\n" ..
				"Executor: %s\n" ..
				"Session uptime: %s"
			):format(totalRuns, placeRuns, currentRun, previousRun, escapeRich(executorName), fmtUptime(now - startTime)))
		end
	end)

	local Activity = Tabs.Logs:AddSection({ Name = "Activity" })
	ScriptLog = Activity:AddConsole({ Height = 200 })
	Activity:AddButton({ Name = "Clear", Callback = function() ScriptLog:Clear() end })
	ScriptLog:Log("BlueSix UI loaded", "success")
	ScriptLog:Log(("Run #%d (this game: %d)  •  %s"):format(totalRuns, placeRuns, executorName), "info")
	ScriptLog:Log("Core systems active (Aim, Vision, Movement, Music, Players, Hide)", "success")

	local Feed = Tabs.Server:AddSection({ Name = "Live feed" })
	ServerLog = Feed:AddConsole({ Height = 250 })
	Feed:AddButton({ Name = "Clear", Callback = function() ServerLog:Clear() end })
	ServerLog:Log(("Joined server with %d players"):format(#Players:GetPlayers()))
	Players.PlayerAdded:Connect(function(p) ServerLog:Log(p.Name .. " joined", "success") end)
	Players.PlayerRemoving:Connect(function(p) ServerLog:Log(p.Name .. " left", "error") end)
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
do
	local Look = Tabs.Settings:AddSection({ Name = "Appearance", Side = "Left" })
	Look:AddDropdown({ Name = "Theme", Options = { "Midnight", "BlueSix", "Amethyst", "Frost" }, Default = "Midnight", Flag = "UI_Theme", Callback = function(v)
		BlueSix:SetTheme(v)
		if BlueSix.Options.UI_Accent and BlueSix.Themes[v] then
			BlueSix.Options.UI_Accent:Set(BlueSix.Themes[v].Accent, true)
		end
	end })
	Look:AddColorPicker({ Name = "Accent color", Default = Color3.fromRGB(255, 255, 255), Flag = "UI_Accent", Callback = function(c)
		BlueSix:SetTheme({ Accent = c, Glow = c })
	end })
	Look:AddInput({ Name = "Nickname", Placeholder = "Shown in the status bar", Flag = "Nickname", Callback = function(v)
		Window:SetStatus(v ~= "" and v or "Ready")
	end })
	Look:AddToggle({ Name = "UI sounds", Description = "Glass SFX feedback", Default = BlueSix.SFXEnabled, Flag = "UI_SFX", Callback = function(v)
		BlueSix:SetSFX(v)
	end })
	Look:AddSlider({ Name = "SFX volume", Min = 0, Max = 100, Default = math.floor(BlueSix.SFXVolume * 100), Suffix = "%", Flag = "UI_SFXVol", Callback = function(v)
		BlueSix:SetSFX(nil, v / 100)
	end })

	local Config = Tabs.Settings:AddSection({ Name = "Config", Side = "Right" })
	Config:AddToggle({ Name = "Auto save", Description = "Remember toggles, colors & settings", Default = true, Flag = "UI_AutoSave", Callback = function(v)
		if BlueSix._LoadingConfig then return end
		BlueSix:SetAutoSave(v)
		if not v then BlueSix:SaveConfig(BlueSix.AutoSaveName or "autosave") end
	end })
	local ConfigName = Config:AddInput({ Name = "Config name", Placeholder = "default", Default = "default" })
	Config:AddButton({ Name = "Save config", Callback = function()
		local ok, err = BlueSix:SaveConfig(ConfigName.Value ~= "" and ConfigName.Value or "default")
		BlueSix:Notify({ Title = ok and "Config saved" or "Save failed", Content = ok and ConfigName.Value or tostring(err), Duration = 3 })
	end })
	Config:AddButton({ Name = "Load config", Callback = function()
		local ok, err = BlueSix:LoadConfig(ConfigName.Value ~= "" and ConfigName.Value or "default")
		BlueSix:Notify({ Title = ok and "Config loaded" or "Load failed", Content = ok and ConfigName.Value or tostring(err), Duration = 3 })
	end })

	local Danger = Tabs.Settings:AddSection({ Name = "Script", Side = "Right" })
	Danger:AddButton({ Name = "Unload BlueSix", Description = "Removes the UI completely", Callback = function()
		BlueSix:Unload()
	end })

	-- Auto Run Script & Auto Run on Server Hop (nested block for register limit)
	do
		local DEFAULT_LOADER_URL = "https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix_API.lua"
		local HOP_FLAG_PATH = BlueSix.Folder .. "/autorun_hop.flag"
		local HOP_URL_PATH = BlueSix.Folder .. "/autorun_url.txt"
		local AUTOEXEC_PATH = BlueSix.Folder .. "/BlueSix_AutoExec.lua"
		local AUTORUN_DIR = BlueSix.Folder .. "/autorun"
		local TeleportService = getServiceSafe("TeleportService")
		local HttpService = getServiceSafe("HttpService")
		local genv = (typeof(getgenv) == "function" and getgenv()) or _G

		local queueTeleportFn = (typeof(queue_on_teleport) == "function" and queue_on_teleport)
			or (typeof(queueonteleport) == "function" and queueonteleport)
			or (typeof(syn) == "table" and typeof(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
			or (typeof(fluxus) == "table" and typeof(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)
			or nil
		local clipboardFn = (typeof(setclipboard) == "function" and setclipboard)
			or (typeof(toclipboard) == "function" and toclipboard)
			or (typeof(syn) == "table" and typeof(syn.write_clipboard) == "function" and syn.write_clipboard)
			or nil
		local httpReqFn = (typeof(request) == "function" and request)
			or (typeof(http_request) == "function" and http_request)
			or (typeof(syn) == "table" and typeof(syn.request) == "function" and syn.request)
			or (typeof(http) == "table" and typeof(http.request) == "function" and http.request)
			or nil
		local canFs = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"

		local function ensureDir(path)
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
				local ok, exists = pcall(isfolder, path)
				if not (ok and exists) then pcall(makefolder, path) end
			end
		end

		local function safeWrite(path, content)
			if not canFs then return false end
			ensureDir(BlueSix.Folder)
			local ok = pcall(writefile, path, content)
			return ok
		end

		local function trimStr(s)
			if type(s) ~= "string" then return "" end
			return (s:gsub("^%s+", ""):gsub("%s+$", ""))
		end

		local function getLoaderUrl()
			local u = trimStr(BlueSix.Flags.AutoRun_Url)
			if u ~= "" then return u end
			local gu = trimStr(genv.BlueSixLoaderUrl)
			if gu ~= "" then return gu end
			return DEFAULT_LOADER_URL
		end

		local function buildLoaderSnippet(url, gated)
			local lines = {}
			if gated then
				table.insert(lines, "if typeof(isfile) == \"function\" and typeof(readfile) == \"function\" and isfile(" .. string.format("%q", HOP_FLAG_PATH) .. ") and readfile(" .. string.format("%q", HOP_FLAG_PATH) .. ") ~= \"1\" then return end")
			else
				table.insert(lines, "-- BlueSix AutoExec Loader (place in your executor's autoexec folder)")
			end
			table.insert(lines, "local _g = (typeof(getgenv) == \"function\" and getgenv()) or _G")
			table.insert(lines, "local _now = os.clock()")
			table.insert(lines, "if _g.__BlueSixAutoBoot and (_now - _g.__BlueSixAutoBoot) < 12 then return end")
			table.insert(lines, "_g.__BlueSixAutoBoot = _now")
			table.insert(lines, "if not game:IsLoaded() then pcall(function() game.Loaded:Wait() end) end")
			table.insert(lines, "local _plrs = game:GetService(\"Players\")")
			table.insert(lines, "if not _plrs.LocalPlayer then local _dl = os.clock() + 15; while not _plrs.LocalPlayer and os.clock() < _dl do task.wait(0.05) end end")
			table.insert(lines, "local _url = " .. string.format("%q", url))
			if gated then
				table.insert(lines, "if typeof(isfile) == \"function\" and typeof(readfile) == \"function\" and isfile(" .. string.format("%q", HOP_URL_PATH) .. ") then")
				table.insert(lines, "\tlocal _ok, _u = pcall(readfile, " .. string.format("%q", HOP_URL_PATH) .. ")")
				table.insert(lines, "\tif _ok and type(_u) == \"string\" then _u = _u:gsub(\"^%s+\", \"\"):gsub(\"%s+$\", \"\"); if _u ~= \"\" then _url = _u end end")
				table.insert(lines, "end")
			end
			table.insert(lines, "local _src = game:HttpGet(_url)")
			table.insert(lines, "local _fn, _err = loadstring(_src)")
			table.insert(lines, "if not _fn then error(\"[BlueSix AutoRun] \" .. tostring(_err)) end")
			table.insert(lines, "_fn()")
			return table.concat(lines, "\n")
		end

		local function syncHopAutoRun(state, silent)
			local on = state and true or false
			local url = getLoaderUrl()
			if canFs then
				safeWrite(HOP_FLAG_PATH, on and "1" or "0")
				safeWrite(HOP_URL_PATH, url)
			end
			if on and queueTeleportFn then
				if canFs then
					if not genv.__BlueSixHopQueued then
						local ok, err = pcall(queueTeleportFn, buildLoaderSnippet(url, true))
						if ok then
							genv.__BlueSixHopQueued = true
							if not silent then logActivity("Auto run on hop armed (queue_on_teleport)", "success") end
						elseif not silent then
							logActivity("queue_on_teleport failed: " .. tostring(err), "error")
						end
					elseif not silent then
						logActivity("Auto run on hop enabled", "info")
					end
				else
					if genv.__BlueSixHopQueuedUrl ~= url then
						local ok, err = pcall(queueTeleportFn, buildLoaderSnippet(url, true))
						if ok then
							genv.__BlueSixHopQueuedUrl = url
							if not silent then logActivity("Auto run on hop queued", "success") end
						elseif not silent then
							logActivity("queue_on_teleport failed: " .. tostring(err), "error")
						end
					end
				end
			elseif not on and not silent then
				logActivity("Auto run on hop disabled (flag cleared)", "info")
			elseif on and not queueTeleportFn and not silent then
				logActivity("Executor does not support queue_on_teleport", "warn")
			end
		end

		local function runAutorunFolder(notifyWhenEmpty)
			ensureDir(BlueSix.Folder)
			ensureDir(AUTORUN_DIR)
			if typeof(listfiles) ~= "function" or typeof(readfile) ~= "function" then
				logActivity("AutoRun folder unavailable (missing listfiles/readfile)", "warn")
				if notifyWhenEmpty then
					BlueSix:Notify({ Title = "Auto Run", Content = "Executor lacks listfiles/readfile", Duration = 3 })
				end
				return 0
			end
			local okList, list = pcall(listfiles, AUTORUN_DIR)
			if not okList or type(list) ~= "table" then
				if notifyWhenEmpty then
					BlueSix:Notify({ Title = "Auto Run", Content = "Put .lua files in " .. AUTORUN_DIR, Duration = 3 })
				end
				return 0
			end
			local files = {}
			for _, p in ipairs(list) do
				if type(p) == "string" then
					local base = p:match("([^/\\]+)$") or p
					local low = base:lower()
					if (low:sub(-4) == ".lua" or low:sub(-4) == ".txt") and low ~= "readme.txt" then
						local isFileOk = true
						if typeof(isfile) == "function" then
							local okF, rf = pcall(isfile, p)
							isFileOk = okF and rf
						end
						if isFileOk then table.insert(files, { path = p, name = base }) end
					end
				end
			end
			table.sort(files, function(a, b) return a.name:lower() < b.name:lower() end)
			if #files == 0 then
				if notifyWhenEmpty then
					BlueSix:Notify({ Title = "No scripts found", Content = "Put .lua files in " .. AUTORUN_DIR, Duration = 4 })
				end
				return 0
			end
			for _, entry in ipairs(files) do
				task.spawn(function()
					local okR, src = pcall(readfile, entry.path)
					if not okR or type(src) ~= "string" then
						logActivity("AutoRun read failed: " .. entry.name, "error")
						return
					end
					local fn, compErr = loadstring(src, "@" .. entry.name)
					if not fn then
						logActivity("AutoRun compile error (" .. entry.name .. "): " .. tostring(compErr), "error")
						return
					end
					local okRun, runErr = pcall(fn)
					if okRun then
						logActivity("AutoRun executed: " .. entry.name, "success")
					else
						logActivity("AutoRun error (" .. entry.name .. "): " .. tostring(runErr), "error")
					end
				end)
			end
			return #files
		end

		local function copyAutoExecLoader()
			local snippet = buildLoaderSnippet(getLoaderUrl(), false)
			local wrote = safeWrite(AUTOEXEC_PATH, snippet)
			local copied = false
			if clipboardFn then
				local ok = pcall(clipboardFn, snippet)
				copied = ok
			end
			local msg = copied and "Copied to clipboard" or ""
			if wrote then
				msg = (msg ~= "" and (msg .. " & saved ") or "Saved ") .. AUTOEXEC_PATH
			end
			if msg == "" then msg = "Clipboard & filesystem unavailable" end
			logActivity("AutoExec loader: " .. msg, (copied or wrote) and "success" or "warn")
			BlueSix:Notify({ Title = "AutoExec loader", Content = msg .. " (drop in executor autoexec)", Duration = 5 })
			return snippet
		end

		local function fetchRawText(url)
			if httpReqFn then
				local ok, res = pcall(httpReqFn, { Url = url, Method = "GET", Headers = { ["User-Agent"] = "Mozilla/5.0" } })
				if ok and type(res) == "table" and (res.StatusCode == nil or (res.StatusCode >= 200 and res.StatusCode < 300)) and type(res.Body) == "string" and res.Body ~= "" then
					return res.Body
				end
			end
			local okG, body = pcall(function() return game:HttpGet(url) end)
			if okG and type(body) == "string" and body ~= "" then return body end
			return nil
		end

		local function fetchPublicServers(placeId)
			if not HttpService then return {} end
			local urls = {
				("https://games.roblox.com/v1/games/%s/servers/Public?sortOrder=Asc&limit=100"):format(tostring(placeId)),
				("https://games.roproxy.com/v1/games/%s/servers/Public?sortOrder=Asc&limit=100"):format(tostring(placeId)),
			}
			for _, u in ipairs(urls) do
				local raw = fetchRawText(u)
				if raw then
					local okJ, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
					if okJ and type(decoded) == "table" and type(decoded.data) == "table" then
						local out = {}
						for _, s in ipairs(decoded.data) do
							if type(s) == "table" and type(s.id) == "string" and s.id ~= "" and s.id ~= game.JobId then
								local pl, mx = tonumber(s.playing) or 0, tonumber(s.maxPlayers) or 0
								if mx > 0 and pl < mx then table.insert(out, s) end
							end
						end
						if #out > 0 then return out end
					end
				end
			end
			return {}
		end

		local function flushBeforeTeleport()
			if BlueSix.AutoSave then
				pcall(function() BlueSix:SaveConfig(BlueSix.AutoSaveName or "autosave") end)
			end
			syncHopAutoRun(BlueSix.Flags.AutoRun_Hop ~= false, true)
		end

		local function doRejoin()
			if not TeleportService then
				BlueSix:Notify({ Title = "Rejoin failed", Content = "TeleportService unavailable", Duration = 3 })
				return
			end
			flushBeforeTeleport()
			BlueSix:Notify({ Title = "Rejoining server...", Content = BlueSix.Flags.AutoRun_Hop ~= false and "BlueSix will auto-run after join" or "Auto-run on hop is OFF", Duration = 3 })
			logActivity("Rejoining server (" .. tostring(game.JobId) .. ")", "info")
			local ok, err = pcall(function()
				if type(game.JobId) == "string" and game.JobId ~= "" then
					TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
				else
					TeleportService:Teleport(game.PlaceId, LocalPlayer)
				end
			end)
			if not ok then
				logActivity("Rejoin failed: " .. tostring(err), "error")
				BlueSix:Notify({ Title = "Rejoin failed", Content = tostring(err), Duration = 4 })
			end
		end

		local hopping = false
		local function doServerHop()
			if hopping then return end
			if not TeleportService then
				BlueSix:Notify({ Title = "Server hop failed", Content = "TeleportService unavailable", Duration = 3 })
				return
			end
			hopping = true
			task.spawn(function()
				flushBeforeTeleport()
				BlueSix:Notify({ Title = "Searching servers...", Content = "Finding an open public server", Duration = 3 })
				local servers = fetchPublicServers(game.PlaceId)
				local ok, err
				if #servers > 0 then
					local pick = servers[math.random(1, #servers)]
					logActivity(("Server hopping to %s (%d/%d)"):format(pick.id, tonumber(pick.playing) or 0, tonumber(pick.maxPlayers) or 0), "info")
					ok, err = pcall(function()
						TeleportService:TeleportToPlaceInstance(game.PlaceId, pick.id, LocalPlayer)
					end)
				else
					logActivity("No alternate server listed; using Teleport fallback", "info")
					ok, err = pcall(function()
						TeleportService:Teleport(game.PlaceId, LocalPlayer)
					end)
				end
				hopping = false
				if not ok then
					logActivity("Server hop failed: " .. tostring(err), "error")
					BlueSix:Notify({ Title = "Server hop failed", Content = tostring(err), Duration = 4 })
				end
			end)
		end

		coreConnect(LocalPlayer and LocalPlayer.OnTeleport, function()
			flushBeforeTeleport()
		end)

		local AutoRunSec = Tabs.Settings:AddSection({ Name = "Auto Run", Side = "Right" })
		AutoRunSec:AddToggle({
			Name = "Auto run scripts",
			Description = "Run .lua files in BlueSix/autorun on startup",
			Default = true,
			Flag = "AutoRun_Custom",
		})
		AutoRunSec:AddInput({
			Name = "Loader URL",
			Placeholder = DEFAULT_LOADER_URL,
			Default = (type(genv.BlueSixLoaderUrl) == "string" and trimStr(genv.BlueSixLoaderUrl) ~= "") and trimStr(genv.BlueSixLoaderUrl) or DEFAULT_LOADER_URL,
			Flag = "AutoRun_Url",
			Callback = function()
				if not BlueSix._LoadingConfig then
					syncHopAutoRun(BlueSix.Flags.AutoRun_Hop ~= false, true)
				end
			end,
		})
		AutoRunSec:AddButton({
			Name = "Run autorun folder",
			Description = "Execute .lua scripts in BlueSix/autorun now",
			Callback = function()
				local n = runAutorunFolder(true)
				if n > 0 then
					BlueSix:Notify({ Title = "Auto Run", Content = ("Executed %d script(s)"):format(n), Duration = 3 })
				end
			end,
		})
		AutoRunSec:AddButton({
			Name = "Server hop",
			Description = "Join another public server (auto-runs if enabled)",
			Callback = doServerHop,
		})
		AutoRunSec:AddButton({
			Name = "Rejoin server",
			Description = "Rejoin current server (auto-runs if enabled)",
			Callback = doRejoin,
		})

		CoreCleanup.SyncAutoRunHop = syncHopAutoRun
		CoreCleanup.RunAutorun = runAutorunFolder
		CoreCleanup.CopyAutoExec = copyAutoExecLoader
		CoreCleanup.ServerHop = doServerHop
		CoreCleanup.Rejoin = doRejoin
		CoreCleanup.InitAutoRun = function()
			syncHopAutoRun(BlueSix.Flags.AutoRun_Hop ~= false, true)
			if BlueSix.Flags.AutoRun_Custom ~= false then
				task.defer(function() runAutorunFolder(false) end)
			end
		end
	end

	local HudSec = Tabs.Settings:AddSection({ Name = "HUD", Side = "Left" })
	HudSec:AddToggle({ Name = "Emote HUD", Description = "Show floating Emote browser HUD", Default = false, Flag = "HUD_Emote", Callback = function(v)
		if CoreCleanup.SetEmoteHud then CoreCleanup.SetEmoteHud(v) end
	end })
	HudSec:AddToggle({ Name = "Marketplace HUD", Description = "Show floating Catalog dresser HUD", Default = false, Flag = "HUD_Marketplace", Callback = function(v)
		if CoreCleanup.SetMarketHud then CoreCleanup.SetMarketHud(v) end
	end })
	HudSec:AddToggle({ Name = "Wearing 3D HUD", Description = "Show 3D avatar preview & remove worn items", Default = false, Flag = "HUD_Wearing", Callback = function(v)
		if CoreCleanup.SetWearingHud then CoreCleanup.SetWearingHud(v) end
	end })
	HudSec:AddToggle({ Name = "Web HUD", Description = "Show floating real WebView browser HUD (with Reader fallback)", Default = false, Flag = "HUD_Web", Callback = function(v)
		if CoreCleanup.SetWebHud then CoreCleanup.SetWebHud(v) end
	end })

	-- Privacy / Hide system (both disabled by default) ----------------------
	local HideSec = Tabs.Settings:AddSection({ Name = "Hide", Side = "Right" })
	local hideNameOn, hideAvatarOn = false, false
	local nameConns, avatarConns = {}, {}
	local savedTexts = setmetatable({}, { __mode = "k" })
	local savedHumanoids = setmetatable({}, { __mode = "k" })
	local savedParts = setmetatable({}, { __mode = "k" })
	local savedDecals = setmetatable({}, { __mode = "k" })
	local savedBodyColors = setmetatable({}, { __mode = "k" })
	local savedRemoved = {}
	local savedRemovedSet = setmetatable({}, { __mode = "k" })
	local masking = false
	local PLAIN_COLOR = Color3.fromRGB(163, 162, 165)
	local myName = tostring(LocalPlayer.Name or "")
	local myDisplay = tostring(LocalPlayer.DisplayName or "")

	local function disconnectAll(list)
		for _, c in ipairs(list) do pcall(function() c:Disconnect() end) end
		table.clear(list)
	end

	local function replacePlain(s, find, repl)
		if find == "" then return s end
		local out, pos = {}, 1
		while true do
			local a, b = string.find(s, find, pos, true)
			if not a then
				table.insert(out, string.sub(s, pos))
				break
			end
			table.insert(out, string.sub(s, pos, a - 1))
			table.insert(out, repl)
			pos = b + 1
		end
		return table.concat(out)
	end

	local function maskText(str)
		if type(str) ~= "string" or str == "" then return str end
		local out = str
		if myDisplay ~= "" and myDisplay ~= myName then
			out = replacePlain(out, myDisplay, "Hidden")
		end
		if myName ~= "" then
			out = replacePlain(out, myName, "Hidden")
		end
		return out
	end

	local function refreshHideUI()
		if ProfileUI.RenderAccount then ProfileUI.RenderAccount(hideNameOn, hideAvatarOn) end
		if ProfileUI.RenderWelcome then ProfileUI.RenderWelcome(hideNameOn) end
	end

	local function processTextObj(obj)
		if not hideNameOn or masking then return end
		local okCls, isText = pcall(function()
			return obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")
		end)
		if not okCls or not isText then return end
		local okT, txt = pcall(function() return obj.Text end)
		if not okT or type(txt) ~= "string" then return end
		local masked = maskText(txt)
		if masked ~= txt then
			if savedTexts[obj] == nil then savedTexts[obj] = txt end
			masking = true
			pcall(function() obj.Text = masked end)
			masking = false
		end
	end

	local function watchTextObj(obj)
		local okCls, isText = pcall(function()
			return obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")
		end)
		if not okCls or not isText then return end
		processTextObj(obj)
		local okSig, sig = pcall(function() return obj:GetPropertyChangedSignal("Text") end)
		if okSig and sig then
			table.insert(nameConns, sig:Connect(function()
				if hideNameOn and not masking then processTextObj(obj) end
			end))
		end
	end

	local function applyHumanoidName(char)
		if not char then return end
		local okH, hum = pcall(function() return char:FindFirstChildOfClass("Humanoid") end)
		if okH and hum then
			if savedHumanoids[hum] == nil then
				savedHumanoids[hum] = getProp(hum, "DisplayName", "")
			end
			pcall(function() hum.DisplayName = "Hidden" end)
		end
	end

	local function setHideName(state)
		hideNameOn = state and true or false
		disconnectAll(nameConns)
		if hideNameOn then
			local roots = {}
			pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
			pcall(function()
				local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
				if pg then table.insert(roots, pg) end
			end)
			pcall(function() table.insert(roots, workspace) end)
			for _, root in ipairs(roots) do
				local okD, list = pcall(function() return root:GetDescendants() end)
				if okD and list then
					for _, inst in ipairs(list) do watchTextObj(inst) end
				end
				pcall(function()
					table.insert(nameConns, root.DescendantAdded:Connect(function(inst)
						if hideNameOn then watchTextObj(inst) end
					end))
				end)
			end
			pcall(function() applyHumanoidName(LocalPlayer.Character) end)
			pcall(function()
				table.insert(nameConns, LocalPlayer.CharacterAdded:Connect(function(char)
					if hideNameOn then
						task.wait(0.2)
						applyHumanoidName(char)
					end
				end))
			end)
		else
			masking = true
			for inst, orig in pairs(savedTexts) do
				pcall(function() if inst and inst.Parent then inst.Text = orig end end)
			end
			table.clear(savedTexts)
			for hum, orig in pairs(savedHumanoids) do
				pcall(function() if hum and hum.Parent then hum.DisplayName = orig end end)
			end
			table.clear(savedHumanoids)
			masking = false
		end
		refreshHideUI()
	end

	local function isInAccessory(inst, char)
		local p = inst.Parent
		while p and p ~= char do
			local ok, yes = pcall(function()
				return p:IsA("Accessory") or p:IsA("Hat") or p:IsA("Accoutrement")
			end)
			if ok and yes then return true end
			p = p.Parent
		end
		return false
	end

	local function stashInstance(inst)
		if savedRemovedSet[inst] or inst.Parent == nil then return end
		savedRemovedSet[inst] = true
		table.insert(savedRemoved, { inst = inst, parent = inst.Parent })
		inst.Parent = nil
	end

	local function hideAvatarInst(inst, char, hasBodyColors)
		if not inst then return end
		pcall(function()
			if inst:IsA("Shirt") or inst:IsA("Pants") or inst:IsA("ShirtGraphic")
				or inst:IsA("CharacterMesh") or inst:IsA("SurfaceAppearance") then
				stashInstance(inst)
			elseif inst:IsA("BodyColors") then
				if savedBodyColors[inst] == nil then
					savedBodyColors[inst] = {
						HeadColor3 = inst.HeadColor3, LeftArmColor3 = inst.LeftArmColor3,
						LeftLegColor3 = inst.LeftLegColor3, RightArmColor3 = inst.RightArmColor3,
						RightLegColor3 = inst.RightLegColor3, TorsoColor3 = inst.TorsoColor3,
					}
				end
				inst.HeadColor3 = PLAIN_COLOR
				inst.LeftArmColor3 = PLAIN_COLOR
				inst.LeftLegColor3 = PLAIN_COLOR
				inst.RightArmColor3 = PLAIN_COLOR
				inst.RightLegColor3 = PLAIN_COLOR
				inst.TorsoColor3 = PLAIN_COLOR
			elseif inst:IsA("Decal") or inst:IsA("Texture") then
				if (inst.Parent and inst.Parent.Name == "Head") or isInAccessory(inst, char) then
					if savedDecals[inst] == nil then savedDecals[inst] = inst.Transparency end
					inst.Transparency = 1
				end
			elseif inst:IsA("BasePart") then
				if isInAccessory(inst, char) then
					if savedParts[inst] == nil then
						savedParts[inst] = {
							Transparency = inst.Transparency,
							LocalTransparencyModifier = inst.LocalTransparencyModifier,
						}
					end
					inst.Transparency = 1
					inst.LocalTransparencyModifier = 1
				elseif not hasBodyColors then
					local rec = savedParts[inst] or {}
					if rec.Color == nil then rec.Color = inst.Color end
					savedParts[inst] = rec
					inst.Color = PLAIN_COLOR
				end
			end
		end)
	end

	local function applyHideAvatar(char)
		if not char then return end
		local okD, list = pcall(function() return char:GetDescendants() end)
		if not okD or not list then return end
		local hasBodyColors = false
		pcall(function() hasBodyColors = char:FindFirstChildOfClass("BodyColors") ~= nil end)
		-- Snapshot body part colors BEFORE modifying BodyColors so real skin color is preserved
		for _, inst in ipairs(list) do
			pcall(function()
				if inst:IsA("BasePart") and not isInAccessory(inst, char) then
					local rec = savedParts[inst] or {}
					if rec.Color == nil then rec.Color = inst.Color end
					savedParts[inst] = rec
				end
			end)
		end
		for _, inst in ipairs(list) do
			hideAvatarInst(inst, char, hasBodyColors)
		end
		pcall(function()
			table.insert(avatarConns, char.DescendantAdded:Connect(function(inst)
				if hideAvatarOn then
					local hasBC = false
					pcall(function() hasBC = char:FindFirstChildOfClass("BodyColors") ~= nil end)
					hideAvatarInst(inst, char, hasBC)
				end
			end))
		end)
	end

	local function restoreAvatar()
		for _, rec in ipairs(savedRemoved) do
			pcall(function()
				if rec.inst and rec.parent and rec.parent.Parent then
					rec.inst.Parent = rec.parent
				end
			end)
		end
		table.clear(savedRemoved)
		table.clear(savedRemovedSet)

		for part, rec in pairs(savedParts) do
			pcall(function()
				if part and part.Parent then
					if rec.Transparency ~= nil then part.Transparency = rec.Transparency end
					if rec.LocalTransparencyModifier ~= nil then part.LocalTransparencyModifier = rec.LocalTransparencyModifier end
					if rec.Color ~= nil then part.Color = rec.Color end
				end
			end)
		end
		table.clear(savedParts)

		for bc, rec in pairs(savedBodyColors) do
			pcall(function()
				if bc and bc.Parent then
					local p = bc.Parent
					for k, col in pairs(rec) do bc[k] = col end
					-- Re-parent once so Humanoid immediately re-bakes body skin & clothes
					bc.Parent = nil
					bc.Parent = p
				end
			end)
		end
		table.clear(savedBodyColors)

		for d, tr in pairs(savedDecals) do
			pcall(function() if d and d.Parent then d.Transparency = tr end end)
		end
		table.clear(savedDecals)
	end

	local function setHideAvatar(state)
		hideAvatarOn = state and true or false
		disconnectAll(avatarConns)
		if hideAvatarOn then
			pcall(function() applyHideAvatar(LocalPlayer.Character) end)
			pcall(function()
				table.insert(avatarConns, LocalPlayer.CharacterAdded:Connect(function(char)
					if hideAvatarOn then
						task.wait(0.25)
						applyHideAvatar(char)
					end
				end))
			end)
		else
			restoreAvatar()
		end
		refreshHideUI()
	end

	HideSec:AddToggle({
		Name = "Hide name",
		Description = "Masks your username in UI & game",
		Default = false,
		Flag = "Hide_Name",
		Callback = setHideName,
	})
	HideSec:AddToggle({
		Name = "Hide avatar",
		Description = "Strips clothes & accessories locally",
		Default = false,
		Flag = "Hide_Avatar",
		Callback = setHideAvatar,
	})

	local prevUnload = BlueSix.OnUnload
	BlueSix.OnUnload = function()
		for _, c in ipairs(CoreConns) do pcall(function() c:Disconnect() end) end
		table.clear(CoreConns)
		if CoreCleanup.RestoreWorld then pcall(CoreCleanup.RestoreWorld) end
		if CoreCleanup.RestoreMovement then pcall(CoreCleanup.RestoreMovement) end
		if CoreCleanup.StopMusic then pcall(CoreCleanup.StopMusic) end
		if CoreCleanup.StopSpectate then pcall(CoreCleanup.StopSpectate) end
		if CoreCleanup.ClearESP then pcall(CoreCleanup.ClearESP) end
		if CoreCleanup.ClearTargetHL then pcall(CoreCleanup.ClearTargetHL) end
		if CoreCleanup.DestroyWings then pcall(CoreCleanup.DestroyWings) end
		if CoreCleanup.DestroyHalo then pcall(CoreCleanup.DestroyHalo) end
		if CoreCleanup.DestroyAvatarSys then pcall(CoreCleanup.DestroyAvatarSys) end
		if CoreCleanup.FovGui then pcall(function() CoreCleanup.FovGui:Destroy() end) end
		if CoreCleanup.EspGui then pcall(function() CoreCleanup.EspGui:Destroy() end) end
		if CoreCleanup.MusicSound then pcall(function() CoreCleanup.MusicSound:Destroy() end) end
		setHideName(false)
		setHideAvatar(false)
		if type(prevUnload) == "function" then pcall(prevUnload) end
	end
end

-- Load last saved toggles, colors, keybinds & settings, and keep auto-saving changes
local loadedAutosave, autosaveErr = BlueSix:EnableAutoSave("autosave")
if loadedAutosave then
	logActivity("Restored latest saved settings (autosave)", "success")
elseif autosaveErr and autosaveErr ~= "Config not found" then
	logActivity("AutoSave load failed: " .. tostring(autosaveErr), "error")
end

-- Initialize Auto Run on Server Hop & BlueSix/autorun folder after AutoSave restores flags
if CoreCleanup.InitAutoRun then CoreCleanup.InitAutoRun() end

Window:SelectTab(Tabs.Home)
task.delay(6.4, function()
	if not BlueSix.Unloaded then
		BlueSix:Notify({ Title = "BlueSix loaded", Content = "Press " .. BlueSix.ToggleKey.Name .. " to hide / show the UI", Duration = 5 })
	end
end)

-- Expose full API so users can extend tabs, sections, features & hooks outside loadstring
BlueSix.Window = Window
BlueSix.Tabs = Tabs
BlueSix.Core = {
	GetCharParts = getCharParts,
	IsMasterOn = isMasterOn,
	Log = logActivity,
	StopMusic = CoreCleanup.StopMusic,
	PlayMusicId = CoreCleanup.PlayMusicId,
	PlayYouTube = CoreCleanup.PlayYouTube,
	SearchYouTube = CoreCleanup.SearchYouTube,
	CheckYTBridge = CoreCleanup.CheckYTBridge,
	StopSpectate = CoreCleanup.StopSpectate,
	SetMusicHud = CoreCleanup.SetMusicHud,
	DockMusicHud = CoreCleanup.DockMusicHud,
	ServerHop = CoreCleanup.ServerHop,
	Rejoin = CoreCleanup.Rejoin,
	RunAutorun = CoreCleanup.RunAutorun,
	SyncAutoRunHop = CoreCleanup.SyncAutoRunHop,
	CopyAutoExec = CoreCleanup.CopyAutoExec,
}
return BlueSix
