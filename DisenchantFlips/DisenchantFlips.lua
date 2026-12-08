--[[
	Disenchant Flips  -  the core: namespace, saved settings, events, the slash command (loaded first; see the .toc)

	An auction house addon for World of Warcraft: Forever (not Classic). It works out what weapons and armor are worth
	disenchanted, from the auction house's live prices of the materials, finds the ones listed for less, buys them at
	a key press, and (from a later version) disenchants them. docs/PLAN.md has the plan, docs/CODE-OVERVIEW.md the map of
	the code, docs/WOW-ADDON-QUICKSTART.md what is known about the client.

	0.1.0: the disenchant table (Data.lua), which auction house you are at and its cut (House.lua), the materials' prices
	read live at the auction house (Prices.lua), an item's disenchant value (Value.lua) and a line on item tooltips
	(Tooltip.lua).
	0.2.0: the window with every feature on a button (Window.lua), the options panel under Options > AddOns
	(Options.lua), the minimap button (Minimap.lua); the price average over 1 minute (the owner's choice).
	0.3.0: renamed from Enchant Helper (the owner's choice): the folder, the global table, the saved settings
	(DisenchantFlipsDB: the game keeps them in a file named after the folder, so the old ones do not carry over), the
	commands (/df; /eh still works). A copy of the old addon left installed is named in chat.
	0.4.0: the scanner (Scan.lua) and the Deals list in the window: every level band browsed for weapons and armor
	listed under what they are worth, each hit's auctions read. One auction house request at a time, through Gate.lua,
	which also keeps the trace (/df trace). Nothing is bought yet.
	0.5.0: press to buy (Buy.lua, Bindings.xml): a bound key, the window's Buy button, a click on a deal's row, or the
	mouse wheel buys one deal a press, after the warm-up and within the limits (one item, a session, least profit).
	0.6.0 (the owner's asks): a warning before buying an item TradeSkillMaster has no disenchant value for (or one far
	under ours); greens that cannot be disenchanted left out (Data.NO_DE_ITEMS); the Ignore list and its menu
	(Ignore.lua); a setting for how often the materials are read (matsEvery).
	0.7.0 (the owner's asks): a right-click menu on the deals and on the Ignore list (Menu.lua), a Remove button and an
	"ignored only" view in the Ignore list, the value math in the window's tooltips (Value.breakdown), and average
	scans: the materials read for `average` seconds, a new scan every `matsEvery` (Prices.lua).

	The owner's rules, for every version: this is Forever, not Classic; never the whisper sound; live auction house data
	beats TradeSkillMaster's, which only fills a gap.
]]

local ADDON_NAME = ...
local DF = {}
_G.DisenchantFlips = DF
DF.name = ADDON_NAME or "DisenchantFlips"

local Core = {}
DF.Core = Core

-- saved settings and what they start as. A newer build fills in what an older one did not save; an older build
-- ignores what it does not know.
DF.DEFAULTS = {
	margin = 20,      -- % under the disenchant value (after the cut) an item is worth buying at (the owner's choice)
	warmup = 180,     -- seconds of live material readings before anything is bought (the owner's idea)
	average = 60,     -- seconds: how long an average scan lasts; the live price is the average of its readings (0.2.0, 0.7.0)
	guard = 20,       -- bait guard: a material reading more than this % under the median of those readings is left out
	cutFaction = 5,   -- your faction's auction house takes this % of a sale
	cutNeutral = 15,  -- the neutral one (Booty Bay, Gadgetzan, Everlook) takes this %
	tooltip = true,   -- the lines on item tooltips
	scan = true,      -- look through the auction house for deals while it is open (Scan.lua, 0.4.0)
	trace = false,    -- write down every auction house request and answer (Gate.lua, 0.4.0)
	buy = true,       -- a press (the bound key, the Buy button, a wheel tick) buys the best deal (Buy.lua, 0.5.0)
	wheel = false,    -- every tick of the mouse wheel is a press while the auction house is open (off, as in Item Sniper)
	capItem = 20,     -- gold: the most a press spends on one item (0: no limit)
	capSession = 200, -- gold: the most spent in one session (0.9.0: Session.lua; until then login to logout) (0: no limit)
	minProfit = 0,    -- silver: a deal that makes less than this is listed, not bought
	buyTSM = false,   -- buy deals whose worth leans on TradeSkillMaster too (off: the owner's rule, live data beats TSM's)
	warnNoTSM = true, -- ask before buying an item TradeSkillMaster has no disenchant value for (the owner's ask, 0.6.0)
	warnOverTSM = 200, -- %: ask before buying an item whose disenchant value here is this far over TSM's (0: never; 0.6.0)
	matsEvery = 15,   -- seconds from the start of one average scan of the materials to the next (0.6.0; scans since 0.7.0)
	ignore = {},      -- the Ignore list (Ignore.lua, 0.6.0): [itemID] = { name, link, t }
	bought = {},      -- what was bought (Buy.lua): { t, itemID, link, paid, worth, best, house, session, de, mats, ... }, the last 1000
	sessions = {},    -- the numbered sessions (Session.lua, 0.9.0); sessionOpen: the open one's number
	sales = {},       -- material sales counted to sessions (Session.lua, 0.9.0)
	pending = {},     -- sold auctions of materials whose gold is on its way, read from the Auctions tab (Session.lua, 0.10.0)
	detable = {},     -- what each item gave disenchanted (Disenchant.lua, 0.9.0): [itemID] = { n, mats = { [matID] = { n, c } }, ... }
	ownRates = 0,     -- disenchants of an item after which its own results replace the guide table (0: never; 0.9.0)
	minimap = { show = true, angle = 225 }, -- the minimap button (Minimap.lua): shown?, where on the edge (degrees, 0 = east)
	window = {},      -- where the window was left (Window.lua): point, relative point, x, y
	prices = {},      -- material readings, per house (Prices.lua)
	warm = {},        -- the warm-up, per house (Prices.lua)
}

function Core.db() return DisenchantFlipsDB end

-- the version in the .toc, as the game reads it
function Core.version()
	local get = C_AddOns and C_AddOns.GetAddOnMetadata
	return get and get(DF.name, "Version") or "?"
end

-- chat ------------------------------------------------------------------------
local PREFIX = "|cff9d7bffDisenchant Flips|r: "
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

-- a length of time in seconds as "45 s", "1 min", "1 min 30 s", "5 min"
function Core.duration(sec)
	sec = math.floor((tonumber(sec) or 0) + 0.5)
	if sec < 60 then return sec .. " s" end
	local m, s = math.floor(sec / 60), sec % 60
	return s == 0 and (m .. " min") or ("%d min %d s"):format(m, s)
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
	if name ~= DF.name then return end
	DisenchantFlipsDB = DisenchantFlipsDB or {}
	local db = DisenchantFlipsDB
	for k, v in pairs(DF.DEFAULTS) do
		if type(v) == "table" then
			if type(db[k]) ~= "table" then db[k] = {} end
			for k2, v2 in pairs(v) do if db[k][k2] == nil then db[k][k2] = v2 end end
		elseif db[k] == nil then
			db[k] = v
		end
	end
	db.settingsVersion = db.settingsVersion or 1
	DF.loaded = true
	for _, fn in ipairs(DF.onLoad or {}) do fn(db) end
end)

-- files loaded after this one ask to be told when the saved settings are there
function Core.afterLoad(fn)
	DF.onLoad = DF.onLoad or {}
	table.insert(DF.onLoad, fn)
end

-- the settings ------------------------------------------------------------------------
-- What the options panel (Options.lua), the window and the commands change, in the panel's order. A number has a
-- range (what the panel's slider and a command accept), a unit and a step (the slider's). `get`/`set` for a setting
-- kept somewhere other than db[key].
Core.SETTINGS = {
	{ key = "margin", section = "Buying", name = "Margin", unit = "%", min = 0, max = 95, step = 1,
		tip = "How far under an item's disenchant value (after the auction house's cut) it is worth buying at. 20% to start with." },
	{ key = "warmup", section = "Buying", name = "Warm-up", unit = "s", min = 0, max = 1800, step = 30,
		tip = "How long the auction house's material prices must have been read, with no break of more than 5 minutes, before anything is bought. Deals found before that are listed, greyed out. 3 minutes to start with." },
	{ key = "scan", section = "Buying", name = "Scan for deals", kind = "boolean",
		tip = "While the auction house is open, look through its weapons and armor, level band by level band, for ones listed under what they are worth disenchanted (or at a vendor). About one request a second. The deals show in the window (/df)." },
	{ key = "buy", section = "Buying", name = "Buy at a press", kind = "boolean",
		tip = "A press buys the deal with the most profit: the key bound under Esc > Options > Keybindings > AddOns (or /df key F8), the Buy button in the window, or a click on a deal's row (that one). The game lets no addon buy without a press. Off: presses do nothing." },
	{ key = "wheel", section = "Buying", name = "Mouse wheel buys", kind = "boolean",
		tip = "While the auction house is open, every tick of the mouse wheel is a press (and the wheel does not zoom the camera). Lists and chat still scroll. Off to start with." },
	{ key = "capItem", section = "Buying", name = "Most for one item", unit = "g", money = 10000, zero = "no limit", min = 0, max = 1000, step = 1,
		tip = "A deal that costs more than this many gold is listed, not bought. 0: no limit. 20 gold to start with: a guard against a wrong value. Raise it if your deals cost more." },
	{ key = "capSession", section = "Buying", name = "Most per session", unit = "g", money = 10000, zero = "no limit", min = 0, max = 10000, step = 10,
		tip = "The most one session spends. A session ends by itself when less than 5% of this is left (tapped out), or when you press End session; nothing is bought until you start the next (the Buy button reads Start session). Sessions carry on across logins. 0: no limit. 200 gold to start with." },
	{ key = "minProfit", section = "Buying", name = "Least profit", unit = "silver", money = 100, min = 0, max = 1000, step = 1,
		tip = "In silver. A deal that makes less than this is listed, not bought. 0 to start with: anything worth more than it costs (a deal the vendor pays more for can make as little as 1 copper)." },
	{ key = "buyTSM", section = "Buying", name = "Buy on TradeSkillMaster values", kind = "boolean",
		tip = "A deal whose worth leans on TradeSkillMaster (purples, blues under item level 20, a material the auction house has never listed) is marked (TSM) and listed, not bought. Tick this to buy those too. TSM's figures are older than the auction house's own." },
	{ key = "warnNoTSM", section = "Buying", name = "Warn: no TSM disenchant value", kind = "boolean",
		tip = "Before buying an item TradeSkillMaster has no disenchant value for at all, ask first: some greens cannot be disenchanted. The question offers Buy anyway, Don't buy, and Ignore item. Needs TradeSkillMaster; without it nothing is asked." },
	{ key = "warnOverTSM", section = "Buying", name = "Warn: over TSM's value by", unit = "%", zero = "never", min = 0, max = 1000, step = 25,
		tip = "Before buying an item whose disenchant value here (before the cut) is more than this far over TradeSkillMaster's own disenchant value, ask first: a gap that wide often means a wrong price or a wrong table row. 200% (three times TSM's) to start with; 0: never ask." },
	{ key = "ownRates", section = "Disenchanting", name = "Use my drop rates after", unit = " disenchants", zero = "never", min = 0, max = 500, step = 5,
		tip = "Every disenchant you make with the Sessions & disenchant window (/df de) is written down: what each item gave. Once an item has this many, what yours gave replaces the guide table in its value. Until then your results show beside the table, in the value's breakdown and in /df detable. 0 to start with: never." },
	{ key = "matsEvery", section = "Material prices", name = "New average scan every", unit = "s", min = 15, max = 900, step = 15,
		tip = "How often a new average scan of the dusts, essences and shards starts, start to start (see Average scan length). The first starts when the auction house opens. Up to the scan's length and 15 s, the scans run into each other: a reading every 15 s and a running average. Longer, and the materials are not read between scans, which leaves those requests to the deal scan; the price then holds until the next scan ends. 15 seconds to start with (always scanning)." },
	{ key = "average", section = "Material prices", name = "Average scan length", unit = "s", min = 15, max = 600, step = 15,
		tip = "How long one average scan reads the materials, a reading every 15 s. A material's live price is the average of those readings (one cheap listing left out by the bait guard). With scans running into each other, it is the average of the readings this recent. When none counts, the last price read counts, with its age. 1 minute to start with." },
	{ key = "guard", section = "Material prices", name = "Bait guard", unit = "%", min = 0, max = 90, step = 5,
		tip = "A reading more than this far under the middle of the others is left out of the average, so one cheap listing cannot pull a price down. 20% to start with." },
	{ key = "cutFaction", section = "Auction house cut", name = "Your faction's auction house", unit = "%", min = 0, max = 50, step = 1,
		tip = "What your faction's auction house keeps of a sale. Material prices are counted after it. 5% to start with." },
	{ key = "cutNeutral", section = "Auction house cut", name = "Neutral auction house", unit = "%", min = 0, max = 50, step = 1,
		tip = "What the neutral auction house (Booty Bay, Gadgetzan, Everlook) keeps of a sale. 15% to start with." },
	{ key = "tooltip", section = "Display", name = "Tooltip lines", kind = "boolean",
		tip = "The disenchant value and the price to buy at, on the tooltips of weapons and armor. Hold Shift to see each material." },
	{ key = "minimap", section = "Display", name = "Minimap button", kind = "boolean",
		get = function(db) return db.minimap.show and true or false end,
		set = function(db, v) db.minimap.show = v end,
		tip = "The Disenchant Flips button on the edge of the minimap. Left-click: the window. Right-click: these options. Drag it to move it." },
	{ key = "trace", section = "Finding faults", name = "Trace", kind = "boolean",
		tip = "Write down every auction house request, answer, deal and press, to show what the game really does. Kept in the saved settings file (DisenchantFlipsTrace) at /reload or logout; /df trace show prints the last lines. Off unless you are asked for it." },
}
local byKey = {}
for _, s in ipairs(Core.SETTINGS) do
	s.kind = s.kind or "number"
	local d = DF.DEFAULTS[s.key]
	s.default = type(d) == "table" and d.show or d
	byKey[s.key] = s
end
function Core.setting(key) return byKey[key] end

function Core.get(key)
	local s, db = byKey[key], Core.db()
	if s and s.get then return s.get(db) end
	return db[key]
end

-- a setting's value as text: "20%", "1 min", "on"
function Core.settingText(key, value)
	local s = byKey[key]
	if value == nil then value = Core.get(key) end
	if s.kind == "boolean" then return value and "on" or "off" end
	if s.money then
		-- an amount of money (kept in gold or silver): "20g", "1g 50s"; `zero` when 0 means no limit
		if s.zero and (tonumber(value) or 0) <= 0 then return s.zero end
		return Core.money((tonumber(value) or 0) * s.money)
	end
	if s.zero and (tonumber(value) or 0) <= 0 then return s.zero end
	if s.unit == "s" then return Core.duration(value) end
	return tostring(value) .. (s.unit or "")
end

-- told of every change: fn(key, value, from) (from: "options" when the options panel made it)
local listeners = {}
function Core.onSet(fn) listeners[#listeners + 1] = fn end

-- change a setting: true, or false and why not (a number outside its range)
function Core.set(key, value, from)
	local s, db = byKey[key], Core.db()
	if not s then return false, "no such setting" end
	if s.kind == "boolean" then
		value = value and true or false
	else
		value = tonumber(value)
		if not value or value < s.min or value > s.max then
			return false, ("%s: %s to %s."):format(s.name, Core.settingText(key, s.min), Core.settingText(key, s.max))
		end
	end
	if s.set then s.set(db, value) else db[key] = value end
	for _, fn in ipairs(listeners) do fn(key, value, from) end
	return true
end

-- the slash command -------------------------------------------------------------
-- Core.command(word, fn, help): /df <word> <rest> calls fn(rest); help is the line /df help prints for it
local commands, helpLines = {}, {}
function Core.command(word, fn, help)
	commands[word] = fn
	if help then helpLines[#helpLines + 1] = help end
end

-- run a command as if typed (the window's buttons): Core.run("prices"), Core.run("value", link)
function Core.run(word, rest)
	local fn = commands[word]
	if fn then fn(rest or "") end
end

-- the state of things and every command, in chat (/df help; the window's "Status and commands")
function Core.status()
	local db = Core.db()
	Print("version %s. %s. Margin %s%%.", Core.version(), DF.House and DF.House.text() or "?", tostring(db.margin))
	if DF.Prices then Print("  %s", DF.Prices.statusLine()) end
	for _, line in ipairs(helpLines) do Print("  %s", line) end
end
local Status = Core.status

Core.command("help", function() Status() end, "/df: the Disenchant Flips window, open or closed. /df help: this list")
Core.command("version", function() Print("version %s", Core.version()) end)

-- seconds, or minutes and seconds (2:30)
local function Seconds(rest)
	local m, s = (rest or ""):match("^%s*(%d+):(%d%d)%s*$")
	if m then return tonumber(m) * 60 + tonumber(s) end
	return tonumber((rest or ""):match("^%s*(%d+)%s*$"))
end

Core.command("margin", function(rest)
	local db = Core.db()
	local n = tonumber((rest or ""):match("^%s*(%d+%.?%d*)%s*%%?%s*$"))
	local ok, why = false, nil
	if n then ok, why = Core.set("margin", n) end
	if ok then
		Print("Margin: %s%%. An item is worth buying at %s%% of its disenchant value after the cut.", tostring(n), tostring(100 - n))
	else
		Print("Margin: %s%% (how far under the disenchant value an item is worth buying). /df margin <0 to 95> changes it.", tostring(db.margin))
	end
end, "/df margin <percent>: how far under the disenchant value to buy (20 to start with)")

Core.command("warmup", function(rest)
	local n = Seconds(rest)
	local ok, why = false, nil
	if n then ok, why = Core.set("warmup", n) end
	if why then Print(why) end
	Print("Warm-up: %s of live material prices before anything is bought%s.", Core.duration(Core.db().warmup), ok and "" or " (/df warmup <seconds> or <m:ss> changes it)")
end, "/df warmup <seconds>: live readings needed before buying (180 to start with)")

Core.command("average", function(rest)
	local n = Seconds(rest)
	local ok, why = false, nil
	if n then ok, why = Core.set("average", n) end
	if why then Print(why) end
	Print("Average scan length: %s. Live price: %s%s.", Core.duration(Core.db().average), DF.Prices.liveText(), ok and "" or " (/df average <seconds> or <m:ss> changes it)")
end, "/df average <seconds>: how long an average scan of the materials lasts (60 to start with)")

Core.command("matscan", function(rest)
	local n = Seconds(rest)
	if not n then
		local m = tonumber((rest or ""):match("^%s*(%d+%.?%d*)%s*m%a*%s*$"))
		if m then n = math.floor(m * 60 + 0.5) end
	end
	local ok, why = false, nil
	if n then ok, why = Core.set("matsEvery", n) end
	if why then Print(why) end
	Print("A new average scan every %s. Live price: %s%s.", Core.duration(Core.db().matsEvery), DF.Prices.liveText(), ok and "" or " (/df matscan <seconds>, <m:ss> or <minutes>m changes it: 15 s to 15 min)")
end, "/df matscan <seconds>: how often a new average scan of the materials starts (15 to start with: always scanning; 5m for every 5 minutes)")

Core.command("tooltip", function(rest)
	local w = (rest or ""):lower():match("^%s*(%S*)")
	if w == "on" then Core.set("tooltip", true) elseif w == "off" then Core.set("tooltip", false) end
	Print("Tooltip lines: %s.", Core.db().tooltip and "on" or "off")
end, "/df tooltip on|off: the disenchant lines on item tooltips")

SLASH_DISENCHANTFLIPS1 = "/df"
SLASH_DISENCHANTFLIPS2 = "/disenchantflips"
SLASH_DISENCHANTFLIPS3 = "/eh" -- (its command when it was Enchant Helper, 0.1.0 and 0.2.0)
SlashCmdList.DISENCHANTFLIPS = function(msg)
	if not DF.loaded then return end
	local word, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	word = (word or ""):lower()
	local fn = commands[word]
	if fn then fn(rest)
	elseif word == "" and DF.Window then DF.Window.toggle()
	else Status() end
end

-- the addon was Enchant Helper until 0.3.0: a copy of it still installed would read the auction house and add tooltip
-- lines as well (after every addon has loaded, so its name is known either way)
Core.on("PLAYER_LOGIN", function()
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
	if loaded and loaded("EnchantHelper") then
		Print("|cffff4040the old Enchant Helper is installed too.|r It is this addon under its old name: delete its folder, Interface\\AddOns\\EnchantHelper, and /reload.")
	end
end)
