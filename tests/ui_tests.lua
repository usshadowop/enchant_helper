-- The window (Window.lua), the options panel under Options > AddOns (Options.lua), the minimap button (Minimap.lua), and
-- the settings they share (Core.SETTINGS, Core.set) with the commands.
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local Core, P, H, O, Win, MM = DF.Core, DF.Prices, DF.House, DF.Options, DF.Window, DF.Minimap
local db = DisenchantFlipsDB

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function chatHas(text) for _, l in ipairs(W.chat) do if strip(l):find(text, 1, true) then return true end end return false end
local function count(list, text) local n = 0; for _, l in ipairs(list) do if strip(l):find(text, 1, true) then n = n + 1 end end return n end

local BRACERS, STAFF, WHITE = 50001, 50003, 50007 -- (value_tests.lua's items)
W.zone, W.subzone = "Orgrimmar", ""
H.reset()
db.prices, db.warm = { faction = {} }, {}
P.note(10940, 144, 100, "faction"); P.note(10939, 504, 10, "faction"); P.note(10978, 454, 10, "faction")
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end

print("== the settings: what the options panel, the window and the commands share")
check(#Core.SETTINGS == 20, "twenty settings: margin, warm-up, scan, buy at a press, mouse wheel, most for one item, most per session, least profit, TSM values, the two warnings (0.6.0), own drop rates (0.9.0), how often the materials are read (0.6.0), price average, bait guard, two cuts, tooltip lines, minimap button, trace")
check(Core.setting("average").default == 60 and db.average == 60, "the price average starts at a minute (the owner's choice)")
check(Core.settingText("average") == "1 min" and Core.settingText("margin") == "20%" and Core.settingText("tooltip") == "on",
	"a setting as text: 1 min, 20%, on")
local ok, why = Core.set("margin", 99)
check(not ok and why == "Margin: 0% to 95%." and db.margin == 20, "a number outside its range is refused, and says the range")
check(Core.duration(45) == "45 s" and Core.duration(90) == "1 min 30 s" and Core.duration(600) == "10 min", "lengths of time: 45 s, 1 min 30 s, 10 min")

print("== the commands")
W.chat = {}
W.slash("average 90")
check(db.average == 90 and lastChat("Average scan length: 1 min 30 s. Live price: the average of the last 1 min 30 s", true) ~= nil, "/df average 90: the live price reaches 90 s back")
W.slash("average 1:00")
check(db.average == 60, "/df average 1:00: a minute")
W.chat = {}
W.slash("average 5")
check(db.average == 60 and lastChat("Average scan length: 15 s to 10 min.", true) ~= nil, "/df average 5: under its range, refused")
W.slash("warmup 2:30")
check(db.warmup == 150, "/df warmup 2:30: 150 s")
W.slash("warmup 99999")
check(db.warmup == 150, "/df warmup past half an hour: refused")
W.slash("warmup 180")

print("== the options panel: Options > AddOns > Disenchant Flips")
local cat = O.category
check(cat ~= nil and cat.name == "Disenchant Flips", "a category named Disenchant Flips")
local inAddOns = false
for _, c in ipairs(W.settings.addOn) do if c == cat then inAddOns = true end end
check(inAddOns and #W.settings.categories == 1, "registered once, under AddOns")
local kinds, headers, order = {}, {}, {}
for _, i in ipairs(cat.layout.initializers) do
	kinds[i.kind] = (kinds[i.kind] or 0) + 1
	if i.kind == "header" then headers[#headers + 1] = i.name end
	if i.setting then order[#order + 1] = i.setting.variable end
end
check(kinds.slider == 12 and kinds.checkbox == 8 and kinds.button == 1, "twelve sliders, eight tick boxes, one button")
check(table.concat(headers, ", ") == "Buying, Disenchanting, Material prices, Auction house cut, Display, Finding faults, Window", "in sections: " .. table.concat(headers, ", "))
check(order[1] == "DISENCHANTFLIPS_MARGIN" and order[3] == "DISENCHANTFLIPS_SCAN" and order[4] == "DISENCHANTFLIPS_BUY" and order[5] == "DISENCHANTFLIPS_WHEEL"
	and order[6] == "DISENCHANTFLIPS_CAPITEM" and order[7] == "DISENCHANTFLIPS_CAPSESSION" and order[8] == "DISENCHANTFLIPS_MINPROFIT" and order[9] == "DISENCHANTFLIPS_BUYTSM"
	and order[10] == "DISENCHANTFLIPS_WARNNOTSM" and order[11] == "DISENCHANTFLIPS_WARNOVERTSM" and order[12] == "DISENCHANTFLIPS_OWNRATES" and order[13] == "DISENCHANTFLIPS_MATSEVERY"
	and order[14] == "DISENCHANTFLIPS_AVERAGE" and order[19] == "DISENCHANTFLIPS_MINIMAP" and order[20] == "DISENCHANTFLIPS_TRACE", "each under its own variable name, in order")
local all = true
for _, s in ipairs(Core.SETTINGS) do
	local st = W.settings.byVar["DISENCHANTFLIPS_" .. s.key:upper()]
	if not st or st.default ~= s.default or st:GetValue() ~= Core.get(s.key) or not st.name then all = false end
end
check(all, "every setting: its default as DF.DEFAULTS has it, its value read from the saved settings")
local margin, average, tip, mini = W.settings.byVar.DISENCHANTFLIPS_MARGIN, W.settings.byVar.DISENCHANTFLIPS_AVERAGE, W.settings.byVar.DISENCHANTFLIPS_TOOLTIP, W.settings.byVar.DISENCHANTFLIPS_MINIMAP
local avgSlider
for _, i in ipairs(cat.layout.initializers) do if i.setting == average then avgSlider = i end end
local fmt = avgSlider.options.formatters and avgSlider.options.formatters[MinimalSliderWithSteppersMixin.Label.Right]
check(avgSlider.options.minValue == 15 and avgSlider.options.maxValue == 600 and avgSlider.options.steps == 39 and fmt and fmt(60) == "1 min",
	"the price average's slider: 15 s to 10 min in steps of 15 s, its value shown as \"1 min\"")
check(avgSlider.tooltip and avgSlider.tooltip:find("average of those readings", 1, true) ~= nil, "every control has a tooltip")
local notified = margin.notified
margin:SetValue(25)
check(db.margin == 25, "moving the margin slider to 25: the margin is 25%")
average:SetValue(37.4)
check(db.average == 30, "a slider's in-between value goes to the nearest step (37.4 s: 30 s)")
tip:SetValue(false)
check(db.tooltip == false and #W.showItemTooltip(BRACERS) == 0, "untick Tooltip lines: no lines on tooltips")
tip:SetValue(true)
check(#W.showItemTooltip(BRACERS) == 2, "tick it: the lines are back")
check(margin.notified == notified, "a change made on the panel is not sent back to it")
W.slash("margin 30")
check(margin.notified == notified + 1 and margin:GetValue() == 30, "a change made by a command shows on the panel at once")
W.settingsDefaults(cat)
check(db.margin == 20 and db.average == 60 and db.tooltip == true and db.minimap.show == true and db.cutNeutral == 15,
	"the panel's Defaults button: every setting back as it started")
local opened = #W.settings.opened
W.slash("options")
check(#W.settings.opened == opened + 1 and W.settings.opened[#W.settings.opened] == cat:GetID(), "/df options opens the game's options at this panel")

print("== the window: /df opens and closes it")
local f = DisenchantFlipsFrame
check(f ~= nil and not f:IsShown(), "a window, shut to start with")
local esc = false
for _, n in ipairs(UISpecialFrames) do if n == "DisenchantFlipsFrame" then esc = true end end
check(esc, "Escape closes it")
W.slash("")
check(f:IsShown(), "/df opens it")
W.slash("")
check(not f:IsShown(), "/df again closes it")
local button
for _, i in ipairs(cat.layout.initializers) do if i.kind == "button" then button = i end end
button.click()
check(f:IsShown(), "the options panel's \"Open the window\" button opens it")

print("== the window: the state of things")
local st = strip(Win.status:GetText())
check(st:find("Horde AH (5% cut). Margin 20%.", 1, true) ~= nil, "the auction house, its cut and the margin")
check(st:find("Materials: 3 live, 0 older, 0 from TSM, 21 with no price.", 1, true) ~= nil, "how many materials have a live price")
check(st:find("Live price: average of the last 1 min. Warm-up: 3:00 left.", 1, true) ~= nil, "the price average and the warm-up")
check(st:find("Prices are read while the auction house is open.", 1, true) ~= nil, "the auction house is shut: says prices are read while it is open")
W.fire("AUCTION_HOUSE_SHOW")
W.run(1.1)
check(strip(Win.status:GetText()):find("The auction house is open", 1, true) ~= nil, "open: says so")
W.fire("AUCTION_HOUSE_CLOSED")
db.margin = 22 -- (changed under it, not through Core.set)
W.run(1.1)
check(strip(Win.status:GetText()):find("Margin 22%.", 1, true) ~= nil, "read again every second")
db.margin = 20
db.prices, db.warm = { faction = {} }, {}
P.note(10940, 144, 100, "faction"); P.note(10939, 504, 10, "faction"); P.note(10978, 454, 10, "faction")
P.note(10998, 700, 5, "faction") -- (Lesser Astral Essence, for the staff's row, as in value_tests.lua)

print("== the window: an item's value")
local slot = Win.slot
check(Win.valueLabel:GetText() == Win.HINT, "an empty slot says what it is for")
W.cursor = { kind = "item", id = BRACERS, link = W.link(BRACERS) }
W.click(slot)
check(W.cursor == nil and Win.item == W.link(BRACERS), "a click with an item on the cursor puts it in the slot (and the item back in its bag)")
local vt = strip(Win.valueLabel:GetText())
check(vt:find("Disenchant: 4s 22c after the 5% cut (live prices).", 1, true) ~= nil and vt:find("Buy at or under 3s 37c (20% margin).", 1, true) ~= nil,
	"it says what the item is worth after the cut, and what to buy it at")
W.chat = {}
W.click(slot)
check(chatHas("disenchant 4s 44c, 4s 22c after the 5% cut") and chatHas("75% x 2.5 Strange Dust"), "a click on the filled slot: the whole working in chat (/df value)")
W.tooltipLines = {}
slot._scripts.OnEnter(slot)
check(count(W.tooltipLines, "Disenchant (after 5% cut) | 4s 22c live") == 1, "hovering it: the item's tooltip, with the addon's lines")
W.cursor = { kind = "item", id = STAFF, link = W.link(STAFF) }
slot._scripts.OnReceiveDrag(slot)
check(Win.item == W.link(STAFF) and strip(Win.valueLabel:GetText()):find("The vendor pays more: 16s 14c.", 1, true) ~= nil, "an item dropped on it: the staff, which the vendor pays more for")
W.cursor = { kind = "item", id = WHITE, link = W.link(WHITE) }
W.click(slot)
check(strip(Win.valueLabel:GetText()):find("cannot be disenchanted", 1, true) ~= nil, "an item that cannot be disenchanted: says so")
W.click(slot, "RightButton")
check(Win.item == nil and Win.valueLabel:GetText() == Win.HINT, "a right-click empties it")
W.cursor = { kind = "money", id = 100 }
W.click(slot)
check(Win.item == nil and W.cursor ~= nil, "gold on the cursor: left alone")
W.cursor = nil

print("== the window: which auction house")
local b = Win.buttons
check(b.auto.selected and not b.neutral.selected, "Auto is lit to start with")
W.click(b.neutral)
check(H.mode() == "neutral" and b.neutral.selected and not b.auto.selected, "Neutral: the neutral house's cut, and its button lit")
check(strip(Win.status:GetText()):find("neutral AH (15% cut, set by hand)", 1, true) ~= nil, "the state of things says so")
W.click(b.faction)
check(H.mode() == "faction" and b.faction.selected, "Faction")
W.click(b.auto)
check(H.mode() == "auto" and b.auto.selected, "Auto: told from the zone again")

print("== the window: the other buttons")
W.chat = {}
W.click(b.prices)
check(count(W.chat, "Strange Dust: 1s 44c (live") == 1 and chatHas("Large Brilliant Shard: no price"), "Material prices: every material in chat (/df prices)")
W.chat = {}
W.click(b.check)
check(chatHas("24 materials, 24 named as expected"), "Check item IDs: /df check")
W.chat = {}
W.click(b.help)
check(chatHas("Materials at the Horde AH:") and chatHas("/df value"), "Status and commands: /df help")
opened = #W.settings.opened
W.click(b.options)
check(#W.settings.opened == opened + 1, "Options: the game's options at this panel")
check(b.tooltip:GetText() == "Tooltip lines: on", "Tooltip lines: on")
W.click(b.tooltip)
check(db.tooltip == false and b.tooltip:GetText() == "Tooltip lines: off" and tip.notified >= 1, "a click turns them off (and the options panel shows it)")
W.click(b.tooltip)
check(db.tooltip == true, "and on again")
check(b.minimap:GetText() == "Minimap button: shown" and MM.button:IsShown(), "Minimap button: shown")
W.click(b.minimap)
check(not MM.button:IsShown() and db.minimap.show == false and b.minimap:GetText() == "Minimap button: hidden", "a click hides it")
W.click(b.minimap)
check(MM.button:IsShown(), "and shows it again")

print("== the window: where it was left")
f:ClearAllPoints()
f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -200)
f._scripts.OnDragStop(f)
check(db.window.point == "TOPLEFT" and db.window.x == 100 and db.window.y == -200, "moved: where it is, saved")
W.slash("")
W.slash("")
local point, rel, _, x, y = f:GetPoint()
check(f:IsShown() and point == "TOPLEFT" and rel == UIParent and x == 100 and y == -200, "opened again: where it was left")
W.click(Win.closeButton)
check(not f:IsShown(), "the X closes it")

print("== the minimap button")
local mb = DisenchantFlipsMinimapButton
check(mb and mb:IsShown(), "shown to start with")
W.click(mb)
check(f:IsShown(), "left-click: the window")
W.click(mb)
check(not f:IsShown(), "again: closed")
opened = #W.settings.opened
W.click(mb, "RightButton")
check(#W.settings.opened == opened + 1, "right-click: the options")
W.chat = {}
W.slash("minimap off")
check(not mb:IsShown() and db.minimap.show == false and mini.notified >= 1 and lastChat("minimap button is hidden", true) ~= nil, "/df minimap off hides it (the options panel shows it)")
mini:SetValue(true)
check(mb:IsShown() and db.minimap.show == true, "ticking Minimap button in the options shows it")
Minimap:SetSize(160, 160)
MM.refresh()
local mp = { mb:GetPoint() }
local r = 160 / 2 + 10
check(mp[1] == "CENTER" and mp[2] == Minimap and math.abs(mp[4] - math.cos(math.rad(225)) * r) < 0.01 and math.abs(mp[5] - math.sin(math.rad(225)) * r) < 0.01,
	"on the minimap's edge, 225 degrees round (clear of Item Sniper's at 200)")

print("== saved settings from 0.1.0")
db.average, db.minimap, db.window = nil, nil, nil
W.fire("ADDON_LOADED", "DisenchantFlips")
check(db.average == 60 and db.minimap.show == true and db.minimap.angle == 225 and type(db.window) == "table", "the new settings are filled in: a minute's average, the minimap button shown")
db.minimap = { show = false }
W.fire("ADDON_LOADED", "DisenchantFlips")
check(db.minimap.show == false and db.minimap.angle == 225, "a minimap setting missing a part: the part is filled in, the rest kept")
check(#W.settings.categories == 1, "the options panel is registered once, however often the settings load")
db.minimap.show = true
