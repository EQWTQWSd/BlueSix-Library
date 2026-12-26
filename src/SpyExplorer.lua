--[[
	BlueSix Spy & Workspace Explorer
	Open-source core architecture combining:
	- Dual-Layer Remote Spy (SimpleSpyV3 + Hydroxide + DataToCode serializer)
	- Virtualized Workspace Explorer & Live Inspector (Dex + BOXLEGENDARY)
	- Native BlueSix frosted-glass UI (no colored outlines, hover highlights, Dynamic Island)
]]

local UI = loadstring(game:HttpGet("https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix.lua"))()

if game and type(game.IsLoaded) == "function" and not game:IsLoaded() then
	pcall(function() game.Loaded:Wait() end)
end

local CloneRef = (typeof(cloneref) == "function" and cloneref) or function(o) return o end
local function Service(name)
	local ok, svc = pcall(function() return CloneRef(game:GetService(name)) end)
	return ok and svc or nil
end

local Players           = Service("Players")
local RunService        = Service("RunService")
local TweenService      = Service("TweenService")
local UserInputService  = Service("UserInputService")
local HttpService       = Service("HttpService")
local CollectionService = Service("CollectionService")

local LocalPlayer = Players and Players.LocalPlayer or nil
if Players and not LocalPlayer then
	pcall(function()
		local dl = os.clock() + 12
		while not Players.LocalPlayer and os.clock() < dl do
			task.wait(0.05)
		end
	end)
	LocalPlayer = Players.LocalPlayer
end

local App = {
	Conns = {},
	ThemeRefs = {
		surfaces = setmetatable({}, { __mode = "v" }),
		texts    = setmetatable({}, { __mode = "v" }),
		subTexts = setmetatable({}, { __mode = "v" }),
		accents  = setmetatable({}, { __mode = "v" }),
		bgs      = setmetatable({}, { __mode = "v" }),
	},
}

local function connectSafe(sig, fn)
	if not sig then return nil end
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then
		table.insert(App.Conns, c)
		return c
	end
	return nil
end

local function safeProp(obj, prop, fallback)
	local ok, v = pcall(function() return obj[prop] end)
	if ok and v ~= nil then return v end
	return fallback
end

-- =========================================================================
-- Capabilities, UI Helpers & Main Window
-- =========================================================================
do
	local genv = (typeof(getgenv) == "function" and getgenv()) or nil
	local fenv = (typeof(getfenv) == "function" and getfenv(0)) or _G
	local function pickFn(names, tbl, tblKey)
		for _, n in ipairs(names) do
			if genv and typeof(genv[n]) == "function" then return genv[n] end
			if fenv and typeof(fenv[n]) == "function" then return fenv[n] end
			if _G and typeof(_G[n]) == "function" then return _G[n] end
		end
		if tbl then
			local t = (genv and genv[tbl]) or (fenv and fenv[tbl]) or (_G and _G[tbl])
			if typeof(t) == "table" and typeof(t[tblKey]) == "function" then return t[tblKey] end
		end
		return nil
	end

	App.Cap = {
		genv          = genv or _G,
		hookMeta      = pickFn({ "hookmetamethod" }),
		hookFunc      = pickFn({ "hookfunction", "replaceclosure" }),
		getRawMt      = pickFn({ "getrawmetatable", "get_raw_metatable" }),
		getMethod     = pickFn({ "getnamecallmethod" }),
		newCClosure   = pickFn({ "newcclosure" }) or function(f) return f end,
		cloneFn       = pickFn({ "clonefunction" }) or function(f) return f end,
		checkCaller   = pickFn({ "checkcaller" }),
		getCalling    = pickFn({ "getcallingscript" }),
		getNil        = pickFn({ "getnilinstances" }),
		decompile     = pickFn({ "decompile" }),
		getHidden     = pickFn({ "gethiddenproperty" }),
		setHidden     = pickFn({ "sethiddenproperty" }),
		setReadOnly   = pickFn({ "setreadonly" }),
		makeWriteable = pickFn({ "make_writeable" }),
		makeReadOnly  = pickFn({ "makereadonly" }),
		setClipboard  = pickFn({ "setclipboard", "toclipboard" }, "syn", "write_clipboard"),
		writeFile     = pickFn({ "writefile" }),
		readFile      = pickFn({ "readfile" }),
		isFile        = pickFn({ "isfile" }),
		isFolder      = pickFn({ "isfolder" }),
		makeFolder    = pickFn({ "makefolder" }),
		request       = pickFn({ "request", "http_request" }, "syn", "request") or pickFn({}, "http", "request"),
	}

	function App.CopyText(str, label)
		local s = tostring(str or "")
		if App.Cap.setClipboard then pcall(App.Cap.setClipboard, s) end
		pcall(function() UI:PlaySFX("click") end)
		UI:Notify({ Title = "Copied", Content = (label or "Text") .. " copied to clipboard", Duration = 2 })
	end

	function App.EnsureDir(dir)
		if App.Cap.isFolder and App.Cap.makeFolder then
			local ok, ex = pcall(App.Cap.isFolder, dir)
			if not (ok and ex) then pcall(App.Cap.makeFolder, dir) end
		end
	end

	function App.Corner(parent, r)
		local c = Instance.new("UICorner")
		c.CornerRadius = typeof(r) == "UDim" and r or UDim.new(0, r or 10)
		c.Parent = parent
		return c
	end

	function App.Pad(parent, t, b, l, r)
		local p = Instance.new("UIPadding")
		p.PaddingTop = UDim.new(0, t or 0)
		p.PaddingBottom = UDim.new(0, b or 0)
		p.PaddingLeft = UDim.new(0, l or 0)
		p.PaddingRight = UDim.new(0, r or 0)
		p.Parent = parent
		return p
	end

	function App.WireHover(btn, idleT, hoverT)
		local info = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		btn.MouseEnter:Connect(function()
			if btn:GetAttribute("BSActive") == true then return end
			if TweenService then pcall(function() TweenService:Create(btn, info, { BackgroundTransparency = hoverT }):Play() end)
			else btn.BackgroundTransparency = hoverT end
		end)
		btn.MouseLeave:Connect(function()
			local t = (btn:GetAttribute("BSActive") == true) and math.max(0.70, hoverT - 0.04) or idleT
			if TweenService then pcall(function() TweenService:Create(btn, info, { BackgroundTransparency = t }):Play() end)
			else btn.BackgroundTransparency = t end
		end)
	end

	function App.SetPillActive(btn, active, idleT, activeT)
		btn:SetAttribute("BSActive", active and true or false)
		btn.BackgroundTransparency = active and (activeT or 0.76) or (idleT or 0.91)
	end

	function App.MakeGlass(parent, name, pos, size, radius, transp, z)
		local f = Instance.new("Frame")
		f.Name = name or "Panel"
		f.BackgroundColor3 = UI.Theme.Surface
		f.BackgroundTransparency = transp or 0.945
		f.BorderSizePixel = 0
		if pos then f.Position = pos end
		f.Size = size
		f.ZIndex = z or 2
		f.Parent = parent
		App.Corner(f, radius or 12)
		table.insert(App.ThemeRefs.surfaces, f)
		return f
	end

	function App.MakeLabel(parent, text, sz, weight, isSub, pos, size, align, z)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Text = tostring(text or "")
		l.TextSize = sz or 11.5
		l.Font = weight or Enum.Font.Gotham
		l.TextColor3 = isSub and UI.Theme.SubText or UI.Theme.Text
		if pos then l.Position = pos end
		if size then l.Size = size end
		l.TextXAlignment = align or Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.ZIndex = z or 3
		l.Parent = parent
		table.insert(isSub and App.ThemeRefs.subTexts or App.ThemeRefs.texts, l)
		return l
	end

	function App.MakePill(parent, name, text, pos, size, onClick, idleT, z)
		local b = Instance.new("TextButton")
		b.Name = name or text
		b.AutoButtonColor = false
		b.Text = text
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 10.5
		b.TextColor3 = UI.Theme.Text
		b.BackgroundColor3 = UI.Theme.Surface
		b.BackgroundTransparency = idleT or 0.90
		b.BorderSizePixel = 0
		if pos then b.Position = pos end
		b.Size = size
		b.ZIndex = z or 4
		b.Parent = parent
		App.Corner(b, 8)
		App.WireHover(b, idleT or 0.90, (idleT or 0.90) - 0.10)
		b.Activated:Connect(function()
			pcall(function() UI:PlaySFX("click", 1.04, 0.7) end)
			if onClick then onClick(b) end
		end)
		table.insert(App.ThemeRefs.surfaces, b)
		table.insert(App.ThemeRefs.texts, b)
		return b
	end

	function App.MakeBox(parent, placeholder, pos, size, z)
		local f = App.MakeGlass(parent, "SearchWrap", pos, size, 8, 0.915, z or 3)
		local tb = Instance.new("TextBox")
		tb.BackgroundTransparency = 1
		tb.ClearTextOnFocus = false
		tb.PlaceholderText = placeholder or "Search..."
		tb.PlaceholderColor3 = UI.Theme.SubText
		tb.TextColor3 = UI.Theme.Text
		tb.TextSize = 11
		tb.Font = Enum.Font.Gotham
		tb.Text = ""
		tb.TextXAlignment = Enum.TextXAlignment.Left
		tb.Size = UDim2.new(1, -16, 1, 0)
		tb.Position = UDim2.fromOffset(8, 0)
		tb.ZIndex = (z or 3) + 1
		tb.Parent = f
		table.insert(App.ThemeRefs.texts, tb)
		table.insert(App.ThemeRefs.subTexts, tb)
		return tb, f
	end

	function App.MakeScroll(parent, pos, size, padVal, gap, z)
		local sf = Instance.new("ScrollingFrame")
		sf.Active = true
		sf.BackgroundColor3 = UI.Theme.Surface
		sf.BackgroundTransparency = 0.955
		sf.BorderSizePixel = 0
		sf.Position = pos
		sf.Size = size
		sf.ScrollBarThickness = 3
		sf.ScrollBarImageColor3 = UI.Theme.SubText
		sf.ScrollBarImageTransparency = 0.55
		sf.CanvasSize = UDim2.new()
		sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sf.ZIndex = z or 3
		sf.Parent = parent
		App.Corner(sf, 10)
		table.insert(App.ThemeRefs.surfaces, sf)
		local lay = Instance.new("UIListLayout")
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Padding = UDim.new(0, gap or 4)
		lay.Parent = sf
		if padVal and padVal > 0 then
			App.Pad(sf, padVal, padVal, padVal, padVal + 3)
		end
		return sf, lay
	end

	local Window = UI:CreateWindow({
		Title     = "BlueSix Spy",
		Subtitle  = "Remote Spy & Explorer",
		Status    = "Spy Active",
		ToggleKey = Enum.KeyCode.RightShift,
		Blur      = true,
		Size      = Vector2.new(860, 540),
		Intro     = {
			Title     = "BlueSix Spy",
			Subtitle  = "Initializing hooks & explorer...",
			ReadyText = "Ready",
			Duration  = 2.6,
		},
	})
	App.Window = Window
	App.Tabs = {
		Spy      = Window:AddTab({ Name = "Remote Spy", Icon = "spy",      Description = "Intercept, inspect, block & replay remotes", Columns = 1 }),
		Explorer = Window:AddTab({ Name = "Explorer",   Icon = "explorer", Description = "Virtualized game hierarchy & live inspector", Columns = 1 }),
		Settings = Window:AddTab({ Name = "Settings",   Icon = "settings", Description = "Hooks, serializer, explorer & theme" }),
	}

	UI:OnThemeChanged(function()
		pcall(function()
			for _, f in pairs(App.ThemeRefs.surfaces) do
				if f and f.Parent then f.BackgroundColor3 = UI.Theme.Surface end
			end
			for _, l in pairs(App.ThemeRefs.texts) do
				if l and l.Parent then l.TextColor3 = UI.Theme.Text end
			end
			for _, l in pairs(App.ThemeRefs.subTexts) do
				if l and l.Parent then
					if l:IsA("TextBox") then l.PlaceholderColor3 = UI.Theme.SubText
					else l.TextColor3 = UI.Theme.SubText end
				end
			end
			for _, l in pairs(App.ThemeRefs.accents) do
				if l and l.Parent then l.BackgroundColor3 = UI.Theme.Accent end
			end
			for _, l in pairs(App.ThemeRefs.bgs) do
				if l and l.Parent then l.BackgroundColor3 = UI.Theme.Background end
			end
		end)
	end)
end

-- =========================================================================
-- Serializer & Instance Path Resolver (DataToCode + i2p)
-- =========================================================================
do
	local Ser = {}
	local KEYWORDS = {
		["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true, ["elseif"] = true,
		["end"] = true, ["false"] = true, ["for"] = true, ["function"] = true, ["if"] = true,
		["in"] = true, ["local"] = true, ["nil"] = true, ["not"] = true, ["or"] = true,
		["repeat"] = true, ["return"] = true, ["then"] = true, ["true"] = true, ["until"] = true,
		["while"] = true, ["continue"] = true,
	}

	local function isIdent(s)
		return type(s) == "string" and s:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[s]
	end

	local function formatStr(s)
		local out = {}
		for i = 1, #s do
			local c = string.sub(s, i, i)
			local b = string.byte(c)
			if c == "\\" then out[#out + 1] = "\\\\"
			elseif c == '"' then out[#out + 1] = '\\"'
			elseif c == "\n" then out[#out + 1] = "\\n"
			elseif c == "\r" then out[#out + 1] = "\\r"
			elseif c == "\t" then out[#out + 1] = "\\t"
			elseif b < 32 or b >= 127 then out[#out + 1] = string.format("\\%03d", b)
			else out[#out + 1] = c end
		end
		return '"' .. table.concat(out) .. '"'
	end

	local function fmtNum(n)
		if n ~= n then return "0/0" end
		if n == math.huge then return "math.huge" end
		if n == -math.huge then return "-math.huge" end
		return tostring(n)
	end

	function Ser.InstanceToPath(inst)
		if typeof(inst) ~= "Instance" then return "nil" end
		local okP, _ = pcall(function() return inst.Parent end)
		if not okP then return "nil --[[restricted instance]]" end
		if inst == game then return "game" end

		local parts = {}
		local cur = inst
		local guard = 0
		while cur and cur ~= game and guard < 64 do
			guard += 1
			local parent = safeProp(cur, "Parent", nil)
			local name = tostring(safeProp(cur, "Name", ""))
			local cls = tostring(safeProp(cur, "ClassName", "Instance"))

			if LocalPlayer and cur == LocalPlayer then
				table.insert(parts, 1, 'game:GetService("Players").LocalPlayer')
				cur = nil
				break
			elseif parent == game then
				table.insert(parts, 1, ("game:GetService(%s)"):format(formatStr(cls)))
				cur = nil
				break
			elseif parent == nil then
				table.insert(parts, 1, ("getNil(%s, %s)"):format(formatStr(name), formatStr(cls)))
				cur = nil
				break
			else
				if isIdent(name) then
					table.insert(parts, 1, "." .. name)
				else
					table.insert(parts, 1, (":WaitForChild(%s)"):format(formatStr(name)))
				end
				cur = parent
			end
		end

		if #parts == 0 then return "game" end
		local res = table.concat(parts)
		if res:sub(1, 1) == "." then res = "nil" .. res end
		return res
	end

	local Methods = {}
	local function toLua(v, depth, seen)
		depth = depth or 0
		local t = typeof(v)
		local m = Methods[t]
		if m then return m(v, depth, seen) end
		local okS, s = pcall(tostring, v)
		return ("nil --[[%s: %s]]"):format(t, okS and s or "?")
	end

	Methods["nil"] = function() return "nil" end
	Methods["boolean"] = function(v) return v and "true" or "false" end
	Methods["number"] = function(v) return fmtNum(v) end
	Methods["string"] = function(v) return formatStr(v) end
	Methods["Instance"] = function(v) return Ser.InstanceToPath(v) end
	Methods["Vector2"] = function(v) return ("Vector2.new(%s, %s)"):format(fmtNum(v.X), fmtNum(v.Y)) end
	Methods["Vector3"] = function(v) return ("Vector3.new(%s, %s, %s)"):format(fmtNum(v.X), fmtNum(v.Y), fmtNum(v.Z)) end
	Methods["Vector2int16"] = function(v) return ("Vector2int16.new(%d, %d)"):format(v.X, v.Y) end
	Methods["Vector3int16"] = function(v) return ("Vector3int16.new(%d, %d, %d)"):format(v.X, v.Y, v.Z) end
	Methods["Color3"] = function(v) return ("Color3.fromRGB(%d, %d, %d)"):format(math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5)) end
	Methods["BrickColor"] = function(v) return ("BrickColor.new(%s)"):format(formatStr(v.Name)) end
	Methods["UDim"] = function(v) return ("UDim.new(%s, %d)"):format(fmtNum(v.Scale), v.Offset) end
	Methods["UDim2"] = function(v) return ("UDim2.new(%s, %d, %s, %d)"):format(fmtNum(v.X.Scale), v.X.Offset, fmtNum(v.Y.Scale), v.Y.Offset) end
	Methods["Rect"] = function(v) return ("Rect.new(%s, %s, %s, %s)"):format(fmtNum(v.Min.X), fmtNum(v.Min.Y), fmtNum(v.Max.X), fmtNum(v.Max.Y)) end
	Methods["Ray"] = function(v) return ("Ray.new(%s, %s)"):format(Methods.Vector3(v.Origin), Methods.Vector3(v.Direction)) end
	Methods["NumberRange"] = function(v) return ("NumberRange.new(%s, %s)"):format(fmtNum(v.Min), fmtNum(v.Max)) end
	Methods["EnumItem"] = function(v) return ("Enum.%s.%s"):format(tostring(v.EnumType), v.Name) end
	Methods["CFrame"] = function(v)
		local comps = { v:GetComponents() }
		local parts = {}
		for i = 1, #comps do parts[i] = fmtNum(comps[i]) end
		return "CFrame.new(" .. table.concat(parts, ", ") .. ")"
	end
	Methods["TweenInfo"] = function(v)
		return ("TweenInfo.new(%s, %s, %s, %d, %s, %s)"):format(
			fmtNum(v.Time), tostring(v.EasingStyle), tostring(v.EasingDirection),
			v.RepeatCount, tostring(v.Reverses), fmtNum(v.DelayTime)
		)
	end
	Methods["NumberSequence"] = function(v)
		local ks = {}
		for _, k in ipairs(v.Keypoints) do
			ks[#ks + 1] = ("NumberSequenceKeypoint.new(%s, %s, %s)"):format(fmtNum(k.Time), fmtNum(k.Value), fmtNum(k.Envelope))
		end
		return "NumberSequence.new({" .. table.concat(ks, ", ") .. "})"
	end
	Methods["ColorSequence"] = function(v)
		local ks = {}
		for _, k in ipairs(v.Keypoints) do
			ks[#ks + 1] = ("ColorSequenceKeypoint.new(%s, %s)"):format(fmtNum(k.Time), Methods.Color3(k.Value))
		end
		return "ColorSequence.new({" .. table.concat(ks, ", ") .. "})"
	end
	Methods["Font"] = function(v)
		return ("Font.new(%s, %s, %s)"):format(formatStr(v.Family), tostring(v.Weight), tostring(v.Style))
	end
	Methods["buffer"] = function(v)
		local okB, s = pcall(function() return buffer.tostring(v) end)
		return okB and ("buffer.fromstring(" .. formatStr(s) .. ")") or "buffer.create(0)"
	end
	Methods["function"] = function(v)
		local name = ""
		if debug and debug.info then
			local okN, n = pcall(debug.info, v, "n")
			if okN and n and n ~= "" then name = n end
		end
		return ("function() --[[%s]] end"):format(name ~= "" and name or "closure")
	end
	Methods["table"] = function(tbl, depth, seen)
		seen = seen or {}
		if seen[tbl] then return "{ --[[cyclic reference]] }" end
		if depth >= 6 then return "{ --[[max depth reached]] }" end
		seen[tbl] = true

		local lines = {}
		local pad = string.rep("\t", depth + 1)
		local count, arrayIdx = 0, 1
		local k, v = next(tbl)
		while k ~= nil do
			count += 1
			if count > 80 then
				lines[#lines + 1] = pad .. "-- ... truncated"
				break
			end
			local valStr = toLua(v, depth + 1, seen)
			if k == arrayIdx then
				arrayIdx += 1
				lines[#lines + 1] = pad .. valStr
			else
				local keyStr
				if isIdent(k) then
					keyStr = k .. " = "
				else
					keyStr = "[" .. toLua(k, depth + 1, seen) .. "] = "
				end
				lines[#lines + 1] = pad .. keyStr .. valStr
			end
			k, v = next(tbl, k)
		end
		seen[tbl] = nil
		if #lines == 0 then return "{}" end
		return "{\n" .. table.concat(lines, ",\n") .. "\n" .. string.rep("\t", depth) .. "}"
	end

	Ser.ValueToLua = toLua

	function Ser.DeepClone(val, seen, depth)
		depth = depth or 0
		if type(val) ~= "table" or depth > 6 then return val end
		seen = seen or {}
		if seen[val] then return { ["__cyclic"] = true } end
		local out = {}
		seen[val] = out
		local count = 0
		local k, v = next(val)
		while k ~= nil do
			count += 1
			if count > 100 then break end
			out[Ser.DeepClone(k, seen, depth + 1)] = Ser.DeepClone(v, seen, depth + 1)
			k, v = next(val, k)
		end
		return out
	end

	function Ser.HasCycle(tbl, seen, depth)
		if type(tbl) ~= "table" then return false end
		depth = depth or 0
		if depth > 6 then return false end
		seen = seen or {}
		if seen[tbl] then return true end
		seen[tbl] = true
		local k, v = next(tbl)
		while k ~= nil do
			if (type(k) == "table" and Ser.HasCycle(k, seen, depth + 1))
				or (type(v) == "table" and Ser.HasCycle(v, seen, depth + 1)) then
				return true
			end
			k, v = next(tbl, k)
		end
		seen[tbl] = nil
		return false
	end

	function Ser.BuildRemoteScript(entry, call, withComments)
		local rPath = Ser.InstanceToPath(entry.Remote)
		local method = entry.Method or "FireServer"
		local args = (call and call.Args) or {}
		local n = (call and call.ArgCount) or #args
		local out = {}
		if withComments ~= false then
			out[#out + 1] = ("-- %s [%s] (%s)"):format(entry.Name, entry.Class, entry.Direction == "In" and "Incoming" or method)
			if call and call.CallingScriptName and call.CallingScriptName ~= "" then
				out[#out + 1] = "-- Script: " .. call.CallingScriptName
			end
		end
		if rPath:find("getNil(", 1, true) then
			out[#out + 1] = "local function getNil(name, class)\n\tfor _, v in ipairs(getnilinstances()) do\n\t\tif v.ClassName == class and v.Name == name then return v end\n\tend\nend"
		end
		if entry.Direction == "In" then
			out[#out + 1] = "-- Observed OnClientEvent payload:"
		end
		if n == 0 then
			out[#out + 1] = ("%s:%s()"):format(rPath, entry.Direction == "In" and "FireServer" or method)
		else
			local items = {}
			for i = 1, n do
				items[#items + 1] = "\t[" .. i .. "] = " .. toLua(args[i], 1, {})
			end
			out[#out + 1] = "local args = {\n" .. table.concat(items, ",\n") .. "\n}"
			out[#out + 1] = ("%s:%s(unpack(args))"):format(rPath, entry.Direction == "In" and "FireServer" or method)
		end
		return table.concat(out, "\n")
	end

	function Ser.HighlightLuau(src)
		local s = tostring(src or "")
		if #s > 10000 then
			s = s:sub(1, 10000) .. "\n-- ... preview truncated (Copy gives full script)"
		end
		local function esc(t)
			return (t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
		end
		local out = {}
		local i, len = 1, #s
		while i <= len do
			local c = string.sub(s, i, i)
			if c == "-" and string.sub(s, i, i + 1) == "--" then
				local nl = s:find("\n", i, true) or (len + 1)
				out[#out + 1] = '<font color="#737B8C">' .. esc(string.sub(s, i, nl - 1)) .. "</font>"
				i = nl
			elseif c == '"' or c == "'" then
				local j = i + 1
				while j <= len do
					local cj = string.sub(s, j, j)
					if cj == "\\" then j += 2
					elseif cj == c then j += 1; break
					else j += 1 end
				end
				out[#out + 1] = '<font color="#98EC8C">' .. esc(string.sub(s, i, j - 1)) .. "</font>"
				i = j
			elseif c:match("[%a_]") then
				local _, e = s:find("^[%a_][%w_]*", i)
				local word = string.sub(s, i, e)
				if KEYWORDS[word] or word == "nil" or word == "true" or word == "false" then
					out[#out + 1] = '<font color="#C792EA">' .. word .. "</font>"
				elseif word == "game" or word == "workspace" or word == "unpack" or word == "Vector3"
					or word == "CFrame" or word == "Color3" or word == "UDim2" or word == "Enum" or word == "BrickColor" then
					out[#out + 1] = '<font color="#82AAFF">' .. word .. "</font>"
				else
					out[#out + 1] = esc(word)
				end
				i = e + 1
			elseif c:match("%d") then
				local _, e = s:find("^%d+%.?%d*", i)
				out[#out + 1] = '<font color="#F78C6C">' .. string.sub(s, i, e) .. "</font>"
				i = e + 1
			else
				out[#out + 1] = esc(c)
				i += 1
			end
		end
		return table.concat(out)
	end

	App.Ser = Ser
end

-- =========================================================================
-- Remote Spy Core Engine (Dual-Layer Hooks + Incoming + Heartbeat Queue)
-- =========================================================================
do
	local S = {
		Enabled           = true,
		HookNamecall      = true,
		HookDirect        = true,
		TrackIncoming     = true,
		TrackBindables    = false,
		IgnoreCheckCaller = true,
		CaptureReturns    = true,
		WithComments      = true,
		MaxCalls          = 50,
		MaxEntries        = 150,
		Hooked            = false,
		BypassHook        = false,
		FilterKind        = "All",
		SearchQuery       = "",
		Entries           = {},
		EntryMap          = {},
		Queue             = {},
		IgnoredInst       = {},
		IgnoredName       = {},
		BlockedInst       = {},
		BlockedName       = {},
		InConns           = {},
		WatchedRemotes    = setmetatable({}, { __mode = "k" }),
		Originals         = {},
		SelectedKey       = nil,
		SelectedCallIdx   = nil,
	}

	local Cap = App.Cap
	local Ser = App.Ser
	local InternalGuard = Instance.new("BindableEvent")
	InternalGuard.Name = "__BlueSixSpyGuard"
	S.InternalGuard = InternalGuard

	local CLASS_OK = {
		RemoteEvent = "FireServer",
		UnreliableRemoteEvent = "FireServer",
		RemoteFunction = "InvokeServer",
	}
	local BINDABLE_OK = {
		BindableEvent = "Fire",
		BindableFunction = "Invoke",
	}

	local function checkPerm(inst)
		return inst.ClassName
	end

	local function enqueuePacket(remote, cls, method, dir, rawArgs, argCount, calling, callerFn, pktRef)
		if #S.Queue > 400 then table.remove(S.Queue, 1) end
		local cName = "Unknown"
		if calling then
			cName = safeProp(calling, "Name", "Script")
			local okFull, fp = pcall(function() return calling:GetFullName() end)
			if okFull and fp and fp ~= "" then cName = fp end
		end
		local pkt = pktRef or {
			Remote = remote,
			Name = tostring(safeProp(remote, "Name", "Remote")),
			Class = cls,
			Method = method,
			Direction = dir,
			Args = Ser.DeepClone(rawArgs),
			ArgCount = argCount,
			CallingScript = calling,
			CallingScriptName = cName,
			CallerFn = callerFn,
			Return = nil,
			ReturnCount = 0,
			Time = os.clock(),
			Clock = os.date("%H:%M:%S"),
		}
		table.insert(S.Queue, pkt)
		return pkt
	end

	local function handleOutgoing(origFn, isDirect, expectedClass, ...)
		if UI.Unloaded or not S.Enabled or S.BypassHook then
			return origFn(...)
		end
		local inst = ...
		if typeof(inst) ~= "Instance" then
			return origFn(...)
		end
		if isDirect then
			local okP = pcall(checkPerm, inst)
			if not okP then return origFn(...) end
		end
		if S.IgnoreCheckCaller and Cap.checkCaller and Cap.checkCaller() then
			return origFn(...)
		end

		local method = isDirect and (CLASS_OK[expectedClass] or BINDABLE_OK[expectedClass]) or nil
		if not isDirect and Cap.getMethod then
			method = Cap.getMethod()
			if method == "fireServer" then method = "FireServer"
			elseif method == "invokeServer" then method = "InvokeServer"
			elseif method == "fire" then method = "Fire"
			elseif method == "invoke" then method = "Invoke" end
		end
		if not method then return origFn(...) end

		local remote = CloneRef(inst)
		if remote == InternalGuard then return origFn(...) end
		local cls = safeProp(remote, "ClassName", "")
		if isDirect and expectedClass and cls ~= expectedClass then
			return origFn(...)
		end

		local match = (CLASS_OK[cls] == method) or (S.TrackBindables and BINDABLE_OK[cls] == method)
		if not match then
			return origFn(...)
		end

		local rName = tostring(safeProp(remote, "Name", "Remote"))
		if S.BlockedInst[remote] or S.BlockedName[rName] then
			return nil
		end

		if not (S.IgnoredInst[remote] or S.IgnoredName[rName]) then
			local packed = table.pack(...)
			local args = {}
			local argc = math.max(0, packed.n - 1)
			for i = 2, packed.n do args[i - 1] = packed[i] end

			local calling = Cap.getCalling and Cap.getCalling() or nil
			if typeof(calling) == "Instance" then calling = CloneRef(calling) else calling = nil end
			local callerFn = (debug and debug.info) and select(2, pcall(debug.info, 2, "f")) or nil
			local pkt = enqueuePacket(remote, cls, method, "Out", args, argc, calling, callerFn)

			if (method == "InvokeServer" or method == "Invoke") and S.CaptureReturns then
				local rets = table.pack(origFn(...))
				local retSlice = {}
				for i = 1, rets.n do retSlice[i] = rets[i] end
				pkt.Return = Ser.DeepClone(retSlice)
				pkt.ReturnCount = rets.n
				return table.unpack(rets, 1, rets.n)
			end
		end
		return origFn(...)
	end

	function S.WatchRemoteIncoming(obj)
		if not S.TrackIncoming or not S.Enabled then return end
		if typeof(obj) ~= "Instance" or S.WatchedRemotes[obj] then return end
		local cls = safeProp(obj, "ClassName", "")
		if cls ~= "RemoteEvent" and cls ~= "UnreliableRemoteEvent" then return end
		local sig = safeProp(obj, "OnClientEvent", nil)
		if not sig then return end
		S.WatchedRemotes[obj] = true
		local okC, c = pcall(function()
			return sig:Connect(function(...)
				if UI.Unloaded or not S.Enabled or not S.TrackIncoming then return end
				local rName = tostring(safeProp(obj, "Name", "Remote"))
				if S.IgnoredInst[obj] or S.IgnoredName[rName] or S.BlockedInst[obj] or S.BlockedName[rName] then return end
				local packed = table.pack(...)
				local args = {}
				for i = 1, packed.n do args[i] = packed[i] end
				enqueuePacket(obj, cls, "OnClientEvent", "In", args, packed.n, nil, nil)
			end)
		end)
		if okC and c then table.insert(S.InConns, c) end
	end

	function S.ScanIncoming()
		if not S.TrackIncoming then return 0 end
		local n = 0
		for _, svcName in ipairs({ "ReplicatedStorage", "Workspace", "Players", "ReplicatedFirst", "StarterGui", "SoundService", "Lighting" }) do
			local svc = Service(svcName)
			if svc then
				local okD, desc = pcall(function() return svc:GetDescendants() end)
				if okD and type(desc) == "table" then
					for _, obj in ipairs(desc) do
						local cls = safeProp(obj, "ClassName", "")
						if cls == "RemoteEvent" or cls == "UnreliableRemoteEvent" then
							S.WatchRemoteIncoming(obj)
							n += 1
						end
					end
				end
			end
		end
		return n
	end

	function S.Unhook()
		if S.Originals.Namecall and S.Originals.GameMT then
			if Cap.hookMeta then
				pcall(Cap.hookMeta, game, "__namecall", S.Originals.Namecall)
			elseif Cap.hookFunc then
				pcall(Cap.hookFunc, S.Originals.GameMT.__namecall, S.Originals.Namecall)
			end
			S.Originals.Namecall = nil
		end
		if S.Originals.Direct and Cap.hookFunc then
			for targetFn, origFn in pairs(S.Originals.Direct) do
				pcall(Cap.hookFunc, targetFn, origFn)
			end
			S.Originals.Direct = nil
		end
		for _, c in ipairs(S.InConns) do pcall(function() c:Disconnect() end) end
		table.clear(S.InConns)
		S.WatchedRemotes = setmetatable({}, { __mode = "k" })
		S.Hooked = false
	end

	function S.InstallHooks()
		if S.Hooked then S.Unhook() end
		if not S.Enabled then return end

		if S.HookNamecall and Cap.getMethod then
			local mt = Cap.getRawMt and select(2, pcall(Cap.getRawMt, game)) or nil
			S.Originals.GameMT = mt
			local origNMC
			local wrappedNMC = Cap.newCClosure(function(...)
				return handleOutgoing(origNMC, false, nil, ...)
			end)
			if Cap.hookMeta then
				local ok, orig = pcall(Cap.hookMeta, game, "__namecall", Cap.cloneFn(wrappedNMC))
				if ok and orig then
					origNMC = orig
					S.Originals.Namecall = orig
				end
			elseif mt and mt.__namecall and Cap.hookFunc then
				if Cap.setReadOnly then pcall(Cap.setReadOnly, mt, false)
				elseif Cap.makeWriteable then pcall(Cap.makeWriteable, mt) end
				local ok, orig = pcall(Cap.hookFunc, mt.__namecall, Cap.cloneFn(wrappedNMC))
				if ok and orig then
					origNMC = orig
					S.Originals.Namecall = orig
				end
				if Cap.setReadOnly then pcall(Cap.setReadOnly, mt, true)
				elseif Cap.makeReadOnly then pcall(Cap.makeReadOnly, mt) end
			end
		end

		if S.HookDirect and Cap.hookFunc then
			S.Originals.Direct = {}
			local targets = {
				{ "RemoteEvent", "FireServer" },
				{ "RemoteFunction", "InvokeServer" },
				{ "UnreliableRemoteEvent", "FireServer" },
			}
			if S.TrackBindables then
				targets[#targets + 1] = { "BindableEvent", "Fire" }
				targets[#targets + 1] = { "BindableFunction", "Invoke" }
			end
			for _, spec in ipairs(targets) do
				local okI, dummy = pcall(Instance.new, spec[1])
				local targetFn = okI and dummy and safeProp(dummy, spec[2], nil)
				if typeof(targetFn) == "function" then
					local clsName = spec[1]
					local origMethod
					local wrapped = Cap.newCClosure(function(...)
						return handleOutgoing(origMethod, true, clsName, ...)
					end)
					local okH, orig = pcall(Cap.hookFunc, targetFn, Cap.cloneFn(wrapped))
					if okH and orig then
						origMethod = orig
						S.Originals.Direct[targetFn] = orig
					end
				end
				if okI and dummy then pcall(function() dummy:Destroy() end) end
			end
		end

		if S.TrackIncoming then S.ScanIncoming() end
		S.Hooked = true
	end

	function S.ReplayCall(entry, call)
		if not entry or typeof(entry.Remote) ~= "Instance" then return false end
		local remote = entry.Remote
		local method = entry.Direction == "In" and "FireServer" or (entry.Method or "FireServer")
		local args = (call and call.Args) or {}
		local n = (call and call.ArgCount) or #args
		S.BypassHook = true
		local ok, err = pcall(function()
			remote[method](remote, table.unpack(args, 1, n))
		end)
		S.BypassHook = false
		if ok then
			UI:Notify({ Title = "Remote Spy", Content = ("Replayed %s:%s"):format(entry.Name, method), Duration = 2 })
		else
			UI:Notify({ Title = "Replay Failed", Content = tostring(err), Duration = 3 })
		end
		return ok
	end

	function S.ClearAll()
		table.clear(S.Queue)
		table.clear(S.Entries)
		S.EntryMap = {}
		S.SelectedKey = nil
		S.SelectedCallIdx = nil
		if S.OnUpdated then S.OnUpdated(true) end
	end

	function S.Drain()
		if #S.Queue == 0 then return false end
		local processed = 0
		while #S.Queue > 0 and processed < 40 do
			processed += 1
			local pkt = table.remove(S.Queue, 1)
			local key = tostring(pkt.Remote) .. "|" .. pkt.Direction .. "|" .. pkt.Method
			local entry = S.EntryMap[key]
			if not entry then
				if #S.Entries >= S.MaxEntries then
					local oldest = table.remove(S.Entries)
					if oldest then S.EntryMap[oldest.Key] = nil end
				end
				entry = {
					Key = key,
					Remote = pkt.Remote,
					Name = pkt.Name,
					Class = pkt.Class,
					Method = pkt.Method,
					Direction = pkt.Direction,
					Calls = {},
					TotalCount = 0,
				}
				S.EntryMap[key] = entry
				table.insert(S.Entries, 1, entry)
			else
				for i, e in ipairs(S.Entries) do
					if e == entry then
						if i > 1 then
							table.remove(S.Entries, i)
							table.insert(S.Entries, 1, entry)
						end
						break
					end
				end
			end
			entry.TotalCount += 1
			table.insert(entry.Calls, 1, pkt)
			while #entry.Calls > S.MaxCalls do
				table.remove(entry.Calls)
			end
			if not S.SelectedKey then
				S.SelectedKey = key
				S.SelectedCallIdx = 1
			end
		end
		if S.OnUpdated then S.OnUpdated(false) end
		return true
	end

	connectSafe(game.DescendantAdded, function(obj)
		if S.Enabled and S.TrackIncoming then S.WatchRemoteIncoming(obj) end
	end)
	if RunService and RunService.Heartbeat then
		connectSafe(RunService.Heartbeat, function()
			if not UI.Unloaded then S.Drain() end
		end)
	end

	App.Spy = S
end

-- =========================================================================
-- Remote Spy UI (Tabs.Spy)
-- =========================================================================
do
	local S = App.Spy
	local Ser = App.Ser
	local root = App.Tabs.Spy.Left
	local panel = Instance.new("Frame")
	panel.Name = "SpyWorkspace"
	panel.BackgroundTransparency = 1
	panel.Size = UDim2.new(1, 0, 0, 408)
	panel.ZIndex = 2
	panel.Parent = root

	local CLASS_BADGES = {
		RemoteEvent = { "RE", Color3.fromRGB(251, 191, 36) },
		RemoteFunction = { "RF", Color3.fromRGB(168, 85, 247) },
		UnreliableRemoteEvent = { "UR", Color3.fromRGB(56, 189, 248) },
		BindableEvent = { "BE", Color3.fromRGB(52, 211, 153) },
		BindableFunction = { "BF", Color3.fromRGB(244, 114, 182) },
	}

	local sUI = {
		tab = "Script",
		rows = {},
		callBtns = {},
		filterBtns = {},
		inspTabs = {},
	}

	-- Top Toolbar
	local topBar = App.MakeGlass(panel, "Toolbar", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 32), 10, 0.94, 3)
	sUI.toggleBtn = App.MakePill(topBar, "SpyState", "Spy: ON", UDim2.fromOffset(6, 4), UDim2.fromOffset(74, 24), function()
		if UI.Options.Spy_Enabled then
			UI.Options.Spy_Enabled:Set(not S.Enabled)
		else
			S.Enabled = not S.Enabled
			if S.Enabled then S.InstallHooks() else S.Unhook() end
			sUI.refreshStatus()
		end
	end, 0.86, 4)
	App.SetPillActive(sUI.toggleBtn, true)

	local filters = {
		{ id = "All", lbl = "All", w = 36 },
		{ id = "RemoteEvent", lbl = "Event", w = 48 },
		{ id = "RemoteFunction", lbl = "Func", w = 42 },
		{ id = "In", lbl = "In", w = 30 },
	}
	local fx = 86
	for _, fSpec in ipairs(filters) do
		local b = App.MakePill(topBar, "Filter_" .. fSpec.id, fSpec.lbl, UDim2.fromOffset(fx, 4), UDim2.fromOffset(fSpec.w, 24), function()
			S.FilterKind = fSpec.id
			for id, btn in pairs(sUI.filterBtns) do App.SetPillActive(btn, id == S.FilterKind) end
			sUI.renderList()
		end, 0.91, 4)
		sUI.filterBtns[fSpec.id] = b
		App.SetPillActive(b, fSpec.id == "All")
		fx += fSpec.w + 4
	end

	local searchBox = App.MakeBox(topBar, "Filter remotes...", UDim2.fromOffset(fx + 2, 4), UDim2.new(1, -(fx + 128), 0, 24), 4)
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		S.SearchQuery = searchBox.Text or ""
		sUI.renderList()
	end)
	App.MakePill(topBar, "ScanIn", "Scan", UDim2.new(1, -120, 0, 4), UDim2.fromOffset(54, 24), function()
		local n = S.ScanIncoming()
		UI:Notify({ Title = "Remote Spy", Content = ("Watching %d incoming remote(s)"):format(n), Duration = 2 })
	end, 0.90, 4)
	App.MakePill(topBar, "ClearAll", "Clear", UDim2.new(1, -62, 0, 4), UDim2.fromOffset(56, 24), function()
		S.ClearAll()
		UI:Notify({ Title = "Remote Spy", Content = "Cleared captured logs", Duration = 2 })
	end, 0.90, 4)

	-- Left Pane: Remotes List
	local leftPane = App.MakeGlass(panel, "RemotesPane", UDim2.fromOffset(0, 38), UDim2.new(0.36, -4, 1, -38), 12, 0.945, 2)
	sUI.remoteScroll = App.MakeScroll(leftPane, UDim2.fromOffset(4, 4), UDim2.new(1, -8, 1, -8), 4, 4, 3)

	-- Right Pane: Detail Header + Call Strip + Inspector
	local rightPane = Instance.new("Frame")
	rightPane.Name = "InspectorPane"
	rightPane.BackgroundTransparency = 1
	rightPane.Position = UDim2.new(0.36, 4, 0, 38)
	rightPane.Size = UDim2.new(0.64, -4, 1, -38)
	rightPane.ZIndex = 2
	rightPane.Parent = panel

	local hdrCard = App.MakeGlass(rightPane, "HeaderCard", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 62), 12, 0.945, 3)
	sUI.selTitle = App.MakeLabel(hdrCard, "No remote selected", 13, Enum.Font.GothamBold, false, UDim2.fromOffset(10, 6), UDim2.new(1, -20, 0, 18), Enum.TextXAlignment.Left, 4)
	sUI.selPath = App.MakeLabel(hdrCard, "Fire any game action or run Scan to capture remotes", 10, Enum.Font.RobotoMono, true, UDim2.fromOffset(10, 22), UDim2.new(1, -20, 0, 14), Enum.TextXAlignment.Left, 4)

	local actSpecs = {
		{ id = "Copy", lbl = "Copy", w = 48 },
		{ id = "Run", lbl = "Run", w = 42 },
		{ id = "Explore", lbl = "Explorer", w = 60 },
		{ id = "Ignore", lbl = "Ignore", w = 52 },
		{ id = "Block", lbl = "Block", w = 48 },
		{ id = "Decompile", lbl = "Decompile", w = 66 },
		{ id = "ClearOne", lbl = "Clear", w = 46 },
	}
	local ax = 10
	local function getSelEntryAndCall()
		local entry = S.SelectedKey and S.EntryMap[S.SelectedKey] or nil
		local call = entry and entry.Calls[S.SelectedCallIdx or 1] or nil
		return entry, call
	end

	for _, a in ipairs(actSpecs) do
		App.MakePill(hdrCard, a.id, a.lbl, UDim2.fromOffset(ax, 38), UDim2.fromOffset(a.w, 20), function()
			local entry, call = getSelEntryAndCall()
			if not entry then return end
			if a.id == "Copy" then
				App.CopyText(Ser.BuildRemoteScript(entry, call, S.WithComments), "Remote script")
			elseif a.id == "Run" then
				S.ReplayCall(entry, call)
			elseif a.id == "Explore" then
				if App.Explorer and App.Explorer.RevealObject then
					App.Explorer.RevealObject(entry.Remote)
					App.Window:SelectTab(App.Tabs.Explorer)
				end
			elseif a.id == "Ignore" then
				S.IgnoredInst[entry.Remote] = true
				UI:Notify({ Title = "Ignored", Content = entry.Name .. " muted from logs", Duration = 2 })
			elseif a.id == "Block" then
				S.BlockedInst[entry.Remote] = true
				UI:Notify({ Title = "Blocked", Content = entry.Name .. " calls will be dropped", Duration = 2.5 })
			elseif a.id == "Decompile" then
				if call and call.CallingScript and App.Cap.decompile then
					local okD, src = pcall(App.Cap.decompile, call.CallingScript)
					sUI.codeView.Text = Ser.HighlightLuau(okD and tostring(src) or ("-- Failed to decompile: " .. tostring(src)))
				else
					UI:Notify({ Title = "Decompile", Content = call and "Executor lacks decompile()" or "No calling script recorded", Duration = 2.5 })
				end
			elseif a.id == "ClearOne" then
				for i, e in ipairs(S.Entries) do
					if e == entry then table.remove(S.Entries, i); break end
				end
				S.EntryMap[entry.Key] = nil
				S.SelectedKey = S.Entries[1] and S.Entries[1].Key or nil
				S.SelectedCallIdx = 1
				sUI.renderAll()
			end
		end, 0.89, 4)
		ax += a.w + 4
	end

	-- Call History Strip
	local callCard = App.MakeGlass(rightPane, "CallStrip", UDim2.fromOffset(0, 68), UDim2.new(1, 0, 0, 74), 12, 0.945, 3)
	sUI.callScroll = App.MakeScroll(callCard, UDim2.fromOffset(4, 4), UDim2.new(1, -8, 1, -8), 2, 3, 4)

	-- Code & Args Inspector Card
	local codeCard = App.MakeGlass(rightPane, "CodeCard", UDim2.fromOffset(0, 148), UDim2.new(1, 0, 1, -148), 12, 0.945, 3)
	local iTabNames = { "Script", "Args", "Info" }
	for idx, nm in ipairs(iTabNames) do
		local b = App.MakePill(codeCard, "Tab_" .. nm, nm, UDim2.fromOffset(8 + (idx - 1) * 58, 6), UDim2.fromOffset(54, 22), function()
			sUI.tab = nm
			for tName, tb in pairs(sUI.inspTabs) do App.SetPillActive(tb, tName == sUI.tab) end
			sUI.renderDetail()
		end, 0.90, 5)
		sUI.inspTabs[nm] = b
		App.SetPillActive(b, nm == "Script")
	end

	local codeScroll = App.MakeScroll(codeCard, UDim2.fromOffset(6, 32), UDim2.new(1, -12, 1, -38), 6, 2, 4)
	sUI.codeView = Instance.new("TextBox")
	sUI.codeView.Name = "CodeOutput"
	sUI.codeView.BackgroundTransparency = 1
	sUI.codeView.BorderSizePixel = 0
	sUI.codeView.TextEditable = false
	sUI.codeView.ClearTextOnFocus = false
	sUI.codeView.MultiLine = true
	sUI.codeView.RichText = true
	sUI.codeView.TextWrapped = true
	sUI.codeView.Font = Enum.Font.RobotoMono
	sUI.codeView.TextSize = 11.5
	sUI.codeView.TextXAlignment = Enum.TextXAlignment.Left
	sUI.codeView.TextYAlignment = Enum.TextYAlignment.Top
	sUI.codeView.TextColor3 = UI.Theme.Text
	sUI.codeView.Size = UDim2.new(1, 0, 0, 0)
	sUI.codeView.AutomaticSize = Enum.AutomaticSize.Y
	sUI.codeView.Text = "-- Waiting for remote traffic..."
	sUI.codeView.ZIndex = 5
	sUI.codeView.Parent = codeScroll
	table.insert(App.ThemeRefs.texts, sUI.codeView)

	function sUI.refreshStatus()
		sUI.toggleBtn.Text = S.Enabled and "Spy: ON" or "Spy: OFF"
		App.SetPillActive(sUI.toggleBtn, S.Enabled)
		App.Window:SetStatus(S.Enabled and "Spy Active" or "Spy Paused")
	end

	function sUI.renderDetail()
		local entry, call = getSelEntryAndCall()
		if not entry then
			sUI.selTitle.Text = "No remote selected"
			sUI.selPath.Text = "Fire any game action or run Scan to capture remotes"
			sUI.codeView.Text = "-- Waiting for remote traffic..."
			return
		end
		sUI.selTitle.Text = ("%s  (%s)"):format(entry.Name, entry.Class)
		sUI.selPath.Text = Ser.InstanceToPath(entry.Remote)

		if not call then
			sUI.codeView.Text = "-- No calls recorded for this remote"
			return
		end

		if sUI.tab == "Script" then
			sUI.codeView.Text = Ser.HighlightLuau(Ser.BuildRemoteScript(entry, call, S.WithComments))
		elseif sUI.tab == "Args" then
			local lines = { ("-- Arguments (%d)"):format(call.ArgCount or 0) }
			for i = 1, (call.ArgCount or 0) do
				local v = call.Args[i]
				lines[#lines + 1] = ("[%d] (%s) = %s"):format(i, typeof(v), Ser.ValueToLua(v, 0, {}))
			end
			if (call.ArgCount or 0) == 0 then lines[#lines + 1] = "(no arguments)" end
			if call.ReturnCount and call.ReturnCount > 0 then
				lines[#lines + 1] = "\n-- Return Values:"
				for i = 1, call.ReturnCount do
					local rv = call.Return[i]
					lines[#lines + 1] = ("[%d] (%s) = %s"):format(i, typeof(rv), Ser.ValueToLua(rv, 0, {}))
				end
			end
			sUI.codeView.Text = Ser.HighlightLuau(table.concat(lines, "\n"))
		else
			local lines = {
				"Remote: " .. entry.Name,
				"Class: " .. entry.Class,
				"Method: " .. entry.Method,
				"Direction: " .. entry.Direction,
				"Path: " .. Ser.InstanceToPath(entry.Remote),
				"Captured Calls: " .. tostring(entry.TotalCount),
				"Last Caller: " .. tostring(call.CallingScriptName or "Unknown"),
				"Timestamp: " .. tostring(call.Clock or "-"),
				"Ignored: " .. tostring((S.IgnoredInst[entry.Remote] or S.IgnoredName[entry.Name]) and true or false),
				"Blocked: " .. tostring((S.BlockedInst[entry.Remote] or S.BlockedName[entry.Name]) and true or false),
			}
			sUI.codeView.Text = Ser.HighlightLuau(table.concat(lines, "\n"))
		end
	end

	function sUI.renderCalls()
		for _, b in ipairs(sUI.callBtns) do pcall(function() b:Destroy() end) end
		table.clear(sUI.callBtns)
		local entry = S.SelectedKey and S.EntryMap[S.SelectedKey] or nil
		if not entry then sUI.renderDetail(); return end
		if not entry.Calls[S.SelectedCallIdx or 1] then S.SelectedCallIdx = 1 end

		for idx, call in ipairs(entry.Calls) do
			if idx > 20 then break end
			local shortCaller = tostring(call.CallingScriptName or "Unknown"):match("([^%.]+)$") or "Unknown"
			local lbl = ("#%d  •  %s  •  %d arg(s)  [%s]"):format(idx, shortCaller, call.ArgCount or 0, call.Clock or "")
			local b = App.MakePill(sUI.callScroll, "Call_" .. idx, lbl, nil, UDim2.new(1, 0, 0, 20), function()
				S.SelectedCallIdx = idx
				for j, cb in ipairs(sUI.callBtns) do App.SetPillActive(cb, j == idx, 0.925, 0.78) end
				sUI.renderDetail()
			end, 0.925, 5)
			b.TextXAlignment = Enum.TextXAlignment.Left
			b.Font = Enum.Font.RobotoMono
			b.TextSize = 10
			b.LayoutOrder = idx
			App.Pad(b, 0, 0, 8, 8)
			App.SetPillActive(b, idx == (S.SelectedCallIdx or 1), 0.925, 0.78)
			sUI.callBtns[idx] = b
		end
		sUI.renderDetail()
	end

	function sUI.renderList()
		for _, r in ipairs(sUI.rows) do pcall(function() r:Destroy() end) end
		table.clear(sUI.rows)
		local q = string.lower(S.SearchQuery or "")
		local order = 0
		for _, entry in ipairs(S.Entries) do
			local fk = S.FilterKind
			local okKind = (fk == "All") or (fk == "In" and entry.Direction == "In") or (entry.Class == fk)
			local okSearch = (q == "") or string.find(string.lower(entry.Name), q, 1, true) ~= nil
			if okKind and okSearch then
				order += 1
				local row = Instance.new("TextButton")
				row.Name = "Entry_" .. entry.Name
				row.AutoButtonColor = false
				row.Text = ""
				row.BackgroundColor3 = UI.Theme.Surface
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, 0, 0, 32)
				row.LayoutOrder = order
				row.ZIndex = 4
				row.Parent = sUI.remoteScroll
				App.Corner(row, 8)
				App.WireHover(row, 0.925, 0.84)
				App.SetPillActive(row, entry.Key == S.SelectedKey, 0.925, 0.78)
				table.insert(App.ThemeRefs.surfaces, row)

				local badgeSpec = CLASS_BADGES[entry.Class] or { "RM", Color3.fromRGB(160, 170, 190) }
				local tag = Instance.new("Frame")
				tag.BackgroundColor3 = badgeSpec[2]
				tag.BackgroundTransparency = 0.78
				tag.BorderSizePixel = 0
				tag.Position = UDim2.fromOffset(6, 7)
				tag.Size = UDim2.fromOffset(22, 18)
				tag.ZIndex = 5
				tag.Parent = row
				App.Corner(tag, 5)
				local tl = Instance.new("TextLabel")
				tl.BackgroundTransparency = 1
				tl.Size = UDim2.fromScale(1, 1)
				tl.Font = Enum.Font.GothamBold
				tl.TextSize = 8.5
				tl.TextColor3 = badgeSpec[2]
				tl.Text = entry.Direction == "In" and "IN" or badgeSpec[1]
				tl.ZIndex = 6
				tl.Parent = tag

				App.MakeLabel(row, entry.Name, 11, Enum.Font.GothamMedium, false, UDim2.fromOffset(33, 7), UDim2.new(1, -68, 0, 18), Enum.TextXAlignment.Left, 5)
				App.MakeLabel(row, "×" .. tostring(entry.TotalCount), 9.5, Enum.Font.RobotoMono, true, UDim2.new(1, -34, 0, 7), UDim2.fromOffset(28, 18), Enum.TextXAlignment.Right, 5)

				row.Activated:Connect(function()
					pcall(function() UI:PlaySFX("click", 1.05, 0.75) end)
					S.SelectedKey = entry.Key
					S.SelectedCallIdx = 1
					sUI.renderList()
					sUI.renderCalls()
				end)
				sUI.rows[#sUI.rows + 1] = row
			end
		end
	end

	function sUI.renderAll()
		sUI.renderList()
		sUI.renderCalls()
	end

	S.OnUpdated = function(full)
		sUI.renderList()
		if full or S.SelectedKey then sUI.renderCalls() end
	end
	S.RefreshStatus = sUI.refreshStatus
	App.SpyUI = sUI

	S.InstallHooks()
	sUI.refreshStatus()
end

-- =========================================================================
-- Workspace Explorer & Live Properties Inspector (Dex Core)
-- =========================================================================
do
	local Ser = App.Ser
	local root = App.Tabs.Explorer.Left
	local panel = Instance.new("Frame")
	panel.Name = "ExplorerWorkspace"
	panel.BackgroundTransparency = 1
	panel.Size = UDim2.new(1, 0, 0, 408)
	panel.ZIndex = 2
	panel.Parent = root

	local ROW_H, POOL_N = 22, 18
	local BASE_PROPS = {
		Instance = { "Name", "ClassName", "Archivable" },
		PVInstance = {},
		BasePart = { "Position", "Orientation", "Size", "Color", "Transparency", "Reflectance", "Material", "Anchored", "CanCollide", "CanTouch", "CanQuery", "CastShadow", "Massless" },
		Part = { "Shape" },
		MeshPart = { "MeshId", "TextureID" },
		Model = { "PrimaryPart", "WorldPivot" },
		Humanoid = { "Health", "MaxHealth", "WalkSpeed", "JumpPower", "JumpHeight", "HipHeight", "AutoRotate", "PlatformStand", "Sit" },
		GuiBase2d = {},
		GuiObject = { "Visible", "Position", "Size", "AnchorPoint", "BackgroundColor3", "BackgroundTransparency", "ZIndex", "LayoutOrder", "ClipsDescendants", "Active" },
		TextLabel = { "Text", "TextColor3", "TextTransparency", "TextSize", "TextWrapped", "RichText" },
		TextButton = { "Text", "TextColor3", "TextTransparency", "TextSize", "AutoButtonColor" },
		TextBox = { "Text", "PlaceholderText", "TextColor3", "TextSize", "ClearTextOnFocus" },
		ImageLabel = { "Image", "ImageColor3", "ImageTransparency", "ScaleType" },
		ImageButton = { "Image", "ImageColor3", "ImageTransparency", "AutoButtonColor" },
		ScreenGui = { "Enabled", "IgnoreGuiInset", "ResetOnSpawn", "DisplayOrder" },
		BillboardGui = { "Enabled", "AlwaysOnTop", "MaxDistance", "StudsOffset" },
		Sound = { "SoundId", "Playing", "Looped", "Volume", "PlaybackSpeed", "TimePosition", "TimeLength" },
		Light = { "Enabled", "Color", "Brightness", "Range" },
		PointLight = {},
		SpotLight = { "Angle", "Face" },
		ParticleEmitter = { "Enabled", "Texture", "Rate", "Lifetime", "Speed" },
		Beam = { "Enabled", "Texture", "Width0", "Width1", "Brightness" },
		ValueBase = { "Value" },
		BoolValue = { "Value" }, IntValue = { "Value" }, NumberValue = { "Value" }, StringValue = { "Value" },
		ObjectValue = { "Value" }, Color3Value = { "Value" }, Vector3Value = { "Value" }, CFrameValue = { "Value" },
		LuaSourceContainer = { "Enabled", "Disabled" },
		LocalScript = {}, ModuleScript = {}, Script = {},
		RemoteEvent = {}, RemoteFunction = {}, UnreliableRemoteEvent = {}, BindableEvent = {}, BindableFunction = {},
		Tool = { "CanBeDropped", "Enabled", "ManualActivationOnly", "RequiresHandle", "Grip" },
		Camera = { "CFrame", "FieldOfView", "CameraType", "CameraSubject" },
		Lighting = { "Brightness", "ClockTime", "TimeOfDay", "Ambient", "OutdoorAmbient", "FogColor", "FogStart", "FogEnd", "GlobalShadows" },
		Workspace = { "Gravity", "FallenPartsDestroyHeight" },
		Player = { "UserId", "DisplayName", "Team", "Character", "AccountAge" },
		Highlight = { "Enabled", "FillColor", "FillTransparency", "OutlineColor", "OutlineTransparency" },
		ProximityPrompt = { "Enabled", "ActionText", "ObjectText", "MaxActivationDistance", "HoldDuration" },
		ClickDetector = { "MaxActivationDistance" },
	}
	local SUPER = {
		Part = "BasePart", MeshPart = "BasePart", UnionOperation = "BasePart", TrussPart = "BasePart", WedgePart = "BasePart",
		BasePart = "PVInstance", Model = "PVInstance", PVInstance = "Instance", Humanoid = "Instance",
		GuiObject = "GuiBase2d", GuiBase2d = "Instance",
		Frame = "GuiObject", ScrollingFrame = "GuiObject", CanvasGroup = "GuiObject", ViewportFrame = "GuiObject",
		TextLabel = "GuiObject", TextButton = "GuiObject", TextBox = "GuiObject", ImageLabel = "GuiObject", ImageButton = "GuiObject",
		ScreenGui = "Instance", BillboardGui = "Instance", SurfaceGui = "Instance",
		Sound = "Instance", PointLight = "Light", SpotLight = "Light", SurfaceLight = "Light", Light = "Instance",
		ParticleEmitter = "Instance", Beam = "Instance", BoolValue = "ValueBase", IntValue = "ValueBase",
		NumberValue = "ValueBase", StringValue = "ValueBase", ObjectValue = "ValueBase", Color3Value = "ValueBase",
		Vector3Value = "ValueBase", CFrameValue = "ValueBase", ValueBase = "Instance",
		LocalScript = "LuaSourceContainer", ModuleScript = "LuaSourceContainer", Script = "LuaSourceContainer", LuaSourceContainer = "Instance",
		RemoteEvent = "Instance", RemoteFunction = "Instance", UnreliableRemoteEvent = "Instance",
		BindableEvent = "Instance", BindableFunction = "Instance", Tool = "Model", Camera = "Instance",
		Lighting = "Instance", Workspace = "Model", Player = "Instance", Highlight = "Instance",
		ProximityPrompt = "Instance", ClickDetector = "Instance",
	}
	local READONLY_PROPS = { ClassName = true, TimeLength = true, UserId = true, AccountAge = true, DisplayName = true }

	local SERVICE_ORDER = {
		"Workspace", "Players", "Lighting", "MaterialService", "ReplicatedFirst", "ReplicatedStorage",
		"StarterGui", "StarterPack", "StarterPlayer", "Teams", "SoundService", "TextChatService", "CoreGui",
	}

	local E = {
		LiveSync   = true,
		ShowNil    = true,
		Search     = "",
		Nodes      = {},
		RootNodes  = {},
		FlatTree   = {},
		Selected   = nil,
		InspectorTab = "Props",
		PropFilter = "",
		DirtyTree  = false,
		LastSync   = 0,
		ApiClasses = nil,
		ScriptCache = setmetatable({}, { __mode = "k" }),
		Pool       = {},
		PropRows   = {},
	}

	local CLASS_BADGE = {
		Workspace = { "WS", Color3.fromRGB(52, 211, 153) },
		Players = { "PL", Color3.fromRGB(96, 165, 250) },
		Model = { "MD", Color3.fromRGB(56, 189, 248) },
		Part = { "PT", Color3.fromRGB(148, 163, 184) },
		MeshPart = { "MP", Color3.fromRGB(148, 163, 184) },
		Folder = { "FD", Color3.fromRGB(250, 204, 21) },
		RemoteEvent = { "RE", Color3.fromRGB(251, 191, 36) },
		RemoteFunction = { "RF", Color3.fromRGB(168, 85, 247) },
		UnreliableRemoteEvent = { "UR", Color3.fromRGB(56, 189, 248) },
		LocalScript = { "LS", Color3.fromRGB(74, 222, 128) },
		ModuleScript = { "MS", Color3.fromRGB(192, 132, 252) },
		Script = { "SC", Color3.fromRGB(248, 113, 113) },
		ScreenGui = { "UI", Color3.fromRGB(244, 114, 182) },
		Frame = { "UI", Color3.fromRGB(244, 114, 182) },
		NilRoot = { "NL", Color3.fromRGB(248, 113, 113) },
	}

	local function safeChildren(obj)
		if not obj then return {} end
		local ok, ch = pcall(function() return obj:GetChildren() end)
		return (ok and type(ch) == "table") and ch or {}
	end

	local function makeNode(obj, depth, isNilRoot)
		if isNilRoot then
			return { Obj = nil, Key = "__NIL__", Name = "Nil Instances", Class = "NilRoot", Depth = 0, Expanded = false, Loaded = false, Children = {}, IsNilRoot = true }
		end
		if E.Nodes[obj] then
			E.Nodes[obj].Depth = depth
			return E.Nodes[obj]
		end
		local n = {
			Obj = obj,
			Key = obj,
			Name = tostring(safeProp(obj, "Name", "Instance")),
			Class = tostring(safeProp(obj, "ClassName", "Instance")),
			Depth = depth or 0,
			Expanded = false,
			Loaded = false,
			Children = {},
		}
		E.Nodes[obj] = n
		return n
	end

	local function loadNodeChildren(node)
		if node.IsNilRoot then
			table.clear(node.Children)
			if App.Cap.getNil then
				local okN, list = pcall(App.Cap.getNil)
				if okN and type(list) == "table" then
					for idx, obj in ipairs(list) do
						if idx > 300 then break end
						if typeof(obj) == "Instance" then
							table.insert(node.Children, makeNode(obj, node.Depth + 1))
						end
					end
				end
			end
			node.Loaded = true
			return
		end
		table.clear(node.Children)
		for _, ch in ipairs(safeChildren(node.Obj)) do
			table.insert(node.Children, makeNode(ch, node.Depth + 1))
		end
		table.sort(node.Children, function(a, b) return a.Name:lower() < b.Name:lower() end)
		node.Loaded = true
	end

	local function buildSearchMatcher(raw)
		local q = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if q == "" then return nil end
		local clsFilter = q:match("^is:(%S+)$")
		if clsFilter then
			local lowCls = clsFilter:lower()
			return function(obj, name, cls)
				if cls:lower() == lowCls then return true end
				local okI, r = pcall(function() return obj:IsA(clsFilter) end)
				return okI and r
			end
		end
		local pName, pVal = q:match("^prop:([^=]+)=(.*)$")
		if pName then
			local lowVal = pVal:lower()
			return function(obj)
				local okP, v = pcall(function() return obj[pName] end)
				return okP and v ~= nil and tostring(v):lower():find(lowVal, 1, true) ~= nil
			end
		end
		local lowQ = q:lower()
		return function(_, name, cls)
			return name:lower():find(lowQ, 1, true) ~= nil or cls:lower():find(lowQ, 1, true) ~= nil
		end
	end

	function E.InitRoots()
		table.clear(E.RootNodes)
		E.Nodes = {}
		local seen = {}
		for _, sName in ipairs(SERVICE_ORDER) do
			local svc = Service(sName)
			if svc and not seen[svc] then
				seen[svc] = true
				table.insert(E.RootNodes, makeNode(svc, 0))
			end
		end
		for _, ch in ipairs(safeChildren(game)) do
			if not seen[ch] then
				seen[ch] = true
				table.insert(E.RootNodes, makeNode(ch, 0))
			end
		end
		if E.ShowNil then
			table.insert(E.RootNodes, makeNode(nil, 0, true))
		end
	end

	function E.RebuildFlat()
		table.clear(E.FlatTree)
		local matcher = buildSearchMatcher(E.Search)
		if matcher then
			local visited = 0
			local function scanMatch(obj, depth)
				if visited >= 2500 or #E.FlatTree >= 250 then return end
				visited += 1
				local nm = tostring(safeProp(obj, "Name", ""))
				local cls = tostring(safeProp(obj, "ClassName", ""))
				if matcher(obj, nm, cls) then
					local nd = makeNode(obj, depth)
					nd.Depth = math.min(depth, 4)
					table.insert(E.FlatTree, nd)
				end
				for _, ch in ipairs(safeChildren(obj)) do
					scanMatch(ch, depth + 1)
				end
			end
			for _, rn in ipairs(E.RootNodes) do
				if not rn.IsNilRoot and rn.Obj then scanMatch(rn.Obj, 0) end
			end
			if E.OnTreeChanged then E.OnTreeChanged() end
			return
		end

		local function walk(node, depth)
			node.Depth = depth
			table.insert(E.FlatTree, node)
			if node.Expanded then
				if not node.Loaded then loadNodeChildren(node) end
				for _, ch in ipairs(node.Children) do
					walk(ch, depth + 1)
				end
			end
		end
		for _, rn in ipairs(E.RootNodes) do
			if rn.IsNilRoot then
				if E.ShowNil then walk(rn, 0) end
			else
				walk(rn, 0)
			end
		end
		if E.OnTreeChanged then E.OnTreeChanged() end
	end

	function E.LoadFullAPIDump()
		local cachePath = UI.Folder .. "/spy_api_dump.json"
		local raw = nil
		if App.Cap.isFile and App.Cap.readFile then
			local okE, ex = pcall(App.Cap.isFile, cachePath)
			if okE and ex then
				local okR, data = pcall(App.Cap.readFile, cachePath)
				if okR and type(data) == "string" and #data > 100 then raw = data end
			end
		end
		if not raw then
			local url = "https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/roblox/Mini-API-Dump.json"
			if App.Cap.request then
				local okQ, res = pcall(App.Cap.request, { Url = url, Method = "GET" })
				if okQ and type(res) == "table" and type(res.Body) == "string" then raw = res.Body end
			end
			if not raw then
				local okG, body = pcall(function() return game:HttpGet(url) end)
				if okG and type(body) == "string" then raw = body end
			end
			if raw and App.Cap.writeFile then
				App.EnsureDir(UI.Folder)
				pcall(App.Cap.writeFile, cachePath, raw)
			end
		end
		if raw and HttpService then
			local okJ, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
			if okJ and type(decoded) == "table" and type(decoded.Classes) == "table" then
				local map = {}
				for _, cls in ipairs(decoded.Classes) do
					local props = {}
					if type(cls.Members) == "table" then
						for _, m in ipairs(cls.Members) do
							if m.MemberType == "Property" then props[#props + 1] = m.Name end
						end
					end
					map[cls.Name] = { Super = cls.Superclass, Props = props }
				end
				E.ApiClasses = map
				UI:Notify({ Title = "Explorer API", Content = "Full Roblox API Dump loaded!", Duration = 3 })
				return true
			end
		end
		UI:Notify({ Title = "Explorer API", Content = "Failed to fetch API dump (using built-in schema)", Duration = 3 })
		return false
	end

	local function getClassProps(obj)
		local out, seen = {}, {}
		local cls = tostring(safeProp(obj, "ClassName", "Instance"))
		local cur = cls
		local guard = 0
		while cur and cur ~= "" and guard < 20 do
			guard += 1
			local list = BASE_PROPS[cur]
			if list then
				for _, p in ipairs(list) do
					if not seen[p] then
						local okP = pcall(function() return obj[p] end)
						if okP then seen[p] = true; out[#out + 1] = p end
					end
				end
			end
			local apiEntry = E.ApiClasses and E.ApiClasses[cur]
			if apiEntry and apiEntry.Props then
				for _, p in ipairs(apiEntry.Props) do
					if not seen[p] and #out < 65 then
						local okP = pcall(function() return obj[p] end)
						if okP then seen[p] = true; out[#out + 1] = p end
					end
				end
			end
			cur = (E.ApiClasses and E.ApiClasses[cur] and E.ApiClasses[cur].Super) or SUPER[cur]
		end
		return out
	end

	local function parsePropString(oldVal, raw)
		local t = typeof(oldVal)
		local s = tostring(raw or "")
		if t == "string" then return s, true end
		if t == "number" then
			local n = tonumber(s)
			return n, n ~= nil
		end
		if t == "boolean" then
			local low = s:lower()
			return (low == "true" or low == "1" or low == "yes"), true
		end
		if t == "Vector3" then
			local x, y, z = s:match("([^,%s]+)[,%s]+([^,%s]+)[,%s]+([^,%s]+)")
			if tonumber(x) and tonumber(y) and tonumber(z) then
				return Vector3.new(tonumber(x), tonumber(y), tonumber(z)), true
			end
		elseif t == "Color3" then
			local r, g, b = s:match("(%d+)[,%s]+(%d+)[,%s]+(%d+)")
			if tonumber(r) and tonumber(g) and tonumber(b) then
				return Color3.fromRGB(math.clamp(tonumber(r), 0, 255), math.clamp(tonumber(g), 0, 255), math.clamp(tonumber(b), 0, 255)), true
			end
		elseif t == "UDim2" then
			local xs, xo, ys, yo = s:match("([^,%s]+)[,%s]+([^,%s]+)[,%s]+([^,%s]+)[,%s]+([^,%s]+)")
			if tonumber(xs) and tonumber(xo) and tonumber(ys) and tonumber(yo) then
				return UDim2.new(tonumber(xs), tonumber(xo), tonumber(ys), tonumber(yo)), true
			end
		elseif t == "BrickColor" then
			return BrickColor.new(s), true
		elseif t == "EnumItem" then
			local okE, val = pcall(function() return oldVal.EnumType[s] end)
			if okE and val then return val, true end
		end
		return nil, false
	end

	local function fmtPropVal(v)
		local t = typeof(v)
		if t == "Vector3" then return ("%.2f, %.2f, %.2f"):format(v.X, v.Y, v.Z)
		elseif t == "Color3" then return ("%d, %d, %d"):format(math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5))
		elseif t == "UDim2" then return ("%.2f, %d, %.2f, %d"):format(v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset)
		elseif t == "CFrame" then local p = v.Position; return ("%.2f, %.2f, %.2f"):format(p.X, p.Y, p.Z)
		elseif t == "EnumItem" then return v.Name
		elseif t == "Instance" then return safeProp(v, "Name", "Instance")
		elseif t == "number" then return (math.floor(v) == v) and tostring(v) or string.format("%.3f", v)
		end
		return tostring(v)
	end

	function E.RevealObject(obj)
		if typeof(obj) ~= "Instance" then return end
		local chain = {}
		local cur = obj
		local g = 0
		while cur and cur ~= game and g < 64 do
			g += 1
			table.insert(chain, 1, cur)
			cur = safeProp(cur, "Parent", nil)
		end
		for i = 1, #chain - 1 do
			local nd = E.Nodes[chain[i]]
			if not nd then
				E.RebuildFlat()
				nd = E.Nodes[chain[i]]
			end
			if nd then
				nd.Expanded = true
				loadNodeChildren(nd)
			end
		end
		E.Selected = obj
		E.RebuildFlat()
		if E.OnSelectedChanged then E.OnSelectedChanged() end
	end

	-- Explorer UI Controls
	local topBar = App.MakeGlass(panel, "ExpToolbar", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 32), 10, 0.94, 3)
	local searchBox = App.MakeBox(topBar, "Search name, is:RemoteEvent, prop:Anchored=true", UDim2.fromOffset(6, 4), UDim2.new(1, -214, 0, 24), 4)
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		E.Search = searchBox.Text or ""
		E.RebuildFlat()
	end)
	App.MakePill(topBar, "RefreshBtn", "Refresh", UDim2.new(1, -202, 0, 4), UDim2.fromOffset(58, 24), function()
		E.InitRoots()
		E.RebuildFlat()
	end, 0.90, 4)
	local nilPill = App.MakePill(topBar, "NilBtn", "Nil", UDim2.new(1, -138, 0, 4), UDim2.fromOffset(38, 24), function(b)
		E.ShowNil = not E.ShowNil
		App.SetPillActive(b, E.ShowNil)
		E.RebuildFlat()
	end, 0.90, 4)
	App.SetPillActive(nilPill, E.ShowNil)
	local livePill = App.MakePill(topBar, "LiveBtn", "Live", UDim2.new(1, -94, 0, 4), UDim2.fromOffset(42, 24), function(b)
		E.LiveSync = not E.LiveSync
		App.SetPillActive(b, E.LiveSync)
	end, 0.90, 4)
	App.SetPillActive(livePill, E.LiveSync)
	App.MakePill(topBar, "CollapseBtn", "Fold", UDim2.new(1, -46, 0, 4), UDim2.fromOffset(40, 24), function()
		for _, rn in ipairs(E.RootNodes) do rn.Expanded = false end
		for _, nd in pairs(E.Nodes) do nd.Expanded = false end
		E.RebuildFlat()
	end, 0.90, 4)

	-- Left Pane: Virtualized Tree
	local treePane = App.MakeGlass(panel, "TreePane", UDim2.fromOffset(0, 38), UDim2.new(0.45, -4, 1, -38), 12, 0.945, 2)
	local treeScroll = Instance.new("ScrollingFrame")
	treeScroll.Name = "VirtualTreeScroll"
	treeScroll.Active = true
	treeScroll.BackgroundTransparency = 1
	treeScroll.BorderSizePixel = 0
	treeScroll.Position = UDim2.fromOffset(4, 4)
	treeScroll.Size = UDim2.new(1, -8, 1, -8)
	treeScroll.ScrollBarThickness = 3
	treeScroll.ScrollBarImageColor3 = UI.Theme.SubText
	treeScroll.ScrollBarImageTransparency = 0.5
	treeScroll.CanvasSize = UDim2.fromOffset(0, 0)
	treeScroll.ZIndex = 3
	treeScroll.Parent = treePane

	for i = 1, POOL_N do
		local row = Instance.new("TextButton")
		row.Name = "TreeRow_" .. i
		row.AutoButtonColor = false
		row.Text = ""
		row.BackgroundColor3 = UI.Theme.Surface
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, -4, 0, ROW_H - 1)
		row.Visible = false
		row.ZIndex = 4
		row.Parent = treeScroll
		App.Corner(row, 6)
		table.insert(App.ThemeRefs.surfaces, row)

		local expBtn = Instance.new("TextButton")
		expBtn.Name = "Exp"
		expBtn.AutoButtonColor = false
		expBtn.BackgroundTransparency = 1
		expBtn.Size = UDim2.fromOffset(16, ROW_H)
		expBtn.Font = Enum.Font.GothamBold
		expBtn.TextSize = 10
		expBtn.TextColor3 = UI.Theme.SubText
		expBtn.Text = "▸"
		expBtn.ZIndex = 5
		expBtn.Parent = row
		table.insert(App.ThemeRefs.subTexts, expBtn)

		local badge = Instance.new("Frame")
		badge.Name = "Badge"
		badge.BorderSizePixel = 0
		badge.BackgroundTransparency = 0.78
		badge.Size = UDim2.fromOffset(20, 15)
		badge.ZIndex = 5
		badge.Parent = row
		App.Corner(badge, 4)
		local bLbl = Instance.new("TextLabel")
		bLbl.BackgroundTransparency = 1
		bLbl.Size = UDim2.fromScale(1, 1)
		bLbl.Font = Enum.Font.GothamBold
		bLbl.TextSize = 8
		bLbl.ZIndex = 6
		bLbl.Parent = badge

		local nameLbl = App.MakeLabel(row, "", 11, Enum.Font.Gotham, false, UDim2.fromOffset(42, 0), UDim2.new(1, -46, 1, 0), Enum.TextXAlignment.Left, 5)

		local slot = { Row = row, Exp = expBtn, Badge = badge, BadgeLbl = bLbl, Name = nameLbl, Node = nil }
		expBtn.Activated:Connect(function()
			local nd = slot.Node
			if not nd then return end
			nd.Expanded = not nd.Expanded
			if nd.Expanded then loadNodeChildren(nd) end
			E.RebuildFlat()
		end)
		row.Activated:Connect(function()
			local nd = slot.Node
			if not nd then return end
			pcall(function() UI:PlaySFX("click", 1.04, 0.65) end)
			if nd.IsNilRoot then
				nd.Expanded = not nd.Expanded
				loadNodeChildren(nd)
				E.RebuildFlat()
				return
			end
			E.Selected = nd.Obj
			if E.OnTreeChanged then E.OnTreeChanged() end
			if E.OnSelectedChanged then E.OnSelectedChanged() end
		end)
		E.Pool[i] = slot
	end

	local function renderVisibleTree()
		local total = #E.FlatTree
		treeScroll.CanvasSize = UDim2.fromOffset(0, total * ROW_H)
		local topIdx = math.max(1, math.floor((treeScroll.CanvasPosition.Y or 0) / ROW_H) + 1)
		for i = 1, POOL_N do
			local slot = E.Pool[i]
			local dataIdx = topIdx + i - 1
			local nd = E.FlatTree[dataIdx]
			if nd then
				slot.Node = nd
				slot.Row.Visible = true
				slot.Row.Position = UDim2.fromOffset(0, (dataIdx - 1) * ROW_H)
				local indent = nd.Depth * 12 + 2
				slot.Exp.Position = UDim2.fromOffset(indent, 0)
				local hasKids = nd.IsNilRoot or (#safeChildren(nd.Obj) > 0)
				slot.Exp.Text = hasKids and (nd.Expanded and "▾" or "▸") or "·"
				slot.Badge.Position = UDim2.fromOffset(indent + 17, 3)
				local spec = CLASS_BADGE[nd.Class] or { nd.Class:sub(1, 2):upper(), Color3.fromRGB(165, 175, 195) }
				slot.Badge.BackgroundColor3 = spec[2]
				slot.BadgeLbl.TextColor3 = spec[2]
				slot.BadgeLbl.Text = spec[1]
				slot.Name.Position = UDim2.fromOffset(indent + 41, 0)
				slot.Name.Size = UDim2.new(1, -(indent + 45), 1, 0)
				slot.Name.Text = nd.Name
				local isSel = (not nd.IsNilRoot) and E.Selected == nd.Obj
				slot.Row.BackgroundTransparency = isSel and 0.78 or 1
			else
				slot.Node = nil
				slot.Row.Visible = false
			end
		end
	end
	E.OnTreeChanged = renderVisibleTree
	treeScroll:GetPropertyChangedSignal("CanvasPosition"):Connect(renderVisibleTree)

	-- Right Pane: Live Inspector (Props | Attrs | Actions | Script)
	local inspPane = App.MakeGlass(panel, "InspPane", UDim2.new(0.45, 4, 0, 38), UDim2.new(0.55, -4, 1, -38), 12, 0.945, 2)
	local iTitle = App.MakeLabel(inspPane, "Select an instance", 13, Enum.Font.GothamBold, false, UDim2.fromOffset(10, 8), UDim2.new(1, -90, 0, 18), Enum.TextXAlignment.Left, 4)
	local iSub = App.MakeLabel(inspPane, "Click any node in the Explorer tree", 10, Enum.Font.RobotoMono, true, UDim2.fromOffset(10, 25), UDim2.new(1, -90, 0, 14), Enum.TextXAlignment.Left, 4)
	App.MakePill(inspPane, "CopyPathBtn", "Copy Path", UDim2.new(1, -78, 0, 10), UDim2.fromOffset(68, 22), function()
		if E.Selected then App.CopyText(Ser.InstanceToPath(E.Selected), "Instance path") end
	end, 0.89, 4)

	local iTabBtns = {}
	for idx, nm in ipairs({ "Props", "Attrs", "Actions", "Script" }) do
		local b = App.MakePill(inspPane, "ITab_" .. nm, nm, UDim2.fromOffset(10 + (idx - 1) * 62, 44), UDim2.fromOffset(58, 22), function()
			E.InspectorTab = nm
			for k, btn in pairs(iTabBtns) do App.SetPillActive(btn, k == E.InspectorTab) end
			if E.OnSelectedChanged then E.OnSelectedChanged() end
		end, 0.90, 4)
		iTabBtns[nm] = b
		App.SetPillActive(b, nm == "Props")
	end

	local propFilterBox = App.MakeBox(inspPane, "Filter properties...", UDim2.fromOffset(10, 72), UDim2.new(1, -20, 0, 22), 4)
	propFilterBox:GetPropertyChangedSignal("Text"):Connect(function()
		E.PropFilter = propFilterBox.Text or ""
		if E.InspectorTab == "Props" and E.OnSelectedChanged then E.OnSelectedChanged() end
	end)

	local inspScroll = App.MakeScroll(inspPane, UDim2.fromOffset(6, 98), UDim2.new(1, -12, 1, -104), 4, 4, 3)

	local function clearInspRows()
		for _, r in ipairs(E.PropRows) do pcall(function() r:Destroy() end) end
		table.clear(E.PropRows)
	end

	local function renderInspector()
		clearInspRows()
		local obj = E.Selected
		local showFilter = (E.InspectorTab == "Props")
		propFilterBox.Parent.Visible = showFilter
		inspScroll.Position = showFilter and UDim2.fromOffset(6, 98) or UDim2.fromOffset(6, 72)
		inspScroll.Size = showFilter and UDim2.new(1, -12, 1, -104) or UDim2.new(1, -12, 1, -78)

		if not obj then
			iTitle.Text = "Select an instance"
			iSub.Text = "Click any node in the Explorer tree"
			return
		end
		local cls = tostring(safeProp(obj, "ClassName", "Instance"))
		iTitle.Text = tostring(safeProp(obj, "Name", "Instance"))
		iSub.Text = cls .. "  •  " .. Ser.InstanceToPath(obj)

		if E.InspectorTab == "Props" then
			local props = getClassProps(obj)
			local pq = string.lower(E.PropFilter or "")
			local order = 0
			for _, pName in ipairs(props) do
				if pq == "" or pName:lower():find(pq, 1, true) then
					local okV, val = pcall(function() return obj[pName] end)
					if okV then
						order += 1
						local row = App.MakeGlass(inspScroll, "Prop_" .. pName, nil, UDim2.new(1, 0, 0, 26), 7, 0.925, 4)
						row.LayoutOrder = order
						App.MakeLabel(row, pName, 10.5, Enum.Font.Gotham, true, UDim2.fromOffset(8, 0), UDim2.new(0.44, -8, 1, 0), Enum.TextXAlignment.Left, 5)
						if typeof(val) == "boolean" and not READONLY_PROPS[pName] then
							local tb = App.MakePill(row, "ValBool", tostring(val), UDim2.new(0.46, 0, 0, 3), UDim2.new(0.54, -6, 0, 20), function(b)
								local okW = pcall(function() obj[pName] = not obj[pName] end)
								if not okW and App.Cap.setHidden then pcall(App.Cap.setHidden, obj, pName, not val) end
								local _, nv = pcall(function() return obj[pName] end)
								b.Text = tostring(nv)
								App.SetPillActive(b, nv == true, 0.90, 0.78)
							end, 0.90, 5)
							App.SetPillActive(tb, val == true, 0.90, 0.78)
						else
							if typeof(val) == "Color3" then
								local sw = Instance.new("Frame")
								sw.BackgroundColor3 = val
								sw.BorderSizePixel = 0
								sw.Position = UDim2.new(0.44, 0, 0, 6)
								sw.Size = UDim2.fromOffset(14, 14)
								sw.ZIndex = 5
								sw.Parent = row
								App.Corner(sw, 4)
							end
							local box = Instance.new("TextBox")
							box.BackgroundTransparency = 1
							box.ClearTextOnFocus = false
							box.TextEditable = not READONLY_PROPS[pName]
							box.Position = UDim2.new(0.48, 0, 0, 0)
							box.Size = UDim2.new(0.52, -6, 1, 0)
							box.Font = Enum.Font.RobotoMono
							box.TextSize = 10
							box.TextXAlignment = Enum.TextXAlignment.Right
							box.TextColor3 = READONLY_PROPS[pName] and UI.Theme.SubText or UI.Theme.Text
							box.Text = fmtPropVal(val)
							box.ZIndex = 5
							box.Parent = row
							box.FocusLost:Connect(function(enter)
								if enter and not READONLY_PROPS[pName] then
									local parsed, okParse = parsePropString(val, box.Text)
									if okParse then
										local okS = pcall(function() obj[pName] = parsed end)
										if not okS and App.Cap.setHidden then pcall(App.Cap.setHidden, obj, pName, parsed) end
									end
									local okN, nv = pcall(function() return obj[pName] end)
									if okN then box.Text = fmtPropVal(nv) end
								end
							end)
						end
						E.PropRows[#E.PropRows + 1] = row
					end
				end
			end
		elseif E.InspectorTab == "Attrs" then
			local okA, attrs = pcall(function() return obj:GetAttributes() end)
			local order = 0
			if okA and type(attrs) == "table" then
				for k, v in pairs(attrs) do
					order += 1
					local row = App.MakeGlass(inspScroll, "Attr_" .. k, nil, UDim2.new(1, 0, 0, 26), 7, 0.925, 4)
					row.LayoutOrder = order
					App.MakeLabel(row, k, 10.5, Enum.Font.GothamMedium, false, UDim2.fromOffset(8, 0), UDim2.new(0.45, 0, 1, 0), Enum.TextXAlignment.Left, 5)
					local ab = Instance.new("TextBox")
					ab.BackgroundTransparency = 1
					ab.ClearTextOnFocus = false
					ab.Position = UDim2.new(0.46, 0, 0, 0)
					ab.Size = UDim2.new(0.54, -8, 1, 0)
					ab.Font = Enum.Font.RobotoMono
					ab.TextSize = 10
					ab.TextXAlignment = Enum.TextXAlignment.Right
					ab.TextColor3 = UI.Theme.Text
					ab.Text = tostring(v)
					ab.ZIndex = 5
					ab.Parent = row
					ab.FocusLost:Connect(function(enter)
						if enter then
							local nv = tonumber(ab.Text) or (ab.Text == "true" and true) or (ab.Text == "false" and false or ab.Text)
							pcall(function() obj:SetAttribute(k, nv) end)
						end
					end)
					E.PropRows[#E.PropRows + 1] = row
				end
			end
			if CollectionService then
				local okT, tags = pcall(function() return CollectionService:GetTags(obj) end)
				if okT and type(tags) == "table" and #tags > 0 then
					order += 1
					local tRow = App.MakeGlass(inspScroll, "TagsRow", nil, UDim2.new(1, 0, 0, 26), 7, 0.925, 4)
					tRow.LayoutOrder = order
					App.MakeLabel(tRow, "Tags: " .. table.concat(tags, ", "), 10.5, Enum.Font.RobotoMono, true, UDim2.fromOffset(8, 0), UDim2.new(1, -16, 1, 0), Enum.TextXAlignment.Left, 5)
					E.PropRows[#E.PropRows + 1] = tRow
				end
			end
			if order == 0 then
				local empty = App.MakeLabel(inspScroll, "No attributes or tags on this instance", 11, Enum.Font.Gotham, true, nil, UDim2.new(1, 0, 0, 24), Enum.TextXAlignment.Center, 4)
				empty.LayoutOrder = 98
				E.PropRows[#E.PropRows + 1] = empty
			end
			local addWrap = App.MakeGlass(inspScroll, "AddAttrRow", nil, UDim2.new(1, 0, 0, 28), 7, 0.925, 4)
			addWrap.LayoutOrder = 99
			local aName = App.MakeBox(addWrap, "Attr name", UDim2.fromOffset(4, 3), UDim2.new(0.38, -6, 0, 22), 5)
			local aVal = App.MakeBox(addWrap, "Value", UDim2.new(0.38, 2, 0, 3), UDim2.new(0.42, -6, 0, 22), 5)
			App.MakePill(addWrap, "AddAttrBtn", "+ Add", UDim2.new(0.80, 0, 0, 3), UDim2.new(0.20, -4, 0, 22), function()
				local k = (aName.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
				if k == "" then return end
				local rawV = aVal.Text or ""
				local pv = tonumber(rawV) or (rawV == "true" and true) or (rawV == "false" and false or rawV)
				pcall(function() obj:SetAttribute(k, pv) end)
				renderInspector()
			end, 0.88, 5)
			E.PropRows[#E.PropRows + 1] = addWrap
		elseif E.InspectorTab == "Actions" then
			local acts = {
				{ "Copy Path", function() App.CopyText(Ser.InstanceToPath(obj), "Path") end },
				{ "Teleport To", function()
					local char = LocalPlayer and LocalPlayer.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					local okC, cf = pcall(function()
						if obj:IsA("BasePart") then return obj.CFrame + Vector3.new(0, 4, 0)
						elseif obj:IsA("Model") then return obj:GetPivot() + Vector3.new(0, 4, 0) end
						return nil
					end)
					if hrp and okC and cf then
						hrp.CFrame = cf
						UI:Notify({ Title = "Teleport", Content = "Moved to " .. iTitle.Text, Duration = 2 })
					else
						UI:Notify({ Title = "Teleport", Content = "Selected object has no 3D position", Duration = 2.5 })
					end
				end },
				{ "Clone Instance", function()
					local okCl, cl = pcall(function() local c = obj:Clone(); if c then c.Parent = obj.Parent end; return c end)
					UI:Notify({ Title = okCl and cl and "Cloned" or "Clone failed", Content = iTitle.Text, Duration = 2 })
					E.RebuildFlat()
				end },
				{ "Select Parent", function()
					local p = safeProp(obj, "Parent", nil)
					if p and p ~= game then E.RevealObject(p) end
				end },
				{ "Delete / Destroy", function()
					if obj == game or obj == workspace or obj == Players then return end
					pcall(function() obj:Destroy() end)
					E.Selected = nil
					E.RebuildFlat()
					renderInspector()
				end },
			}
			if cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
				table.insert(acts, 2, { "Fire / Invoke (Test)", function()
					App.Spy.BypassHook = true
					local m = cls == "RemoteFunction" and "InvokeServer" or "FireServer"
					local okF = pcall(function() obj[m](obj) end)
					App.Spy.BypassHook = false
					UI:Notify({ Title = okF and "Fired" or "Failed", Content = iTitle.Text .. ":" .. m .. "()", Duration = 2 })
				end })
			end
			if cls == "LocalScript" or cls == "ModuleScript" or cls == "Script" then
				table.insert(acts, 2, { "View / Decompile Script", function()
					E.InspectorTab = "Script"
					for k, btn in pairs(iTabBtns) do App.SetPillActive(btn, k == "Script") end
					renderInspector()
				end })
			end
			for idx, spec in ipairs(acts) do
				local b = App.MakePill(inspScroll, "Act_" .. idx, spec[1], nil, UDim2.new(1, 0, 0, 28), spec[2], 0.90, 4)
				b.LayoutOrder = idx
				E.PropRows[#E.PropRows + 1] = b
			end
		else
			-- Script Viewer & Decompiler
			local src = E.ScriptCache[obj]
			if src == nil then
				local okRaw, directSrc = pcall(function() return obj.Source end)
				if okRaw and type(directSrc) == "string" and directSrc ~= "" then
					src = directSrc
				elseif App.Cap.decompile and (cls == "LocalScript" or cls == "ModuleScript" or cls == "Script") then
					local okD, dec = pcall(App.Cap.decompile, obj)
					src = okD and tostring(dec) or ("-- Decompile error: " .. tostring(dec))
				else
					src = "-- Select a LocalScript / ModuleScript (requires executor decompile())"
				end
				E.ScriptCache[obj] = src
			end
			local copyBtn = App.MakePill(inspScroll, "CopySrc", "Copy Script Source", nil, UDim2.new(1, 0, 0, 24), function()
				App.CopyText(src, "Script source")
			end, 0.89, 5)
			copyBtn.LayoutOrder = 1
			E.PropRows[#E.PropRows + 1] = copyBtn

			local box = Instance.new("TextBox")
			box.Name = "ScriptSourceBox"
			box.BackgroundTransparency = 1
			box.BorderSizePixel = 0
			box.TextEditable = false
			box.ClearTextOnFocus = false
			box.MultiLine = true
			box.RichText = true
			box.TextWrapped = true
			box.Font = Enum.Font.RobotoMono
			box.TextSize = 11
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.TextYAlignment = Enum.TextYAlignment.Top
			box.TextColor3 = UI.Theme.Text
			box.Size = UDim2.new(1, 0, 0, 0)
			box.AutomaticSize = Enum.AutomaticSize.Y
			box.LayoutOrder = 2
			box.Text = Ser.HighlightLuau(src)
			box.ZIndex = 4
			box.Parent = inspScroll
			table.insert(App.ThemeRefs.texts, box)
			E.PropRows[#E.PropRows + 1] = box
		end
	end

	E.OnSelectedChanged = renderInspector

	local function markDirty(obj)
		if not E.LiveSync then return end
		if App.Window and App.Window.Gui and typeof(obj) == "Instance" then
			local ok, isOwn = pcall(function() return obj:IsDescendantOf(App.Window.Gui) end)
			if ok and isOwn then return end
		end
		E.DirtyTree = true
	end
	connectSafe(game.DescendantAdded, markDirty)
	connectSafe(game.DescendantRemoving, markDirty)
	connectSafe(game.ItemChanged, function(_, prop)
		if E.LiveSync and (prop == "Name" or prop == "Parent") then E.DirtyTree = true end
	end)
	if RunService and RunService.Heartbeat then
		connectSafe(RunService.Heartbeat, function()
			if not UI.Unloaded and E.DirtyTree and os.clock() - E.LastSync >= 0.35 then
				E.DirtyTree = false
				E.LastSync = os.clock()
				for _, nd in pairs(E.Nodes) do
					if nd.Expanded then nd.Loaded = false end
				end
				E.RebuildFlat()
			end
		end)
	end

	E.InitRoots()
	E.RebuildFlat()
	App.Explorer = E
end

-- =========================================================================
-- Settings, AutoSave & Clean Unhook / Unload
-- =========================================================================
do
	local S = App.Spy
	local E = App.Explorer
	local Tabs = App.Tabs

	local HookSec = Tabs.Settings:AddSection({ Name = "Remote Spy Hook", Side = "Left" })
	HookSec:AddToggle({ Name = "Spy enabled", Default = true, Flag = "Spy_Enabled", Callback = function(v)
		S.Enabled = v and true or false
		if S.Enabled then S.InstallHooks() else S.Unhook() end
		if App.SpyUI and App.SpyUI.refreshStatus then App.SpyUI.refreshStatus() end
	end })
	HookSec:AddToggle({ Name = "Hook __namecall", Default = true, Flag = "Spy_Namecall", Callback = function(v)
		S.HookNamecall = v and true or false
		if S.Enabled then S.InstallHooks() end
	end })
	HookSec:AddToggle({ Name = "Hook direct methods", Description = "FireServer / InvokeServer", Default = true, Flag = "Spy_HookFunc", Callback = function(v)
		S.HookDirect = v and true or false
		if S.Enabled then S.InstallHooks() end
	end })
	HookSec:AddToggle({ Name = "Track incoming", Description = "Listen to OnClientEvent", Default = true, Flag = "Spy_Incoming", Callback = function(v)
		S.TrackIncoming = v and true or false
		if S.Enabled then S.InstallHooks() end
	end })
	HookSec:AddToggle({ Name = "Track bindables", Description = "BindableEvent & BindableFunction", Default = false, Flag = "Spy_Bindables", Callback = function(v)
		S.TrackBindables = v and true or false
		if S.Enabled then S.InstallHooks() end
	end })
	HookSec:AddToggle({ Name = "Ignore executor calls", Description = "Skip checkcaller() threads", Default = true, Flag = "Spy_CheckCaller", Callback = function(v)
		S.IgnoreCheckCaller = v and true or false
	end })
	HookSec:AddToggle({ Name = "Include script comments", Default = true, Flag = "Spy_Comments", Callback = function(v)
		S.WithComments = v and true or false
		if App.SpyUI then App.SpyUI.renderDetail() end
	end })
	HookSec:AddSlider({ Name = "Max calls per remote", Min = 10, Max = 200, Default = 50, Increment = 10, Flag = "Spy_MaxCalls", Callback = function(v)
		S.MaxCalls = v
	end })
	HookSec:AddButton({ Name = "Clear ignore & block lists", Callback = function()
		table.clear(S.IgnoredInst); table.clear(S.IgnoredName)
		table.clear(S.BlockedInst); table.clear(S.BlockedName)
		UI:Notify({ Title = "Remote Spy", Content = "Ignore & block lists cleared", Duration = 2.5 })
	end })

	local ExpSec = Tabs.Settings:AddSection({ Name = "Explorer & API", Side = "Left" })
	ExpSec:AddButton({ Name = "Load full Roblox API Dump", Description = "Fetches Mini-API-Dump.json", Callback = function()
		task.spawn(function() E.LoadFullAPIDump() end)
	end })

	local Look = Tabs.Settings:AddSection({ Name = "Appearance", Side = "Right" })
	Look:AddDropdown({ Name = "Theme", Options = { "Midnight", "BlueSix", "Amethyst", "Frost" }, Default = "Midnight", Flag = "SpyUI_Theme", Callback = function(v)
		UI:SetTheme(v)
		if UI.Options.SpyUI_Accent and UI.Themes[v] then UI.Options.SpyUI_Accent:Set(UI.Themes[v].Accent, true) end
	end })
	Look:AddColorPicker({ Name = "Accent color", Default = Color3.fromRGB(255, 255, 255), Flag = "SpyUI_Accent", Callback = function(c)
		UI:SetTheme({ Accent = c, Glow = c })
	end })
	Look:AddToggle({ Name = "Acrylic blur", Description = "Needs graphics quality 8+", Default = UI.BlurEnabled, Flag = "SpyUI_Blur", Callback = function(v)
		UI:SetBlur(v)
	end })
	Look:AddSlider({ Name = "Glass opacity", Min = 0, Max = 100, Default = math.floor((1 - UI.Theme.GlassTransparency) * 100), Suffix = "%", Flag = "SpyUI_Opacity", Callback = function(v)
		UI:SetTheme({ GlassTransparency = 1 - v / 100 })
	end })
	Look:AddKeybind({ Name = "Toggle UI", Default = UI.ToggleKey, ShowMode = false, Flag = "SpyUI_Key", Callback = function(k)
		UI.ToggleKey = k
	end })
	Look:AddToggle({ Name = "UI sounds", Default = UI.SFXEnabled, Flag = "SpyUI_SFX", Callback = function(v)
		UI:SetSFX(v)
	end })

	local SessionSec = Tabs.Settings:AddSection({ Name = "Session", Side = "Right" })
	SessionSec:AddButton({ Name = "Unload & unhook all", Description = "Restores hooks and destroys UI", Callback = function()
		UI:Unload()
	end })

	local prevUnload = UI.OnUnload
	UI.OnUnload = function()
		S.Unhook()
		if S.InternalGuard then pcall(function() S.InternalGuard:Destroy() end) end
		for _, c in ipairs(App.Conns) do pcall(function() c:Disconnect() end) end
		table.clear(App.Conns)
		if type(prevUnload) == "function" then pcall(prevUnload) end
	end
end

UI:EnableAutoSave("bluesix_spy")
App.Window:SelectTab(App.Tabs.Spy)
App.UI = UI
return App
