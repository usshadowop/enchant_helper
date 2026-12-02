--[[
	Enchant Helper  -  the core: namespace, saved settings, events, the slash command (loaded first; see the .toc)

	An auction house addon for World of Warcraft: Forever (not Classic). It works out what weapons and armor are worth
	disenchanted, from the auction house's live prices of the materials, and (from later versions) finds the ones listed
	for less, buys them at a key press and disenchants them. docs/PLAN.md has the plan, docs/CODE-OVERVIEW.md the map of
	the code, docs/WOW-ADDON-QUICKSTART.md what is known about the client.

	0.1.0: the disenchant table (Data.lua), which auction house you are at and its cut (House.lua), the materials' prices
	read live at the auction house (Prices.lua), an item's disenchant value (Value.lua) and a line on item tooltips
	(Tooltip.lua).

	The owner's rules, for every version: this is Forever, not Classic; never the whisper sound; live auction house data
	beats TradeSkillMaster's, which only fills a gap.
]]

local ADDON_NAME = ...
local EH = {}
_G.EnchantHelper = EH
EH.name = ADDON_NAME or "EnchantHelper"

local Core = {}
EH.Core = Core

-- saved settings and what they start as. A newer build fills in what an older one did not save; an older build
-- ignores what it does not know.
EH.DEFAULTS = {
	margin = 20,      -- % under the disenchant value (after the cut) an item is worth buying at (the owner's choice)
	warmup = 180,     -- seconds of live material readings before anything is bought (the owner's idea; buying is 0.3.0)
	guard = 20,       -- bait guard: a material reading more than this % under the median of the last 5 minutes is left out
	cutFaction = 5,   -- your faction's auction house takes this % of a sale
	cutNeutral = 15,  -- the neutral one (Booty Bay, Gadgetzan, Everlook) takes this %
	tooltip = true,   -- the lines on item tooltips
	prices = {},      -- material readings, per house (Prices.lua)
	warm = {},        -- the warm-up, per house (Prices.lua)
}

function Core.db() return EnchantHelperDB end

-- the version in the .toc, as the game reads it
function Core.version()
	local get = C_AddOns and C_AddOns.GetAddOnMetadata
	return get and get(EH.name, "Version") or "?"
end

-- chat ------------------------------------------------------------------------
local PREFIX = "|cff9d7bffEnchant Helper|r: "
function Core.Print(fmt, ...)
	local msg = select("#", ...) > 0 and fmt:format(...) or fmt
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end
local Print = Core.Print

-- money: copper as "1g 20s 5c" (whole copper; nil as "?")
function Core.money(c)
	if type(c) ~= "number" then return "?" end
	c = math.floor(c + 0.5)
	local neg = c < 0
	if neg then c = -c end
	local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "g" end
	if s > 0 then parts[#parts + 1] = s .. "s" end
	if cc > 0 or #parts == 0 then parts[#parts + 1] = cc .. "c" end
	return (neg and "-" or "") .. table.concat(parts, " ")
end

-- an age in seconds as "40 s", "12 min", "3 h", "2 days"
function Core.age(sec)
	if type(sec) ~= "number" then return "?" end
	if sec < 90 then return ("%d s"):format(math.max(0, math.floor(sec))) end
	if sec < 90 * 60 then return ("%d min"):format(math.floor(sec / 60 + 0.5)) end
	if sec < 36 * 3600 then return ("%d h"):format(math.floor(sec / 3600 + 0.5)) end
	return ("%d days"):format(math.floor(sec / 86400 + 0.5))
end

-- the game can hand out values an addon may pass on but not read (quick start, section 10)
function Core.IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) and true or false end

-- events ------------------------------------------------------------------------
-- Core.on(event, fn): fn(...) runs on the event; any file can add its own
local handlers = {}
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end)
function Core.on(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		ev:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end

Core.on("ADDON_LOADED", function(name)
	if name ~= EH.name then return end
	EnchantHelperDB = EnchantHelperDB or {}
	local db = EnchantHelperDB
	for k, v in pairs(EH.DEFAULTS) do
		if db[k] == nil then db[k] = type(v) == "table" and {} or v end
	end
	db.settingsVersion = db.settingsVersion or 1
	EH.loaded = true
	for _, fn in ipairs(EH.onLoad or {}) do fn(db) end
end)

-- files loaded after this one ask to be told when the saved settings are there
function Core.afterLoad(fn)
	EH.onLoad = EH.onLoad or {}
	table.insert(EH.onLoad, fn)
end

-- the slash command -------------------------------------------------------------
-- Core.command(word, fn, help): /eh <word> <rest> calls fn(rest); help is the line /eh prints for it
local commands, helpLines = {}, {}
function Core.command(word, fn, help)
	commands[word] = fn
	if help then helpLines[#helpLines + 1] = help end
end

local function Status()
	local db = Core.db()
	Print("version %s. %s. Margin %s%%.", Core.version(), EH.House and EH.House.text() or "?", tostring(db.margin))
	if EH.Prices then Print("  %s", EH.Prices.statusLine()) end
	for _, line in ipairs(helpLines) do Print("  %s", line) end
end

Core.command("version", function() Print("version %s", Core.version()) end)

Core.command("margin", function(rest)
	local db = Core.db()
	local n = tonumber((rest or ""):match("^%s*(%d+%.?%d*)%s*%%?%s*$"))
	if n and n >= 0 and n < 100 then
		db.margin = n
		Print("Margin: %s%%. An item is worth buying at %s%% of its disenchant value after the cut.", tostring(n), tostring(100 - n))
	else
		Print("Margin: %s%% (how far under the disenchant value an item is worth buying). /eh margin <0 to 99> changes it.", tostring(db.margin))
	end
end, "/eh margin <percent>: how far under the disenchant value to buy (20 to start with)")

Core.command("warmup", function(rest)
	local db = Core.db()
	local m, s = (rest or ""):match("^%s*(%d+):(%d%d)%s*$")
	local n = m and (tonumber(m) * 60 + tonumber(s)) or tonumber((rest or ""):match("^%s*(%d+)%s*$"))
	if n then db.warmup = n end
	Print("Warm-up: %d s of live material prices before anything is bought%s.", db.warmup, n and "" or " (/eh warmup <seconds> or <m:ss> changes it)")
end, "/eh warmup <seconds>: live readings needed before buying (180 to start with)")

Core.command("tooltip", function(rest)
	local db = Core.db()
	local w = (rest or ""):lower():match("^%s*(%S*)")
	if w == "on" then db.tooltip = true elseif w == "off" then db.tooltip = false end
	Print("Tooltip lines: %s.", db.tooltip and "on" or "off")
end, "/eh tooltip on|off: the disenchant lines on item tooltips")

SLASH_ENCHANTHELPER1 = "/eh"
SLASH_ENCHANTHELPER2 = "/enchanthelper"
SlashCmdList.ENCHANTHELPER = function(msg)
	if not EH.loaded then return end
	local word, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	local fn = commands[(word or ""):lower()]
	if fn then fn(rest) else Status() end
end
