--[[
	Disenchant Flips  -  the options panel: Options > AddOns > Disenchant Flips (loaded after Tooltip.lua; see the .toc)

	The game's own settings list, as Forever's client builds it (Blizzard_Settings_Shared in the forever branch of
	Gethe/wow-ui-source, 1.60.1; its Blizzard_ImplementationReadme.lua shows the calls): Settings.RegisterVerticalLayoutCategory,
	one Settings.RegisterProxySetting per setting, a slider (Settings.CreateSlider) for a number and a tick box
	(Settings.CreateCheckbox) for on / off, a section header over each group, and a button that opens the window. The
	panel's Defaults button puts every setting back as DF.DEFAULTS has it.

	The settings are Core.SETTINGS (DisenchantFlips.lua). Each is a proxy: the panel reads and writes it through Core.get
	and Core.set, so the panel, the window and the commands always agree; a change made by a command shows on the panel
	at once (NotifyUpdate).

	Not checked in the game yet: all of it (the calls are the ones the client's own readme gives).
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print

local O = {}
DF.Options = O

O.NAME = "Disenchant Flips"
local VAR = "DISENCHANTFLIPS_" -- the settings system's variable names: DISENCHANTFLIPS_MARGIN, ...

-- a slider's value as the panel shows it at its right: "20%", "1 min"
local function Formatter(s)
	return function(v) return Core.settingText(s.key, v) end
end

-- a slider gives in-between values while it is dragged: the nearest step
local function Snap(s, v)
	v = tonumber(v) or s.default
	v = s.min + math.floor((v - s.min) / s.step + 0.5) * s.step
	return math.max(s.min, math.min(s.max, v))
end
O.snap = Snap

function O.register()
	if O.category then return end
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting and Settings.RegisterAddOnCategory) then return end
	local category, layout = Settings.RegisterVerticalLayoutCategory(O.NAME)
	if not layout and SettingsPanel and SettingsPanel.GetLayout then layout = SettingsPanel:GetLayout(category) end
	O.category, O.settings = category, {}
	local function Header(text)
		if layout and layout.AddInitializer and CreateSettingsListSectionHeaderInitializer then
			layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
		end
	end
	local section
	for _, s in ipairs(Core.SETTINGS) do
		if s.section ~= section then
			section = s.section
			Header(section)
		end
		local function get()
			local v = Core.get(s.key)
			if s.kind == "boolean" then return v and true or false end
			return tonumber(v) or s.default
		end
		local function set(v)
			if s.kind == "number" then v = Snap(s, v) end
			Core.set(s.key, v, "options")
		end
		local setting = Settings.RegisterProxySetting(category, VAR .. s.key:upper(),
			s.kind == "boolean" and Settings.VarType.Boolean or Settings.VarType.Number, s.name, s.default, get, set)
		O.settings[s.key] = setting
		if s.kind == "boolean" then
			Settings.CreateCheckbox(category, setting, s.tip)
		else
			local options = Settings.CreateSliderOptions(s.min, s.max, s.step)
			if options.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
				options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, Formatter(s))
			end
			Settings.CreateSlider(category, setting, options, s.tip)
		end
	end
	if layout and layout.AddInitializer and CreateSettingsButtonInitializer then
		Header("Window")
		layout:AddInitializer(CreateSettingsButtonInitializer("Disenchant Flips window", "Open the window",
			function() if DF.Window then DF.Window.show() end end,
			"Every feature on a button: item values, material prices, the item ID check, which auction house counts. /df opens it too.", true))
	end
	Settings.RegisterAddOnCategory(category)
end

-- open the game's options at this panel (the window's Options button, a right-click on the minimap button, /df options)
function O.open()
	if not O.category then O.register() end
	local c = O.category
	if c and Settings and Settings.OpenToCategory then
		local id = (c.GetID and c:GetID()) or c.ID
		if pcall(Settings.OpenToCategory, id) then return true end
	end
	Print("The options are in the game's Options, under AddOns > Disenchant Flips.")
	return false
end

-- a change made elsewhere (a command, the window): the panel shows it at once
Core.onSet(function(key, _, from)
	local setting = from ~= "options" and O.settings and O.settings[key]
	if setting and setting.NotifyUpdate then pcall(setting.NotifyUpdate, setting) end
end)

Core.afterLoad(function() O.register() end)

Core.command("options", function() O.open() end, "/df options: the options (also in the game's Options > AddOns > Disenchant Flips)")
