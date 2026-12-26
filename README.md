# BlueSix UI Library

Borderless frosted-glass (acrylic blur) UI library for Roblox executors, with a monochrome 2D icon tab bar, hover spotlight feedback, Dynamic-Island status bar morph on close, embedded PNG icons, live theming, and config saving.

<p align="center">
  <img src="assets/preview.png" alt="BlueSix UI Preview" width="100%" />
</p>

## Folder Structure

| Path | Description |
| :--- | :--- |
| `dist/BlueSix_API.lua` | Extensible hub + Core API (comment-stripped, headings kept) for `loadstring` |
| `dist/BlueSix_Demo.lua` | Standalone demo script (library + all 11 tabs bundled) — paste straight into your executor to preview |
| `dist/BlueSix.lua` | Pure standalone UI library (`return Library`) with all PNG assets embedded |
| `src/BlueSixLib.lua` | Unbundled library source |
| `src/Example.lua` | Example / template script wiring all 10 tabs |
| `assets/svg/` | Editable 2D monochrome SVG icons (10 icons) |
| `assets/icons/` | Rendered 128×128 white transparent PNGs |
| `assets/logo.png` | Cropped 256×256 logo generated from `BlueSix icon.png` |
| `assets/shadow.png` | 512×512 white 9-slice soft window shadow |
| `assets/pill_shadow.png` | 256×256 white 9-slice pill halo for the Dynamic Island |
| `tools/build.py` | Asset renderer & bundler script |

## Quick Start (GitHub Loadstring)

```lua
-- Full BlueSix Hub + Core API (add tabs/features/hooks outside loadstring)
local BlueSix = loadstring(game:HttpGet("https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix_API.lua"))()

-- Or pure standalone UI library only
local UI = loadstring(game:HttpGet("https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix.lua"))()
```

### Extending Outside Loadstring

```lua
local BlueSix = loadstring(game:HttpGet("https://raw.githubusercontent.com/EQWTQWSd/BlueSix-Library/main/dist/BlueSix_API.lua"))()

-- Add a new tab & button
local Custom = BlueSix:AddTab({ Name = "Custom", Icon = "home", Description = "Added externally" })
Custom:AddSection({ Name = "Extra", Side = "Left" }):AddButton("Hello", function()
	BlueSix:Notify({ Title = "Hi", Content = "Added outside loadstring!" })
end)

-- Add a button to an existing section
local CharSec = BlueSix:GetSection("Movement", "Character")
if CharSec then
	CharSec:AddButton("Reset Speed", function() BlueSix:SetFlag("WalkSpeed", 16) end)
end

-- Hook existing flag changes
BlueSix:OnFlagChanged("WalkSpeed", function(v) print("WalkSpeed:", v) end)
```

## Quick Start (Local Library)

```lua
-- Load from executor workspace (or loadstring(game:HttpGet(...))())
local BlueSix = loadstring(readfile("BlueSix/BlueSix.lua"))()

local Window = BlueSix:CreateWindow({
	Title     = "BlueSix",
	Subtitle  = "Premium  •  v" .. BlueSix.Version,
	Status    = "Ready",
	ToggleKey = Enum.KeyCode.RightShift,
	Blur      = true,
	Size      = Vector2.new(720, 470),
	Theme     = "Midnight", -- Midnight | BlueSix | Amethyst | Frost
})

local Home = Window:AddTab({ Name = "Home", Icon = "home", Description = "Welcome back" })
local Main = Home:AddSection({ Name = "Main", Side = "Left" })

Main:AddToggle({
	Name = "Example Toggle",
	Description = "Toggle on or off",
	Default = false,
	Flag = "ExampleToggle",
	Callback = function(state)
		print("Toggle:", state)
	end,
})

Main:AddSlider({
	Name = "WalkSpeed",
	Min = 16,
	Max = 200,
	Default = 16,
	Increment = 1,
	Suffix = " sp",
	Flag = "WalkSpeed",
	Callback = function(val)
		print("Slider:", val)
	end,
})

Main:AddInput({
	Name = "Target Name",
	Placeholder = "Enter player name...",
	Default = "",
	Flag = "TargetName",
	Callback = function(text)
		print("Input:", text)
	end,
})

Main:AddButton({
	Name = "Run Action",
	Description = "Single click button",
	Callback = function()
		BlueSix:Notify({ Title = "BlueSix", Content = "Action triggered!", Duration = 3 })
	end,
})
```

## API Reference

### Library

| Method | Description |
| :--- | :--- |
| `BlueSix:CreateWindow(opts)` | Creates the main glass window (`Title`, `Subtitle`, `Status`, `Size`, `ToggleKey`, `Blur`, `Theme`, `Logo`, `MaxScale`) |
| `BlueSix:SetTheme(themeOrName)` | Switches theme preset (`"Midnight"`, `"BlueSix"`, `"Amethyst"`, `"Frost"`) or overrides individual color/transparency keys live |
| `BlueSix:RegisterTheme(name, tbl)` | Registers a custom theme inheriting defaults from `Midnight` |
| `BlueSix:SetBlur(boolean)` | Toggles acrylic `DepthOfField` + Glass blur (requires Roblox Graphics Quality 8+) |
| `BlueSix:AddIcon(name, source)` | Registers/overrides an icon (`number`, `rbxassetid://...`, URL, or executor workspace PNG path) |
| `BlueSix:GetFlag(flag)` | Returns the current value for `flag` |
| `BlueSix:SetFlag(flag, value, silent)` | Updates the control registered under `flag` |
| `BlueSix:Notify(optsOrString)` | Shows a Dynamic Island alert when hidden, or a glass toast when open (`Title`, `Content`, `Duration`, `Icon`) |
| `BlueSix:SaveConfig(name)` / `LoadConfig(name)` / `ListConfigs()` | Saves/loads flags (including `ColorPicker`, `Keybind`, `Dropdown` multi) to `BlueSix/configs/<name>.json` |
| `BlueSix:Unload()` | Disconnects all signals, destroys GUIs and acrylic parts |

### Window

- `Window:AddTab({ Name, Icon, Description, Columns })` — adds an icon tab on the top dock (`Columns` defaults to `2`; use `1` for full-width pages like logs).
- `Window:SelectTab(tabOrName)` — switches active tab with animated pill slider.
- `Window:SetTitle(title, subtitle)` — updates header & Dynamic Island title.
- `Window:SetStatus(text)` — updates the status label inside the Dynamic Island.
- `Window:Open()` / `Window:Close()` / `Window:Toggle()` / `Window:SetVisible(bool)` — morphs between the glass window and the Dynamic Island status bar.

### Elements (`Section:Add...`)

All elements accept `Name`, `Description`, `Flag`, and `Callback`, and return an object with `:SetVisible(bool)` and `:Destroy()`.

1. `AddButton({ Name, Description, Callback })` — `:SetText(t)`, `:Fire()`
2. `AddToggle({ Name, Description, Default, Flag, Callback })` — `:Set(v, silent)`, `:Get()`
3. `AddSlider({ Name, Description, Min, Max, Default, Increment, Suffix, Flag, Callback })` — `:Set(v, silent)`, `:Get()`
4. `AddInput({ Name, Description, Default, Placeholder, Numeric, MaxLength, Live, ClearOnFocus, Flag, Callback })` — `:Set(v, silent)`, `:Get()`
5. `AddDropdown({ Name, Description, Options, Default, Multi, MaxVisible, Flag, Callback })` — `:Refresh(options, keep)`, `:Select(v)`, `:Set(v, silent)`, `:Get()`, `:SetOpen(bool)`
6. `AddColorPicker({ Name, Description, Default, Flag, Callback })` — `:Set(color3OrHex, silent)`, `:Get()`, `:SetOpen(bool)`
7. `AddKeybind({ Name, Description, Default, Flag, Callback, OnPress })` — `:Set(key, silent)`, `:Get()`
8. `AddLabel({ Text, TextSize, Color })` — `:Set(text)`
9. `AddParagraph({ Title, Content })` — `:SetTitle(v)`, `:SetContent(v)`, `:Set(title, content)`
10. `AddConsole({ Height, MaxLines, AutoScroll })` — `:Log(text, "info"|"success"|"warn"|"error")`, `:Clear()`

### Built-in Icons

`profile`, `home`, `aim`, `vision`, `movement`, `music`, `playerlist`, `logs`, `serverlogs`, `settings`, `logo`

## Rebuilding Assets & Bundles

To customize an icon, edit its SVG inside `assets/svg/` (or replace `BlueSix icon.png`). Then run:

```bash
python tools/build.py
```

Requires `pillow` and `resvg-py`:

```bash
pip install pillow resvg-py
```
