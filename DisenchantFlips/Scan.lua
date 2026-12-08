--[[
	Disenchant Flips  -  the scanner: finds weapons and armor listed for less than they are worth (loaded after Value.lua)

	While the auction house is open it goes round the 11 level bands of the disenchant table (Data.ROWS), over and over
	(docs/PLAN.md, section 3):

	1. One browse per band: C_AuctionHouse.SendBrowseQuery with the band's required levels, green, blue and purple
	   quality, weapons and armor, cheapest first. The answer (AUCTION_HOUSE_BROWSE_RESULTS_UPDATED, GetBrowseResults)
	   has one row per item key: the key, its lowest price, how many are listed.
	2. The rows are looked at a few per frame, cheapest first, until the price passes the most the band's table row can
	   make an item worth buying at (Value.rowBuy): nothing dearer can be a deal from the table. More pages
	   (RequestMoreBrowseResults) only while the last row read is still under that.
	3. A row whose lowest price is at or under its item's own buy price (Value.of(itemID).maxBuy) is a hit.
	4. Each hit gets a detailed search of its key, as the game's own Buy tab does when a row is clicked
	   (SendSearchQuery, or RefreshItemSearchResults for a key searched before; answered at ITEM_SEARCH_RESULTS_UPDATED,
	   read with GetItemSearchResultInfo). Every auction with a buyout at or under the buy price, and not your own
	   (containsOwnerItem) or another character's of yours (containsAccountItem: the auction house does not sell you
	   those), is a deal: kept with its auction number, ready for the press that buys it (Buy.lua, 0.5.0).
	5. A hit whose row has not changed (the same lowest price and count) is not searched again for a minute: its deals
	   stand. A key that is no longer a hit loses its deals. A deal nobody has confirmed for 3 minutes goes.

	Requests go through Gate.lua: one in flight at a time, about one a second, and the materials' reading (Prices.lua)
	first whenever its 15 seconds are up, except in the middle of a band's pages (they share the browse list).

	The game's own auction house window shares the browse list and its events too (0.5.1, OnBrowseUnasked below): rows
	its Buy tab fetches while a band is read are taken as the band's next rows; a list that a typed search put in the
	band's place ends the band for this pass, with nothing concluded from it; and the first rows after an answer that
	came empty are that answer's (the client can announce a list before its rows are there).

	Not checked in the game yet (docs/PLAN.md, section 9; /df trace on writes down what the game answers):
	* that minLevel / maxLevel filter by required level. The client's own code says the auction house goes by required
	  level on Forever (AuctionHouse_ShouldUseRequiredLevel in Blizzard_AuctionHouseUI/Camelot), and that 0 means "no
	  limit" (its level boxes send 0 when empty): the first band asks 0 to 10, the last 56 and up.
	* that { classID = 2 } alone means every weapon (the documentation marks subClassID as optional; the game's own
	  window always sends one).
	* what a row's key carries for an item with a random suffix, and whether its search lists only that version.
	* what the game's own window really does to the list while the scan runs, and whether a browse is ever announced
	  empty first (both from how Item Sniper has seen the client behave, not seen here).
	* an item whose value is not from its band's table row (the vendor pays more, TradeSkillMaster's value for purples
	  and low blues, no required level) is found only while it is listed at or under the band's table price.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local D, P, V, G, I = DF.Data, DF.Prices, DF.Value, DF.Gate, DF.Ignore

local Sc = {}
DF.Scan = Sc

Sc.RECHECK = 60      -- seconds: a hit whose row has not changed is searched again after this long
Sc.FRESH = 180       -- seconds: a deal not confirmed for this long goes (and is not bought)
Sc.MAX_PAGES = 10    -- pages read of one band in one pass
Sc.PER_FRAME = 40    -- listing rows looked at per frame (quick start, section 8: spread such work over frames)
Sc.LOAD_WAIT = 1     -- seconds before a row whose item the client had not loaded is looked at again
Sc.LOAD_TRIES = 5    -- times; after that, the next round
Sc.STAND_BACK = 0.7  -- seconds: nothing is sent this close to the materials' next reading

local SO = Enum.AuctionHouseSortOrder
local BROWSE_SORTS = { { sortOrder = SO.Price, reverseSort = false }, { sortOrder = SO.Name, reverseSort = false } }
local ITEM_SORTS = { { sortOrder = SO.Buyout, reverseSort = false }, { sortOrder = SO.Bid, reverseSort = false } }
local F = Enum.AuctionHouseFilter or {}
local QUALITY_FILTERS = { F.UncommonQuality or 8, F.RareQuality or 9, F.EpicQuality or 10 }
local CLASS_FILTERS = { { classID = D.WEAPON }, { classID = D.ARMOR } }

local S
local function Reset()
	S = {
		open = false,
		band = 0,          -- the band being read (0: none yet)
		phase = "next",    -- "next" (the next band's browse is due), "wait" (its answer), "rows" (looking at them),
		                   -- "page" (another page is due), "search" (the hits' searches)
		pass = 0,          -- counts band browses
		round = 0,         -- rounds finished
		rows = {}, rowAt = 1, pages = 0,
		hits = {},         -- key records waiting for their search
		keys = {},         -- key text -> record
		deals = {},        -- auction number -> deal
		loading = {},      -- rows whose item the client had not loaded
		stats = { browses = 0, pages = 0, searches = 0, rows = 0, hits = 0, outside = 0 },
	}
	Sc.state = S
end
Reset()

local function IsNum(x) return type(x) == "number" and not Core.IsSecret(x) end
local function KeyText(k) return tostring(k.itemID) .. ":" .. tostring(k.itemLevel or 0) .. ":" .. tostring(k.itemSuffix or 0) end
Sc.keyText = KeyText

-- an item's value, worked out at most once every few seconds (a band's rows ask for the same items again and again)
local values, valuesHouse = {}, nil
local function Value(itemID)
	local house = DF.House.current()
	if house ~= valuesHouse then values, valuesHouse = {}, house end -- (each auction house has its own prices and cut)
	local c, now = values[itemID], GetTime()
	if c and now - c.at < 5 then return c.v, c.why end
	local v, why = V.of(itemID)
	if not v and why == "loading" then return nil, why end -- (not kept: asked again as soon as it may be there)
	values[itemID] = { v = v, why = why, at = now }
	return v, why
end
function Sc.forget() values = {} end
-- a setting that moves what an item is worth buying at: every value afresh, and every hit's auctions read again at the
-- next pass (one that was too dear a moment ago may be a deal now)
local MOVES_PRICES = { margin = true, average = true, matsEvery = true, guard = true, cutFaction = true, cutNeutral = true }
Core.onSet(function(key)
	values = {}
	if MOVES_PRICES[key] then
		for _, rec in pairs(S.keys) do rec.dirty = true end
	end
end)

-- the bands -----------------------------------------------------------------------------
-- what a band asks the auction house for: required levels (0: no limit at that end)
function Sc.levels(band)
	local r = D.ROWS[band]
	return band == 1 and 0 or r.req[1], band == #D.ROWS and 0 or r.req[2]
end
function Sc.bandText(band)
	local r = D.ROWS[band]
	if not r then return "?" end
	return band == #D.ROWS and (r.req[1] .. " and up") or (r.req[1] .. "-" .. r.req[2])
end

-- deals -----------------------------------------------------------------------------------
local function DropDeals(rec)
	for id in pairs(rec.deals) do S.deals[id] = nil end
	rec.deals = {}
end

local function Record(key, band)
	local ks = KeyText(key)
	local rec = S.keys[ks]
	if not rec then
		rec = { ks = ks, key = { itemID = key.itemID, itemLevel = key.itemLevel or 0, itemSuffix = key.itemSuffix or 0, battlePetSpeciesID = key.battlePetSpeciesID or 0 },
			itemID = key.itemID, band = band, deals = {} }
		S.keys[ks] = rec
	end
	return rec
end

local function Queue(rec)
	if rec.queued then return end
	rec.queued = true
	S.hits[#S.hits + 1] = rec
end

-- read a key's auctions as the client holds them now (the answer to its search; a re-send by the server after a
-- purchase): every auction with a buyout at or under the item's buy price, not your own, is a deal
function Sc.readKey(rec, why)
	local v = Value(rec.itemID)
	local now = GetTime()
	if I.has(rec.itemID) then
		-- (put on the Ignore list while its search was on its way: none of its auctions is a deal)
		DropDeals(rec)
		rec.searchedAt, rec.dirty, rec.found = now, nil, 0
		return 0
	end
	local n = C_AuctionHouse.GetNumItemSearchResults(rec.key) or 0
	DropDeals(rec)
	local kept, own, cheapest = 0, 0, nil
	for i = 1, n do
		local r = C_AuctionHouse.GetItemSearchResultInfo(rec.key, i)
		local b = r and r.buyoutAmount
		if r and IsNum(b) and b > 0 and r.auctionID then
			if not cheapest or b < cheapest then cheapest = b end
			if r.containsOwnerItem or r.containsAccountItem then
				-- (yours, or another character's on your account: the game's own window offers no buyout on either)
				own = own + 1
			elseif v and b <= v.maxBuy then
				local d = { auctionID = r.auctionID, itemID = rec.itemID, ks = rec.ks, link = r.itemLink or v.link, name = v.name, quality = v.quality,
					buyout = b, worth = v.worth, maxBuy = v.maxBuy, profit = v.worth - b, best = v.best, source = v.source, kind = v.kind, age = v.age,
					gross = v.gross, cut = v.cut,
					band = rec.band, qty = IsNum(r.quantity) and r.quantity or 1, seen = now, house = v.house }
				S.deals[d.auctionID] = d
				rec.deals[d.auctionID] = true
				kept = kept + 1
			end
		end
		if G.tracing and i <= 6 then
			G.trace("  row %d: auction %s buyout %s qty %s own %s account %s link %s", i, G.tv(r and r.auctionID), G.tv(b), G.tv(r and r.quantity),
				G.tv(r and r.containsOwnerItem), G.tv(r and r.containsAccountItem), (tostring(r and r.itemLink or "-"):gsub("|", "!")))
		end
	end
	rec.searchedAt, rec.dirty, rec.found = now, nil, kept
	if G.tracing then
		G.trace("READ %s (%s): %d auctions, cheapest %s, buy at %s, %d deal(s), %d your own, full %s", rec.ks, why or "answer", n, G.tv(cheapest),
			G.tv(v and v.maxBuy), kept, own, G.tv(C_AuctionHouse.HasFullItemSearchResults and C_AuctionHouse.HasFullItemSearchResults(rec.key)))
	end
	return kept
end

-- one listing row of a band's browse: a hit, or not
local function Look(row, band, pass, tries)
	local key = row.itemKey
	local id = type(key) == "table" and key.itemID
	local price, qty = row.minPrice, row.totalQuantity
	if not id or not IsNum(price) or price <= 0 then return end
	if I.has(id) then
		-- (on the Ignore list: never a deal)
		local rec = S.keys[KeyText(key)]
		if rec and next(rec.deals) then DropDeals(rec) end
		return
	end
	local v, why = Value(id)
	if not v then
		if why == "loading" and (tries or 0) < Sc.LOAD_TRIES then
			S.loading[#S.loading + 1] = { row = row, band = band, pass = pass, at = GetTime() + Sc.LOAD_WAIT, tries = (tries or 0) + 1 }
		end
		return
	end
	local rec = Record(key, band)
	rec.band, rec.pass = band, pass
	if price > v.maxBuy then
		if next(rec.deals) then DropDeals(rec) end
		rec.sig = nil
		return
	end
	-- a hit
	S.stats.hits = S.stats.hits + 1
	local sig = tostring(price) .. ":" .. tostring(IsNum(qty) and qty or "?")
	local now = GetTime()
	if rec.sig == sig and rec.searchedAt and now - rec.searchedAt < Sc.RECHECK and not rec.dirty then
		for auctionID in pairs(rec.deals) do
			local d = S.deals[auctionID]
			if d then d.seen = now end -- (the row is as it was when its auctions were read: they stand)
		end
		return
	end
	rec.sig = sig
	if G.tracing then G.trace("HIT %s %s: lowest %s (x%s), buy at %s (%s), band %d", rec.ks, tostring(v.name), G.tv(price), G.tv(qty), G.tv(v.maxBuy), v.best, band) end
	Queue(rec)
end

-- the rows of the page in hand, a few per frame
local function LookAtRows()
	local n = 0
	local levelLo, levelHi = D.ROWS[S.band].req[1], D.ROWS[S.band].req[2]
	while S.rowAt <= #S.rows and n < Sc.PER_FRAME do
		local row = S.rows[S.rowAt]
		S.rowAt, n = S.rowAt + 1, n + 1
		local price = row.minPrice
		if IsNum(price) then
			if S.lastPrice and price < S.lastPrice then
				if not S.unsorted and G.tracing then G.trace("the rows are not cheapest first (%s after %s): every row of this band is looked at", G.tv(price), G.tv(S.lastPrice)) end
				S.unsorted = true
			end
			S.lastPrice = price
			if price > S.ceiling and not S.unsorted then
				-- cheapest first: nothing from here on can be a deal from the table
				S.stopped = true
				S.rowAt = #S.rows + 1
				break
			end
		end
		S.stats.rows = S.stats.rows + 1
		Look(row, S.band, S.pass)
		if G.tracing and S.tracedRows < 5 then
			-- (the first rows of each band, for the open questions: what a key carries, which levels come back)
			S.tracedRows = S.tracedRows + 1
			local k = row.itemKey or {}
			local name, _, quality, ilvl, req = C_Item.GetItemInfo(k.itemID or 0)
			local keyReq = C_AuctionHouse.GetItemKeyRequiredLevel and C_AuctionHouse.GetItemKeyRequiredLevel(k)
			G.trace("  row: %s %s lowest %s x%s own %s | quality %s ilvl %s requires %s (key says %s)", G.tv(k), tostring(name), G.tv(price), G.tv(row.totalQuantity),
				G.tv(row.containsOwnerItem), G.tv(quality), G.tv(ilvl), G.tv(req), G.tv(keyReq))
		end
		-- (how many rows came back from outside the levels asked: the answer to "does it filter by required level?")
		local req = row.itemKey and select(5, C_Item.GetItemInfo(row.itemKey.itemID or 0))
		if type(req) == "number" and req > 1 and (req < levelLo or (req > levelHi and S.band < #D.ROWS)) then S.stats.outside = S.stats.outside + 1 end
	end
end

-- rows put aside because the client had not loaded their item
local function RetryLoading()
	if #S.loading == 0 then return end
	local now, list, n = GetTime(), S.loading, 0
	S.loading = {} -- (Look puts a row back here when its item is still not loaded)
	for _, e in ipairs(list) do
		if e.at <= now and n < Sc.PER_FRAME then
			n = n + 1
			Look(e.row, e.band, e.pass, e.tries)
		else
			S.loading[#S.loading + 1] = e
		end
	end
end

-- a band's browse is over (complete: every row up to the band's price was read): keys of the band that were not
-- among the rows are gone, and their deals with them
local function BandDone(complete)
	G.releaseList("scan")
	-- (a band answered with no rows at all proves nothing gone: its deals age out by themselves. Nor does a band whose
	--  list another search replaced.)
	if (S.taken or 0) == 0 or S.foreign then complete = false end
	if complete then
		for ks, rec in pairs(S.keys) do
			if rec.band == S.band and rec.pass ~= S.pass and not rec.queued then
				if next(rec.deals) then
					if G.tracing then G.trace("GONE %s: no longer listed under the band's price", rec.ks) end
					DropDeals(rec)
				end
				S.keys[ks] = nil
			end
		end
	end
	if G.tracing then
		G.trace("BAND %d (%s) done%s: %d page(s), %d row(s) looked at, stopped at the band's price: %s, %d hit(s) to search, %d row(s) from outside its levels so far",
			S.band, Sc.bandText(S.band), complete and "" or " (cut short)", S.pages, S.rowAt - 1, tostring(S.stopped or false), #S.hits, S.stats.outside)
	end
	S.rows, S.rowAt = {}, 1
	S.phase = "search"
end

-- sending ---------------------------------------------------------------------------------
local function NextBand()
	local n = #D.ROWS
	for _ = 1, n do
		S.band = S.band + 1
		if S.band > n then
			S.band = 1
			if S.roundAt then
				S.round = S.round + 1
				S.lastRound = GetTime() - S.roundAt
				if G.tracing then G.trace("ROUND %d done in %.1f s: %d deal(s)", S.round, S.lastRound, Sc.count()) end
			end
			S.roundAt = GetTime()
		end
		S.roundAt = S.roundAt or GetTime()
		S.ceiling = V.rowBuy(D.ROWS[S.band])
		if S.ceiling > 0 then return true end
		-- (a band whose materials have no price yet, or are worth nothing: skipped)
	end
	S.band = 0
	return false
end

local function SendBrowse()
	if not NextBand() then
		S.idleUntil = GetTime() + 5 -- (no band has a price yet: look again in a few seconds)
		return
	end
	local lo, hi = Sc.levels(S.band)
	S.pass = S.pass + 1
	S.rows, S.rowAt, S.pages, S.stopped, S.unsorted, S.lastPrice, S.tracedRows = {}, 1, 0, false, false, nil, 0
	S.taken, S.foreign, S.firstKey = 0, false, nil
	S.phase = "wait"
	S.stats.browses = S.stats.browses + 1
	G.claimList("scan")
	G.take("browse", { band = S.band, onTimeout = function() BandDone(false) end })
	S.browseSent = G.state.sent
	if G.tracing then G.trace("SEND browse: band %d, required level %d to %d (0 = no limit), green+blue+purple weapons and armor, cheapest first; read up to %s", S.band, lo, hi, G.tv(S.ceiling)) end
	C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = BROWSE_SORTS, minLevel = lo, maxLevel = hi, filters = QUALITY_FILTERS, itemClassFilters = CLASS_FILTERS })
end

local function SendMore()
	S.phase = "wait"
	S.stats.pages = S.stats.pages + 1
	G.take("more", { band = S.band, onTimeout = function() BandDone(false) end })
	S.browseSent = G.state.sent
	if G.tracing then G.trace("SEND more rows of band %d (page %d)", S.band, S.pages + 1) end
	C_AuctionHouse.RequestMoreBrowseResults()
end

local function SendSearch(rec)
	S.stats.searches = S.stats.searches + 1
	rec.queued = nil
	local again = C_AuctionHouse.HasSearchResults and C_AuctionHouse.HasSearchResults(rec.key)
	G.take("search", { rec = rec, onTimeout = function()
		rec.searchedAt = GetTime() -- (not asked again at once; its old deals, if any, age out)
		if G.tracing then G.trace("no answer to the search of %s", rec.ks) end
	end })
	if G.tracing then G.trace("SEND search %s (%s)", rec.ks, again and "refresh" or "first search") end
	-- (as the game's own Buy tab: the first request for a key is a search, every later one a refresh; only a refresh is
	--  sure to go back to the server for a key the client already holds)
	if again then
		C_AuctionHouse.RefreshItemSearchResults(rec.key)
	else
		C_AuctionHouse.SendSearchQuery(rec.key, ITEM_SORTS, false)
	end
end

function Sc.on() return Core.get("scan") and true or false end

-- the scan was switched off: nothing of its is left holding the browse list or the request in flight (the materials'
-- reading waits for the list), and it starts with a fresh band when it is switched on again
local function StandDown()
	S.running = false
	G.releaseList("scan")
	local b = G.busy()
	if b and (b.who == "browse" or b.who == "more" or b.who == "search") then G.release(b.who) end
	S.phase, S.rows, S.rowAt, S.hits, S.loading = "next", {}, 1, {}, {}
	for _, rec in pairs(S.keys) do rec.queued = nil end
	if G.tracing then G.trace("the scan is off: it lets go of the browse list") end
end

-- every frame while the auction house is open (Gate.lua)
function Sc.update()
	if not S.open then return end
	if not Sc.on() then
		if S.running then StandDown() end
		return
	end
	S.running = true
	if S.phase == "rows" then
		LookAtRows()
		if S.rowAt > #S.rows then
			local full = C_AuctionHouse.HasFullBrowseResults()
			if not S.stopped and not full and not S.foreign and S.pages < Sc.MAX_PAGES then
				S.phase = "page"
			else
				BandDone(S.stopped or full)
			end
		end
	end
	RetryLoading()
	if G.busy() then return end
	if G.held() then return end -- (a purchase is on its way, Buy.lua: nothing else goes out until it is answered)
	if S.phase == "page" then
		if G.paced() then SendMore() end
		return
	end
	if S.phase == "wait" then S.phase = "next" end -- (its answer was given up on)
	if S.phase == "rows" then return end
	-- between bands: the materials first when their reading is close
	if P.dueIn() < Sc.STAND_BACK then return end
	if S.idleUntil and GetTime() < S.idleUntil then return end
	if not G.paced() then return end
	local rec = table.remove(S.hits, 1)
	if rec then
		SendSearch(rec)
	else
		SendBrowse()
	end
end

-- answers ---------------------------------------------------------------------------------
local function TakeRows(rows)
	for _, row in ipairs(rows or {}) do S.rows[#S.rows + 1] = row end
end

-- the first row's key, as text: tells one browse list from another
local function FirstKey(all)
	local row = all[1]
	return row and type(row.itemKey) == "table" and KeyText(row.itemKey) or nil
end

-- A browse event while no answer of ours is awaited. The game's own auction house window shares the browse list and
-- its events: it asks for more rows itself when its list is scrolled, and the player's own search replaces the list.
local function OnBrowseUnasked(added, all)
	if not S.open or not Sc.on() or S.band == 0 then return end
	local reading = S.phase == "rows" or S.phase == "page"
	if type(added) == "table" then
		-- more rows joined the list unasked: they are the band's next rows all the same
		if reading and not S.foreign and #added > 0 then
			TakeRows(added)
			S.taken = math.max(#all, (S.taken or 0) + #added)
			S.pages = S.pages + 1
			if S.phase == "page" then S.phase = "rows" end
			if G.tracing then G.trace("%d more row(s) of band %d arrived unasked (the game's own window asked): looked at too", #added, S.band) end
		end
		return
	end
	if (S.taken or 0) == 0 and #all > 0 and S.browseSent == G.state.sent and (reading or S.phase == "search") then
		-- our browse was answered with an empty list a moment ago and nothing has been asked since: these are its rows
		-- (the client can name an answer before its rows are there; quick start, "Searching")
		if G.tracing then G.trace("ANSWER browse band %d, late: %d row(s) after an empty list", S.band, #all) end
		S.rows, S.rowAt, S.stopped, S.unsorted, S.lastPrice = {}, 1, false, false, nil
		TakeRows(all)
		S.taken, S.firstKey, S.pages = #all, FirstKey(all), math.max(1, S.pages)
		S.phase = "rows"
		G.claimList("scan")
		return
	end
	if not reading or S.foreign then return end
	if #all >= (S.taken or 0) and FirstKey(all) == S.firstKey then
		-- the same list again (the client says so when item data arrives): any rows past those taken are new
		for i = (S.taken or 0) + 1, #all do S.rows[#S.rows + 1] = all[i] end
		S.taken = #all
		return
	end
	-- another search's list (the player searched in the game's own window): the rows in hand are still looked at, no
	-- further page is asked for, and nothing is concluded from what the band did not show
	S.foreign = true
	if S.phase == "page" then S.phase = "rows" end -- (Sc.update ends the band: the next page would be the other search's)
	if G.tracing then G.trace("the browse list was replaced by another search while band %d was read: no more pages of it this pass", S.band) end
end

local function OnBrowse(added)
	local b = G.busy()
	local all = C_AuctionHouse.GetBrowseResults() or {}
	if not b or (b.who ~= "browse" and b.who ~= "more") then return OnBrowseUnasked(added, all) end
	local full = C_AuctionHouse.HasFullBrowseResults()
	if b.who == "browse" then
		S.rows, S.rowAt = {}, 1
		TakeRows(all)
		S.taken, S.firstKey = #all, FirstKey(all)
	elseif type(added) == "table" then
		TakeRows(added) -- (the rows that came with ..._ADDED)
		S.taken = math.max(#all, (S.taken or 0) + #added)
	else
		-- (the whole list again: the rows past those already taken)
		for i = (S.taken or 0) + 1, #all do S.rows[#S.rows + 1] = all[i] end
		S.taken = #all
	end
	S.pages = S.pages + 1
	if G.tracing then G.trace("ANSWER %s band %d: %d row(s) in the list, %d to look at, full %s", b.who, S.band, #all, #S.rows - S.rowAt + 1, tostring(full)) end
	G.release(b.who)
	S.phase = "rows"
end

local function OnItemResults(itemKey, event)
	if type(itemKey) ~= "table" then return end
	local b = G.busy()
	local job = b and b.who == "search" and b.what.rec or nil
	local rec = S.keys[KeyText(itemKey)]
	if job and (rec == job or (not rec and itemKey.itemID == job.itemID)) then
		-- the answer to the search in flight
		Sc.readKey(job, event)
		G.release("search")
		return
	end
	-- a key searched earlier: its rows arriving late, or the server sending them again after a purchase
	if rec and rec.searchedAt then Sc.readKey(rec, event .. ", unasked") end
end

Core.on("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() OnBrowse(nil) end)
Core.on("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(added) OnBrowse(added or false) end)
Core.on("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey) OnItemResults(itemKey, "ITEM_SEARCH_RESULTS_UPDATED") end)
Core.on("ITEM_SEARCH_RESULTS_ADDED", function(itemKey) OnItemResults(itemKey, "ITEM_SEARCH_RESULTS_ADDED") end)
Core.on("AUCTION_HOUSE_BROWSE_FAILURE", function()
	local b = G.busy()
	if b and (b.who == "browse" or b.who == "more") then
		if G.tracing then G.trace("AUCTION_HOUSE_BROWSE_FAILURE for band %d", S.band) end
		G.release(b.who)
		BandDone(false)
	end
end)

G.add(Sc.update)
G.onOpen(function()
	local house = DF.House.current()
	if S.house ~= house then
		-- another auction house: nothing found at the last one counts here
		local stats = S.stats
		Reset()
		S.stats = stats
	end
	S.open, S.house = true, house
	S.band, S.phase, S.rows, S.rowAt, S.hits, S.loading, S.roundAt = 0, "next", {}, 1, {}, {}, nil
	for _, rec in pairs(S.keys) do rec.queued = nil end
end)
G.onClose(function()
	S.open = false
	S.phase, S.rows, S.rowAt = "next", {}, 1
end)

-- the deals -------------------------------------------------------------------------------
-- a deal as things stand now: its worth and profit at this moment's prices; `over` when it is no longer worth buying
-- at its buyout, `stale` when nobody has confirmed it for too long
function Sc.refresh(d)
	local v = Value(d.itemID)
	if v then
		d.worth, d.maxBuy, d.profit, d.best, d.kind, d.source, d.age = v.worth, v.maxBuy, v.worth - d.buyout, v.best, v.kind, v.source, v.age
		d.gross, d.cut = v.gross, v.cut
		d.over = d.buyout > v.maxBuy
	else
		d.over = true
	end
	d.stale = GetTime() - d.seen > Sc.FRESH
	return d
end

-- every deal, the most profit first (stale ones are dropped on the way)
function Sc.list()
	local out = {}
	for id, d in pairs(S.deals) do
		Sc.refresh(d)
		if d.stale or I.has(d.itemID) then
			S.deals[id] = nil
			local rec = S.keys[d.ks]
			if rec then rec.deals[id] = nil end
		elseif not d.over then
			out[#out + 1] = d
		end
	end
	table.sort(out, function(a, b)
		if a.profit ~= b.profit then return a.profit > b.profit end
		return a.auctionID < b.auctionID
	end)
	return out
end

function Sc.count()
	local n = 0
	for _ in pairs(S.deals) do n = n + 1 end
	return n
end

-- a deal is gone (bought, or the auction house said it is no longer there)
function Sc.drop(auctionID, recheck)
	local d = S.deals[auctionID]
	if not d then return end
	S.deals[auctionID] = nil
	local rec = S.keys[d.ks]
	if rec then
		rec.deals[auctionID] = nil
		if recheck then rec.dirty = true end -- (its row is read again at the next pass, whatever the browse says)
	end
end

function Sc.deal(auctionID) return S.deals[auctionID] end

-- an item put on the Ignore list (Ignore.lua): its deals go at once, and its searches waiting in line with them
I.onChange(function(itemID, ignored)
	if not ignored then
		-- (taken off the list: its rows are hits again at the next pass of their band)
		for _, rec in pairs(S.keys) do if rec.itemID == itemID then rec.sig, rec.dirty = nil, true end end
		return
	end
	for _, rec in pairs(S.keys) do
		if rec.itemID == itemID then DropDeals(rec) end
	end
	for i = #S.hits, 1, -1 do
		if S.hits[i].itemID == itemID then
			S.hits[i].queued = nil
			table.remove(S.hits, i)
		end
	end
end)

-- the state of the scan in one line (the window)
function Sc.statusText()
	if not Sc.on() then return "Scanning is off (/df scan on)." end
	if not S.open then return "The scan runs while the auction house is open." end
	local where
	if S.band == 0 then
		where = "waiting for material prices"
	else
		where = ("band %d of %d (level %s)"):format(S.band, #D.ROWS, Sc.bandText(S.band))
	end
	return ("Scanning %s. Round %d%s."):format(where, S.round + 1, S.lastRound and (", the last took " .. Core.duration(S.lastRound)) or "")
end

-- /df scan [on | off]
Core.command("scan", function(rest)
	local w = (rest or ""):lower():match("^%s*(%S*)")
	if w == "on" then Core.set("scan", true) elseif w == "off" then Core.set("scan", false) end
	local st = S.stats
	Print("Scan: %s. %s", Sc.on() and "on" or "off", Sc.statusText())
	Print("  This session: %d band browse(s), %d more page(s), %d listing row(s) looked at, %d search(es) of a hit. Deals now: %d.",
		st.browses, st.pages, st.rows, st.searches, Sc.count())
end, "/df scan on|off: look through the auction house for deals while it is open")

-- /df deals: the list in chat
Core.command("deals", function()
	local list = Sc.list()
	local warm = P.warmState()
	local Buy = DF.Buy
	Print("%d deal(s)%s:", #list, warm and "" or " (the warm-up is not done: nothing is bought yet)")
	for i, d in ipairs(list) do
		if i > 15 then Print("  ... and %d more", #list - 15) break end
		local why = warm and Buy and Buy.why(d) or nil -- (why a press would pass it over; the warm-up is said once, above)
		Print("  %s: buyout %s, worth %s (%s), profit %s%s", d.link or d.name or ("item " .. d.itemID), Core.money(d.buyout), Core.money(d.worth),
			d.best == "vendor" and "vendor" or V.sourceText(d), Core.money(d.profit), why and (". Not bought: " .. why) or "")
	end
end, "/df deals: the deals found, in chat")
