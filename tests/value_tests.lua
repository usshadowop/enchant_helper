-- An item's disenchant value (Value.lua), /df value, and the tooltip lines (Tooltip.lua).
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local P, V, D = DF.Prices, DF.Value, DF.Data
local db = DisenchantFlipsDB

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function tipText(id)
	local out = {}
	for _, l in ipairs(W.showItemTooltip(id)) do out[#out + 1] = strip(l) end
	return out
end
local function has(lines, text) for _, l in ipairs(lines) do if l:find(text, 1, true) then return l end end end

-- test items (made-up IDs; the levels, kinds and vendor prices of the two the owner showed from the game)
local BRACERS, WBRACERS, STAFF, BLUE, LOWBLUE, PURPLE, WHITE, CLOTH, UNLOADED, SHIRT = 50001, 50002, 50003, 50004, 50005, 50006, 50007, 50008, 50009, 50010
W.items[BRACERS] = { name = "Buccaneer's Bracers of Spirit", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 238, equipLoc = "INVTYPE_WRIST" }
W.items[WBRACERS] = { name = "Test Green Dagger", quality = 2, classID = 2, minLevel = 14, ilvl = 19, sellPrice = 300, equipLoc = "INVTYPE_WEAPON" }
W.items[STAFF] = { name = "Staff of Orgrimmar", quality = 2, classID = 2, minLevel = 0, ilvl = 24, sellPrice = 1614, equipLoc = "INVTYPE_2HWEAPON" }
W.items[BLUE] = { name = "Test Blue Helm", quality = 3, classID = 4, minLevel = 33, ilvl = 38, sellPrice = 900, equipLoc = "INVTYPE_HEAD" }
W.items[LOWBLUE] = { name = "Test Low Blue Sword", quality = 3, classID = 2, minLevel = 13, ilvl = 18, sellPrice = 200, equipLoc = "INVTYPE_WEAPON" }
W.items[PURPLE] = { name = "Test Purple Axe", quality = 4, classID = 2, minLevel = 45, ilvl = 50, sellPrice = 5000, equipLoc = "INVTYPE_2HWEAPON" }
W.items[WHITE] = { name = "Test White Shirt Armor", quality = 1, classID = 4, minLevel = 5, ilvl = 10, sellPrice = 10, equipLoc = "INVTYPE_CHEST" }
W.items[CLOTH] = { name = "Test Cloth", quality = 1, classID = 7, ilvl = 10, sellPrice = 5 }
W.items[UNLOADED] = { name = "Test Not Loaded", quality = 2, classID = 4, minLevel = 23, ilvl = 28, sellPrice = 100, uncached = true }
W.items[SHIRT] = { name = "Test Green Shirt", quality = 2, classID = 4, minLevel = 10, ilvl = 15, sellPrice = 50, equipLoc = "INVTYPE_BODY" }

-- fresh readings at each house: Strange Dust 1s 44c, Greater Magic Essence 5s 4c, Small Glimmering Shard 4s 54c (the
-- owner's TSM figures), and a Large Glowing Shard at 20s for the blue
db.prices, db.warm = {}, {}
W.tsm = {}
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
for _, house in ipairs({ "faction", "neutral" }) do
	P.note(10940, 144, 100, house)
	P.note(10939, 504, 10, house)
	P.note(10978, 454, 10, house)
	P.note(11139, 2000, 3, house)
end

print("== a green: the guides' table with live prices")
local v = V.of(BRACERS)
-- 75% x 2.5 x 144 + 20% x 1.5 x 504 + 5% x 1 x 454 = 270 + 151.2 + 22.7 = 443.9
check(v and v.source == "table" and v.gross == 444, "Buccaneer's Bracers (armor, required level 14): 4s 44c before the cut (" .. tostring(v and v.gross) .. ")")
check(v.net == 422 and v.cut == 5, "4s 22c after the Horde AH's 5% cut")
check(v.deBuy == 337 and v.maxBuy == 337 and v.best == "disenchant", "worth buying at 3s 37c or less (20% margin)")
check(v.kind == "live" and v.row == 2 and v.by == "req" and v.class == "armor", "from live prices, row 2 by its required level")
local w = V.of(WBRACERS)
-- 20% x 2.5 x 144 + 75% x 1.5 x 504 + 5% x 454 = 72 + 567 + 22.7 = 661.7
check(w and w.gross == 662, "the same level as a weapon: mostly essence, 6s 62c")

print("== the house in use decides the cut")
W.zone, W.subzone = "Tanaris", "Gadgetzan"
DF.House.reset()
v = V.of(BRACERS)
check(v.cut == 15 and v.net == 377 and v.house == "neutral", "at the neutral AH: 15% cut, 3s 77c")
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()

print("== the vendor price is a floor")
P.note(10998, 700, 5, "faction") -- Lesser Astral Essence, for the staff's row
local s = V.of(STAFF)
-- no required level: item level 24, row 3. A weapon: 20% x 5 x 144 + 75% x 1.5 x 700 + 5% x 454 = 144 + 787.5 + 22.7
check(s and s.by == "ilvl" and s.row == 3 and s.gross == 954, "Staff of Orgrimmar (no required level): row 3 by item level, 9s 54c")
check(s.best == "vendor" and s.worth == 1614 and s.maxBuy == 1613, "the vendor pays 16s 14c, more: worth that, buy under it")

print("== blues and purples")
local b = V.of(BLUE)
check(b and b.gross == 2000 and #b.parts == 1, "a blue (required level 33): one Large Glowing Shard, 20s")
check(V.of(LOWBLUE) == nil, "a blue under item level 20, no TSM value: no value")
W.tsm.Destroy = { [LOWBLUE] = 1234, [PURPLE] = 50000 }
local lb = V.of(LOWBLUE)
check(lb and lb.source == "tsm" and lb.gross == 1234 and lb.kind == "tsm", "with TSM: its Destroy value, marked as TSM's")
local pv = V.of(PURPLE)
check(pv and pv.source == "tsm" and pv.gross == 50000 and pv.net == 47500, "a purple: TSM's Destroy value, after the cut")

print("== what has no value")
local x, why = V.of(WHITE)
check(x == nil and why == "cannot be disenchanted", "a white item: cannot be disenchanted")
x, why = V.of(CLOTH)
check(x == nil and why == "cannot be disenchanted", "trade goods: cannot be disenchanted")
x, why = V.of(SHIRT)
check(x == nil and why == "cannot be disenchanted", "a shirt: never disenchanted")
local loads = W.itemLoads or 0
x, why = V.of(UNLOADED)
check(x == nil and why == "loading" and (W.itemLoads or 0) == loads + 1, "an item the client has not loaded: asked for, no value yet")
V.of(UNLOADED)
check((W.itemLoads or 0) == loads + 1, "asked for at most once in 5 seconds")
W.items[UNLOADED].uncached = nil
x, why = V.of(UNLOADED)
check(x == nil and why == "no price for Soul Dust", "a material with no price at all (Soul Dust): no value, and it says which")
W.tsm.DBMarket = { [11083] = 700, [11082] = 1200, [11084] = 1500 }
x = V.of(UNLOADED)
check(x and x.kind == "tsm", "with TSM prices for its materials: a value, marked as made from TSM prices")
W.tsm.DBMarket = {}

print("== old readings")
W.run(400)
v = V.of(BRACERS)
check(v and v.kind == "last" and v.age >= 400, "readings over 5 minutes old: the value says how old (" .. tostring(v and v.age) .. " s)")

print("== the margin is a setting")
W.chat = {}
W.slash("margin 25")
v = V.of(BRACERS)
check(db.margin == 25 and v.deBuy == math.floor(421.705 * 0.75), "/df margin 25: buy at 75% of the value after the cut")
W.slash("margin 20")
W.slash("margin abc")
check(db.margin == 20 and lastChat("Margin: 20%", true) ~= nil, "a word that is not a number changes nothing")

print("== /df value")
W.chat = {}
W.slash("value " .. W.link(BRACERS))
check(lastChat("disenchant 4s 44c, 4s 22c after the 5% cut", true) ~= nil and lastChat("Buy at or under 3s 37c (20% margin)", true) ~= nil,
	"/df value <link>: the value, after the cut, and what to buy at")
check(lastChat("75% x 2.5 Strange Dust at 1s 44c", true) ~= nil and lastChat("5% x 1 Small Glimmering Shard", true) ~= nil, "and what it is made of")
check(lastChat("green armor, row 2 (by required level 14)", true) ~= nil, "and which row, decided by what")
W.chat = {}
W.slash("value " .. W.link(STAFF))
check(lastChat("the vendor pays more than disenchanting", true) ~= nil, "/df value says when the vendor pays more")
W.chat = {}
W.slash("value " .. W.link(WHITE))
check(lastChat("cannot be disenchanted", true) ~= nil, "and when an item cannot be disenchanted")

print("== the tooltip")
P.note(10940, 144, 100, "faction"); P.note(10939, 504, 10, "faction"); P.note(10978, 454, 10, "faction") -- (fresh again)
local t = tipText(BRACERS)
check(has(t, "Disenchant (after 5% cut) | 4s 22c live") ~= nil, "a green's tooltip: the value after the cut, from live prices")
check(has(t, "Buy at or under (20% margin) | 3s 37c") ~= nil, "and what to buy it at")
check(#t == 2, "two lines, nothing else")
W.shift = true
t = tipText(BRACERS)
check(#t == 5 and has(t, "75% x 2.5 Strange Dust | 1s 44c each") ~= nil, "with Shift held: each material, its chance and price")
W.shift = false
t = tipText(STAFF)
check(has(t, "Vendor pays more | 16s 14c") ~= nil and has(t, "Buy under the vendor price | 16s 13c") ~= nil, "the staff: the vendor pays more")
t = tipText(PURPLE)
check(has(t, "| 4g 75s TSM") ~= nil, "a purple: TSM's figure, marked TSM")
W.tsm.Destroy = {}
t = tipText(PURPLE)
check(has(t, "Disenchant | no value (needs TSM)") ~= nil, "a purple with no TSM value: says it needs TSM")
check(#tipText(WHITE) == 0 and #tipText(CLOTH) == 0, "nothing on items that cannot be disenchanted")
db.prices.faction[11083] = nil
t = tipText(UNLOADED)
check(has(t, "Disenchant | no price yet (open the auction house)") ~= nil, "a material with no price: says so")
W.slash("tooltip off")
check(#tipText(BRACERS) == 0, "/df tooltip off: no lines")
W.slash("tooltip on")
local real = V.of
V.of = function() error("boom") end
W.chat = {}
local ok = pcall(W.showItemTooltip, BRACERS)
tipText(BRACERS)
V.of = real
local said = 0
for _, l in ipairs(W.chat) do if l:find("a tooltip error", 1, true) then said = said + 1 end end
check(ok and said == 1, "an error in the addon never breaks the tooltip, and is said once")
