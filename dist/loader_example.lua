--[[
	BlueSix Loadstring API Example
	Replace <USER>/<REPO> with your GitHub repository after pushing.
]]

-- Option A: Load full BlueSix Hub + Core features as an extensible API
local BlueSix = loadstring(game:HttpGet("https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix_API.lua"))()

-- 1) Add a brand-new tab & features outside the loadstring
local Custom = BlueSix:AddTab({
	Name = "Custom",
	Icon = "home",
	Description = "Added outside loadstring",
})
local Sec = Custom:AddSection({ Name = "My Features", Side = "Left" })
Sec:AddToggle({
	Name = "My Toggle",
	Flag = "My_Toggle",
	Callback = function(on)
		print("My Toggle:", on)
	end,
})
Sec:AddButton({
	Name = "Hello",
	Callback = function()
		BlueSix:Notify({ Title = "Custom", Content = "Works outside loadstring!", Duration = 3 })
	end,
})

-- 2) Add a button directly into an existing section (e.g. Movement -> Character)
local CharSec = BlueSix:GetSection("Movement", "Character")
if CharSec then
	CharSec:AddButton({
		Name = "Reset Speed",
		Callback = function()
			BlueSix:SetFlag("WalkSpeed", 16)
			BlueSix:SetFlag("JumpPower", 50)
		end,
	})
end

-- 3) Hook/listen to any existing setting change outside the loadstring
BlueSix:OnFlagChanged("WalkSpeed", function(speed)
	print("[Hook] WalkSpeed changed to:", speed)
end)

-- 4) Customize theme / colors / icon / SFX externally
BlueSix:SetTheme({ Accent = Color3.fromRGB(78, 120, 255) })
-- BlueSix:RemoveOption("ESP_Tracer") -- remove an existing element if you want

--[[
-- Option B: Load ONLY the pure UI library (blank window, build everything yourself)
local UI = loadstring(game:HttpGet("https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix.lua"))()
local Win = UI:CreateWindow({ Title = "MyHub", Intro = true })
local Tab = Win:AddTab({ Name = "Main", Icon = "home" })
Tab:AddSection({ Name = "Controls", Side = "Left" }):AddButton("Click me", function() print("hi") end)
]]
