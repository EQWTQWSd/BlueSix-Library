--[[
	 ____  _              ____  _
	| __ )| |_   _  ___  / ___|(_)_  __
	|  _ \| | | | |/ _ \ \___ \| \ \/ /
	| |_) | | |_| |  __/  ___) | |>  <
	|____/|_|\__,_|\___| |____/|_/_/\_\   UI Library

	BlueSix UI Library  v1.0.0
	Glass / acrylic UI library for Roblox executors.

	- Rounded, frosted-glass (acrylic blur) windows, no coloured outlines
	- Hover spotlight + press feedback on every control
	- Icon tab bar on top, Dynamic-Island style status bar when closed
	- Elements: Button, Toggle, Slider, Input, Dropdown, ColorPicker, Keybind,
	            Label, Paragraph, Console
	- Live theming (Library:SetTheme), config save / load, notifications

	Quick start:
		local BlueSix = loadstring(readfile("BlueSix.lua"))()
		local Window  = BlueSix:CreateWindow({ Title = "BlueSix" })
		local Home    = Window:AddTab({ Name = "Home", Icon = "home" })
		local Main    = Home:AddSection({ Name = "Main", Side = "Left" })
		Main:AddToggle({ Name = "Example", Flag = "Example", Callback = print })
]]

-- Build step (tools/build.py) replaces the line below with embedded PNG assets.
local EMBEDDED_ASSETS, ASSET_VERSION = {}, "dev" --@@BLUESIX_ASSETS@@
local EMBEDDED_SOUNDS = EMBEDDED_SOUNDS or {}

---------------------------------------------------------------------------
-- Environment
---------------------------------------------------------------------------
local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.BlueSixLibrary and type(genv.BlueSixLibrary.Unload) == "function" then
	pcall(function() genv.BlueSixLibrary:Unload() end)
end

local CloneRef = (typeof(cloneref) == "function" and cloneref) or function(o) return o end
local function Service(name) return CloneRef(game:GetService(name)) end

if game and type(game.IsLoaded) == "function" and not game:IsLoaded() then
	pcall(function() game.Loaded:Wait() end)
end

local Players          = Service("Players")
local TweenService     = Service("TweenService")
local UserInputService = Service("UserInputService")
local GuiService       = Service("GuiService")
local RunService       = Service("RunService")
local Lighting         = Service("Lighting")
local HttpService      = Service("HttpService")
local TextService      = Service("TextService")
local CoreGui          = Service("CoreGui")
local SoundService     = Service("SoundService")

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

local fs = {
	writefile  = typeof(writefile) == "function" and writefile or nil,
	readfile   = typeof(readfile) == "function" and readfile or nil,
	isfile     = typeof(isfile) == "function" and isfile or nil,
	isfolder   = typeof(isfolder) == "function" and isfolder or nil,
	makefolder = typeof(makefolder) == "function" and makefolder or nil,
	listfiles  = typeof(listfiles) == "function" and listfiles or nil,
}
fs.ok = fs.writefile and fs.readfile and fs.isfile and fs.isfolder and fs.makefolder and true or false
local getasset = (typeof(getcustomasset) == "function" and getcustomasset)
	or (typeof(getsynasset) == "function" and getsynasset) or nil

---------------------------------------------------------------------------
-- Library table
---------------------------------------------------------------------------
local Library = {
	Version        = "1.0.0",
	Folder         = "BlueSix",
	Flags          = {},   -- [flag] = value
	Options        = {},   -- [flag] = element object
	FlagListeners  = {},   -- [flag] = { fn, ... }
	Icons          = {},   -- [name] = asset string
	Sounds         = {},   -- [name] = Sound asset string
	SoundPool      = {},   -- [name] = Sound instance
	SFXEnabled     = true,
	SFXVolume      = 0.55,
	AutoSave       = false,
	AutoSaveName   = "autosave",
	Windows        = {},
	Connections    = {},
	ThemeObjects   = setmetatable({}, { __mode = "k" }),
	ThemeCallbacks = {},
	BlurEnabled    = true,
	ToggleKey      = Enum.KeyCode.RightShift,
	Unloaded       = false,
}
genv.BlueSixLibrary = Library

Library.Themes = {
	Midnight = {
		FontFamily               = "rbxasset://fonts/families/GothamSSm.json",
		Background               = Color3.fromRGB(11, 12, 16),
		GlassTransparency        = 0.24,  -- base glass when blur is ON
		SolidTransparency        = 0.06,  -- base glass when blur is OFF
		Surface                  = Color3.fromRGB(255, 255, 255),
		SurfaceTransparency      = 0.925, -- element background
		SurfaceHover             = 0.87,
		SurfacePress             = 0.82,
		SectionTransparency      = 0.955,
		Glow                     = Color3.fromRGB(255, 255, 255),
		Text                     = Color3.fromRGB(242, 242, 246),
		SubText                  = Color3.fromRGB(148, 148, 160),
		Accent                   = Color3.fromRGB(255, 255, 255),
		AccentText               = Color3.fromRGB(16, 16, 20),
		Island                   = Color3.fromRGB(7, 8, 12),
		IslandText               = Color3.fromRGB(245, 245, 248),
		IslandSubText            = Color3.fromRGB(150, 150, 162),
		IslandGlassTransparency  = 0.20,
		IslandSolidTransparency  = 0.04,
		Shadow                   = Color3.fromRGB(0, 0, 0),
		ShadowTransparency       = 0.30,
	},
	BlueSix = {
		Background = Color3.fromRGB(11, 13, 24),
		Accent     = Color3.fromRGB(78, 120, 255),
		AccentText = Color3.fromRGB(255, 255, 255),
		Glow       = Color3.fromRGB(150, 175, 255),
		SubText    = Color3.fromRGB(140, 146, 172),
		Island     = Color3.fromRGB(5, 6, 12),
	},
	Amethyst = {
		Background = Color3.fromRGB(16, 12, 24),
		Accent     = Color3.fromRGB(168, 120, 255),
		AccentText = Color3.fromRGB(255, 255, 255),
		Glow       = Color3.fromRGB(205, 175, 255),
		SubText    = Color3.fromRGB(152, 142, 172),
		Island     = Color3.fromRGB(8, 5, 12),
	},
	Frost = {
		Background          = Color3.fromRGB(236, 238, 244),
		GlassTransparency   = 0.28,
		SolidTransparency   = 0.04,
		Surface             = Color3.fromRGB(0, 0, 0),
		SurfaceTransparency = 0.955,
		SurfaceHover        = 0.93,
		SurfacePress        = 0.9,
		SectionTransparency = 0.975,
		Glow                = Color3.fromRGB(255, 255, 255),
		Text                = Color3.fromRGB(22, 22, 28),
		SubText             = Color3.fromRGB(104, 104, 116),
		Accent              = Color3.fromRGB(22, 22, 28),
		AccentText          = Color3.fromRGB(250, 250, 252),
		ShadowTransparency  = 0.6,
	},
}
-- Presets other than Midnight only override some keys, so fill them from Midnight.
for name, preset in pairs(Library.Themes) do
	if name ~= "Midnight" then
		for k, v in pairs(Library.Themes.Midnight) do
			if preset[k] == nil then preset[k] = v end
		end
	end
end
Library.Theme = table.clone(Library.Themes.Midnight)
local Theme = Library.Theme

---------------------------------------------------------------------------
-- Constants
---------------------------------------------------------------------------
local ISLAND_Y, ISLAND_H = 10, 36
local WINDOW_RADIUS = 16
local SHADOW = { Pad = 96, Slice = Rect.new(140, 140, 372, 372) } -- matches tools/build.py
local PILL_SHADOW = { Pad = 56, Slice = Rect.new(124, 124, 132, 132) } -- matches tools/build.py
local EASE = Enum.EasingStyle
local DIR = Enum.EasingDirection
local MB1, TOUCH = Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch
local MOVE = Enum.UserInputType.MouseMovement

---------------------------------------------------------------------------
-- Utilities
---------------------------------------------------------------------------
local function Create(class, props, children)
	local inst = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then parent = v else inst[k] = v end
	end
	for _, child in ipairs(children or {}) do child.Parent = inst end
	if parent then inst.Parent = parent end
	return inst
end

local function Tween(obj, info, props)
	if type(info) == "number" then
		info = TweenInfo.new(info, EASE.Quint, DIR.Out)
	end
	local t = TweenService:Create(obj, info, props)
	t:Play()
	return t
end

local function Corner(parent, radius)
	if typeof(radius) ~= "UDim" then radius = UDim.new(0, radius or 10) end
	return Create("UICorner", { CornerRadius = radius, Parent = parent })
end

local function Padding(parent, t, b, l, r)
	return Create("UIPadding", {
		PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0),
		PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or 0),
		Parent = parent,
	})
end

local function Themed(inst, map)
	Library.ThemeObjects[inst] = map
	for prop, key in pairs(map) do inst[prop] = Theme[key] end
	return inst
end

local function Font_(weight)
	return Font.new(Theme.FontFamily, weight or Enum.FontWeight.Regular)
end

local function Label(props)
	local weight, colorKey = props.Weight, props.Color or "Text"
	props.Weight, props.Color = nil, nil
	local p = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		FontFace = Font_(weight),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 2,
	}
	for k, v in pairs(props) do p[k] = v end
	return Themed(Create("TextLabel", p), { TextColor3 = colorKey })
end

local function TextWidth(text, size, bold, font)
	local ok, v = pcall(function()
		return TextService:GetTextSize(text, size, font or (bold and Enum.Font.GothamBold or Enum.Font.GothamMedium), Vector2.new(10000, 200))
	end)
	return ok and v.X or (#text * size * 0.55)
end

local function SafeCall(fn, ...)
	if type(fn) ~= "function" then return end
	local args = table.pack(...)
	task.spawn(function()
		local ok, err = pcall(fn, table.unpack(args, 1, args.n))
		if not ok then warn("[BlueSix] callback error: " .. tostring(err)) end
	end)
end

local function Connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(Library.Connections, c)
	return c
end

local function IsPointer(input)
	return input.UserInputType == MB1 or input.UserInputType == TOUCH
end

local function GuiInset()
	local ok, tl = pcall(function() return GuiService:GetGuiInset() end)
	return (ok and typeof(tl) == "Vector2") and tl or Vector2.zero
end

local function MousePos()
	return UserInputService:GetMouseLocation() - GuiInset()
end

local function AbsToScreenPos(absPos)
	return absPos + GuiInset()
end

local function IsRendered(obj)
	local o = obj
	while o and not o:IsA("LayerCollector") do
		if o:IsA("GuiObject") and not o.Visible then return false end
		o = o.Parent
	end
	return o ~= nil and o.Enabled
end

local function GetGuiParent()
	local ok, hui = pcall(function() return typeof(gethui) == "function" and gethui() end)
	if ok and hui then return hui end
	local ok2 = pcall(function()
		local probe = Instance.new("Folder")
		probe.Parent = CoreGui
		probe:Destroy()
	end)
	if ok2 then return CoreGui end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function ProtectGui(gui)
	pcall(function()
		if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then syn.protect_gui(gui) end
	end)
	pcall(function()
		if typeof(protectgui) == "function" then protectgui(gui) end
	end)
end

---------------------------------------------------------------------------
-- Base64 + asset loading (embedded PNG -> executor workspace -> getcustomasset)
---------------------------------------------------------------------------
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64Lookup = {}
for i = 1, #B64 do B64Lookup[string.byte(B64, i)] = i - 1 end

local function Base64Decode(s)
	s = string.gsub(s, "[^%w%+/]", "")
	local out, n, len = {}, 0, #s
	for i = 1, len, 4 do
		local a, b = B64Lookup[string.byte(s, i)], B64Lookup[string.byte(s, i + 1) or 0]
		local c, d = B64Lookup[string.byte(s, i + 2) or 0], B64Lookup[string.byte(s, i + 3) or 0]
		local v = (a or 0) * 262144 + (b or 0) * 4096 + (c or 0) * 64 + (d or 0)
		n += 1; out[n] = string.char(bit32.extract(v, 16, 8))
		if c then n += 1; out[n] = string.char(bit32.extract(v, 8, 8)) end
		if d then n += 1; out[n] = string.char(bit32.band(v, 255)) end
	end
	return table.concat(out)
end

local function EnsureFolder(path)
	if not fs.ok then return end
	local ok, exists = pcall(fs.isfolder, path)
	if not (ok and exists) then
		pcall(fs.makefolder, path)
	end
end

function Library:LoadAssets()
	if not (fs.ok and getasset) then return false end
	local dir = self.Folder .. "/assets/" .. tostring(ASSET_VERSION)
	EnsureFolder(self.Folder)
	EnsureFolder(self.Folder .. "/assets")
	EnsureFolder(dir)
	for name, data in pairs(EMBEDDED_ASSETS) do
		local path = dir .. "/" .. name .. ".png"
		local ok, id = pcall(function()
			if not fs.isfile(path) then fs.writefile(path, Base64Decode(data)) end
			return getasset(path)
		end)
		if ok and id and self.Icons[name] == nil then self.Icons[name] = id end
	end
	for name, data in pairs(EMBEDDED_SOUNDS) do
		local path = dir .. "/" .. name .. ".wav"
		local ok, id = pcall(function()
			if not fs.isfile(path) then fs.writefile(path, Base64Decode(data)) end
			return getasset(path)
		end)
		if ok and id and self.Sounds[name] == nil then self.Sounds[name] = id end
	end
	return true
end

function Library:AddSound(name, source)
	if type(source) == "number" then source = "rbxassetid://" .. source end
	if type(source) == "string" and not source:find("^rbxasset") and not source:find("^http") then
		if fs.isfile and getasset and fs.isfile(source) then
			local ok, id = pcall(getasset, source)
			source = ok and id or nil
		end
	end
	self.Sounds[name] = source
	if self.SoundPool[name] then
		pcall(function() self.SoundPool[name]:Destroy() end)
		self.SoundPool[name] = nil
	end
	return source
end

function Library:SetSFX(enabled, volume)
	if enabled ~= nil then self.SFXEnabled = enabled and true or false end
	if volume ~= nil then self.SFXVolume = math.clamp(tonumber(volume) or 0.55, 0, 1) end
end

local lastHoverSFX = 0
function Library:PlaySFX(name, pitch, volumeScale)
	if not self.SFXEnabled or self.SFXVolume <= 0 or self.Unloaded or self._LoadingConfig then return end
	if name == "hover" then
		local now = os.clock()
		if now - lastHoverSFX < 0.045 then return end
		lastHoverSFX = now
	end
	local id = self.Sounds[name]
	if not id then return end
	pcall(function()
		local snd = self.SoundPool[name]
		if not snd or not snd.Parent then
			snd = Create("Sound", {
				Name = "BlueSixSFX_" .. tostring(name),
				SoundId = id,
				Volume = self.SFXVolume * (volumeScale or 1),
				PlaybackSpeed = pitch or 1,
				Parent = SoundService or CoreGui,
			})
			self.SoundPool[name] = snd
		end
		snd.Volume = self.SFXVolume * (volumeScale or 1)
		snd.PlaybackSpeed = pitch or 1
		snd.TimePosition = 0
		snd:Play()
	end)
end

--- Register / override an icon. Source can be an asset id (number or rbxassetid://),
--- or a path of a PNG inside the executor workspace folder.
function Library:AddIcon(name, source)
	if type(source) == "number" then source = "rbxassetid://" .. source end
	if type(source) == "string" and not source:find("^rbxasset") and not source:find("^http") then
		if fs.isfile and getasset and fs.isfile(source) then
			local ok, id = pcall(getasset, source)
			source = ok and id or nil
		end
	end
	self.Icons[name] = source
	return source
end

function Library:GetIcon(icon)
	if icon == nil or icon == "" then return nil end
	if type(icon) == "number" then return "rbxassetid://" .. icon end
	if self.Icons[icon] then return self.Icons[icon] end
	if type(icon) == "string" and (icon:find("^rbxasset") or icon:find("^http")) then return icon end
	return nil
end

---------------------------------------------------------------------------
-- Theme API
---------------------------------------------------------------------------
function Library:GetGlassTransparency()
	return self.BlurEnabled and Theme.GlassTransparency or Theme.SolidTransparency
end

function Library:GetIslandTransparency()
	return self.BlurEnabled and Theme.IslandGlassTransparency or Theme.IslandSolidTransparency
end

function Library:SetTheme(t)
	if type(t) == "string" then t = self.Themes[t] end
	if type(t) ~= "table" then return end
	for k, v in pairs(t) do Theme[k] = v end
	for inst, map in pairs(self.ThemeObjects) do
		for prop, key in pairs(map) do
			pcall(function() inst[prop] = Theme[key] end)
		end
	end
	for _, cb in ipairs(self.ThemeCallbacks) do pcall(cb) end
end

function Library:RegisterTheme(name, tbl)
	local base = table.clone(self.Themes.Midnight)
	if type(tbl) == "table" then
		for k, v in pairs(tbl) do base[k] = v end
	end
	self.Themes[name] = base
	return base
end

function Library:GetFlag(flag)
	return self.Flags[flag]
end

function Library:SetFlag(flag, value, silent)
	local el = self.Options[flag]
	if el and el.Set then
		el:Set(value, silent)
	else
		self.Flags[flag] = value
	end
end

function Library:OnFlagChanged(flag, fn)
	if type(flag) ~= "string" or type(fn) ~= "function" then return function() end end
	self.FlagListeners[flag] = self.FlagListeners[flag] or {}
	table.insert(self.FlagListeners[flag], fn)
	return function()
		local list = self.FlagListeners[flag]
		if not list then return end
		for i, f in ipairs(list) do
			if f == fn then table.remove(list, i); break end
		end
	end
end

function Library:AddTab(o)
	local win = self.Windows[#self.Windows]
	return win and win:AddTab(o) or nil
end

function Library:GetTab(name)
	local win = self.Windows[#self.Windows]
	if not win then return nil end
	for _, t in ipairs(win.Tabs) do
		if t.Name == name then return t end
	end
	return nil
end

function Library:GetSection(tabName, secName)
	local tab = type(tabName) == "table" and tabName or self:GetTab(tabName)
	if not tab or not tab.Sections then return nil end
	return tab.Sections[secName]
end

function Library:RemoveOption(flag)
	local el = self.Options[flag]
	if el then
		if el.Destroy then pcall(function() el:Destroy() end) end
		self.Options[flag] = nil
	end
	self.Flags[flag] = nil
end

function Library:OnThemeChanged(cb)
	table.insert(self.ThemeCallbacks, cb)
end

---------------------------------------------------------------------------
-- Acrylic blur (Glass part + DepthOfField trick)
---------------------------------------------------------------------------
local Acrylic = { Objects = {}, Bound = false }

function Acrylic:Effect()
	if self.DOF and self.DOF.Parent then return self.DOF end
	self.DOF = Create("DepthOfFieldEffect", {
		Name = "BlueSixAcrylic", FarIntensity = 0, FocusDistance = 51.6,
		InFocusRadius = 50, NearIntensity = 1, Enabled = Library.BlurEnabled,
		Parent = Lighting,
	})
	return self.DOF
end

function Acrylic:Step()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local camCF = cam.CFrame
	for obj in pairs(self.Objects) do
		obj:Update(cam, camCF)
	end
end

function Acrylic:Bind()
	if self.Bound then return end
	self.Bound = true
	local ok = pcall(function()
		RunService:BindToRenderStep("BlueSixAcrylic", Enum.RenderPriority.Camera.Value + 1, function() Acrylic:Step() end)
	end)
	if not ok then
		self.Conn = RunService.RenderStepped:Connect(function() Acrylic:Step() end)
	end
end

function Acrylic.new(frame, inset)
	Acrylic:Effect()
	Acrylic:Bind()
	local part = Create("Part", {
		Name = "BlueSixGlass", Material = Enum.Material.Glass, Color = Color3.new(0, 0, 0),
		Transparency = 0.98, Size = Vector3.new(1, 1, 0), Anchored = true, CanCollide = false,
		CanQuery = false, CanTouch = false, CastShadow = false, Locked = true,
	}, {
		Create("SpecialMesh", { Name = "Mesh", MeshType = Enum.MeshType.Brick, Offset = Vector3.new(0, 0, -0.000001) }),
	})
	local obj = { Frame = frame, Part = part, Inset = inset or 4, Enabled = true }

	function obj:Update(cam, camCF)
		local f = self.Frame
		local show = self.Enabled and Library.BlurEnabled and f.Parent ~= nil and IsRendered(f)
		local size = f.AbsoluteSize - Vector2.new(self.Inset * 2, self.Inset * 2)
		if not show or size.X < 2 or size.Y < 2 then
			if self.Part.Parent then self.Part.Parent = nil end
			return
		end
		local pos = f.AbsolutePosition + GuiInset() + Vector2.new(self.Inset, self.Inset)
		local d = 0.001
		local r1 = cam:ViewportPointToRay(pos.X, pos.Y)
		local r2 = cam:ViewportPointToRay(pos.X + size.X, pos.Y)
		local r3 = cam:ViewportPointToRay(pos.X + size.X, pos.Y + size.Y)
		local tl, tr, br = r1.Origin + r1.Direction * d, r2.Origin + r2.Direction * d, r3.Origin + r3.Direction * d
		self.Part.CFrame = CFrame.fromMatrix((tl + br) / 2, camCF.XVector, camCF.YVector, camCF.ZVector)
		self.Part.Mesh.Scale = Vector3.new((tr - tl).Magnitude, (tr - br).Magnitude, 0)
		if self.Part.Parent ~= cam then self.Part.Parent = cam end
	end

	function obj:Destroy()
		Acrylic.Objects[self] = nil
		self.Part:Destroy()
	end

	Acrylic.Objects[obj] = true
	frame.Destroying:Connect(function() obj:Destroy() end)
	return obj
end

function Acrylic:Destroy()
	for obj in pairs(self.Objects) do pcall(function() obj.Part:Destroy() end) end
	self.Objects = {}
	pcall(function() RunService:UnbindFromRenderStep("BlueSixAcrylic") end)
	if self.Conn then self.Conn:Disconnect() end
	if self.DOF then self.DOF:Destroy() end
	self.Bound = false
end

function Library:SetBlur(state)
	self.BlurEnabled = state and true or false
	if Acrylic.DOF then Acrylic.DOF.Enabled = self.BlurEnabled end
	for _, cb in ipairs(self.ThemeCallbacks) do pcall(cb) end
end

---------------------------------------------------------------------------
-- Visual helpers
---------------------------------------------------------------------------
local function Shadow(parent, spread, zindex, kind)
	local isPill = kind == "pill"
	local img = isPill and (Library.Icons.pill_shadow or Library.Icons.shadow) or Library.Icons.shadow
	if not img then return nil end
	local cfg = (isPill and Library.Icons.pill_shadow) and PILL_SHADOW or SHADOW
	return Themed(Create("ImageLabel", {
		Name = "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, spread * 2, 1, spread * 2), BackgroundTransparency = 1, Image = img,
		ScaleType = Enum.ScaleType.Slice, SliceCenter = cfg.Slice, SliceScale = spread / cfg.Pad,
		ZIndex = zindex or 0, Parent = parent,
	}), { ImageColor3 = "Shadow", ImageTransparency = "ShadowTransparency" })
end

-- Draws a "V" chevron made from two rounded bars (no font glyph dependency).
local function Chevron(parent, props)
	local holder = Create("Frame", { Size = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, ZIndex = 3, Parent = parent })
	for k, v in pairs(props or {}) do holder[k] = v end
	for i, rot in ipairs({ 45, -45 }) do
		local bar = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, i == 1 and -2 or 2, 0.5, 0),
			Size = UDim2.fromOffset(7, 2), Rotation = rot, ZIndex = holder.ZIndex, Parent = holder,
		})
		Corner(bar, UDim.new(1, 0))
		Themed(bar, { BackgroundColor3 = "SubText" })
	end
	return holder
end

-- Hover spotlight (follows the cursor), background lift and press scale.
local function Interactive(obj, opts)
	opts = opts or {}
	local fx = { Hover = false, Pressed = false }
	local baseKey = opts.Base or "SurfaceTransparency"
	local glow = Create("Frame", {
		Name = "Glow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1, Parent = obj,
	})
	Themed(glow, { BackgroundColor3 = "Glow" })
	Corner(glow, opts.Radius or 10)
	local grad = Create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.32, 1),
			NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(0.68, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = glow,
	})
	local scale = Create("UIScale", { Parent = obj })
	local track

	function fx.Refresh()
		local idle = (opts.IdleTransparency ~= nil) and opts.IdleTransparency
			or (Theme[baseKey] ~= nil and Theme[baseKey] or 1)
		if not opts.NoBackground then
			local target = fx.Pressed and Theme.SurfacePress or (fx.Hover and Theme.SurfaceHover) or idle
			Tween(obj, 0.2, { BackgroundTransparency = target })
		end
		Tween(glow, 0.3, { BackgroundTransparency = fx.Hover and (opts.Glow or 0.86) or 1 })
		Tween(scale, TweenInfo.new(0.3, EASE.Back, DIR.Out), { Scale = fx.Pressed and (opts.PressScale or 0.98) or 1 })
	end

	obj.MouseEnter:Connect(function()
		fx.Hover = true
		fx.Refresh()
		if not track then
			track = RunService.RenderStepped:Connect(function()
				local m, ap, as = MousePos(), obj.AbsolutePosition, obj.AbsoluteSize
				grad.Offset = Vector2.new(math.clamp((m.X - ap.X) / math.max(as.X, 1), 0, 1) - 0.5, 0)
			end)
		end
	end)
	obj.MouseLeave:Connect(function()
		fx.Hover, fx.Pressed = false, false
		fx.Refresh()
		if track then track:Disconnect(); track = nil end
	end)
	obj.Destroying:Connect(function()
		if track then track:Disconnect(); track = nil end
	end)
	Library:OnThemeChanged(function()
		if obj.Parent then fx.Refresh() end
	end)
	obj.InputBegan:Connect(function(i)
		if IsPointer(i) then fx.Pressed = true; fx.Refresh() end
	end)
	obj.InputEnded:Connect(function(i)
		if IsPointer(i) then fx.Pressed = false; fx.Refresh() end
	end)
	return fx
end

local function Ripple(obj, radius)
	local holder = obj:FindFirstChild("RippleHolder")
	if not holder then
		holder = Create("CanvasGroup", {
			Name = "RippleHolder", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1, Parent = obj,
		})
		Corner(holder, radius or 10)
	end
	local m, ap, as = MousePos(), obj.AbsolutePosition, obj.AbsoluteSize
	local circle = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale((m.X - ap.X) / math.max(as.X, 1), (m.Y - ap.Y) / math.max(as.Y, 1)),
		Size = UDim2.fromScale(0, 0), SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundTransparency = 0.82, ZIndex = 1, Parent = holder,
	})
	Themed(circle, { BackgroundColor3 = "Glow" })
	Corner(circle, UDim.new(1, 0))
	Tween(circle, TweenInfo.new(0.65, EASE.Quart, DIR.Out), { Size = UDim2.fromScale(2.4, 2.4), BackgroundTransparency = 1 })
	task.delay(0.7, function() circle:Destroy() end)
end

---------------------------------------------------------------------------
-- Notifications (toasts, bottom-right)
---------------------------------------------------------------------------
local NotifyCount = 0

function Library:_NotifyHolder()
	if self.NotifyGui and self.NotifyGui.Parent then return self.NotifyHolder end
	local gui = Create("ScreenGui", {
		Name = "BlueSixNotify", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 10000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	ProtectGui(gui)
	gui.Parent = GetGuiParent()
	self.NotifyGui = gui
	self.NotifyHolder = Create("Frame", {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -18), Size = UDim2.new(0, 300, 1, -36),
		BackgroundTransparency = 1, Parent = gui,
	}, {
		Create("UIListLayout", {
			VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	return self.NotifyHolder
end

function Library:_Toast(o)
	local holder = self:_NotifyHolder()
	NotifyCount += 1
	local wrap = Create("Frame", {
		Name = "Toast", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = NotifyCount, Parent = holder,
	})
	local card = Create("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(40, 0),
		BackgroundTransparency = self:GetGlassTransparency(), GroupTransparency = 1, Parent = wrap,
	})
	Themed(card, { BackgroundColor3 = "Background" })
	Corner(card, 14)
	Padding(card, 12, 14, 12, 12)
	local icon = self:GetIcon(o.Icon or "logo")
	if icon then
		Create("ImageLabel", {
			Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, Image = icon,
			ScaleType = Enum.ScaleType.Fit, ZIndex = 2, Parent = card,
		})
	end
	local col = Create("Frame", {
		Position = UDim2.fromOffset(icon and 42 or 0, 0), Size = UDim2.new(1, icon and -42 or 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2, Parent = card,
	}, { Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }) })
	Label({ Text = o.Title or "BlueSix", TextSize = 13, Weight = Enum.FontWeight.Bold, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1, Parent = col })
	Label({
		Text = o.Content or o.Text or "", TextSize = 12, Color = "SubText", TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = col,
	})
	local bar = Create("Frame", {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -12, 1, 14), Size = UDim2.new(1, 24, 0, 2),
		BackgroundTransparency = 0.7, ZIndex = 3, Parent = card,
	})
	Themed(bar, { BackgroundColor3 = "Accent" })

	local blur = Acrylic.new(card, 6)
	local duration = o.Duration or 4
	Tween(card, TweenInfo.new(0.5, EASE.Quint, DIR.Out), { Position = UDim2.fromOffset(0, 0), GroupTransparency = 0 })
	Tween(bar, TweenInfo.new(duration, EASE.Linear), { Size = UDim2.new(0, 0, 0, 2) })
	task.delay(duration, function()
		Tween(card, TweenInfo.new(0.4, EASE.Quint, DIR.In), { Position = UDim2.fromOffset(40, 0), GroupTransparency = 1 })
		task.wait(0.4)
		blur:Destroy()
		wrap.AutomaticSize = Enum.AutomaticSize.None
		wrap.Size = UDim2.new(1, 0, 0, card.AbsoluteSize.Y)
		card.AutomaticSize = Enum.AutomaticSize.None
		Tween(wrap, 0.3, { Size = UDim2.new(1, 0, 0, 0) })
		task.wait(0.3)
		wrap:Destroy()
	end)
end

--- Library:Notify({ Title, Content, Duration, Icon }) or Library:Notify("text")
--- Uses the Dynamic Island while the window is closed, toasts otherwise.
function Library:Notify(o)
	if type(o) == "string" then o = { Title = "BlueSix", Content = o } end
	o = o or {}
	if o.Silent ~= true then self:PlaySFX(o.Sound or "notify") end
	local win = self.Windows[#self.Windows]
	if win and not win.Opened and not win.Animating and win.Island then
		win:_IslandNotify(o)
	else
		self:_Toast(o)
	end
end

---------------------------------------------------------------------------
-- Elements
---------------------------------------------------------------------------
local Section = {}
Section.__index = Section

local function FireFlag(flag, value)
	if not flag then return end
	local list = Library.FlagListeners[flag]
	if list then
		for _, fn in ipairs(table.clone(list)) do SafeCall(fn, value) end
	end
end

local function TouchAutoSave(immediate)
	if not (Library.AutoSave and not Library._LoadingConfig) then return end
	if immediate then
		Library._autoSaveSeq = (Library._autoSaveSeq or 0) + 1
		pcall(function() Library:SaveConfig(Library.AutoSaveName or "autosave") end)
	elseif Library._ScheduleAutoSave then
		Library:_ScheduleAutoSave()
	end
end

local function Register(el, flag)
	if flag then
		Library.Options[flag] = el
		Library.Flags[flag] = el.Value
	end
end

local function NewRow(section, o, height)
	section.Count += 1
	local hasDesc = o.Description ~= nil and o.Description ~= ""
	local h = height or (hasDesc and 52 or 38)
	local row = Create("TextButton", {
		Name = o.Name or "Element", AutoButtonColor = false, Text = "", Size = UDim2.new(1, 0, 0, h),
		LayoutOrder = section.Count, Parent = section.Container,
	})
	Themed(row, { BackgroundColor3 = "Surface", BackgroundTransparency = "SurfaceTransparency" })
	Corner(row, 10)
	local title = Label({
		Name = "Title", Text = o.Name or "", TextSize = 13, Weight = Enum.FontWeight.Medium,
		Position = UDim2.fromOffset(12, hasDesc and 9 or 0), Size = UDim2.new(1, -24, 0, hasDesc and 16 or h),
		TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
	})
	local desc
	if hasDesc then
		desc = Label({
			Name = "Description", Text = o.Description, TextSize = 11, Color = "SubText",
			Position = UDim2.fromOffset(12, 27), Size = UDim2.new(1, -24, 0, 14),
			TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
		})
	end
	local fx = Interactive(row, { Radius = 10, PressScale = o._PressScale })
	return row, title, desc, fx, h
end

local function BaseElement(el, row)
	el.Row = row
	function el:SetVisible(v) row.Visible = v end
	function el:Destroy() row:Destroy(); if el.Flag then Library.Options[el.Flag] = nil end end
	return el
end

-- Button --------------------------------------------------------------------
function Section:AddButton(o, cb)
	if type(o) == "string" then o = { Name = o, Callback = cb } end
	o = o or {}
	local B = { Type = "Button" }
	local row, title, desc = NewRow(self, o)
	title.Size = UDim2.new(1, -44, 0, title.Size.Y.Offset)
	if desc then desc.Size = UDim2.new(1, -44, 0, 14) end
	local arrow = Chevron(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Rotation = -90 })
	row.MouseEnter:Connect(function()
		Library:PlaySFX("hover", 1.0, 0.7)
		Tween(arrow, 0.25, { Position = UDim2.new(1, -9, 0.5, 0) })
	end)
	row.MouseLeave:Connect(function() Tween(arrow, 0.25, { Position = UDim2.new(1, -12, 0.5, 0) }) end)
	row.Activated:Connect(function()
		Library:PlaySFX("click")
		Ripple(row, 10)
		SafeCall(o.Callback)
	end)
	function B:SetText(t) title.Text = t end
	function B:Fire() SafeCall(o.Callback) end
	return BaseElement(B, row)
end

-- Toggle --------------------------------------------------------------------
function Section:AddToggle(o)
	o = o or {}
	local T = { Type = "Toggle", Value = o.Default == true, Flag = o.Flag }
	local row, title, desc = NewRow(self, o)
	title.Size = UDim2.new(1, -72, 0, title.Size.Y.Offset)
	if desc then desc.Size = UDim2.new(1, -72, 0, 14) end
	local sw = Create("Frame", {
		Name = "Switch", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(40, 22), ZIndex = 2, Parent = row,
	})
	Corner(sw, UDim.new(1, 0))
	local knob = Create("Frame", { Name = "Knob", Size = UDim2.fromOffset(16, 16), ZIndex = 3, Parent = sw })
	Corner(knob, UDim.new(1, 0))
	local pressed = false

	local function render(instant)
		local info = instant and TweenInfo.new(0) or TweenInfo.new(0.35, EASE.Quint, DIR.Out)
		local kw = pressed and 20 or 16
		if T.Value then
			Tween(sw, info, { BackgroundColor3 = Theme.Accent, BackgroundTransparency = 0 })
			Tween(knob, info, {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -3, 0.5, 0), Size = UDim2.fromOffset(kw, 16),
				BackgroundColor3 = Theme.AccentText, BackgroundTransparency = 0,
			})
		else
			Tween(sw, info, { BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.86 })
			Tween(knob, info, {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(kw, 16),
				BackgroundColor3 = Theme.Text, BackgroundTransparency = 0.2,
			})
		end
	end

	function T:Set(v, silent)
		self.Value = v and true or false
		if self.Flag then Library.Flags[self.Flag] = self.Value end
		render()
		if not silent then
			Library:PlaySFX(self.Value and "toggle_on" or "toggle_off")
			SafeCall(o.Callback, self.Value)
			FireFlag(self.Flag, self.Value)
			TouchAutoSave(true)
		end
	end
	function T:Get() return self.Value end

	row.InputBegan:Connect(function(i) if IsPointer(i) then pressed = true; render() end end)
	row.InputEnded:Connect(function(i) if IsPointer(i) then pressed = false; render() end end)
	row.MouseLeave:Connect(function() if pressed then pressed = false; render() end end)
	row.Activated:Connect(function() T:Set(not T.Value) end)
	Library:OnThemeChanged(function() render(true) end)

	render(true)
	Register(T, o.Flag)
	return BaseElement(T, row)
end

-- Slider --------------------------------------------------------------------
function Section:AddSlider(o)
	o = o or {}
	o._PressScale = 0.995
	local min, max = o.Min or 0, o.Max or 100
	local inc = o.Increment or o.Rounding or 1
	local decimals = #(tostring(inc):match("%.(%d+)") or "")
	local S = { Type = "Slider", Min = min, Max = max, Flag = o.Flag }
	local hasDesc = o.Description ~= nil and o.Description ~= ""
	local row, title, desc = NewRow(self, o, hasDesc and 64 or 50)
	title.Position = UDim2.fromOffset(12, 8)
	title.Size = UDim2.new(1, -110, 0, 16)
	if desc then desc.Position = UDim2.fromOffset(12, 25); desc.Size = UDim2.new(1, -110, 0, 14) end

	local valueBox = Create("TextBox", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 7), Size = UDim2.fromOffset(90, 18),
		BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", TextSize = 12,
		FontFace = Font_(Enum.FontWeight.Medium), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3, Parent = row,
	})
	Themed(valueBox, { TextColor3 = "SubText" })
	local bar = Create("Frame", {
		Name = "Bar", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.new(1, -24, 0, 6),
		BackgroundTransparency = 0.9, ZIndex = 2, Parent = row,
	})
	Themed(bar, { BackgroundColor3 = "Surface" })
	Corner(bar, UDim.new(1, 0))
	local fill = Create("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), ZIndex = 3, Parent = bar })
	Themed(fill, { BackgroundColor3 = "Accent" })
	Corner(fill, UDim.new(1, 0))
	local knob = Create("Frame", {
		Name = "Knob", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14), ZIndex = 4, Parent = bar,
	})
	Themed(knob, { BackgroundColor3 = "Accent" })
	Corner(knob, UDim.new(1, 0))
	local knobScale = Create("UIScale", { Scale = 0.7, Parent = knob })

	local function fmt(v)
		return string.format("%." .. decimals .. "f", v) .. (o.Suffix or "")
	end

	function S:Set(v, silent)
		v = tonumber(v) or self.Value or min
		v = math.floor((v - min) / inc + 0.5) * inc + min
		v = math.clamp(tonumber(string.format("%." .. decimals .. "f", v)), min, max)
		local changed = v ~= self.Value
		self.Value = v
		local pct = (max == min) and 0 or (v - min) / (max - min)
		Tween(fill, 0.12, { Size = UDim2.fromScale(pct, 1) })
		Tween(knob, 0.12, { Position = UDim2.fromScale(pct, 0.5) })
		if not valueBox:IsFocused() then valueBox.Text = fmt(v) end
		if self.Flag then Library.Flags[self.Flag] = v end
		if changed and not silent then
			SafeCall(o.Callback, v)
			FireFlag(self.Flag, v)
			TouchAutoSave()
		end
	end
	function S:Get() return self.Value end

	local dragging = false
	local function fromX(x)
		local ap, as = bar.AbsolutePosition, bar.AbsoluteSize
		S:Set(min + math.clamp((x - ap.X) / math.max(as.X, 1), 0, 1) * (max - min))
	end
	local function setScrolling(state)
		local sc = row:FindFirstAncestorWhichIsA("ScrollingFrame")
		if sc then sc.ScrollingEnabled = state end
	end
	row.InputBegan:Connect(function(i)
		if IsPointer(i) and MousePos().Y >= bar.AbsolutePosition.Y - 14 then
			dragging = true
			setScrolling(false)
			Library:PlaySFX("hover", 1.15, 0.9)
			Tween(knobScale, TweenInfo.new(0.3, EASE.Back, DIR.Out), { Scale = 1.15 })
			fromX(MousePos().X)
		end
	end)
	row.MouseEnter:Connect(function() if not dragging then Tween(knobScale, 0.25, { Scale = 1 }) end end)
	row.MouseLeave:Connect(function() if not dragging then Tween(knobScale, 0.25, { Scale = 0.7 }) end end)
	Connect(UserInputService.InputChanged, function(i)
		if dragging and (i.UserInputType == MOVE or i.UserInputType == TOUCH) then fromX(i.Position.X) end
	end)
	Connect(UserInputService.InputEnded, function(i)
		if dragging and IsPointer(i) then
			dragging = false
			setScrolling(true)
			Tween(knobScale, 0.25, { Scale = 0.7 })
		end
	end)
	valueBox.FocusLost:Connect(function()
		local n = tonumber((valueBox.Text:gsub("[^%d%.%-]", "")))
		if n then S:Set(n) end
		valueBox.Text = fmt(S.Value)
	end)

	S:Set(o.Default or min, true)
	Register(S, o.Flag)
	return BaseElement(S, row)
end

-- Input ---------------------------------------------------------------------
function Section:AddInput(o)
	o = o or {}
	local I = { Type = "Input", Value = tostring(o.Default or ""), Flag = o.Flag }
	local row, title, desc = NewRow(self, o)
	title.Size = UDim2.new(0.5, -18, 0, title.Size.Y.Offset)
	if desc then desc.Size = UDim2.new(0.5, -18, 0, 14) end
	local box = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.new(0.5, 0, 0, 26),
		BackgroundTransparency = 0.95, ClipsDescendants = true, ZIndex = 2, Parent = row,
	})
	Themed(box, { BackgroundColor3 = "Surface" })
	Corner(box, 8)
	local tb = Create("TextBox", {
		Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -18, 1, 0), BackgroundTransparency = 1,
		Text = I.Value, PlaceholderText = o.Placeholder or "Type here...", ClearTextOnFocus = o.ClearOnFocus == true,
		TextSize = 12, FontFace = Font_(), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3, Parent = box,
	})
	Themed(tb, { TextColor3 = "Text", PlaceholderColor3 = "SubText" })

	function I:Set(v, silent)
		self.Value = tostring(v or "")
		if tb.Text ~= self.Value then tb.Text = self.Value end
		if self.Flag then Library.Flags[self.Flag] = self.Value end
		if not silent then
			SafeCall(o.Callback, self.Value)
			FireFlag(self.Flag, self.Value)
			TouchAutoSave(true)
		end
	end
	function I:Get() return self.Value end

	tb.Focused:Connect(function() Tween(box, 0.2, { BackgroundTransparency = 0.88 }) end)
	tb.FocusLost:Connect(function(enter)
		Tween(box, 0.25, { BackgroundTransparency = 0.95 })
		if o.Numeric and not tonumber(tb.Text) then tb.Text = I.Value; return end
		if not o.Live then I:Set(tb.Text) end
	end)
	tb:GetPropertyChangedSignal("Text"):Connect(function()
		if o.Numeric then
			local clean = tb.Text:gsub("[^%d%.%-]", "")
			if clean ~= tb.Text then tb.Text = clean; return end
		end
		if o.MaxLength and #tb.Text > o.MaxLength then tb.Text = tb.Text:sub(1, o.MaxLength); return end
		if o.Live then I:Set(tb.Text) end
	end)
	row.Activated:Connect(function() tb:CaptureFocus() end)

	Register(I, o.Flag)
	return BaseElement(I, row)
end

-- Dropdown ------------------------------------------------------------------
function Section:AddDropdown(o)
	o = o or {}
	local D = { Type = "Dropdown", Options = o.Options or o.Values or {}, Multi = o.Multi == true, Open = false, Flag = o.Flag }
	if D.Multi then
		D.Value = {}
		for _, v in ipairs(type(o.Default) == "table" and o.Default or {}) do D.Value[v] = true end
	else
		D.Value = o.Default
	end
	o._PressScale = 0.995
	local hasDesc = o.Description ~= nil and o.Description ~= ""
	local baseH = hasDesc and 52 or 38
	local row, title, desc = NewRow(self, o, baseH)
	row.ClipsDescendants = true
	title.Size = UDim2.new(0.5, -12, 0, title.Size.Y.Offset)
	if desc then desc.Size = UDim2.new(0.5, -12, 0, 14) end

	local valueLbl = Label({
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -32, 0, 0), Size = UDim2.new(0.5, -20, 0, baseH),
		TextXAlignment = Enum.TextXAlignment.Right, TextSize = 12, Color = "SubText",
		TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
	})
	local chev = Chevron(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0, baseH / 2) })
	local list = Create("ScrollingFrame", {
		Position = UDim2.fromOffset(6, baseH), Size = UDim2.new(1, -12, 0, 0), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 3, Parent = row,
	}, { Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }) })
	Themed(list, { ScrollBarImageColor3 = "SubText" })

	-- [value] = { Button = TextButton, Label = TextLabel, Dot = Frame }
	local items = {}

	local function selected(v)
		if D.Multi then return D.Value[v] == true end
		return D.Value == v
	end
	local function display()
		if D.Multi then
			local t = {}
			for _, v in ipairs(D.Options) do if D.Value[v] then table.insert(t, tostring(v)) end end
			return #t > 0 and table.concat(t, ", ") or "None"
		end
		return D.Value ~= nil and tostring(D.Value) or "None"
	end
	local function paint()
		valueLbl.Text = display()
		for v, it in pairs(items) do
			local s = selected(v)
			Tween(it.Button, 0.2, { BackgroundTransparency = s and 0.9 or 1 })
			Tween(it.Label, 0.2, { TextColor3 = s and Theme.Text or Theme.SubText })
			Tween(it.Dot, 0.25, { Size = s and UDim2.fromOffset(6, 6) or UDim2.fromOffset(0, 0) })
		end
	end
	local function setOpen(state)
		D.Open = state
		local lh = math.min(#D.Options, o.MaxVisible or 6) * 30
		list.Size = UDim2.new(1, -12, 0, lh)
		Tween(row, TweenInfo.new(0.4, EASE.Quint, DIR.Out), { Size = UDim2.new(1, 0, 0, state and (baseH + lh + 6) or baseH) })
		Tween(chev, 0.35, { Rotation = state and 180 or 0 })
	end

	function D:Refresh(options, keep)
		for _, it in pairs(items) do it.Button:Destroy() end
		items = {}
		self.Options = options or {}
		if not keep then
			if self.Multi then self.Value = {} else self.Value = nil end
		end
		for i, v in ipairs(self.Options) do
			local b = Create("TextButton", {
				Name = tostring(v), AutoButtonColor = false, Text = "", Size = UDim2.new(1, -4, 0, 28),
				BackgroundTransparency = 1, LayoutOrder = i, ZIndex = 4, Parent = list,
			})
			Themed(b, { BackgroundColor3 = "Surface" })
			Corner(b, 7)
			local dot = Create("Frame", {
				Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 13, 0.5, 0),
				Size = UDim2.fromOffset(0, 0), ZIndex = 5, Parent = b,
			})
			Themed(dot, { BackgroundColor3 = "Accent" })
			Corner(dot, UDim.new(1, 0))
			local lbl = Label({
				Name = "Label", Text = tostring(v), TextSize = 12, Color = "SubText", Position = UDim2.fromOffset(26, 0),
				Size = UDim2.new(1, -32, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5, Parent = b,
			})
			items[v] = { Button = b, Label = lbl, Dot = dot }
			b.MouseEnter:Connect(function() if not selected(v) then Tween(b, 0.15, { BackgroundTransparency = 0.95 }) end end)
			b.MouseLeave:Connect(function() if not selected(v) then Tween(b, 0.15, { BackgroundTransparency = 1 }) end end)
			b.Activated:Connect(function() D:Select(v) end)
		end
		if self.Open then setOpen(true) end
		if self.Flag then Library.Flags[self.Flag] = self.Value end
		paint()
	end

	function D:Select(v)
		if self.Multi then
			self.Value[v] = (not self.Value[v]) or nil
		else
			self.Value = v
			setOpen(false)
		end
		if self.Flag then Library.Flags[self.Flag] = self.Value end
		paint()
		Library:PlaySFX("click", 1.08, 0.85)
		SafeCall(o.Callback, self.Value)
		FireFlag(self.Flag, self.Value)
		TouchAutoSave(true)
	end

	function D:Set(v, silent)
		if self.Multi then
			self.Value = {}
			for _, x in ipairs(type(v) == "table" and v or { v }) do self.Value[x] = true end
		else
			self.Value = v
		end
		if self.Flag then Library.Flags[self.Flag] = self.Value end
		paint()
		if not silent then
			SafeCall(o.Callback, self.Value)
			FireFlag(self.Flag, self.Value)
			TouchAutoSave(true)
		end
	end
	function D:Get() return self.Value end
	function D:SetOpen(state) setOpen(state) end

	row.Activated:Connect(function()
		-- only the header area toggles the list (UIScale aware)
		local scale = row.AbsoluteSize.Y / math.max(row.Size.Y.Offset, 1)
		if MousePos().Y <= row.AbsolutePosition.Y + baseH * scale then
			Library:PlaySFX("click", D.Open and 0.92 or 1.06, 0.75)
			setOpen(not D.Open)
		end
	end)
	Library:OnThemeChanged(paint)

	D:Refresh(D.Options, true)
	Register(D, o.Flag)
	return BaseElement(D, row)
end

-- ColorPicker ---------------------------------------------------------------
local function ColorToHex(c)
	return string.format("#%02X%02X%02X",
		math.clamp(math.floor(c.R * 255 + 0.5), 0, 255),
		math.clamp(math.floor(c.G * 255 + 0.5), 0, 255),
		math.clamp(math.floor(c.B * 255 + 0.5), 0, 255))
end

local function ParseColor(v)
	if typeof(v) == "Color3" then return v end
	if type(v) == "table" and v[1] and v[2] and v[3] then
		return Color3.new(math.clamp(v[1], 0, 1), math.clamp(v[2], 0, 1), math.clamp(v[3], 0, 1))
	end
	if type(v) == "string" then
		local hex = v:gsub("#", ""):gsub("%s+", "")
		if #hex == 6 then
			local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
			if r and g and b then return Color3.fromRGB(r, g, b) end
		end
	end
	return nil
end

function Section:AddColorPicker(o)
	o = o or {}
	local initial = ParseColor(o.Default) or Color3.fromRGB(255, 255, 255)
	local h, s, v = Color3.toHSV(initial)
	local CP = { Type = "ColorPicker", Value = initial, Open = false, Flag = o.Flag }
	o._PressScale = 0.995
	local hasDesc = o.Description ~= nil and o.Description ~= ""
	local baseH = hasDesc and 52 or 38
	local expandedH = baseH + 146
	local row, title, desc = NewRow(self, o, baseH)
	row.ClipsDescendants = true
	title.Size = UDim2.new(1, -126, 0, title.Size.Y.Offset)
	if desc then desc.Size = UDim2.new(1, -126, 0, 14) end

	local hexLbl = Label({
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -48, 0, 0), Size = UDim2.fromOffset(70, baseH),
		TextXAlignment = Enum.TextXAlignment.Right, TextSize = 11, Color = "SubText",
		FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium),
		Text = ColorToHex(initial), Parent = row,
	})
	local swatch = Create("Frame", {
		Name = "Swatch", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0, baseH / 2),
		Size = UDim2.fromOffset(28, 18), BackgroundColor3 = initial, ZIndex = 3, Parent = row,
	})
	Corner(swatch, 6)

	local panel = Create("Frame", {
		Name = "Panel", Position = UDim2.fromOffset(10, baseH + 4), Size = UDim2.new(1, -20, 0, 136),
		BackgroundTransparency = 1, Visible = false, ZIndex = 3, Parent = row,
	})

	-- SV saturation / value box
	local svBox = Create("Frame", {
		Name = "SV", Size = UDim2.new(1, -28, 0, 102), BackgroundColor3 = Color3.fromHSV(h, 1, 1),
		ZIndex = 3, Parent = panel,
	})
	Corner(svBox, 8)
	local satOverlay = Create("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, Parent = svBox,
	}, {
		Create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	Corner(satOverlay, 8)
	local valOverlay = Create("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 5, Parent = svBox,
	}, {
		Create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
	Corner(valOverlay, 8)
	local SV_PAD = 7
	local function svDotPos()
		return UDim2.new(s, (1 - 2 * s) * SV_PAD, 1 - v, (2 * v - 1) * SV_PAD)
	end
	local svDot = Create("Frame", {
		Name = "Cursor", AnchorPoint = Vector2.new(0.5, 0.5), Position = svDotPos(),
		Size = UDim2.fromOffset(10, 10), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 6, Parent = svBox,
	})
	Corner(svDot, UDim.new(1, 0))
	local svDotInner = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6), BackgroundColor3 = initial, ZIndex = 7, Parent = svDot,
	})
	Corner(svDotInner, UDim.new(1, 0))

	-- Hue bar (vertical 7-stop rainbow)
	local hueBar = Create("Frame", {
		Name = "Hue", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(18, 102), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3, Parent = panel,
	}, {
		Create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0,     Color3.fromRGB(255, 0, 0)),
				ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
				ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
				ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
				ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
				ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
				ColorSequenceKeypoint.new(1,     Color3.fromRGB(255, 0, 0)),
			}),
		}),
	})
	Corner(hueBar, 6)
	local hueKnob = Create("Frame", {
		Name = "Cursor", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, h),
		Size = UDim2.fromOffset(20, 4), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 5, Parent = hueBar,
	})
	Corner(hueKnob, UDim.new(1, 0))

	-- Hex input row
	local hexWrap = Create("Frame", {
		Position = UDim2.fromOffset(0, 110), Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 0.92, ZIndex = 3, Parent = panel,
	})
	Themed(hexWrap, { BackgroundColor3 = "Surface" })
	Corner(hexWrap, 8)
	Label({
		Text = "HEX", TextSize = 10, Weight = Enum.FontWeight.Bold, Color = "SubText",
		Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(30, 26), ZIndex = 4, Parent = hexWrap,
	})
	local hexBox = Create("TextBox", {
		Position = UDim2.fromOffset(42, 0), Size = UDim2.new(1, -50, 1, 0), BackgroundTransparency = 1,
		Text = ColorToHex(initial), PlaceholderText = "#FFFFFF", ClearTextOnFocus = false,
		TextSize = 12, FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = hexWrap,
	})
	Themed(hexBox, { TextColor3 = "Text", PlaceholderColor3 = "SubText" })

	local function render()
		local c = Color3.fromHSV(h, s, v)
		CP.Value = c
		swatch.BackgroundColor3 = c
		svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svDot.Position = svDotPos()
		svDotInner.BackgroundColor3 = c
		hueKnob.Position = UDim2.fromScale(0.5, h)
		local hex = ColorToHex(c)
		hexLbl.Text = hex
		if not hexBox:IsFocused() then hexBox.Text = hex end
		if CP.Flag then Library.Flags[CP.Flag] = c end
	end

	local openSeq = 0
	local function setOpen(state)
		CP.Open = state
		openSeq += 1
		local seq = openSeq
		if state then panel.Visible = true end
		Tween(row, TweenInfo.new(0.4, EASE.Quint, DIR.Out), { Size = UDim2.new(1, 0, 0, state and (expandedH + 2) or baseH) })
		if not state then
			task.delay(0.4, function()
				if openSeq == seq and not CP.Open then panel.Visible = false end
			end)
		end
	end

	function CP:Set(color, silent)
		local parsed = ParseColor(color)
		if not parsed then return end
		h, s, v = Color3.toHSV(parsed)
		render()
		if not silent then
			SafeCall(o.Callback, self.Value)
			FireFlag(self.Flag, self.Value)
			TouchAutoSave(true)
		end
	end
	function CP:Get() return self.Value end
	function CP:SetOpen(state) setOpen(state) end

	local dragMode
	local function setScrolling(state)
		local sc = row:FindFirstAncestorWhichIsA("ScrollingFrame")
		if sc then sc.ScrollingEnabled = state end
	end
	local function updateSV(pos)
		local ap, as = svBox.AbsolutePosition, svBox.AbsoluteSize
		s = math.clamp((pos.X - ap.X) / math.max(as.X, 1), 0, 1)
		v = 1 - math.clamp((pos.Y - ap.Y) / math.max(as.Y, 1), 0, 1)
		render()
		SafeCall(o.Callback, CP.Value)
		TouchAutoSave()
	end
	local function updateHue(pos)
		local ap, as = hueBar.AbsolutePosition, hueBar.AbsoluteSize
		h = math.clamp((pos.Y - ap.Y) / math.max(as.Y, 1), 0, 1)
		render()
		SafeCall(o.Callback, CP.Value)
		TouchAutoSave()
	end

	svBox.InputBegan:Connect(function(i)
		if IsPointer(i) then
			dragMode = "sv"
			setScrolling(false)
			updateSV(MousePos())
		end
	end)
	hueBar.InputBegan:Connect(function(i)
		if IsPointer(i) then
			dragMode = "hue"
			setScrolling(false)
			updateHue(MousePos())
		end
	end)
	Connect(UserInputService.InputChanged, function(i)
		if dragMode and (i.UserInputType == MOVE or i.UserInputType == TOUCH) then
			local p = MousePos()
			if dragMode == "sv" then updateSV(p) else updateHue(p) end
		end
	end)
	Connect(UserInputService.InputEnded, function(i)
		if dragMode and IsPointer(i) then
			dragMode = nil
			setScrolling(true)
		end
	end)

	hexBox.Focused:Connect(function() Tween(hexWrap, 0.2, { BackgroundTransparency = 0.85 }) end)
	hexBox.FocusLost:Connect(function()
		Tween(hexWrap, 0.25, { BackgroundTransparency = 0.92 })
		local parsed = ParseColor(hexBox.Text)
		if parsed then
			CP:Set(parsed)
		else
			hexBox.Text = ColorToHex(CP.Value)
		end
	end)

	row.Activated:Connect(function()
		local scale = row.AbsoluteSize.Y / math.max(row.Size.Y.Offset, 1)
		if MousePos().Y <= row.AbsolutePosition.Y + baseH * scale then
			Library:PlaySFX("click", CP.Open and 0.92 or 1.06, 0.75)
			setOpen(not CP.Open)
		end
	end)

	render()
	Register(CP, o.Flag)
	return BaseElement(CP, row)
end

-- Keybind -------------------------------------------------------------------
local MouseAliases = {
	MouseButton1 = Enum.UserInputType.MouseButton1, MB1 = Enum.UserInputType.MouseButton1, LMB = Enum.UserInputType.MouseButton1,
	MouseButton2 = Enum.UserInputType.MouseButton2, MB2 = Enum.UserInputType.MouseButton2, RMB = Enum.UserInputType.MouseButton2,
	MouseButton3 = Enum.UserInputType.MouseButton3, MB3 = Enum.UserInputType.MouseButton3, MMB = Enum.UserInputType.MouseButton3,
}

local MouseDisplay = {
	[Enum.UserInputType.MouseButton1] = "MB1",
	[Enum.UserInputType.MouseButton2] = "MB2",
	[Enum.UserInputType.MouseButton3] = "MB3",
}

local function ToKeyCode(k)
	if typeof(k) == "EnumItem" then
		if k.EnumType == Enum.KeyCode or MouseDisplay[k] then return k end
		return nil
	end
	if type(k) == "string" and k ~= "" and k ~= "None" then
		if MouseAliases[k] then return MouseAliases[k] end
		local ok, v = pcall(function() return Enum.KeyCode[k] end)
		return ok and v or nil
	end
	return nil
end

local function FormatBind(bind)
	if not bind then return "None" end
	return MouseDisplay[bind] or bind.Name
end

local function MatchesBind(input, bind)
	if not bind then return false end
	if bind.EnumType == Enum.UserInputType then
		return input.UserInputType == bind
	end
	return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == bind
end

local KeybindModes = { "Hold", "Toggle", "Always", "Tap" }

local function CloseModePopup()
	if Library._ActivePopup then
		local p = Library._ActivePopup
		Library._ActivePopup = nil
		if p.Conn then pcall(function() p.Conn:Disconnect() end) end
		if p.Gui then pcall(function() p.Gui:Destroy() end) end
	end
end

local function OpenModePopup(anchorGui, anchorPos, currentMode, onSelect)
	CloseModePopup()
	if not anchorGui then return end
	local w, rowH, pad = 122, 28, 5
	local h = #KeybindModes * rowH + (#KeybindModes - 1) * 2 + pad * 2
	local vp = anchorGui.AbsoluteSize
	local x = math.clamp(anchorPos.X, 8, math.max(8, vp.X - w - 8))
	local y = math.clamp(anchorPos.Y, 8, math.max(8, vp.Y - h - 8))

	local holder = Create("Frame", {
		Name = "KeybindModeMenu", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1, ZIndex = 400, Parent = anchorGui,
	})
	Shadow(holder, 18, 399)
	local card = Create("Frame", {
		Name = "Card", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 400, Parent = holder,
	})
	Themed(card, { BackgroundColor3 = "Background" })
	Corner(card, 10)
	Padding(card, pad, pad, pad, pad)
	Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2), Parent = card })
	local scale = Create("UIScale", { Scale = 0.92, Parent = holder })

	for i, mode in ipairs(KeybindModes) do
		local active = (mode == currentMode)
		local btn = Create("TextButton", {
			Name = mode, AutoButtonColor = false, Text = "",
			Size = UDim2.new(1, 0, 0, rowH), LayoutOrder = i,
			BackgroundTransparency = active and 0.86 or 1, ZIndex = 401, Parent = card,
		})
		Themed(btn, { BackgroundColor3 = "Surface" })
		Corner(btn, 7)
		local dot = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 12, 0.5, 0),
			Size = active and UDim2.fromOffset(6, 6) or UDim2.fromOffset(0, 0),
			ZIndex = 402, Parent = btn,
		})
		Themed(dot, { BackgroundColor3 = "Accent" })
		Corner(dot, UDim.new(1, 0))
		Label({
			Text = mode, TextSize = 12, Weight = active and Enum.FontWeight.Bold or Enum.FontWeight.Medium,
			Color = active and "Text" or "SubText",
			Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -28, 1, 0), ZIndex = 402, Parent = btn,
		})
		btn.MouseEnter:Connect(function()
			if not active then Tween(btn, 0.12, { BackgroundTransparency = 0.92 }) end
		end)
		btn.MouseLeave:Connect(function()
			if not active then Tween(btn, 0.12, { BackgroundTransparency = 1 }) end
		end)
		btn.Activated:Connect(function()
			Library:PlaySFX("click", 1.08, 0.85)
			CloseModePopup()
			onSelect(mode)
		end)
	end

	local openedAt = os.clock()
	local conn = UserInputService.InputBegan:Connect(function(input)
		if os.clock() - openedAt < 0.15 then return end
		if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
			CloseModePopup()
			return
		end
		if IsPointer(input) or input.UserInputType == Enum.UserInputType.MouseButton2 then
			local m = MousePos()
			local ap, as = holder.AbsolutePosition, holder.AbsoluteSize
			local inside = m.X >= ap.X and m.X <= ap.X + as.X and m.Y >= ap.Y and m.Y <= ap.Y + as.Y
			if not inside then CloseModePopup() end
		end
	end)
	Library._ActivePopup = { Gui = holder, Conn = conn }

	Tween(card, TweenInfo.new(0.16, EASE.Quint, DIR.Out), { BackgroundTransparency = 0.06 })
	Tween(scale, TweenInfo.new(0.2, EASE.Back, DIR.Out), { Scale = 1 })
end

function Section:AddKeybind(o)
	o = o or {}
	local showMode = o.ShowMode ~= false
	local initMode = o.Mode or "Toggle"
	if not table.find(KeybindModes, initMode) then initMode = "Toggle" end
	local K = {
		Type = "Keybind",
		Value = ToKeyCode(o.Default),
		Mode = initMode,
		State = (initMode == "Always"),
		Listening = false,
		Flag = o.Flag,
	}
	local row, title, desc = NewRow(self, o)
	title.Size = UDim2.new(1, -110, 0, title.Size.Y.Offset)
	if desc then desc.Size = UDim2.new(1, -110, 0, 14) end

	local pill = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0.92, ZIndex = 2, Parent = row,
	})
	Themed(pill, { BackgroundColor3 = "Surface" })
	Corner(pill, 7)
	Padding(pill, 0, 0, 10, 10)
	local keyLbl = Label({
		Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12,
		Weight = Enum.FontWeight.Medium, Color = "Text", ZIndex = 3, Parent = pill,
	})

	local function paint()
		keyLbl.Text = K.Listening and "..." or FormatBind(K.Value)
		Tween(pill, 0.2, { BackgroundTransparency = K.Listening and 0.84 or 0.92 })
	end

	local function setState(active)
		active = active and true or false
		if K.State == active then return end
		K.State = active
		paint()
		SafeCall(o.OnState, active)
	end

	function K:SetMode(mode, silent)
		if not table.find(KeybindModes, mode) then return end
		self.Mode = mode
		self.State = (mode == "Always")
		paint()
		if not silent then
			SafeCall(o.OnModeChanged, mode)
			SafeCall(o.OnState, self.State)
			TouchAutoSave(true)
		end
	end
	function K:GetMode() return self.Mode end
	function K:GetState() return self.Mode == "Always" or self.State end
	function K:IsActive() return self:GetState() end

	function K:OpenModeMenu(posOverride)
		if not showMode then return end
		local now = os.clock()
		if now - (self._lastMenuOpen or 0) < 0.15 then return end
		self._lastMenuOpen = now
		Library:PlaySFX("click", 1.15, 0.75)
		local sg = row:FindFirstAncestorWhichIsA("ScreenGui")
		local pos = posOverride
		if not pos then
			local m = AbsToScreenPos(pill.AbsolutePosition)
			pos = Vector2.new(m.X, m.Y + pill.AbsoluteSize.Y + 6)
		end
		OpenModePopup(sg, pos, K.Mode, function(mode) K:SetMode(mode) end)
	end

	if showMode then
		-- 1) Native TextButton right-click events
		row.MouseButton2Click:Connect(function()
			if not K.Listening then K:OpenModeMenu(MousePos()) end
		end)
		-- 2) Direct InputBegan on row
		row.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton2 and not K.Listening then
				K:OpenModeMenu(MousePos())
			end
		end)
		-- 3) Global MouseButton2 hit-test fallback (never swallowed by ScrollingFrame/CanvasGroup/camera)
		Connect(UserInputService.InputBegan, function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton2 or K.Listening or not IsRendered(row) then return end
			local m = MousePos()
			local ap, as = row.AbsolutePosition, row.AbsoluteSize
			if m.X >= ap.X and m.X <= ap.X + as.X and m.Y >= ap.Y and m.Y <= ap.Y + as.Y then
				K:OpenModeMenu(m)
			end
		end)
	end

	function K:Set(v, silent)
		self.Value = ToKeyCode(v)
		if self.Flag then Library.Flags[self.Flag] = self.Value end
		paint()
		if not silent then
			Library:PlaySFX("click", 1.05, 0.8)
			SafeCall(o.Callback, self.Value)
			TouchAutoSave(true)
		end
	end
	function K:Get() return self.Value end

	local ignoreFirstClick = false
	row.Activated:Connect(function()
		CloseModePopup()
		K.Listening = true
		Library._ListeningKey = true
		ignoreFirstClick = true
		paint()
		task.defer(function() ignoreFirstClick = false end)
	end)
	Connect(UserInputService.InputBegan, function(input, gp)
		if K.Listening then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				K.Listening = false
				if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
					K:Set(nil)
				else
					K:Set(input.KeyCode)
				end
				task.defer(function() Library._ListeningKey = false end)
			elseif MouseDisplay[input.UserInputType] then
				if input.UserInputType == Enum.UserInputType.MouseButton1 and ignoreFirstClick then return end
				K.Listening = false
				K:Set(input.UserInputType)
				task.defer(function() Library._ListeningKey = false end)
			end
			return
		end
		if gp or not K.Value or not MatchesBind(input, K.Value) then return end
		if K.Mode == "Hold" then
			setState(true)
			SafeCall(o.OnPress or o.Pressed, true)
		elseif K.Mode == "Toggle" then
			setState(not K.State)
			SafeCall(o.OnPress or o.Pressed, K.State)
		elseif K.Mode == "Tap" then
			K.State = true
			paint()
			SafeCall(o.OnState, true)
			SafeCall(o.OnPress or o.Pressed, true)
			task.defer(function()
				K.State = false
				paint()
				SafeCall(o.OnState, false)
			end)
		elseif K.Mode == "Always" then
			SafeCall(o.OnPress or o.Pressed, true)
		end
	end)
	Connect(UserInputService.InputEnded, function(input)
		if K.Mode == "Hold" and K.Value and MatchesBind(input, K.Value) then
			setState(false)
		end
	end)

	Library:OnThemeChanged(paint)
	paint()
	Register(K, o.Flag)
	return BaseElement(K, row)
end

-- Label / Paragraph -----------------------------------------------------------
function Section:AddLabel(o)
	if type(o) == "string" then o = { Text = o } end
	o = o or {}
	self.Count += 1
	local lbl = Label({
		Text = o.Text or "", TextSize = o.TextSize or 12, Color = o.Color or "SubText", TextWrapped = true,
		RichText = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self.Count, Parent = self.Container,
	})
	Padding(lbl, 2, 2, 4, 4)
	local L = { Type = "Label" }
	function L:Set(t) lbl.Text = t end
	return BaseElement(L, lbl)
end

function Section:AddParagraph(o)
	o = o or {}
	self.Count += 1
	local frame = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = self.Count,
		Parent = self.Container,
	}, { Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }) })
	Themed(frame, { BackgroundColor3 = "Surface", BackgroundTransparency = "SurfaceTransparency" })
	Corner(frame, 10)
	Padding(frame, 10, 11, 12, 12)
	local t = Label({
		Text = o.Title or "", TextSize = 13, Weight = Enum.FontWeight.Medium, Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 1, Parent = frame,
	})
	local c = Label({
		Text = o.Content or "", TextSize = 12, Color = "SubText", TextWrapped = true, RichText = true,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = frame,
	})
	local P = { Type = "Paragraph" }
	function P:SetTitle(v) t.Text = v end
	function P:SetContent(v) c.Text = v end
	function P:Set(title, content)
		if title then t.Text = title end
		if content then c.Text = content end
	end
	return BaseElement(P, frame)
end

-- Image (avatar / banner / icon) ----------------------------------------------
function Section:AddImage(o)
	o = o or {}
	self.Count += 1
	local h = o.Height or 120
	local radius = o.CornerRadius or 10
	local holder = Create("Frame", {
		Name = o.Name or "Image", Size = UDim2.new(1, 0, 0, h),
		LayoutOrder = self.Count, Parent = self.Container,
	})
	Themed(holder, { BackgroundColor3 = "Surface", BackgroundTransparency = "SurfaceTransparency" })
	Corner(holder, 10)
	local imgSize = o.ImageSize or UDim2.fromOffset(h - 16, h - 16)
	local img = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = imgSize, BackgroundTransparency = 1, Image = o.Image or "",
		ScaleType = o.ScaleType or Enum.ScaleType.Crop, ZIndex = 2, Parent = holder,
	})
	Corner(img, radius)
	local I = { Type = "Image", Image = o.Image or "" }
	function I:Set(src)
		self.Image = src or ""
		img.Image = self.Image
	end
	function I:Get() return self.Image end
	return BaseElement(I, holder)
end

-- Console (for logs) ----------------------------------------------------------
local LogColors = {
	info = nil,
	success = Color3.fromRGB(120, 220, 150),
	warn = Color3.fromRGB(240, 200, 95),
	error = Color3.fromRGB(240, 105, 105),
}

function Section:AddConsole(o)
	o = o or {}
	self.Count += 1
	local frame = Create("Frame", {
		Size = UDim2.new(1, 0, 0, o.Height or 220), LayoutOrder = self.Count, Parent = self.Container,
	})
	Themed(frame, { BackgroundColor3 = "Surface", BackgroundTransparency = "SurfaceTransparency" })
	Corner(frame, 10)
	local scroll = Create("ScrollingFrame", {
		Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 2, Parent = frame,
	}, { Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }) })
	Themed(scroll, { ScrollBarImageColor3 = "SubText" })
	Padding(scroll, 4, 4, 6, 8)
	local C = { Type = "Console", Lines = 0 }
	local max = o.MaxLines or 300
	local order = 0

	local function esc(s)
		return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
	end

	function C:Log(text, kind)
		order += 1
		self.Lines += 1
		local col = LogColors[kind or "info"] or Theme.Text
		local hex = string.format("#%02X%02X%02X", col.R * 255, col.G * 255, col.B * 255)
		local sub = Theme.SubText
		local subHex = string.format("#%02X%02X%02X", sub.R * 255, sub.G * 255, sub.B * 255)
		local stamp = os.date("%H:%M:%S")
		Label({
			Text = string.format('<font color="%s">%s</font>  <font color="%s">%s</font>', subHex, stamp, hex, esc(text)),
			RichText = true, TextWrapped = true, TextSize = 12, FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json"),
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, ZIndex = 3, Parent = scroll,
		})
		if self.Lines > max then
			local first
			for _, ch in ipairs(scroll:GetChildren()) do
				if ch:IsA("TextLabel") and (not first or ch.LayoutOrder < first.LayoutOrder) then first = ch end
			end
			if first then first:Destroy(); self.Lines -= 1 end
		end
		if o.AutoScroll ~= false then
			task.defer(function() scroll.CanvasPosition = Vector2.new(0, 1e7) end)
		end
	end
	function C:Clear()
		for _, ch in ipairs(scroll:GetChildren()) do if ch:IsA("TextLabel") then ch:Destroy() end end
		self.Lines = 0
	end
	return BaseElement(C, frame)
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local Tab = {}
Tab.__index = Tab

function Tab:AddSection(o)
	if type(o) == "string" then o = { Name = o } end
	o = o or {}
	self.SectionCount += 1
	local column
	if self.Columns == 1 then
		column = self.Left
	elseif o.Side == "Right" or o.Side == 2 then
		column = self.Right
	elseif o.Side == "Left" or o.Side == 1 then
		column = self.Left
	else
		column = (self.SectionCount % 2 == 1) and self.Left or self.Right
	end
	local frame = Create("Frame", {
		Name = o.Name or "Section", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self.SectionCount, Parent = column,
	}, { Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }) })
	Themed(frame, { BackgroundColor3 = "Surface", BackgroundTransparency = "SectionTransparency" })
	Corner(frame, 14)
	Padding(frame, 8, 8, 8, 8)
	Create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.35),
		}),
		Parent = frame,
	})
	if o.Name and o.Name ~= "" then
		local head = Label({
			Text = string.upper(o.Name), TextSize = 11, Weight = Enum.FontWeight.Bold, Color = "SubText",
			Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 0, Parent = frame,
		})
		Padding(head, 0, 0, 4, 4)
	end
	local sec = setmetatable({ Container = frame, Count = 0, Tab = self, Name = o.Name }, Section)
	if self.Sections and o.Name and o.Name ~= "" then
		self.Sections[o.Name] = sec
	end
	return sec
end

---------------------------------------------------------------------------
-- Intro / Outro splash screen (blur + dim + spin-pause logo + progress bar)
---------------------------------------------------------------------------
function Library:PlayIntro(o, onDone)
	if type(o) == "function" then onDone = o; o = {} end
	o = o or {}
	local duration = math.max(1.2, tonumber(o.Duration) or 3.8)
	local titleText = o.Title or "BlueSix"
	local subText = o.Subtitle or "Initializing..."
	local readyText = o.ReadyText or "Ready"

	local gui = Create("ScreenGui", {
		Name = "BlueSixIntro", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 11000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	ProtectGui(gui)
	gui.Parent = GetGuiParent()
	self._IntroGui = gui

	local blur
	pcall(function()
		blur = Create("BlurEffect", { Name = "BlueSixIntroBlur", Size = 0, Enabled = true, Parent = Lighting })
	end)
	self._IntroBlur = blur

	local backdrop = Create("Frame", {
		Name = "Backdrop", Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 7, 11), BackgroundTransparency = 1,
		ZIndex = 1, Parent = gui,
	})

	local center = Create("Frame", {
		Name = "Center", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 340), BackgroundTransparency = 1, ZIndex = 2, Parent = gui,
	})

	local logoWrap = Create("Frame", {
		Name = "LogoWrap", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -52),
		Size = UDim2.fromOffset(176, 176), BackgroundTransparency = 1, ZIndex = 3, Parent = center,
	})
	local logoScale = Create("UIScale", { Scale = 0, Parent = logoWrap })
	local logoImg = self:GetIcon(o.Logo or "logo")
	local logo
	if logoImg then
		logo = Create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = logoImg,
			ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 4, Parent = logoWrap,
		})
	else
		local fb = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(128, 128), BackgroundColor3 = Theme.Accent, ZIndex = 4, Parent = logoWrap,
		})
		Corner(fb, 34)
		Label({
			Text = "B6", TextSize = 44, Weight = Enum.FontWeight.Bold, Color = "AccentText",
			Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, Parent = fb,
		})
		logo = fb
	end

	-- Per-character Unicode-safe wave text builder
	local function buildWaveText(parent, text, opts)
		opts = opts or {}
		local size = opts.TextSize or 16
		local weight = opts.Weight or Enum.FontWeight.Medium
		local bold = (weight == Enum.FontWeight.Bold or weight == Enum.FontWeight.ExtraBold or weight == Enum.FontWeight.Heavy)
		local tracking = opts.Tracking or 0.6
		local baseColor = opts.Color or Theme.Text
		local align = opts.Align or "Center"
		local height = opts.Height or math.ceil(size * 1.45)

		local holder = Create("Frame", {
			BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height),
			ZIndex = opts.ZIndex or 3, Parent = parent,
		})
		local raw = {}
		local totalW = 0
		local str = tostring(text or "")
		local okUtf = pcall(function()
			for _, cp in utf8.codes(str) do
				local ch = utf8.char(cp)
				local w = (ch == " ") and math.ceil(size * 0.32) or math.max(4, TextWidth(ch, size, bold))
				table.insert(raw, { ch = ch, w = w })
				totalW += w + tracking
			end
		end)
		if not okUtf then
			for i = 1, #str do
				local ch = str:sub(i, i)
				local w = (ch == " ") and math.ceil(size * 0.32) or math.max(4, TextWidth(ch, size, bold))
				table.insert(raw, { ch = ch, w = w })
				totalW += w + tracking
			end
		end
		if #raw > 0 then totalW -= tracking end

		local x = (align == "Center") and -totalW / 2 or 0
		local chars = {}
		local idx = 0
		local ff = Font_(weight)
		for _, item in ipairs(raw) do
			if item.ch ~= " " then
				idx += 1
				local baseX = (align == "Center") and (x + item.w / 2) or (x + item.w / 2)
				local lbl = Create("TextLabel", {
					BackgroundTransparency = 1, Text = item.ch, TextSize = size, FontFace = ff,
					TextColor3 = baseColor, TextTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = (align == "Center") and UDim2.new(0.5, baseX, 0.5, 6) or UDim2.new(0, baseX, 0.5, 4),
					Size = UDim2.fromOffset(item.w + 6, height),
					TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
					ZIndex = opts.ZIndex or 3, Parent = holder,
				})
				table.insert(chars, {
					lbl = lbl, align = align, baseX = baseX, baseY = 0,
					index = idx, color = baseColor, alpha = 1,
				})
			end
			x += item.w + tracking
		end

		local obj = { holder = holder, chars = chars, baseColor = baseColor }
		function obj:setAlpha(alpha, dur, stagger)
			for i, c in ipairs(self.chars) do
				local delay = (stagger and stagger > 0) and ((i - 1) * stagger) or 0
				local function apply()
					if not c.lbl.Parent then return end
					if dur and dur > 0 then
						Tween(c.lbl, TweenInfo.new(dur, EASE.Quint, alpha < 0.5 and DIR.Out or DIR.In), { TextTransparency = alpha })
					else
						c.lbl.TextTransparency = alpha
					end
				end
				if delay > 0 then task.delay(delay, apply) else apply() end
			end
		end
		function obj:setColor(col)
			self.baseColor = col
			for _, c in ipairs(self.chars) do c.color = col end
		end
		function obj:destroy()
			pcall(function() self.holder:Destroy() end)
		end
		return obj
	end

	-- Upgraded Title Wave
	local titleHolder = Create("Frame", {
		Name = "TitleWave", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 48),
		Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, ZIndex = 3, Parent = center,
	})
	local titleWave = buildWaveText(titleHolder, titleText, {
		TextSize = 34, Weight = Enum.FontWeight.ExtraBold, Tracking = 2,
		Color = Theme.Text, Align = "Center", Height = 44, ZIndex = 3,
	})

	-- Remade Frosted-Glass Capsule Loading Bar
	local barWrap = Create("Frame", {
		Name = "BarWrap", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 104),
		Size = UDim2.fromOffset(360, 12), BackgroundTransparency = 1, ZIndex = 3, Parent = center,
	})
	local barScale = Create("UIScale", { Scale = 0.90, Parent = barWrap })
	local barShadow = Shadow(barWrap, 18, 2, "pill")
	if barShadow then barShadow.ImageTransparency = 1 end

	local barTrack = Create("Frame", {
		Name = "Bar", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Surface,
		BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 3, Parent = barWrap,
	}, {
		Create("UIPadding", {
			PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
			PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2),
		}),
		Create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.25),
			}),
		}),
	})
	Corner(barTrack, UDim.new(1, 0))

	local accentSoft = Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.12)
	local barFill = Create("Frame", {
		Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 4, Parent = barTrack,
	}, {
		Create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, accentSoft),
				ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
			}),
		}),
	})
	Corner(barFill, UDim.new(1, 0))

	local barGlow = Create("Frame", {
		Name = "TipGlow", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(28, 14), BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1, ZIndex = 5, Parent = barFill,
	}, {
		Create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
	Corner(barGlow, UDim.new(1, 0))

	local barSheen = Create("Frame", {
		Name = "Sheen", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.38, 2),
		Position = UDim2.fromScale(-0.35, 0.5), Rotation = 18,
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.52, ZIndex = 6, Parent = barFill,
	}, {
		Create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})

	-- Meta row: Status wave text (left) + live monospace percentage (right)
	local metaRow = Create("Frame", {
		Name = "MetaRow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 126),
		Size = UDim2.fromOffset(360, 26), BackgroundTransparency = 1, ZIndex = 3, Parent = center,
	})
	local statusHolder = Create("Frame", {
		Name = "StatusWave", Size = UDim2.new(1, -56, 1, 0),
		BackgroundTransparency = 1, ZIndex = 3, Parent = metaRow,
	})
	local statusWave = buildWaveText(statusHolder, subText, {
		TextSize = 15, Weight = Enum.FontWeight.Medium, Tracking = 0.5,
		Color = Theme.SubText, Align = "Left", Height = 26, ZIndex = 3,
	})
	local pctLbl = Label({
		Text = "0%", TextSize = 13, Color = "Text",
		FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.SemiBold),
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(52, 22), TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1, ZIndex = 3, Parent = metaRow,
	})

	-- Single RenderStepped wave + live percentage loop
	local waveStart = os.clock()
	local waveActive = true
	local fadingOut = false
	local brightAccent = Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.35)
	if self._IntroWaveConn then pcall(function() self._IntroWaveConn:Disconnect() end) end
	local waveConn
	waveConn = RunService.RenderStepped:Connect(function()
		if not waveActive or self.Unloaded then
			if waveConn then waveConn:Disconnect() end
			if self._IntroWaveConn == waveConn then self._IntroWaveConn = nil end
			return
		end
		local t = os.clock() - waveStart
		-- Title wave
		for _, c in ipairs(titleWave.chars) do
			local phase = t * 4.0 - c.index * 0.45
			local dy = math.sin(phase) * 3.6
			local crest = math.max(0, math.sin(phase))
			c.lbl.Position = UDim2.new(0.5, c.baseX, 0.5, dy)
			c.lbl.TextColor3 = titleWave.baseColor:Lerp(brightAccent, crest * 0.45)
		end
		-- Status wave
		if statusWave then
			for _, c in ipairs(statusWave.chars) do
				local phase = t * 5.2 - c.index * 0.34
				local dy = math.sin(phase) * 2.4
				local crest = math.max(0, math.sin(phase))
				c.lbl.Position = UDim2.new(0, c.baseX, 0.5, dy)
				c.lbl.TextColor3 = statusWave.baseColor:Lerp(Theme.Text, crest * 0.65)
			end
		end
		-- Live percentage & tip bloom pulse (stopped during outro so barGlow fades cleanly)
		if not fadingOut then
			local pct = math.clamp(math.floor(barFill.Size.X.Scale * 100 + 0.5), 0, 100)
			pctLbl.Text = tostring(pct) .. "%"
			if pct > 0 then
				barGlow.BackgroundTransparency = 0.35 + 0.2 * math.sin(t * 6)
			end
		end
	end)
	self._IntroWaveConn = waveConn

	local function setStatusWave(newText, isReady)
		if statusWave then
			statusWave:destroy()
			statusWave = nil
		end
		local col = isReady and Theme.Accent:Lerp(Theme.Text, 0.25) or Theme.SubText
		statusWave = buildWaveText(statusHolder, newText, {
			TextSize = 15, Weight = isReady and Enum.FontWeight.SemiBold or Enum.FontWeight.Medium,
			Tracking = 0.5, Color = col, Align = "Left", Height = 26, ZIndex = 3,
		})
		statusWave:setAlpha(0, 0.28, 0.015)
	end

	local done = false
	task.spawn(function()
		-- 1) Dim & blur screen + dynamic lift & pop-in for logo (no framing box)
		logoWrap.Position = UDim2.new(0.5, 0, 0.5, -24)
		Tween(backdrop, TweenInfo.new(0.90, EASE.Quart, DIR.Out), { BackgroundTransparency = 0.36 })
		if blur then Tween(blur, TweenInfo.new(0.90, EASE.Quart, DIR.Out), { Size = 24 }) end
		Tween(logoScale, TweenInfo.new(0.95, EASE.Back, DIR.Out), { Scale = 1 })
		Tween(logoWrap, TweenInfo.new(0.95, EASE.Quint, DIR.Out), { Position = UDim2.new(0.5, 0, 0.5, -52) })
		if logo:IsA("ImageLabel") then
			Tween(logo, TweenInfo.new(0.65, EASE.Quint, DIR.Out), { ImageTransparency = 0 })
		end
		titleWave:setAlpha(0, 0.45, 0.035)
		Tween(barScale, TweenInfo.new(0.72, EASE.Back, DIR.Out), { Scale = 1 })
		Tween(barTrack, TweenInfo.new(0.72, EASE.Quint, DIR.Out), { BackgroundTransparency = 0.86 })
		if barShadow then Tween(barShadow, TweenInfo.new(0.72, EASE.Quint, DIR.Out), { ImageTransparency = Theme.ShadowTransparency or 0.30 }) end
		Tween(barFill, TweenInfo.new(0.60, EASE.Quint, DIR.Out), { BackgroundTransparency = 0 })
		statusWave:setAlpha(0, 0.40, 0.018)
		Tween(pctLbl, TweenInfo.new(0.65, EASE.Quint, DIR.Out), { TextTransparency = 0 })
		task.wait(0.55)
		if self.Unloaded then done = true end

		-- 2) Smooth progress bar + dynamic spin-pulse -> pause -> spin-pulse loop
		local rot = 0
		local stages = {
			{ pct = 0.28, dur = duration * 0.26, label = subText, ready = false },
			{ pct = 0.62, dur = duration * 0.32, label = "Loading assets...", ready = false },
			{ pct = 0.88, dur = duration * 0.26, label = "Setting up UI...", ready = false },
			{ pct = 1.00, dur = duration * 0.16, label = readyText, ready = true },
		}
		local spinRunning = true
		task.spawn(function()
			local spins = 0
			while spinRunning and not self.Unloaded and spins < 8 do
				spins += 1
				rot += 360
				Tween(logoWrap, TweenInfo.new(0.92, EASE.Quint, DIR.InOut), { Rotation = rot })
				Tween(logoScale, TweenInfo.new(0.46, EASE.Sine, DIR.Out), { Scale = 1.07 })
				task.wait(0.46)
				if not spinRunning or self.Unloaded then break end
				Tween(logoScale, TweenInfo.new(0.46, EASE.Sine, DIR.InOut), { Scale = 1 })
				task.wait(0.46)
				if not spinRunning or self.Unloaded then break end
				task.wait(0.55) -- unhurried pause before next spin
			end
		end)
		task.spawn(function()
			local sweeps = 0
			while spinRunning and not self.Unloaded and sweeps < 8 do
				sweeps += 1
				barSheen.Position = UDim2.fromScale(-0.35, 0.5)
				Tween(barSheen, TweenInfo.new(1.15, EASE.Quad, DIR.InOut), { Position = UDim2.fromScale(1.35, 0.5) })
				task.wait(1.30)
			end
		end)

		for idx, st in ipairs(stages) do
			if self.Unloaded then break end
			if idx > 1 then setStatusWave(st.label, st.ready) end
			Tween(barFill, TweenInfo.new(st.dur, EASE.Sine, DIR.InOut), { Size = UDim2.fromScale(st.pct, 1) })
			task.wait(st.dur)
		end

		spinRunning = false
		done = true
		if self.Unloaded then
			waveActive = false
			if waveConn then pcall(function() waveConn:Disconnect() end) end
			if self._IntroWaveConn == waveConn then self._IntroWaveConn = nil end
			if blur then pcall(function() blur:Destroy() end) end
			if gui then pcall(function() gui:Destroy() end) end
			return
		end

		-- 3) Hold on Ready, play completion SFX & smooth cinematic outro
		pctLbl.Text = "100%"
		self:PlaySFX(self.Sounds.ready and "ready" or "notify")
		task.wait(0.45)
		Tween(logoScale, TweenInfo.new(0.26, EASE.Quint, DIR.Out), { Scale = 1.09 })
		task.wait(0.26)

		fadingOut = true
		local outInfo = TweenInfo.new(0.72, EASE.Back, DIR.In)
		Tween(logoScale, outInfo, { Scale = 0 })
		Tween(logoWrap, TweenInfo.new(0.72, EASE.Quint, DIR.In), { Rotation = rot + 120, Position = UDim2.new(0.5, 0, 0.5, -24) })
		if logo:IsA("ImageLabel") then Tween(logo, TweenInfo.new(0.60, EASE.Quint, DIR.In), { ImageTransparency = 1 }) end
		titleWave:setAlpha(1, 0.45, 0)
		if statusWave then statusWave:setAlpha(1, 0.42, 0) end
		Tween(pctLbl, TweenInfo.new(0.42, EASE.Quint, DIR.In), { TextTransparency = 1 })
		Tween(barScale, TweenInfo.new(0.46, EASE.Back, DIR.In), { Scale = 0.90 })
		Tween(barTrack, TweenInfo.new(0.42, EASE.Quint, DIR.In), { BackgroundTransparency = 1 })
		Tween(barFill, TweenInfo.new(0.42, EASE.Quint, DIR.In), { BackgroundTransparency = 1 })
		Tween(barGlow, TweenInfo.new(0.28, EASE.Quint, DIR.In), { BackgroundTransparency = 1 })
		Tween(barSheen, TweenInfo.new(0.28, EASE.Quint, DIR.In), { BackgroundTransparency = 1 })
		if barShadow then Tween(barShadow, TweenInfo.new(0.42, EASE.Quint, DIR.In), { ImageTransparency = 1 }) end
		task.wait(0.46)
		barWrap.Visible = false
		barGlow.Visible = false
		barSheen.Visible = false

		Tween(backdrop, TweenInfo.new(0.95, EASE.Quart, DIR.Out), { BackgroundTransparency = 1 })
		if blur then Tween(blur, TweenInfo.new(0.95, EASE.Quart, DIR.Out), { Size = 0 }) end
		if type(onDone) == "function" then SafeCall(onDone) end
		task.wait(0.98)

		waveActive = false
		if waveConn then pcall(function() waveConn:Disconnect() end) end
		if self._IntroWaveConn == waveConn then self._IntroWaveConn = nil end
		if blur then pcall(function() blur:Destroy() end) end
		if gui then pcall(function() gui:Destroy() end) end
		if self._IntroGui == gui then self._IntroGui = nil end
		if self._IntroBlur == blur then self._IntroBlur = nil end
	end)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local Window = {}
Window.__index = Window

function Library:CreateWindow(o)
	o = o or {}
	if not self._AssetsLoaded then self._AssetsLoaded = true; self:LoadAssets() end
	if o.ToggleKey then self.ToggleKey = ToKeyCode(o.ToggleKey) or self.ToggleKey end
	if o.Blur ~= nil then self.BlurEnabled = o.Blur end
	if o.Theme then self:SetTheme(o.Theme) end

	local size = o.Size or Vector2.new(760, 470)
	if typeof(size) == "UDim2" then size = Vector2.new(size.X.Offset, size.Y.Offset) end

	local W = setmetatable({
		Title = o.Title or "BlueSix", Subtitle = o.Subtitle or ("v" .. self.Version), Status = o.Status or "Ready",
		Size = size, Tabs = {}, Opened = true, Animating = false, _islandQueue = {}, _firstClose = true,
	}, Window)
	table.insert(self.Windows, W)

	-- ScreenGui ---------------------------------------------------------------
	local gui = Create("ScreenGui", {
		Name = "BlueSix", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 9999,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	ProtectGui(gui)
	gui.Parent = GetGuiParent()
	W.Gui = gui

	-- Main window ---------------------------------------------------------------
	local main = Create("Frame", {
		Name = "Main", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y), BackgroundTransparency = 1, Parent = gui,
	})
	local uiScale = Create("UIScale", { Parent = main })
	W.Main, W.Scale = main, uiScale
	W.Shadow = Shadow(main, 44, 0)

	local body = Create("CanvasGroup", {
		Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundTransparency = self:GetGlassTransparency(),
		ZIndex = 1, Parent = main,
	})
	Themed(body, { BackgroundColor3 = "Background" })
	Corner(body, WINDOW_RADIUS)
	W.Body = body
	local sheen = Create("Frame", {
		Name = "Sheen", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.955, ZIndex = 0, Parent = body,
	}, {
		Create("UIGradient", {
			Rotation = 120,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.8), NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	Themed(sheen, { BackgroundColor3 = "Glow" })
	W.Acrylic = Acrylic.new(body, 5)

	-- Top bar -------------------------------------------------------------------
	local top = Create("Frame", { Name = "TopBar", Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, ZIndex = 2, Parent = body })
	local logoImg = self:GetIcon(o.Logo or "logo")
	if logoImg then
		Create("ImageLabel", {
			Name = "Logo", Position = UDim2.fromOffset(12, 9), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1,
			Image = logoImg, ScaleType = Enum.ScaleType.Fit, ZIndex = 3, Parent = top,
		})
	else
		local fb = Create("Frame", { Position = UDim2.fromOffset(16, 13), Size = UDim2.fromOffset(32, 32), ZIndex = 3, Parent = top })
		Themed(fb, { BackgroundColor3 = "Accent" })
		Corner(fb, 10)
		Label({ Text = "B6", TextSize = 13, Weight = Enum.FontWeight.Bold, Color = "AccentText", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Parent = fb })
	end
	W.TitleLabel = Label({
		Text = W.Title, TextSize = 15, Weight = Enum.FontWeight.Bold, Position = UDim2.fromOffset(58, 13),
		Size = UDim2.fromOffset(124, 18), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3, Parent = top,
	})
	W.SubtitleLabel = Label({
		Text = W.Subtitle, TextSize = 11, Color = "SubText", Position = UDim2.fromOffset(58, 31),
		Size = UDim2.fromOffset(124, 14), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3, Parent = top,
	})

	-- close (-> island) button
	local closeBtn = Create("TextButton", {
		Name = "Close", AutoButtonColor = false, Text = "", AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -13, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundTransparency = 1, ZIndex = 3, Parent = top,
	})
	Themed(closeBtn, { BackgroundColor3 = "Surface" })
	Corner(closeBtn, 10)
	local closeBars = {}
	for _, rot in ipairs({ 45, -45 }) do
		local bar = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(13, 2),
			Rotation = rot, ZIndex = 4, Parent = closeBtn,
		})
		Corner(bar, UDim.new(1, 0))
		Themed(bar, { BackgroundColor3 = "SubText" })
		table.insert(closeBars, bar)
	end
	Interactive(closeBtn, { Radius = 10, IdleTransparency = 1, PressScale = 0.9 })
	closeBtn.MouseEnter:Connect(function()
		for _, bar in ipairs(closeBars) do Tween(bar, 0.2, { BackgroundColor3 = Theme.Text }) end
	end)
	closeBtn.MouseLeave:Connect(function()
		for _, bar in ipairs(closeBars) do Tween(bar, 0.2, { BackgroundColor3 = Theme.SubText }) end
	end)
	closeBtn.Activated:Connect(function() W:Close() end)

	-- tab capsule dock + scrolling strip
	local tabCapsule = Create("Frame", {
		Name = "TabCapsule", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -54, 0.5, 0),
		Size = UDim2.fromOffset(6, 44), Visible = false, ZIndex = 3, Parent = top,
	})
	Themed(tabCapsule, { BackgroundColor3 = "Surface", BackgroundTransparency = "SectionTransparency" })
	Corner(tabCapsule, 13)
	local strip = Create("ScrollingFrame", {
		Name = "Tabs", Position = UDim2.fromOffset(3, 2), Size = UDim2.fromOffset(0, 40),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
		ScrollBarImageTransparency = 1, TopImage = "", MidImage = "", BottomImage = "",
		ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.new(),
		ScrollingEnabled = false, ElasticBehavior = Enum.ElasticBehavior.Never,
		ZIndex = 4, Parent = tabCapsule,
	})
	local pill = Create("Frame", {
		Name = "Pill", Position = UDim2.fromOffset(0, 1), Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 0.86,
		Visible = false, ZIndex = 4, Parent = strip,
	})
	Themed(pill, { BackgroundColor3 = "Surface" })
	Corner(pill, 11)
	local tabList = Create("Frame", {
		Name = "List", Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1,
		ZIndex = 5, Parent = strip,
	}, {
		Create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4),
			VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	W.TabCapsule, W.Strip, W.Pill, W.TabList = tabCapsule, strip, pill, tabList

	-- Page header ------------------------------------------------------------------
	local header = Create("Frame", { Name = "Header", Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, ZIndex = 2, Parent = body })
	W.HeaderIcon = Create("ImageLabel", {
		Position = UDim2.fromOffset(20, 11), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, ZIndex = 3, Parent = header,
	})
	Themed(W.HeaderIcon, { ImageColor3 = "Text" })
	W.HeaderTitle = Label({ Text = "", TextSize = 18, Weight = Enum.FontWeight.Bold, Position = UDim2.fromOffset(52, 5), Size = UDim2.new(1, -70, 0, 20), Parent = header })
	W.HeaderDesc = Label({ Text = "", TextSize = 11, Color = "SubText", Position = UDim2.fromOffset(52, 25), Size = UDim2.new(1, -70, 0, 14), Parent = header })

	-- Content ---------------------------------------------------------------------------
	W.Content = Create("Frame", {
		Name = "Content", Position = UDim2.fromOffset(12, 106), Size = UDim2.new(1, -24, 1, -118),
		BackgroundTransparency = 1, ZIndex = 2, Parent = body,
	})

	-- Tooltip ---------------------------------------------------------------------------
	local tip = Create("Frame", {
		Name = "Tooltip", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1, Visible = false, ZIndex = 200, Parent = gui,
	})
	Themed(tip, { BackgroundColor3 = "Island" })
	Corner(tip, 8)
	Padding(tip, 0, 0, 10, 10)
	W.Tip = tip
	W.TipLabel = Label({ Text = "", TextSize = 12, Weight = Enum.FontWeight.Medium, Color = "IslandText", Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, TextTransparency = 1, ZIndex = 201, Parent = tip })

	-- Morph blob (used for the open / close transition) -----------------------------------
	W.Blob = Create("Frame", { Name = "Morph", AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 300, Parent = gui })
	W.BlobCorner = Corner(W.Blob, 16)

	-- Dynamic Island ------------------------------------------------------------------------
	W:_BuildIsland()

	-- Dragging (ignore hits inside the tab capsule and close button) -----------------------------
	local function inside(obj, pt)
		local ap, as = obj.AbsolutePosition, obj.AbsoluteSize
		return pt.X >= ap.X and pt.X <= ap.X + as.X and pt.Y >= ap.Y and pt.Y <= ap.Y + as.Y
	end
	local dragging, dragStart, startPos
	top.InputBegan:Connect(function(input)
		if IsPointer(input) then
			local pt = MousePos()
			if inside(tabCapsule, pt) or inside(closeBtn, pt) then return end
			dragging, dragStart = true, input.Position
			local p = main.Position
			startPos = Vector2.new(gui.AbsoluteSize.X * p.X.Scale + p.X.Offset, gui.AbsoluteSize.Y * p.Y.Scale + p.Y.Offset)
		end
	end)
	Connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == MOVE or input.UserInputType == TOUCH) then
			local d = input.Position - dragStart
			Tween(main, TweenInfo.new(0.14, EASE.Quint, DIR.Out), { Position = UDim2.fromOffset(startPos.X + d.X, startPos.Y + d.Y) })
		end
	end)
	Connect(UserInputService.InputEnded, function(input)
		if IsPointer(input) then dragging = false end
	end)

	-- Toggle key -------------------------------------------------------------------------------
	Connect(UserInputService.InputBegan, function(input, gp)
		if gp or Library._ListeningKey then return end
		if Library.ToggleKey and MatchesBind(input, Library.ToggleKey) then W:Toggle() end
	end)

	-- Responsive scale --------------------------------------------------------------------------
	local function rescale()
		local vp = gui.AbsoluteSize
		if vp.X < 10 then return end
		uiScale.Scale = math.clamp(math.min((vp.X - 24) / size.X, (vp.Y - 24) / size.Y), 0.45, o.MaxScale or 1)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()

	-- Theme / blur refresh ---------------------------------------------------------------------
	Library:OnThemeChanged(function()
		if W.Opened and not W.Animating then body.BackgroundTransparency = Library:GetGlassTransparency() end
		if W.Island.Visible and not W.Animating then W.Island.BackgroundTransparency = Library:GetIslandTransparency() end
	end)

	-- Intro animation ---------------------------------------------------------------------------
	local function showWindow()
		if Library.Unloaded then return end
		main.Visible = true
		body.GroupTransparency = 1
		local target = uiScale.Scale
		uiScale.Scale = target * 0.94
		Tween(body, 0.55, { GroupTransparency = 0 })
		Tween(uiScale, TweenInfo.new(0.65, EASE.Quint, DIR.Out), { Scale = target })
		if W.Shadow then Tween(W.Shadow, 0.55, { ImageTransparency = Theme.ShadowTransparency }) end
	end

	if o.Intro then
		main.Visible = false
		body.GroupTransparency = 1
		if W.Shadow then W.Shadow.ImageTransparency = 1 end
		W.Acrylic.Enabled = false
		self:PlayIntro(type(o.Intro) == "table" and o.Intro or {
			Title = W.Title,
			Subtitle = "Loading " .. W.Title .. "...",
			Logo = o.Logo or "logo",
		}, function()
			if not Library.Unloaded then
				W.Acrylic.Enabled = true
				showWindow()
			end
		end)
	else
		task.defer(showWindow)
	end

	return W
end

function Window:_BuildIsland()
	local gui = self.Gui
	local island = Create("TextButton", {
		Name = "Island", AutoButtonColor = false, Text = "", AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, ISLAND_Y), Size = UDim2.fromOffset(200, ISLAND_H),
		BackgroundTransparency = Library:GetIslandTransparency(), Visible = false, ZIndex = 50, Parent = gui,
	})
	Themed(island, { BackgroundColor3 = "Island" })
	self.IslandCorner = Corner(island, ISLAND_H / 2)
	self.IslandScale = Create("UIScale", { Parent = island })
	Shadow(island, 22, 49, "pill")
	self.Island = island

	-- subtle frosted sheen matching the main glass window
	local iSheen = Create("Frame", {
		Name = "Sheen", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.95, ZIndex = 50, Parent = island,
	}, {
		Create("UIGradient", {
			Rotation = 120,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.45, 0.8), NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	Themed(iSheen, { BackgroundColor3 = "Glow" })
	Corner(iSheen, UDim.new(1, 0))

	-- compact view
	local compact = Create("CanvasGroup", { Name = "Compact", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 51, Parent = island })
	local logo = Library:GetIcon("logo")
	self.ILogo = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1,
		Image = logo or "", ScaleType = Enum.ScaleType.Fit, ZIndex = 52, Parent = compact,
	})
	self.ITitle = Label({ Text = self.Title, TextSize = 13, Weight = Enum.FontWeight.Bold, Color = "IslandText", Size = UDim2.new(0, 60, 1, 0), ZIndex = 52, Parent = compact })
	self.ISep = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(5, 5),
		BackgroundColor3 = Color3.fromRGB(52, 211, 153), ZIndex = 52, Parent = compact,
	})
	Corner(self.ISep, UDim.new(1, 0))
	self.IStatus = Label({ Text = self.Status, TextSize = 12, Weight = Enum.FontWeight.Medium, Color = "IslandSubText", Size = UDim2.new(0, 60, 1, 0), ZIndex = 52, Parent = compact })
	self.IPulse = Create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(6, 6), ZIndex = 52, Parent = compact })
	Themed(self.IPulse, { BackgroundColor3 = "Accent" })
	Corner(self.IPulse, UDim.new(1, 0))
	Tween(self.IPulse, TweenInfo.new(0.9, EASE.Sine, DIR.InOut, -1, true), { BackgroundTransparency = 0.75 })
	self.IStats = Label({
		Text = "-- FPS", TextSize = 11, Color = "IslandSubText", FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium),
		Size = UDim2.new(0, 60, 1, 0), ZIndex = 52, Parent = compact,
	})
	self.IServerIcon = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(13, 13), BackgroundTransparency = 1,
		Image = Library:GetIcon("serverlogs") or "", ScaleType = Enum.ScaleType.Fit, ZIndex = 52, Parent = compact,
	})
	Themed(self.IServerIcon, { ImageColor3 = "IslandSubText" })
	self.IPlayers = Label({
		Text = "--", TextSize = 11, Color = "IslandSubText", FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium),
		Size = UDim2.new(0, 36, 1, 0), ZIndex = 52, Parent = compact,
	})
	self.ICompact = compact

	-- expanded (notification) view
	local expand = Create("CanvasGroup", { Name = "Expanded", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 51, Parent = island })
	self.NIcon = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1, Image = logo or "", ScaleType = Enum.ScaleType.Fit, ZIndex = 52, Parent = expand,
	})
	self.NTitle = Label({ Text = "", TextSize = 13, Weight = Enum.FontWeight.Bold, Color = "IslandText", Position = UDim2.new(0, 58, 0.5, -17), Size = UDim2.new(1, -74, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 52, Parent = expand })
	self.NText = Label({ Text = "", TextSize = 12, Color = "IslandSubText", Position = UDim2.new(0, 58, 0.5, 1), Size = UDim2.new(1, -74, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 52, Parent = expand })
	self.IExpand = expand

	self.IslandAcrylic = Acrylic.new(island, 6)
	self.IslandAcrylic.Enabled = false

	island.MouseEnter:Connect(function() Tween(self.IslandScale, TweenInfo.new(0.35, EASE.Back, DIR.Out), { Scale = 1.05 }) end)
	island.MouseLeave:Connect(function() Tween(self.IslandScale, 0.3, { Scale = 1 }) end)
	island.Activated:Connect(function() self:Open() end)

	-- live player count (realtime on join/leave + 0.5s sync)
	local function updatePlayerCount()
		local count, maxP = 0, 0
		pcall(function() count = #Players:GetPlayers() end)
		pcall(function() maxP = tonumber(Players.MaxPlayers) or 0 end)
		self.IPlayers.Text = (maxP > 0) and string.format("%d/%d", count, maxP) or tostring(count)
	end
	updatePlayerCount()
	pcall(function() Connect(Players.PlayerAdded, updatePlayerCount) end)
	pcall(function() Connect(Players.PlayerRemoving, updatePlayerCount) end)

	-- live stats (fps / ping / players) while island is visible
	local frames, last = 0, os.clock()
	Connect(RunService.RenderStepped, function()
		frames += 1
		local now = os.clock()
		if now - last >= 0.5 then
			if island.Visible then
				local fps = math.floor(frames / (now - last) + 0.5)
				local ping = 0
				pcall(function() ping = math.floor(LocalPlayer:GetNetworkPing() * 1000 + 0.5) end)
				self.IStats.Text = string.format("%d FPS  %d ms", fps, ping)
				updatePlayerCount()
			end
			frames, last = 0, now
		end
	end)
	self:_LayoutIsland()
end

-- positions the compact island content, returns the needed width
function Window:_LayoutIsland()
	local x = 7
	self.ILogo.Position = UDim2.new(0, x, 0.5, 0); x += 24 + 8
	local tw = TextWidth(self.Title, 13, true)
	self.ITitle.Position = UDim2.fromOffset(x, 0); self.ITitle.Size = UDim2.new(0, tw + 4, 1, 0); x += tw + 10
	self.ISep.Position = UDim2.new(0, x, 0.5, 0); x += 4 + 10
	local sw = TextWidth(self.Status, 12)
	self.IStatus.Text = self.Status
	self.IStatus.Position = UDim2.fromOffset(x, 0); self.IStatus.Size = UDim2.new(0, sw + 4, 1, 0); x += sw + 16
	self.IPulse.Position = UDim2.new(0, x, 0.5, 0); x += 6 + 8
	local statw = TextWidth("000 FPS  000 ms", 11, false, Enum.Font.RobotoMono)
	self.IStats.Position = UDim2.fromOffset(x, 0); self.IStats.Size = UDim2.new(0, statw + 2, 1, 0); x += statw + 10
	self.IServerIcon.Position = UDim2.new(0, x, 0.5, 0); x += 13 + 5
	local maxP = 0
	pcall(function() maxP = tonumber(Players.MaxPlayers) or 0 end)
	local pSample = (maxP >= 100) and "000/000" or ((maxP > 0) and "00/00" or "00")
	local pw = TextWidth(pSample, 11, false, Enum.Font.RobotoMono)
	self.IPlayers.Position = UDim2.fromOffset(x, 0); self.IPlayers.Size = UDim2.new(0, pw + 2, 1, 0); x += pw + 16
	self.IslandWidth = math.floor(x)
	return self.IslandWidth
end

function Window:SetStatus(text)
	self.Status = tostring(text)
	local w = self:_LayoutIsland()
	if self.Island.Visible and not self.Animating and not self._islandBusy then
		Tween(self.Island, TweenInfo.new(0.45, EASE.Back, DIR.Out), { Size = UDim2.fromOffset(w, ISLAND_H) })
	end
end

function Window:SetTitle(title, subtitle)
	if title then self.Title = title; self.TitleLabel.Text = title; self.ITitle.Text = title; self:_LayoutIsland() end
	if subtitle then self.Subtitle = subtitle; self.SubtitleLabel.Text = subtitle end
end

function Window:Notify(o) Library:Notify(o) end

function Window:_IslandNotify(o)
	table.insert(self._islandQueue, o)
	if self._islandBusy then return end
	self._islandBusy = true
	task.spawn(function()
		while #self._islandQueue > 0 do
			local n = table.remove(self._islandQueue, 1)
			if self.Opened or self.Animating then
				Library:_Toast(n)
			else
				local icon = Library:GetIcon(n.Icon or "logo")
				self.NIcon.Image = icon or ""
				self.NTitle.Text = n.Title or "BlueSix"
				self.NText.Text = n.Content or n.Text or ""
				local w = math.clamp(math.max(TextWidth(self.NTitle.Text, 13, true), TextWidth(self.NText.Text, 12)) + 92, 260, 420)
				Tween(self.ICompact, 0.15, { GroupTransparency = 1 })
				Tween(self.Island, TweenInfo.new(0.55, EASE.Back, DIR.Out), { Size = UDim2.fromOffset(w, 62) })
				Tween(self.IslandCorner, TweenInfo.new(0.55, EASE.Back, DIR.Out), { CornerRadius = UDim.new(0, 24) })
				task.wait(0.22)
				Tween(self.IExpand, 0.3, { GroupTransparency = 0 })
				local deadline = os.clock() + (n.Duration or 3)
				while os.clock() < deadline and not self.Opened and not self.Animating do
					task.wait(0.05)
				end
				Tween(self.IExpand, 0.2, { GroupTransparency = 1 })
				task.wait(0.15)
				if not self.Opened and not self.Animating then
					Tween(self.Island, TweenInfo.new(0.5, EASE.Back, DIR.Out), { Size = UDim2.fromOffset(self:_LayoutIsland(), ISLAND_H) })
					Tween(self.IslandCorner, TweenInfo.new(0.5, EASE.Back, DIR.Out), { CornerRadius = UDim.new(0, ISLAND_H / 2) })
					task.wait(0.25)
					Tween(self.ICompact, 0.3, { GroupTransparency = 0 })
					task.wait(0.3)
				end
			end
		end
		self._islandBusy = false
	end)
end

function Window:_WindowCenter()
	local p, vp = self.Main.Position, self.Gui.AbsoluteSize
	return Vector2.new(vp.X * p.X.Scale + p.X.Offset, vp.Y * p.Y.Scale + p.Y.Offset)
end

--- Close the window: glass panel melts into a dark blob that travels to the
--- top of the screen and stretches into the Dynamic-Island status bar.
function Window:Close()
	if not self.Opened or self.Animating then return end
	self.Opened, self.Animating = false, true
	Library:PlaySFX("close")
	task.spawn(function()
		local main, body, blob, bc, gui = self.Main, self.Body, self.Blob, self.BlobCorner, self.Gui
		local s = self.Scale.Scale
		local center = self:_WindowCenter()
		local wsize = self.Size * s
		self.Acrylic.Enabled = false
		self.Tip.Visible = false
		self.ICompact.GroupTransparency, self.IExpand.GroupTransparency = 1, 1

		blob.BackgroundColor3 = Theme.Background
		blob.BackgroundTransparency = Library:GetGlassTransparency()
		blob.Position = UDim2.fromOffset(center.X, center.Y)
		blob.Size = UDim2.fromOffset(wsize.X, wsize.Y)
		bc.CornerRadius = UDim.new(0, WINDOW_RADIUS * s)
		blob.Visible = true

		Tween(body, 0.22, { GroupTransparency = 1 })
		if self.Shadow then Tween(self.Shadow, 0.22, { ImageTransparency = 1 }) end

		-- 1) collapse into an orb
		local orb = 58
		local i1 = TweenInfo.new(0.5, EASE.Quint, DIR.InOut)
		Tween(blob, i1, { Size = UDim2.fromOffset(orb, orb), BackgroundColor3 = Theme.Island, BackgroundTransparency = 0 })
		Tween(bc, i1, { CornerRadius = UDim.new(0, orb / 2) })
		task.wait(0.24)
		main.Visible = false
		task.wait(0.26)

		-- 2) travel to the top with squash & stretch
		local iw = self:_LayoutIsland()
		local target = Vector2.new(gui.AbsoluteSize.X / 2, ISLAND_Y + ISLAND_H / 2)
		Tween(blob, TweenInfo.new(0.46, EASE.Quint, DIR.InOut), { Position = UDim2.fromOffset(target.X, target.Y) })
		Tween(blob, TweenInfo.new(0.23, EASE.Quad, DIR.Out), { Size = UDim2.fromOffset(orb * 0.78, orb * 1.28) })
		task.wait(0.23)
		Tween(blob, TweenInfo.new(0.23, EASE.Quad, DIR.In), { Size = UDim2.fromOffset(ISLAND_H, ISLAND_H) })
		Tween(bc, TweenInfo.new(0.23, EASE.Quad, DIR.In), { CornerRadius = UDim.new(0, ISLAND_H / 2) })
		task.wait(0.23)

		-- 3) stretch into the island
		Tween(blob, TweenInfo.new(0.6, EASE.Back, DIR.Out), { Size = UDim2.fromOffset(iw, ISLAND_H) })
		task.wait(0.6)

		local island = self.Island
		island.Size = UDim2.fromOffset(iw, ISLAND_H)
		self.IslandCorner.CornerRadius = UDim.new(0, ISLAND_H / 2)
		self.IslandScale.Scale = 1
		island.BackgroundTransparency = 0
		island.Visible = true
		blob.Visible = false
		Tween(self.ICompact, 0.35, { GroupTransparency = 0 })
		Tween(island, 0.6, { BackgroundTransparency = Library:GetIslandTransparency() })
		self.IslandAcrylic.Enabled = true
		self.Animating = false

		if self._firstClose then
			self._firstClose = false
			local key = Library.ToggleKey and Library.ToggleKey.Name or nil
			task.delay(0.6, function()
				if not self.Opened then
					Library:Notify({
						Title = "BlueSix is hidden",
						Content = key and ("Press " .. key .. " or tap the island to reopen") or "Tap the island to reopen",
						Duration = 3,
					})
				end
			end)
		end
	end)
end

--- Open the window: island shrinks into the blob, travels back and expands into glass.
function Window:Open()
	if self.Opened or self.Animating then return end
	self.Opened, self.Animating = true, true
	Library:PlaySFX("open")
	task.spawn(function()
		local main, body, blob, bc, island = self.Main, self.Body, self.Blob, self.BlobCorner, self.Island
		self.IslandAcrylic.Enabled = false
		self.IslandScale.Scale = 1
		Tween(self.ICompact, 0.15, { GroupTransparency = 1 })
		Tween(self.IExpand, 0.15, { GroupTransparency = 1 })
		Tween(island, 0.15, { BackgroundTransparency = 0 })
		task.wait(0.15)

		local ip, is = AbsToScreenPos(island.AbsolutePosition), island.AbsoluteSize
		blob.BackgroundColor3 = Theme.Island
		blob.BackgroundTransparency = 0
		blob.Position = UDim2.fromOffset(ip.X + is.X / 2, ip.Y + is.Y / 2)
		blob.Size = UDim2.fromOffset(is.X, is.Y)
		bc.CornerRadius = UDim.new(0, math.min(is.X, is.Y) / 2)
		blob.Visible = true
		island.Visible = false

		-- 1) contract
		local orb = ISLAND_H + 6
		Tween(blob, TweenInfo.new(0.32, EASE.Back, DIR.In), { Size = UDim2.fromOffset(orb, orb) })
		Tween(bc, TweenInfo.new(0.32, EASE.Back, DIR.In), { CornerRadius = UDim.new(0, orb / 2) })
		task.wait(0.32)

		-- 2) travel to the window position
		local s = self.Scale.Scale
		local c = self:_WindowCenter()
		local wsize = self.Size * s
		Tween(blob, TweenInfo.new(0.46, EASE.Quint, DIR.InOut), { Position = UDim2.fromOffset(c.X, c.Y) })
		Tween(blob, TweenInfo.new(0.23, EASE.Quad, DIR.Out), { Size = UDim2.fromOffset(orb * 0.8, orb * 1.45) })
		task.wait(0.23)
		Tween(blob, TweenInfo.new(0.23, EASE.Quad, DIR.In), { Size = UDim2.fromOffset(58, 58) })
		Tween(bc, TweenInfo.new(0.23, EASE.Quad, DIR.In), { CornerRadius = UDim.new(0, 29) })
		task.wait(0.23)

		-- 3) expand into the glass window
		local ex = TweenInfo.new(0.55, EASE.Quint, DIR.Out)
		Tween(blob, ex, {
			Size = UDim2.fromOffset(wsize.X, wsize.Y), BackgroundColor3 = Theme.Background,
			BackgroundTransparency = Library:GetGlassTransparency(),
		})
		Tween(bc, ex, { CornerRadius = UDim.new(0, WINDOW_RADIUS * s) })
		task.wait(0.3)
		body.BackgroundTransparency = Library:GetGlassTransparency()
		body.GroupTransparency = 1
		main.Visible = true
		Tween(body, 0.35, { GroupTransparency = 0 })
		if self.Shadow then Tween(self.Shadow, 0.35, { ImageTransparency = Theme.ShadowTransparency }) end
		task.wait(0.25)
		self.Acrylic.Enabled = true
		Tween(blob, 0.2, { BackgroundTransparency = 1 })
		task.wait(0.2)
		blob.Visible = false
		self.Animating = false
	end)
end

function Window:Toggle()
	if self.Opened then self:Close() else self:Open() end
end

function Window:SetVisible(v)
	if v then self:Open() else self:Close() end
end

---------------------------------------------------------------------------
-- Tabs on the window
---------------------------------------------------------------------------
local TAB_SIZE, TAB_GAP = 38, 4

function Window:_FitStrip()
	local count = #self.Tabs
	local contentW = math.max(0, count * TAB_SIZE + math.max(0, count - 1) * TAB_GAP)
	local maxW = math.max(120, self.Size.X - 58 - 124 - 70)
	local w = math.min(contentW, maxW)
	self.Strip.Size = UDim2.fromOffset(w, 40)
	self.Strip.CanvasSize = UDim2.fromOffset(contentW, 0)
	self.Strip.ScrollingEnabled = contentW > maxW
	self.TabCapsule.Size = UDim2.fromOffset(w + 6, 44)
	self.TabCapsule.Visible = count > 0
end

function Window:AddTab(o)
	if type(o) == "string" then o = { Name = o } end
	o = o or {}
	local index = #self.Tabs + 1
	local T = setmetatable({
		Name = o.Name or ("Tab " .. index), Description = o.Description or "", Window = self, Index = index,
		Columns = o.Columns or 2, SectionCount = 0, Sections = {},
	}, Tab)
	T.IconImage = Library:GetIcon(o.Icon or string.lower(T.Name))

	-- button
	local btn = Create("TextButton", {
		Name = T.Name, AutoButtonColor = false, Text = "", Size = UDim2.fromOffset(TAB_SIZE, TAB_SIZE),
		BackgroundTransparency = 1, LayoutOrder = index, ZIndex = 4, Parent = self.TabList,
	})
	Themed(btn, { BackgroundColor3 = "Surface" })
	Corner(btn, 11)
	local glyph
	if T.IconImage then
		glyph = Create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20),
			BackgroundTransparency = 1, Image = T.IconImage, ImageTransparency = 0.55, ZIndex = 5, Parent = btn,
		})
		Themed(glyph, { ImageColor3 = "Text" })
	else
		glyph = Label({
			Text = string.upper(string.sub(T.Name, 1, 2)), TextSize = 12, Weight = Enum.FontWeight.Bold,
			Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 0.55, ZIndex = 5, Parent = btn,
		})
	end
	local gScale = Create("UIScale", { Parent = glyph })
	T.Button, T.Glyph = btn, glyph

	local function glyphAlpha(a)
		if glyph:IsA("ImageLabel") then Tween(glyph, 0.25, { ImageTransparency = a })
		else Tween(glyph, 0.25, { TextTransparency = a }) end
	end
	function T:_SetActive(state)
		self.Active = state
		glyphAlpha(state and 0 or 0.55)
		Tween(btn, 0.2, { BackgroundTransparency = 1 })
	end

	btn.MouseEnter:Connect(function()
		Library:PlaySFX("hover", 1.1, 0.65)
		if not T.Active then
			Tween(btn, 0.2, { BackgroundTransparency = 0.95 })
			glyphAlpha(0.2)
		end
		Tween(gScale, TweenInfo.new(0.3, EASE.Back, DIR.Out), { Scale = 1.1 })
		local tip, ap, as = self.Tip, AbsToScreenPos(btn.AbsolutePosition), btn.AbsoluteSize
		self.TipLabel.Text = T.Name
		tip.Position = UDim2.fromOffset(ap.X + as.X / 2, ap.Y + as.Y + 8)
		tip.Visible = true
		Tween(tip, 0.2, { BackgroundTransparency = 0.08 })
		Tween(self.TipLabel, 0.2, { TextTransparency = 0 })
	end)
	btn.MouseLeave:Connect(function()
		if not T.Active then
			Tween(btn, 0.2, { BackgroundTransparency = 1 })
			glyphAlpha(0.55)
		end
		Tween(gScale, 0.25, { Scale = 1 })
		Tween(self.Tip, 0.15, { BackgroundTransparency = 1 })
		Tween(self.TipLabel, 0.15, { TextTransparency = 1 })
		task.delay(0.16, function()
			if self.Tip.BackgroundTransparency > 0.99 then self.Tip.Visible = false end
		end)
	end)
	btn.InputBegan:Connect(function(i) if IsPointer(i) then Tween(gScale, 0.1, { Scale = 0.88 }) end end)
	btn.Activated:Connect(function()
		Tween(gScale, TweenInfo.new(0.35, EASE.Back, DIR.Out), { Scale = 1.1 })
		self:SelectTab(T)
	end)

	-- page
	local page = Create("CanvasGroup", { Name = T.Name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = self.Content })
	local scroll = Create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
		ScrollBarImageTransparency = 0.8, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 2, Parent = page,
	})
	Themed(scroll, { ScrollBarImageColor3 = "Text" })
	Padding(scroll, 2, 10, 2, 8)
	local function column(x, w)
		return Create("Frame", {
			Position = x, Size = w, AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2, Parent = scroll,
		}, { Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10) }) })
	end
	if T.Columns == 1 then
		T.Left = column(UDim2.new(), UDim2.new(1, 0, 0, 0))
		T.Right = T.Left
	else
		T.Left = column(UDim2.new(), UDim2.new(0.5, -5, 0, 0))
		T.Right = column(UDim2.new(0.5, 5, 0, 0), UDim2.new(0.5, -5, 0, 0))
	end
	T.Page, T.Scroll = page, scroll

	table.insert(self.Tabs, T)
	self:_FitStrip()
	if not self.ActiveTab then self:SelectTab(T) end
	return T
end

function Window:SelectTab(tab)
	if type(tab) == "string" then
		for _, t in ipairs(self.Tabs) do
			if t.Name == tab then tab = t; break end
		end
	end
	if type(tab) ~= "table" or self.ActiveTab == tab then return end
	local prev = self.ActiveTab
	self.ActiveTab = tab
	if prev then Library:PlaySFX("tab") end
	for _, t in ipairs(self.Tabs) do t:_SetActive(t == tab) end

	local pill = self.Pill
	local x = (tab.Index - 1) * (TAB_SIZE + TAB_GAP)
	if not pill.Visible then
		pill.Visible = true
		pill.Position = UDim2.fromOffset(x, 1)
	else
		Tween(pill, TweenInfo.new(0.45, EASE.Quint, DIR.Out), { Position = UDim2.fromOffset(x, 1) })
		-- stretch while sliding
		Tween(pill, TweenInfo.new(0.18, EASE.Quad, DIR.Out), { Size = UDim2.fromOffset(TAB_SIZE + 8, TAB_SIZE - 4) })
		task.delay(0.18, function()
			Tween(pill, TweenInfo.new(0.35, EASE.Back, DIR.Out), { Size = UDim2.fromOffset(TAB_SIZE, TAB_SIZE) })
		end)
	end
	-- keep the selected tab visible in the strip
	local strip = self.Strip
	local viewW = strip.AbsoluteSize.X / math.max(self.Scale.Scale, 0.01)
	local cx = strip.CanvasPosition.X
	if x < cx then
		Tween(strip, 0.35, { CanvasPosition = Vector2.new(x, 0) })
	elseif x + TAB_SIZE > cx + viewW then
		Tween(strip, 0.35, { CanvasPosition = Vector2.new(x + TAB_SIZE - viewW, 0) })
	end

	-- header
	self.HeaderTitle.Text = tab.Name
	self.HeaderDesc.Text = tab.Description
	self.HeaderIcon.Image = tab.IconImage or ""
	self.HeaderTitle.Position = UDim2.fromOffset(tab.IconImage and 52 or 20, 5)
	self.HeaderDesc.Position = UDim2.fromOffset(tab.IconImage and 52 or 20, 25)
	for _, obj in ipairs({ self.HeaderTitle, self.HeaderDesc }) do
		obj.TextTransparency = 1
		Tween(obj, 0.35, { TextTransparency = 0 })
	end
	self.HeaderIcon.ImageTransparency = 1
	Tween(self.HeaderIcon, 0.35, { ImageTransparency = 0 })

	-- page transition
	if prev then prev.Page.Visible = false end
	local page = tab.Page
	page.Visible = true
	page.GroupTransparency = 1
	page.Position = UDim2.fromOffset(0, 14)
	Tween(page, TweenInfo.new(0.45, EASE.Quint, DIR.Out), { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
end

---------------------------------------------------------------------------
-- Config save / load
---------------------------------------------------------------------------
function Library:SaveConfig(name)
	if not fs.ok then return false, "File functions are not supported by this executor" end
	local data = {}
	for flag, el in pairs(self.Options) do
		local v = el.Value
		if el.Type == "Keybind" then
			local keyName = (typeof(v) == "EnumItem" and v.Name) or (type(v) == "string" and v) or "None"
			data[flag] = { Type = el.Type, Value = keyName, Mode = el.Mode }
		elseif el.Type ~= "Button" then
			if el.Type == "ColorPicker" and typeof(v) == "Color3" then
				v = { v.R, v.G, v.B }
			elseif el.Type == "Dropdown" and el.Multi then
				local t = {}
				if type(v) == "table" then
					for k, on in pairs(v) do if on then table.insert(t, tostring(k)) end end
				end
				v = t
			elseif type(v) ~= "boolean" and type(v) ~= "number" and type(v) ~= "string" and type(v) ~= "nil" then
				v = tostring(v)
			end
			data[flag] = { Type = el.Type, Value = v }
		end
	end
	EnsureFolder(self.Folder)
	EnsureFolder(self.Folder .. "/configs")
	local ok, err = pcall(function()
		fs.writefile(self.Folder .. "/configs/" .. name .. ".json", HttpService:JSONEncode(data))
	end)
	return ok, err
end

function Library:LoadConfig(name, quiet)
	if not fs.ok then return false, "File functions are not supported by this executor" end
	local path = self.Folder .. "/configs/" .. name .. ".json"
	local okExists, exists = pcall(fs.isfile, path)
	if not (okExists and exists) then return false, "Config not found" end
	local ok, data = pcall(function() return HttpService:JSONDecode(fs.readfile(path)) end)
	if not ok or type(data) ~= "table" then return false, data end

	local prevSFX = self.SFXEnabled
	self._LoadingConfig = true
	if quiet then self.SFXEnabled = false end

	local function applyFlag(flag, d, silent)
		local el = self.Options[flag]
		if el and el.Set and type(d) == "table" then
			local val = d.Value
			if (d.Type == "ColorPicker" or el.Type == "ColorPicker") and type(val) == "table" and val[1] and val[2] and val[3] then
				val = Color3.new(val[1], val[2], val[3])
			end
			pcall(function() el:Set(val, silent) end)
			if el.Type == "Keybind" and d.Mode and el.SetMode then
				pcall(function() el:SetMode(d.Mode, true) end)
			end
		end
	end

	-- Apply UI_Theme first, other flags next, UI_Accent after theme, and UI_AutoSave silently last
	-- so loading never triggers SetAutoSave -> SaveConfig halfway through with default values.
	pcall(function()
		if data.UI_Theme then applyFlag("UI_Theme", data.UI_Theme, false) end
		for flag, d in pairs(data) do
			if flag ~= "UI_Theme" and flag ~= "UI_Accent" and flag ~= "UI_AutoSave" then
				applyFlag(flag, d, false)
			end
		end
		if data.UI_Accent then applyFlag("UI_Accent", data.UI_Accent, false) end
		if data.UI_AutoSave then applyFlag("UI_AutoSave", data.UI_AutoSave, true) end
	end)

	self._LoadingConfig = false
	if quiet and data.UI_SFX == nil then
		self.SFXEnabled = prevSFX
	end
	return true
end

function Library:_ScheduleAutoSave()
	self._autoSaveSeq = (self._autoSaveSeq or 0) + 1
	local seq = self._autoSaveSeq
	task.delay(0.2, function()
		if self.AutoSave and not self.Unloaded and self._autoSaveSeq == seq then
			pcall(function() self:SaveConfig(self.AutoSaveName or "autosave") end)
		end
	end)
end

function Library:SetAutoSave(enabled)
	self.AutoSave = enabled and true or false
	if self.AutoSave and not self._LoadingConfig then
		self:SaveConfig(self.AutoSaveName or "autosave")
	end
end

function Library:EnableAutoSave(name)
	self.AutoSaveName = name or "autosave"
	local loaded, err = self:LoadConfig(self.AutoSaveName, true)
	-- Honor saved UI_AutoSave = false; otherwise default to enabled
	if self.Flags.UI_AutoSave == false then
		self.AutoSave = false
	else
		self.AutoSave = true
	end
	return loaded, err
end

function Library:ListConfigs()
	local out = {}
	if not (fs.ok and fs.listfiles) then return out end
	EnsureFolder(self.Folder)
	EnsureFolder(self.Folder .. "/configs")
	for _, f in ipairs(fs.listfiles(self.Folder .. "/configs")) do
		local n = f:match("([^/\\]+)%.json$")
		if n then table.insert(out, n) end
	end
	return out
end

---------------------------------------------------------------------------
-- Unload
---------------------------------------------------------------------------
function Library:Unload()
	if self.Unloaded then return end
	if self.AutoSave then pcall(function() self:SaveConfig(self.AutoSaveName or "autosave") end) end
	self.Unloaded = true
	CloseModePopup()
	for _, c in ipairs(self.Connections) do pcall(function() c:Disconnect() end) end
	self.Connections = {}
	for _, w in ipairs(self.Windows) do pcall(function() w.Gui:Destroy() end) end
	if self._IntroWaveConn then pcall(function() self._IntroWaveConn:Disconnect() end); self._IntroWaveConn = nil end
	if self._IntroGui then pcall(function() self._IntroGui:Destroy() end); self._IntroGui = nil end
	if self._IntroBlur then pcall(function() self._IntroBlur:Destroy() end); self._IntroBlur = nil end
	for _, snd in pairs(self.SoundPool) do pcall(function() snd:Destroy() end) end
	table.clear(self.SoundPool)
	if self.NotifyGui then pcall(function() self.NotifyGui:Destroy() end) end
	Acrylic:Destroy()
	if genv.BlueSixLibrary == self then genv.BlueSixLibrary = nil end
	SafeCall(self.OnUnload)
end

Library._Acrylic = Acrylic
return Library
