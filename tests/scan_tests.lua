-- The scanner (Scan.lua) and the request gate it shares with the materials' reading (Gate.lua): band browses, the
-- early stop, hits and their searches, deals, what is skipped, the trace, the Deals list in the window.
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local Core, P, V, D, G, Sc, Win = DF.Core, DF.Prices, DF.Value, DF.Data, DF.Gate, DF.Scan, DF.Window
local db = DisenchantFlipsDB
local ah = W.ah

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function sendsOf(name, since)
	local n = 0
	for _, s in ipairs(ah.sendLog or {}) do if s.name == name and s.t >= (since or 0) then n = n + 1 end end
	return n
end
local function searches(since) return sendsOf("SendSearchQuery", since) + sendsOf("RefreshItemSearchResults", since) end
local function deal(auctionID) for _, d in ipairs(Sc.list()) do if d.auctionID == auctionID then return d end end end
local function order() local o = {}; for _, d in ipairs(Sc.list()) do o[#o + 1] = d.auctionID end return table.concat(o, " ") end
-- the scan from the start, with nothing remembered (the auction house shut and opened again)
local function fresh()
	W.fire("AUCTION_HOUSE_CLOSED")
	Sc.state.keys, Sc.state.deals = {}, {}
	W.fire("AUCTION_HOUSE_SHOW")
end

local timeouts0 = G.state.timeouts
-- a clean auction house: only what this file lists
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
ah.listings, ah.pending, ah.sendLog, ah.browseLog = {}, {}, {}, {}
W.throttleViolations = nil
W.tsm, W.noTSM = {}, false
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
db.prices, db.warm = {}, {}
db.margin, db.scan, db.trace = 20, true, false
Sc.forget()

-- the materials of the first three bands are listed; nothing of the higher bands is, so those have no price
ah.setCommodity(10940, { { unitPrice = 144, quantity = 274 } }) -- Strange Dust
ah.setCommodity(10938, { { unitPrice = 300, quantity = 30 } })  -- Lesser Magic Essence
ah.setCommodity(10939, { { unitPrice = 504, quantity = 40 } })  -- Greater Magic Essence
ah.setCommodity(10978, { { unitPrice = 454, quantity = 12 } })  -- Small Glimmering Shard
ah.setCommodity(10998, { { unitPrice = 700, quantity = 9 } })   -- Lesser Astral Essence

-- gear (made-up IDs). Buy prices with those materials, 5% cut, 20% margin:
--   band 1 (required 1-10):  green armor 1s 99c, green weapon 3s 6c
--   band 2 (required 11-15): green armor 3s 37c, green weapon 5s 2c, blue 3s 45c
--   band 3 (required 16-20): green armor 5s 87c, green weapon 7s 25c
local BRACERS, DAGGER, PRICEY, VEST, B3, LATE, VENDOR, CLOTHY = 51001, 51002, 51003, 51004, 51005, 51006, 51007, 51008
W.items[BRACERS] = { name = "Scout's Bracers", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 238, equipLoc = "INVTYPE_WRIST" }
W.items[DAGGER] = { name = "Raider Dagger", quality = 2, classID = 2, minLevel = 13, ilvl = 18, sellPrice = 300, equipLoc = "INVTYPE_WEAPON" }
W.items[PRICEY] = { name = "Pricey Helm", quality = 2, classID = 4, minLevel = 12, ilvl = 17, sellPrice = 200, equipLoc = "INVTYPE_HEAD" }
W.items[VEST] = { name = "Worn Vest", quality = 2, classID = 4, minLevel = 8, ilvl = 13, sellPrice = 90, equipLoc = "INVTYPE_CHEST" }
W.items[B3] = { name = "Band Three Belt", quality = 2, classID = 4, minLevel = 18, ilvl = 23, sellPrice = 310, equipLoc = "INVTYPE_WAIST" }
W.items[LATE] = { name = "Late Loaded Gloves", quality = 2, classID = 4, minLevel = 12, ilvl = 17, sellPrice = 150, equipLoc = "INVTYPE_HAND", uncached = true }
W.items[VENDOR] = { name = "Vendor Trash Shield", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 600, equipLoc = "INVTYPE_SHIELD" }
W.items[CLOTHY] = { name = "Cheap Cloth Lot", quality = 2, classID = 7, minLevel = 12, ilvl = 17, sellPrice = 1 } -- (green, but not a weapon or armor)

ah.setItems(BRACERS, {
	{ auctionID = 9001, buyout = 300, quantity = 1, suffix = 5 },              -- under 3s 37c: a deal
	{ auctionID = 9002, buyout = 400, quantity = 1, suffix = 5 },              -- the same version, dearer: not one
	{ auctionID = 9003, buyout = 320, quantity = 1, suffix = 7, own = true },  -- cheap, but your own
	{ auctionID = 9004, buyout = 900, quantity = 1, suffix = 9 },              -- another version, far too dear
})
ah.setItems(DAGGER, { { auctionID = 9010, buyout = 450, quantity = 1 }, { auctionID = 9011, buyout = 480, quantity = 1 } })
ah.setItems(PRICEY, { { auctionID = 9020, buyout = 5000, quantity = 1 } })
ah.setItems(VEST, { { auctionID = 9030, buyout = 150, quantity = 1 } })
ah.setItems(B3, { { auctionID = 9040, buyout = 700, quantity = 1 } })
ah.setItems(LATE, { { auctionID = 9050, buyout = 100, quantity = 1 } })
ah.setItems(VENDOR, { { auctionID = 9060, buyout = 450, quantity = 1 } })
ah.setItems(CLOTHY, { { auctionID = 9070, buyout = 5, quantity = 1 } })

print("== the scanner: nothing with the auction house shut")
W.run(20)
check(#ah.sendLog == 0, "no request with the auction house shut")
check(#Sc.list() == 0 and strip(Sc.statusText()) == "The scan runs while the auction house is open.", "no deals, and the status says why")

print("== the auction house opens: the materials first, then one browse per band")
local t0 = W.now
W.fire("AUCTION_HOUSE_SHOW")
check(ah.sendLog[1] and ah.sendLog[1].name == "SearchForItemKeys" and #ah.sendLog == 1, "the first request is the materials' reading")
W.run(3)
local q = ah.browseLog[1] and ah.browseLog[1].query
check(q ~= nil and q.searchString == "" and q.minLevel == 0 and q.maxLevel == 10, "then band 1: required level up to 10 (0 = no lower limit)")
check(q and #q.filters == 3 and q.filters[1] == 8 and q.filters[2] == 9 and q.filters[3] == 10, "green, blue and purple quality")
check(q and #q.itemClassFilters == 2 and q.itemClassFilters[1].classID == 2 and q.itemClassFilters[2].classID == 4, "weapons and armor")
check(q and q.sorts[1].sortOrder == Enum.AuctionHouseSortOrder.Price and q.sorts[1].reverseSort == false, "cheapest first")
W.run(17)
local bands = {}
for _, b in ipairs(ah.browseLog) do bands[#bands + 1] = b.query.minLevel .. "-" .. b.query.maxLevel end
check(table.concat(bands, " "):find("^0%-10 11%-15 16%-20 0%-10") ~= nil, "bands 1, 2, 3, then round again (the bands with no material price are skipped): " .. table.concat(bands, " "))
local higher = false
for _, b in ipairs(ah.browseLog) do if b.query.minLevel > 16 then higher = true end end
check(not higher, "no browse for a band whose materials have no price")
check(Sc.levels(11) == 56 and select(2, Sc.levels(11)) == 0, "the last band asks for 56 and up")

print("== the deals: at or under the buy price, not your own")
local d = deal(9001)
check(d ~= nil and d.buyout == 300 and d.worth == 422 and d.profit == 122 and d.maxBuy == 337 and d.band == 2, "Scout's Bracers at 3s: worth 4s 22c after the cut, 1s 22c profit")
check(d and d.link and d.link:find("of Suffix 5", 1, true) ~= nil and d.itemID == BRACERS, "kept with its link, random suffix and all")
check(deal(9002) == nil, "the same version at 4s (over 3s 37c): not a deal")
check(deal(9003) == nil, "your own auction, though cheap: never a deal")
check(deal(9004) == nil and deal(9020) == nil, "the dear ones: not deals")
check(deal(9010) ~= nil and deal(9011) ~= nil and deal(9010).profit == 179, "both cheap daggers (a weapon: buy at 5s 2c or less)")
check(deal(9030) ~= nil and deal(9030).band == 1 and deal(9030).profit == 100, "band 1's vest")
check(deal(9040) == nil, "band 3's belt at 7s (over its 5s 87c): looked at, not a deal")
check(deal(9070) == nil, "a green that is not a weapon or armor is not asked for")
local v = deal(9060)
check(v ~= nil and v.best == "vendor" and v.worth == 600 and v.profit == 150, "the shield the vendor pays 6s for, listed at 4s 50c: a deal, marked vendor")
check(#W.violations == 0, "nothing restricted was called")

print("== an item the client had not loaded is looked at again")
check(deal(9050) == nil, "Late Loaded Gloves: no deal while the client does not know the item")
check((W.itemLoads or 0) > 0, "the client was asked to load it")
W.items[LATE].uncached = nil
W.run(12)
check(deal(9050) ~= nil and deal(9050).profit == 322, "once loaded: found, at the next look")
check(order() == "9050 9010 9060 9011 9001 9030", "the list: the most profit first (" .. order() .. ")")

print("== one request at a time, about one a second, the materials every 15 s")
W.run(60)
check((W.throttleViolations or 0) == 0, "never a request while the game's gate was shut")
local tooClose, scanTooClose, prev = 0, 0, nil
for _, s in ipairs(ah.sendLog) do
	if prev and s.t - prev.t < 0.4 - 1e-6 then tooClose = tooClose + 1 end
	if prev and s.name ~= "SearchForItemKeys" and s.t - prev.t < 1.0 - 1e-6 then scanTooClose = scanTooClose + 1 end
	prev = s
end
check(tooClose == 0 and scanTooClose == 0, "every scan request a second or more after the request before it")
local mats, worstGap, last = 0, 0, nil
for _, s in ipairs(ah.sendLog) do
	if s.name == "SearchForItemKeys" then
		mats = mats + 1
		if last then worstGap = math.max(worstGap, s.t - last) end
		last = s.t
	end
end
check(mats >= 6 and worstGap <= 15.2, ("the materials' reading keeps its 15 s while the scan runs (%d readings, longest gap %.2f s)"):format(mats, worstGap))
check(G.state.timeouts == timeouts0, "every request was answered: none given up on")

print("== a hit whose row has not changed is not searched again for a minute")
local since = W.now
local s0 = searches(0)
W.run(30)
check(searches(since) == 0, "30 s of rounds: no search of a hit that stands as it was (" .. s0 .. " searches before)")
check(sendsOf("SendBrowseQuery", since) >= 8, "while the bands are browsed again and again")
check(deal(9001) ~= nil and W.now - deal(9001).seen < 10, "the deals stand, confirmed by each pass")
W.run(45)
check(searches(since) >= 5, "after a minute each is read again")
check(sendsOf("RefreshItemSearchResults", since) >= 5 and sendsOf("SendSearchQuery", since) == 0, "as a refresh: the client holds these keys already")

print("== a deal that goes, and one that comes")
table.remove(ah.listings[DAGGER], 1) -- (somebody bought the 4s 50c dagger)
ah.listings[VEST][1].buyout = 250    -- (the vest was listed again, over its 1s 99c)
table.insert(ah.listings[B3], { auctionID = 9041, buyout = 500, quantity = 1 }) -- (a belt under 5s 87c appears)
W.run(12)
check(deal(9010) == nil and deal(9011) ~= nil, "the dagger that was bought is gone from the list, the other stays")
check(deal(9030) == nil, "the vest, now over its buy price: gone")
check(deal(9041) ~= nil and deal(9041).profit == 734 - 500, "the new belt: found within a round (" .. tostring(deal(9041) and deal(9041).profit) .. ")")
ah.listings[DAGGER] = {} -- (and the last dagger: its row is gone from the browse altogether)
W.run(8)
check(deal(9011) == nil, "an item no longer listed loses its deals")

print("== the margin moves what is a deal")
check(deal(9002) == nil, "the bracers at 4s: not a deal at 20%")
Core.set("margin", 0)
W.run(8)
check(deal(9002) ~= nil and deal(9002).maxBuy == 421, "at a 0% margin they are (buy at 4s 21c or less): read again at the next pass")
Core.set("margin", 20)
W.run(1)
check(deal(9002) == nil, "back at 20%: off the list at once, before the next pass")

print("== pages: read only up to the band's price")
ah.browsePageSize = 2
-- band 2's rows, cheapest first: gloves 1s, bracers 3s, bracers (own) 3s 20c, shield 4s 50c, bracers 9s, helm 50s.
-- The band's price is 5s 2c: page 1 (1s, 3s), page 2 (3s 20c, 4s 50c), page 3 (9s: stop).
since = W.now
W.run(30)
local browses, more = sendsOf("SendBrowseQuery", since), sendsOf("RequestMoreBrowseResults", since)
local band2 = 0
for _, b in ipairs(ah.browseLog) do if b.t >= since and b.query.minLevel == 11 then band2 = band2 + 1 end end
check(band2 >= 2 and more >= 2 * (band2 - 1) and more <= 2 * band2, ("two more pages for band 2 each pass, never the dear end of the list (%d passes, %d more pages)"):format(band2, more))
check(deal(9001) ~= nil and deal(9060) ~= nil and deal(9050) ~= nil, "the deals of every page are there")
check((W.throttleViolations or 0) == 0, "the gate was respected")
-- the materials wait for a band's pages, not longer
mats, worstGap, last = 0, 0, nil
for _, s in ipairs(ah.sendLog) do
	if s.name == "SearchForItemKeys" and s.t >= since - 16 then
		if last then worstGap = math.max(worstGap, s.t - last) end
		last = s.t
	end
end
check(worstGap <= 18.5, ("the materials' reading waits for a band's pages at most (longest gap %.2f s)"):format(worstGap))
ah.browseMoreUpdated = true -- (the next page announced with ..._UPDATED, the whole list again, instead of ..._ADDED)
fresh()
W.run(20)
check(deal(9001) ~= nil and deal(9060) ~= nil and deal(9050) ~= nil, "pages announced with ..._UPDATED work the same")
ah.browseMoreUpdated = nil
Sc.MAX_PAGES = 1
fresh()
since = W.now
W.run(15)
check(sendsOf("RequestMoreBrowseResults", since) == 0 and deal(9050) ~= nil and deal(9060) == nil, "no more pages than the limit (set to 1 here): only the first page's deals")
Sc.MAX_PAGES = 10
ah.browsePageSize = nil

print("== rows that do not come cheapest first: every row is looked at")
ah.browseUnsorted = true
fresh()
W.run(15)
check(deal(9001) ~= nil and deal(9060) ~= nil, "the deals are found though dear rows came first")
ah.browseUnsorted = nil

print("== rows from outside the band asked for are valued by their own item")
ah.browseIgnoresLevels = true
local outside = Sc.state.stats.outside
fresh()
W.run(15)
check(deal(9001) ~= nil and deal(9001).worth == 422 and deal(9030) == nil, "the bracers are worth their own row's value, whichever band's browse returned them")
check(Sc.state.stats.outside > outside, "and such rows are counted (for the trace)")
ah.browseIgnoresLevels = nil

print("== an auction of another character of yours is never a deal")
-- (the auction house does not sell you your own account's auctions: the game's own window greys their Buyout out)
table.insert(ah.listings[BRACERS], { auctionID = 9005, buyout = 310, quantity = 1, suffix = 11, account = true })
table.insert(ah.listings[BRACERS], { auctionID = 9006, buyout = 330, quantity = 1, suffix = 11 })
W.run(12)
check(deal(9005) == nil, "cheap, but listed by another character of yours: never a deal")
check(deal(9006) ~= nil, "the next auction of the same version is one")
table.remove(ah.listings[BRACERS])
table.remove(ah.listings[BRACERS])
W.run(12)
check(deal(9006) == nil and deal(9001) ~= nil, "(and gone again once it is no longer listed)")

print("== a browse list announced while it is still empty: its rows are taken when they come")
ah.browseEmptyFirst = true
fresh()
since = W.now
timeouts = G.state.timeouts
W.run(15)
check(deal(9001) ~= nil and deal(9060) ~= nil and deal(9050) ~= nil, "the deals are found from the rows that came a moment after the empty list")
check(sendsOf("SendBrowseQuery", since) >= 4 and G.state.timeouts == timeouts, "and the scan goes on at its pace, nothing waited out")
local stood = deal(9001).seen
W.run(10)
check(deal(9001) ~= nil and deal(9001).seen > stood, "an empty first answer takes no deal off the list: they stand, confirmed by each pass")
ah.browseEmptyFirst = nil

-- the scanner is about to ask for the next page of band 2 (it holds the list, nothing is in flight, the gate is open)
local function atPageOfBand2()
	for _ = 1, 600 do
		if Sc.state.band == 2 and Sc.state.phase == "page" and not G.busy() and C_AuctionHouse.IsThrottledMessageSystemReady() then return true end
		W.run(0.05)
	end
	return false
end

print("== the game's own window shares the browse list: more rows it asks for are the band's all the same")
ah.browsePageSize = 2 -- (band 2: gloves 1s, bracers 3s / bracers (own) 3s 20c, shield 4s 50c / bracers 9s, helm 50s)
fresh()
check(atPageOfBand2(), "band 2's first page is read; the second is not asked for yet")
since = W.now
local violations = W.throttleViolations or 0
C_AuctionHouse.RequestMoreBrowseResults() -- (as the game's Buy tab does when its list is scrolled to the end)
W.run(0.5)
check(Sc.state.band == 2 and Sc.state.pages == 2, "the rows that arrive unasked are taken as the band's second page")
W.run(6)
check(deal(9060) ~= nil, "so the shield on that page is found (the scanner's own next request is for the third page)")
check(sendsOf("RequestMoreBrowseResults", since) == 2 and (W.throttleViolations or 0) == violations, "two requests for more rows of band 2 this pass: the window's and one of ours")

print("== the player's own search replaces the browse list: no more pages of it, and nothing is concluded")
W.run(12) -- (a whole round: every deal of band 2 is listed)
check(deal(9060) ~= nil and deal(9050) ~= nil, "the deals of band 2 stand")
check(atPageOfBand2(), "band 2 again, between its first and second page")
since = W.now
ah.browse = { { itemKey = { itemID = 2589, itemLevel = 5, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 50, totalQuantity = 3 } }
ah.browseFull = true
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") -- (the answer to a search typed into the game's window)
W.run(0.1)
check(Sc.state.band == 2 and Sc.state.phase == "search" and G.listFree("materials"), "the band ends there, and the list is let go")
W.run(1.5)
check(sendsOf("RequestMoreBrowseResults", since) == 0, "no next page is asked of a list that is not ours")
check(deal(9060) ~= nil, "the shield, on the page that was not read this time, is not taken for gone")
check(Sc.state.keys["2589:5:0"] == nil, "and the other search's row is not looked at")
W.run(15)
check(deal(9060) ~= nil and deal(9001) ~= nil and W.now - deal(9060).seen < 12, "the next pass reads the band as ever")
ah.browsePageSize = nil

print("== no answer: given up on after 5 s, and on with the next")
ah.browseSilent = true
since = W.now
local timeouts = G.state.timeouts
W.run(14)
check(G.state.timeouts >= timeouts + 2 and sendsOf("SendBrowseQuery", since) >= 2, "a browse that is never answered does not stop the scan")
ah.browseSilent = nil
W.run(10)
check(deal(9001) ~= nil, "and the deals are back once the answers are")

print("== the trace")
check(#G.traceLines(10) == 0 and not G.tracing, "off to start with: nothing written")
W.chat = {}
W.slash("trace on")
check(db.trace == true and G.tracing and lastChat("Trace on", true) ~= nil, "/df trace on")
fresh()
W.run(20)
local text = table.concat(DisenchantFlipsTrace.lines, "\n")
check(text:find("SEND browse: band 2, required level 11 to 15", 1, true) ~= nil, "a browse is written down, with its band and levels")
check(text:find("ANSWER browse band 2", 1, true) ~= nil and text:find("row: key:" .. BRACERS .. "/19/5", 1, true) ~= nil, "its answer, and the first rows with their keys")
check(text:find("HIT " .. BRACERS .. ":19:5", 1, true) ~= nil and text:find("SEND search " .. BRACERS .. ":19:5", 1, true) ~= nil, "a hit and its search")
check(text:find("READ " .. BRACERS .. ":19:5", 1, true) ~= nil and text:find("auction 9001 buyout 300", 1, true) ~= nil, "what the search found")
check(text:find("SEND materials", 1, true) ~= nil and text:find("ANSWER materials", 1, true) ~= nil, "the materials' reading too")
W.chat = {}
W.slash("trace show 5")
check(lastChat("Trace, the last 5 of", true) ~= nil, "/df trace show 5 prints the last lines")
W.slash("trace off")
local lines = #DisenchantFlipsTrace.lines
W.run(5)
check(db.trace == false and #DisenchantFlipsTrace.lines == lines, "/df trace off: nothing more is written, what is there is kept")
W.slash("trace clear")
check(#DisenchantFlipsTrace.lines == 0, "/df trace clear empties it")

print("== the Deals list in the window")
Win.show()
W.run(1)
local list = Sc.list()
check(#list >= 4, "deals to show (" .. #list .. ")")
local warm = P.warmState()
check(warm, "the warm-up is done by now (minutes at the auction house)")
local row1 = Win.dealRows[1]
check(row1:IsShown() and row1.deal == list[1] and strip(row1.cells.name:GetText()):find("Late Loaded Gloves", 1, true) ~= nil, "the first row is the best deal")
check(row1.cells.buyout:GetText() == "1s" and row1.cells.worth:GetText() == "4s 22c" and row1.cells.profit:GetText() == "3s 22c", "its buyout, worth and profit")
check(not row1.grey, "not greyed out: the warm-up is done")
local vendorRow
for _, r in ipairs(Win.dealRows) do if r:IsShown() and r.deal and r.deal.auctionID == 9060 then vendorRow = r end end
check(vendorRow ~= nil and strip(vendorRow.cells.name:GetText()):find("(vendor)", 1, true) ~= nil, "a deal the vendor pays for says so")
check(not Win.dealRows[#list + 1]:IsShown(), "no more rows than deals")
check(strip(Win.scanLabel:GetText()):find("Scanning band", 1, true) ~= nil and strip(Win.scanLabel:GetText()):find(#list .. " deals", 1, true) ~= nil, "the scan's state and the number of deals: " .. strip(Win.scanLabel:GetText()):gsub("\n", " / "))
W.tooltipLines = {}
row1:GetScript("OnEnter")(row1)
check(W.tooltipLink ~= nil and W.tooltipLink:find("item:" .. LATE, 1, true) ~= nil, "hovering a row shows the item")
db.warm = {} -- (the warm-up starts over)
W.run(2)
check(Win.dealRows[1].grey == true and strip(Win.scanLabel:GetText()):find("Greyed out until the warm-up is done", 1, true) ~= nil, "before the warm-up is done the rows are greyed out, and the window says why")
W.chat = {}
W.slash("deals")
check(lastChat("deal(s) (the warm-up is not done", true) ~= nil and lastChat("Late Loaded Gloves", true) ~= nil, "/df deals lists them in chat, and says nothing is bought yet")
W.tsm.Destroy = { [51009] = 4000 }
W.items[51009] = { name = "Test Purple Ring", quality = 4, classID = 4, minLevel = 15, ilvl = 20, sellPrice = 100, equipLoc = "INVTYPE_FINGER" }
ah.setItems(51009, { { auctionID = 9080, buyout = 400, quantity = 1 } })
W.run(12)
local tsmRow
for _, r in ipairs(Win.dealRows) do if r:IsShown() and r.deal and r.deal.auctionID == 9080 then tsmRow = r end end
check(tsmRow ~= nil and strip(tsmRow.cells.name:GetText()):find("(TSM)", 1, true) ~= nil and tsmRow.deal.worth == 3800, "a purple valued by TradeSkillMaster is marked TSM (worth 38s after the cut)")
ah.listings[51009] = nil
W.tsm = {}

print("== /df scan off, and on")
W.chat = {}
W.slash("scan off")
since = W.now
W.run(20)
check(db.scan == false and sendsOf("SendBrowseQuery", since) == 0 and searches(since) == 0, "/df scan off: no browse, no search")
check(sendsOf("SearchForItemKeys", since) >= 1, "the materials are still read")
check(strip(Win.scanLabel:GetText()):find("Scanning is off", 1, true) ~= nil, "the window says the scan is off")
W.slash("scan on")
W.run(5)
check(sendsOf("SendBrowseQuery", since) >= 1 and lastChat("Scan: on", true) ~= nil, "/df scan on: it goes on")
-- switched off in the middle of a band's pages: the browse list is let go, or the materials would wait for it for ever
ah.browsePageSize = 2
check(atPageOfBand2() and not G.listFree("materials"), "between two pages of band 2 the browse list is the scanner's")
W.slash("scan off")
W.run(0.1)
check(G.listFree("materials") and G.busy() == nil, "/df scan off there: the list is let go at once")
since = W.now
W.run(40)
check(sendsOf("SearchForItemKeys", since) >= 2 and sendsOf("RequestMoreBrowseResults", since) == 0, "and the materials are read on, every 15 s")
ah.browsePageSize = nil
W.slash("scan on")
W.run(12)
check(sendsOf("SendBrowseQuery", since) >= 4 and deal(9001) ~= nil, "on again: a fresh band, and the deals are confirmed")

print("== the auction house closes; deals age out; another house starts fresh")
W.fire("AUCTION_HOUSE_CLOSED")
since = W.now
W.run(30)
check(#ah.sendLog > 0 and ah.sendLog[#ah.sendLog].t <= since, "nothing is sent with it shut")
check(#Sc.list() > 0, "the deals are still listed half a minute later")
W.run(Sc.FRESH)
check(#Sc.list() == 0, "three minutes with nobody confirming them: gone")
W.fire("AUCTION_HOUSE_SHOW")
W.run(15)
check(#Sc.list() >= 4, "back at the auction house: found again")
W.fire("AUCTION_HOUSE_CLOSED")
W.zone, W.subzone = "Tanaris", "Gadgetzan"
DF.House.reset()
P.note(10940, 144, 100, "neutral") -- (a reading there, so that the bands have a price before the first answer)
W.fire("AUCTION_HOUSE_SHOW")
check(#Sc.list() == 0, "at the neutral auction house nothing found at the Horde one counts")
W.run(15)
d = deal(9001)
check(d ~= nil and d.worth == 377, "what is found there is valued with its 15% cut (" .. tostring(d and d.worth) .. ")")
W.fire("AUCTION_HOUSE_CLOSED")
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
Win.hide()
check(#W.violations == 0, "nothing restricted was called in all of this")
