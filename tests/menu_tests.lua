-- 0.7.0, the owner's asks: the right-click menu (Menu.lua), taking items off the Ignore list (Ignore.lua), the value
-- math in the window's tooltips (Value.breakdown), and the average scans of the materials (Prices.lua: the settings
-- average and matsEvery).
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local Core, P, Sc, B, Win, V, I, M = DF.Core, DF.Prices, DF.Scan, DF.Buy, DF.Window, DF.Value, DF.Ignore, DF.Menu
local db = DisenchantFlipsDB
local ah = W.ah

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")) end
local function bids() return ah.bids or {} end
local function dealOf(itemID)
	for _, d in ipairs(Sc.list()) do if d.itemID == itemID then return d end end
end
local function rowOf(rows, itemID, field)
	for _, row in ipairs(rows) do
		local e = row[field]
		if row:IsShown() and e and e.itemID == itemID then return row end
	end
end
local function has(lines, text)
	for _, l in ipairs(lines) do if strip(l):find(text, 1, true) then return true end end
	return false
end

-- a clean auction house, as ignore_tests.lua does it
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
ah.listings, ah.pending, ah.sendLog, ah.browseLog, ah.bids = {}, {}, {}, {}, {}
W.violations = {}
W.tsm, W.noTSM = { Destroy = {}, DBMarket = { [10940] = 150 } }, false
V.forgetTSMData()
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
db.prices, db.warm, db.bought, db.ignore = {}, {}, {}, {}
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end
Core.set("warmup", 30)
Sc.state.keys, Sc.state.deals = {}, {}
Sc.forget()
W.money = 1000000
local S = B.state
S.pending, S.late, S.spent, S.count, S.profit, S.warn, S.okItems, S.noItems = nil, {}, 0, 0, 0, nil, {}, {}

ah.setCommodity(10940, { { unitPrice = 144, quantity = 274 } }) -- Strange Dust
ah.setCommodity(10938, { { unitPrice = 300, quantity = 30 } })  -- Lesser Magic Essence
ah.setCommodity(10939, { { unitPrice = 504, quantity = 40 } })  -- Greater Magic Essence
ah.setCommodity(10978, { { unitPrice = 454, quantity = 12 } })  -- Small Glimmering Shard

-- green armor of the second band: worth 4s 22c after a 5% cut, 4s 44c before it
local GLOVES, BELT = 54001, 54002
W.items[GLOVES] = { name = "Menu Gloves", quality = 2, classID = 4, minLevel = 12, ilvl = 17, sellPrice = 150, equipLoc = "INVTYPE_HAND" }
W.items[BELT] = { name = "Menu Belt", quality = 2, classID = 4, minLevel = 13, ilvl = 18, sellPrice = 150, equipLoc = "INVTYPE_WAIST" }
W.tsm.Destroy[GLOVES], W.tsm.Destroy[BELT] = 430, 440
ah.setItems(GLOVES, { { auctionID = 9301, buyout = 100, quantity = 1 } }) -- 3s 22c profit
ah.setItems(BELT, { { auctionID = 9302, buyout = 200, quantity = 1 } })   -- 2s 22c

W.fire("AUCTION_HOUSE_SHOW")
W.run(62) -- (0.8.0: past the first 1 minute average scan, so the deals may be bought)
check(dealOf(GLOVES) and dealOf(BELT), "two deals to work with")
Win.show()
W.run(1)

print("== the value math (0.7.0: the window's tooltips)")
local v = V.of(GLOVES)
local lines = V.breakdown(v, 100)
check(has(lines, "How the value is worked out:") and has(lines, "Green armor, table row"), "a heading, and which row of the table: " .. strip(lines[2]))
local sum = 0
for _, part in ipairs(v.parts) do
	sum = sum + part.value
	check(has(lines, ("%s x %s %s at %s (live, "):format(V.pct(part.chance), tostring(part.count), DF.Data.MATS[part.itemID], strip(Core.money(part.price)))),
		"a line for " .. DF.Data.MATS[part.itemID] .. ": the chance, how many, the live price")
end
check(math.floor(sum + 0.5) == v.gross and has(lines, "Disenchant value (the sum): " .. strip(Core.money(v.gross))), "the lines add up to the disenchant value, 4s 44c")
check(has(lines, "(TradeSkillMaster's disenchant value, to compare: 4s 30c)"), "TradeSkillMaster's value beside it")
check(has(lines, "- the auction house cut, 5%: 4s 22c"), "minus the cut")
check(has(lines, "- your margin, 20%: " .. strip(Core.money(v.deBuy))), "minus the margin")
check(has(lines, "A vendor pays 1s 50c: worth 4s 22c disenchanted.") and has(lines, "Buy at or under " .. strip(Core.money(v.maxBuy)) .. "."), "the vendor, and what to buy at")
check(has(lines, "Buyout 1s: profit 3s 22c"), "with a buyout: the profit")
check(not has(V.breakdown(v), "Buyout"), "without one: no profit line")
local tsmOnly = V.breakdown({ source = "tsm", gross = 500, by = "item", itemLevel = 99, cut = 5, net = 475, margin = 20, deBuy = 380, vendor = 10, worth = 475, maxBuy = 380, best = "disenchant" })
check(has(tsmOnly, "No table row for its level (item level 99): TradeSkillMaster's disenchant value, 5s."), "an item valued by TradeSkillMaster: says so")

-- the deal's row shows it on its tooltip
local gRow = rowOf(Win.dealRows, GLOVES, "deal")
check(gRow ~= nil, "the gloves have a row")
gRow._scripts.OnEnter(gRow)
local tip = table.concat(W.tooltipLines, "\n")
check(strip(tip):find("Disenchant value (the sum): 4s 44c", 1, true) ~= nil and strip(tip):find("Buyout 1s: profit 3s 22c", 1, true) ~= nil, "a deal's tooltip in the window shows the math")
check(strip(tip):find("Right-click: a menu", 1, true) ~= nil, "and says a right-click opens a menu")
Win.setItem(GLOVES)
Win.slot._scripts.OnEnter(Win.slot)
tip = table.concat(W.tooltipLines, "\n")
check(strip(tip):find("Disenchant value (the sum): 4s 44c", 1, true) ~= nil and strip(tip):find("Buyout", 1, true) == nil, "the Item value slot's tooltip too, with no buyout")
Win.setItem(nil)

print("== the right-click menu on a deal")
local n = #bids()
W.click(gRow, "RightButton")
check(M.isOpen() and strip(M.title:GetText()):find("Menu Gloves", 1, true) ~= nil, "a right-click on a deal opens its menu, the item on top")
check(M.find("Buy this one") and M.find("Add to the Ignore list") and M.find("Show the value math in chat") and M.find("Open the Ignore list") and M.find("Cancel"),
	"buy it, ignore it, the math in chat, the Ignore list, cancel")
check(#bids() == n and not I.has(GLOVES), "opening it does nothing yet")
W.click(M.find("Cancel"))
check(not M.isOpen() and not I.has(GLOVES) and #bids() == n, "Cancel: closed, nothing done")
W.click(gRow, "RightButton")
check(W.escape() > 0 and not M.isOpen(), "Escape closes it")
Win.show()
W.run(0.2)
W.chat = {}
W.click(gRow, "RightButton")
W.click(M.find("Show the value math in chat"))
check(lastChat("Strange Dust at", true) ~= nil and not M.isOpen(), "the value math in chat (/df value)")
W.click(gRow, "RightButton")
W.chat = {}
W.click(M.find("Add to the Ignore list"))
check(I.has(GLOVES) and lastChat("Ignoring", true) ~= nil and dealOf(GLOVES) == nil and #bids() == n, "Add to the Ignore list: ignored, said, off the deals, not bought")

print("== buying from the menu")
local bRow = rowOf(Win.dealRows, BELT, "deal")
W.click(bRow, "RightButton")
W.click(M.find("Buy this one"))
W.run(0.3)
check(#bids() == n + 1 and bids()[#bids()].auctionID == 9302 and bids()[#bids()].hw, "Buy this one: bought, inside the click")
W.run(3)

print("== the Ignore list: the ignored items alone, and Remove")
I.hide()
W.click(gRow, "RightButton") -- (a row that shows nothing now: no menu)
check(not M.isOpen() or gRow.deal == nil, "a row with no deal opens nothing")
M.close()
I.show(false)
I.add(BELT)
I.refresh()
local beltRow = rowOf(I.rows, BELT, "entry")
check(beltRow and beltRow.remove:IsShown(), "an ignored item's row has a Remove button")
check(I.viewButton:GetText() == "Show: ignored only", "the Show button: " .. tostring(I.viewButton:GetText()))
W.click(I.viewButton)
check(I.onlyIgnored and I.viewButton:GetText() == "Show: deals too", "a click: the ignored items alone")
local shown = 0
for _, row in ipairs(I.rows) do if row:IsShown() then shown = shown + 1; check(row.entry.ignored, "only ignored items: " .. tostring(row.entry.name)) end end
check(shown == 2, "both ignored items listed (" .. shown .. ")")
W.chat = {}
W.click(rowOf(I.rows, GLOVES, "entry").remove)
check(not I.has(GLOVES) and lastChat("is no longer ignored", true) ~= nil, "Remove: off the list, said")
local gIgRow = rowOf(I.rows, GLOVES, "entry")
check(gIgRow and not gIgRow.tick:GetChecked() and not gIgRow.remove:IsShown(), "still listed, unticked, so a slip can be undone")
W.click(gIgRow)
check(I.has(GLOVES), "a click ticks it again")
W.click(gIgRow, "RightButton")
check(M.isOpen() and M.find("Remove from the Ignore list") and not M.find("Buy this one") and not M.find("Open the Ignore list"), "a right-click on an Ignore row: Remove, and no buying")
W.click(M.find("Remove from the Ignore list"))
check(not I.has(GLOVES), "Remove from the Ignore list, from the menu")
I.hide()
I.show()
check(I.onlyIgnored and rowOf(I.rows, GLOVES, "entry") == nil, "opened again: the view as left, the removed item gone")
I.hide()
I.onlyIgnored = false
W.run(30)
local dRow = rowOf(Win.dealRows, GLOVES, "deal")
check(dRow ~= nil, "the gloves are a deal again")
I.add(GLOVES)
W.run(1)
I.remove(GLOVES)
W.run(30)
dRow = rowOf(Win.dealRows, GLOVES, "deal")
W.click(dRow, "RightButton")
W.click(M.find("Open the Ignore list"))
check(I.frame:IsShown() and I.onlyIgnored, "the menu's Open the Ignore list: the ignored items alone")
I.hide()
I.onlyIgnored = false
db.ignore = {}

print("== average scans: always, to start with")
W.fire("AUCTION_HOUSE_CLOSED")
Sc.forget()
W.run(1)
db.prices, db.warm = {}, {}
check(not P.bursting() and P.every() == 15 and P.window() == 60, "a new scan every 15 s and a 1 minute average: the scans run into each other")
check(P.liveText() == "the average of the last 1 min (a reading every 15 s)", P.liveText())
local sent = P.state.sent or 0
W.fire("AUCTION_HOUSE_SHOW")
W.run(61)
check(P.state.sent - sent == 5 and P.state.burst == nil, "a reading every 15 s (" .. (P.state.sent - sent) .. " in 61 s)")
check(Win.scanText and strip(Win.statusText()):find("The auction house is open: reading every 15 s.", 1, true) ~= nil, "the window: reading every 15 s")

print("== average scans: a 1 minute scan every 5 minutes (the owner's model)")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
Core.set("matsEvery", 300)
check(P.bursting() and Win.matsText() == "Avg scan every 5 min", "every 5 minutes: scans with a pause between them; the button: " .. Win.matsText())
db.prices, db.warm = {}, {}
P.state.done = nil
sent = P.state.sent
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
local scan = P.state.burst
check(scan and P.state.sent == sent + 1 and scan.n == 1, "the auction house opens: the first scan starts at once")
check(strip(Win.statusText()):find("average scan running, 1 of 5 readings", 1, true) ~= nil, "the window: " .. strip(Win.statusText()):match("open: ([^\n]*)"))
local price, kind, _, count = P.price(10940)
check(price == 144 and kind == "live" and count == 1, "while the first scan runs, its readings so far are the live price")
print("== 0.8.0: no buying until the first average scan is done; Warming up, then Live, at the top of the window")
check(not P.warmState() and P.warmText():find("^0:5%d left, the first average scan$") ~= nil, "the warm-up (30 s) waits for the scan: " .. P.warmText())
check(B.why({ itemID = GLOVES, house = DF.House.current() }):find("the first average scan", 1, true) ~= nil, "a deal is not bought, and says why")
Win.refresh()
check(Win.liveLabel.state == "warming" and Win.liveLabel:GetText():find("^Warming up 0:5%d$") ~= nil and Win.agoLabel:GetText() == "first scan running",
	"the top of the window: " .. tostring(Win.liveLabel:GetText()) .. " / " .. tostring(Win.agoLabel:GetText()))
W.run(30)
check(not P.warmState() and Win.liveLabel:GetText():find("^Warming up 0:[23]%d$") ~= nil, "the countdown runs: " .. tostring(Win.liveLabel:GetText()))
W.run(35)
check(P.state.sent == sent + 5 and scan.closed and P.lastScan() ~= nil, "five readings in a minute (0, 15, 30, 45, 60 s), then it ends")
local ago, readings = P.lastScan()
check(readings == 5, "the last scan: 5 readings")
check(P.liveText():find("the average of a 1 min scan, a new one every 5 min (the last: 5 readings", 1, true) ~= nil, P.liveText())
price, kind, _, count = P.price(10940)
check(price == 144 and kind == "live" and count == 5, "the live price: the scan's average, from 5 readings")
check(P.warmState(), "the warm-up (30 s here) done with the first scan")
Win.refresh()
check(Win.liveLabel.state == "live" and Win.liveLabel:GetText() == "Live" and Win.agoLabel:GetText():find("^last scan %d+ s ago$") ~= nil,
	"the scan done: Live, " .. tostring(Win.agoLabel:GetText()))
ah.setCommodity(10940, { { unitPrice = 200, quantity = 274 } })
W.run(120)
check(P.state.sent == sent + 5, "no reading between scans")
price, kind = P.price(10940)
check(price == 144 and kind == "live", "the price holds, still live, until the next scan ends")
check(strip(Win.statusText()):find("next average scan in", 1, true) ~= nil, "the window: when the next scan starts")
check(P.warmState(), "the pause does not break the warm-up")
Win.refresh()
check(Win.liveLabel:GetText() == "Live" and Win.agoLabel:GetText() == "last scan 2 min ago", "still Live between scans: " .. tostring(Win.agoLabel:GetText()))
W.run(120)
check(P.state.sent == sent + 6 and P.state.burst ~= scan, "5 minutes after the first started: the second")
price = P.price(10940)
check(price == 144, "while it runs, the first scan's price still counts")
W.run(65)
price, kind, _, count = P.price(10940)
check(price == 200 and kind == "live" and count == 5, "the second ends: its average is the price now")

print("== average scans: away from the auction house")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
Win.refresh()
check(Win.liveLabel.state == "closed" and Win.liveLabel:GetText() == "Not live", "the auction house shut: Not live")
W.run(59)
sent = P.state.sent
W.fire("AUCTION_HOUSE_SHOW")
W.run(100)
check(P.state.sent == sent, "back before the next scan is due: it waits for its time")
W.run(80)
check(P.state.sent == sent + 1, "and starts then")
W.run(20)
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
sent = P.state.sent
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
check(P.state.sent == sent + 1 and P.state.burst.n == 1, "a scan cut short by closing: a new one at once on the way back")
price, kind = P.price(10940)
check(price == 200 and kind == "live", "the last whole scan's price meanwhile")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1000)
price, kind = P.price(10940)
check(price == 200 and kind == "last", "long away (over 5 minutes and one more): the last scan's price is no longer live, it counts with its age")
ah.setCommodity(10940, { { unitPrice = 180, quantity = 274 } })
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
price, kind, _, count = P.price(10940)
check(price == 180 and kind == "live" and count == 1, "back: the new scan's readings so far are the live price")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)

Core.set("matsEvery", 600)
W.fire("AUCTION_HOUSE_SHOW")
W.run(1000)
W.fire("AUCTION_HOUSE_CLOSED")
W.run(140)
sent = P.state.sent
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
check(P.state.sent == sent + 1, "every 10 minutes, back after 2: waiting for the next scan would break the warm-up, so one starts at once")
W.run(70)
check(P.warmState(), "and the warm-up holds")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)

print("== average scans: readings held back")
Core.set("matsEvery", 300)
W.fire("AUCTION_HOUSE_SHOW")
for _ = 1, 400 do
	W.run(1)
	if P.state.burst and not P.state.burst.closed and P.state.burst.n == 1 then break end
end
check(P.state.burst and not P.state.burst.closed and P.state.burst.n == 1, "a scan running, its first reading in")
local held = P.state.burst
local holdUntil = W.now + 40
local free = DF.Gate.free
DF.Gate.free = function() return W.now >= holdUntil and free() end
sent = P.state.sent
W.run(41)
local burst = P.state.sent - sent
W.run(1)
DF.Gate.free = free
check(burst <= 1, "the gate held for 40 s: one reading when it frees, not the missed ones back to back (" .. burst .. ")")
W.run(60)
check(held.closed and held.n <= 4, "the scan still ends on time, the missed marks skipped (" .. tostring(held.n) .. " readings)")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)

Core.set("matsEvery", 900)
W.fire("AUCTION_HOUSE_SHOW")
W.run(70)
W.fire("AUCTION_HOUSE_CLOSED")
W.run(400)
sent = P.state.sent
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
check(P.state.sent == sent + 1, "away over 5 minutes (the warm-up starts again): a scan at once, not at its time")
check(not P.warmState() and P.warmText():find("the first average scan", 1, true) ~= nil, "and buying waits for that scan again: " .. P.warmText())
W.run(65)
check(P.warmState(), "until it is done")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
Core.set("matsEvery", 300)

print("== average scans: the settings move it")
Core.set("matsEvery", 60)
check(not P.bursting(), "every minute with a 1 minute scan: the scans run into each other again")
Core.set("average", 30)
check(P.bursting() and P.liveText():find("a 30 s scan, a new one every 1 min", 1, true) ~= nil, "a 30 s scan every minute: a pause between")
Core.set("average", 60)
Core.set("matsEvery", 15)
check(Win.matsText() == "Avg scan: always", "back to always: " .. Win.matsText())
W.click(Win.buttons.matsEvery)
check(db.matsEvery == 120, "the button: always, then 2 minutes")
W.click(Win.buttons.matsEvery)
check(db.matsEvery == 300 and Win.buttons.matsEvery:GetText() == "Avg scan every 5 min", "then 5")
W.click(Win.buttons.matsEvery, "RightButton")
W.click(Win.buttons.matsEvery, "RightButton")
check(db.matsEvery == 15, "a right-click goes back")
W.click(Win.buttons.matsEvery, "RightButton")
check(db.matsEvery == 900, "below always: round to 15 minutes")
W.click(Win.buttons.matsEvery)
check(db.matsEvery == 15, "past 15 minutes: round to always")
Core.set("average", 600)
W.click(Win.buttons.matsEvery)
check(db.matsEvery == 900, "a 10 minute scan: the steps that would not pause between scans are skipped")
Core.set("average", 60)
Core.set("matsEvery", 15)

print("== all of it by the rules")
local allHardware = true
for _, bid in ipairs(bids()) do if not bid.hw then allHardware = false end end
check(allHardware and #W.violations == 0, "every buyout was sent inside a key press or a click")
check((W.throttleViolations or 0) == 0, "no search or browse was sent while the game's gate was shut")
W.fire("AUCTION_HOUSE_CLOSED")
M.close()
Win.hide()
I.hide()
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end
db.ignore = {}
P.state.done, P.state.burst = nil, nil
S.okItems, S.noItems, S.warn = {}, {}, nil
W.money = nil
