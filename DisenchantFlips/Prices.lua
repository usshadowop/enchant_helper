--[[
	Disenchant Flips  -  the materials' prices, read live at the auction house (loaded after House.lua; see the .toc)

	The owner's rule: live auction house data beats TradeSkillMaster's, which is always older. So while the auction house
	is open, every material is read every 15 seconds: one C_AuctionHouse.SearchForItemKeys for all 24 (up to 100 keys
	cost one request; quick start, section 5), answered at AUCTION_HOUSE_BROWSE_RESULTS_UPDATED with each item's lowest
	price and how many are listed. A request goes only when the game's gate is open (IsThrottledMessageSystemReady).

	The readings are saved per house (House.lua: your faction's, the neutral one), the last 40 of each material.

	A material's price, the first of these that exists (Prices.price):
	1. "live": the average of the house's readings of the last minute (the setting `average`, 60 s: the owner's choice in
	   0.2.0; 0.1.0 used 5 minutes), leaving out baits: a reading more than the bait guard (20%) under the median of
	   those readings. One cheap listing cannot move it (Item Sniper's AvgMinListed does the same).
	2. "last": the newest reading of that house, however old; its age goes with it.
	3. "tsm": TradeSkillMaster's DBMarket, for a material never read here (nobody had it listed, or never at this house).
	4. nil: no price; an item that needs it gets no disenchant value.

	Average scans (0.7.0, the owner's model): "start the session by doing an average scan that scans for whatever length
	of time our average is defined as ... then every x minutes based on our scan time value it will scan for that long
	to generate a new average." Two settings make it:
	* `average` (60 s): how long one average scan lasts. Its readings, 15 s apart, are averaged into the live price.
	* `matsEvery` (15 s to 15 minutes): how often a new average scan starts, start to start. While it is no longer than
	  the average and 15 s, the scans run into each other: a reading every 15 s and the live price is the average of the
	  last `average` seconds (as before 0.7.0; 15 s to start with). Longer, and the reading stops between scans: the
	  live price is the average of the last finished scan, kept until the next one finishes (P.liveRange). The first scan
	  starts when the auction house opens.

	The warm-up (the owner's idea): buying (Buy.lua) waits until a house has had readings for `warmup` seconds
	(180) in a row. A gap of more than 5 minutes between readings (P.GAP) starts it again; a quick trip to the mailbox
	does not. The gap is its own figure, not the price average: with the average at a minute, every trip to the mailbox
	would start the warm-up again.

	The request goes through Gate.lua (0.4.0): one request of the addon's in flight at a time, shared with the scanner
	(Scan.lua). The materials go first when their 15 seconds are up; while the scanner is reading a band's pages the
	browse list is its own, and the reading waits for the band (a second or two).

	Not checked in the game yet: that one SearchForItemKeys with level-0 keys answers every material (Item Sniper's
	market scan reads commodities this way), and that nothing else on the auction house fires the same event first
	(an answer with none of the materials in it is not taken as ours; an empty list is waited on for a second for its
	rows, P.EMPTY, and is no reading for the warm-up, 0.5.1).
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local D = DF.Data
local G = DF.Gate

local P = {}
DF.Prices = P

P.EVERY = 15     -- seconds between readings while the auction house is open, to start with (the setting matsEvery)
P.GAP = 300      -- a longer gap between readings starts the warm-up again (longer when the readings are further apart: P.gap)
P.EMPTY = 1      -- an answer with no rows at all is waited on this long for its rows (they can come after the event)
P.TIMEOUT = G.TIMEOUT -- an answer not here by then is given up on (Gate.lua)
P.KEEP = 50      -- readings kept per material and house (a 10-minute average scan is 41)

local SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }

local S = { open = false, nextAt = 0 }
P.state = S

local function db() return Core.db() end
local function now() return time() end

-- seconds from the start of one average scan to the start of the next (the setting `matsEvery`, 0.6.0)
function P.every()
	local n = tonumber(db() and db().matsEvery) or P.EVERY
	return math.max(P.EVERY, n)
end

-- seconds: how long an average scan lasts, and in the running mode how far back the live price reaches (`average`)
function P.window() return tonumber(db() and db().average) or 60 end

-- true: average scans with a pause between them; false: readings every 15 s, the price a running average
function P.bursting() return P.every() > P.window() + P.EVERY end

-- the readings that make the live price, as time() seconds: from, to (nil: none counts as live)
function P.liveRange(house)
	house = house or DF.House.current()
	local t = now()
	if not P.bursting() then return t - P.window(), t end
	-- (the last finished scan, until the next one is due to have ended, and a minute more: after a longer time away
	--  from the auction house it is old, and the scan running now, or the last price read with its age, counts)
	local done = S.done and S.done[house]
	if done and t - done.to <= P.every() + 60 then return done.from, done.to end
	local b = S.burst
	if S.open and b and b.house == house and not b.closed then return b.from, t end -- (the scan running now: so far)
	return nil
end

-- seconds: a gap between readings longer than this starts the warm-up again. Five minutes, or twice the time between
-- readings and a little more when that is longer (with readings 5 minutes apart, every gap would restart it).
function P.gap()
	return math.max(P.GAP, 2 * P.every() + 30)
end

-- the readings of a house: { [itemID] = { { t = time(), p = copper, q = listed }, ... } }
function P.readings(house)
	local all = db().prices
	house = house or DF.House.current()
	all[house] = all[house] or {}
	return all[house]
end

-- note one reading (an answer at the auction house; tests)
function P.note(itemID, price, qty, house)
	house = house or DF.House.current()
	local list = P.readings(house)
	list[itemID] = list[itemID] or {}
	local r = list[itemID]
	r[#r + 1] = { t = now(), p = price, q = qty }
	while #r > P.KEEP do table.remove(r, 1) end
end

-- the warm-up of a house: when its unbroken run of readings started, and the last reading
local function Warm(house)
	local w = db().warm
	w[house] = w[house] or {}
	return w[house]
end
-- the gap that breaks the run: P.gap() while the auction house stayed open, but the plain five minutes when the last
-- reading came before this visit opened (time away from the auction house is not waiting for the next reading)
local function Broken(w, t)
	if not w.last then return true end
	local limit = (S.openedAt and w.last < S.openedAt) and P.GAP or P.gap()
	return t - w.last > limit
end
local function AnswerArrived(house)
	local w, t = Warm(house), now()
	if not w.since or Broken(w, t) then w.since, w.n = t, 0 end
	w.n = (w.n or 0) + 1
	w.last = t
	if S.burst and S.burst.house == house then S.burst.n, S.burst.lastAt = (S.burst.n or 0) + 1, t end
end

-- Seconds until the first average scan of this run of readings is done (0: done), 0.8.0, the owner's ask: "don't allow
-- buying until the initial average scan is done". With the scans running into each other, the run must have lasted
-- the average's length; with pauses, a scan must have finished since the run began (S.done, after its last answer).
local function ScanLeft(house, w, t)
	local avg = P.window()
	if not w.since or Broken(w, t) then
		if P.bursting() and S.burst and S.burst.house == house and not S.burst.closed and S.open then
			return math.max(1, S.burst.startT + avg - GetTime())
		end
		return avg
	end
	if not P.bursting() then return math.max(0, avg - (t - w.since)) end
	local d = S.done and S.done[house]
	if d and d.to >= w.since then return 0 end
	local b = S.burst
	if b and b.house == house and not b.closed then
		return math.max(1, b.startT + avg - GetTime()) -- (1 s at least: the last answer is still to come)
	end
	return math.max(0, (S.nextAt or 0) - GetTime()) + avg
end

-- done?, seconds so far, seconds needed, seconds left. Done takes the warm-up's time (`warmup`), the first average scan
-- (0.8.0) and two readings at least (with readings far apart, one reading would otherwise be the whole warm-up, and the
-- bait guard needs others to compare with).
function P.warmState(house)
	house = house or DF.House.current()
	local w, t, need = Warm(house), now(), db().warmup or 180
	local scan = ScanLeft(house, w, t)
	if not w.since or Broken(w, t) then return false, 0, need, math.max(need, scan) end
	local done = t - w.since
	local left = math.max(need - done, scan, 0)
	return left <= 0 and (need <= 0 or (w.n or 2) >= 2), done, need, left
end

-- seconds the warm-up still has to run (0: done), and whether the first average scan is what it waits for
function P.warmLeft(house)
	house = house or DF.House.current()
	local ok, done, need, left = P.warmState(house)
	if ok then return 0, false end
	local w, t = Warm(house), now()
	return math.max(1, left), ScanLeft(house, w, t) >= math.max(0, need - done)
end

-- a time left as m:ss ("2:45", "0:09")
function P.clock(sec)
	sec = math.max(0, math.ceil(sec))
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

-- the state at the top of the window (0.8.0, the owner's ask): "Warming up 2:45" or "Live", and the time since the last
-- average scan finished ("last scan 3 min ago"; with no pauses, the last reading). state: "closed" / "warming" / "live".
function P.liveState(house)
	house = house or DF.House.current()
	local state, text
	if not S.open then
		state, text = "closed", "Not live"
	else
		local left = P.warmLeft(house)
		if left > 0 then state, text = "warming", "Warming up " .. P.clock(left)
		else state, text = "live", "Live" end
	end
	local ago
	if P.bursting() then
		local a = P.lastScan(house)
		if a then ago = ("last scan %s ago"):format(Core.age(a))
		elseif S.open and S.burst and not S.burst.closed then ago = "first scan running" end
	else
		local w = Warm(house)
		if w.last then ago = ("last reading %s ago"):format(Core.age(now() - w.last)) end
	end
	return state, text, ago
end

local function Median(values)
	local s = {}
	for i, v in ipairs(values) do s[i] = v end
	table.sort(s)
	local n = #s
	if n == 0 then return nil end
	if n % 2 == 1 then return s[(n + 1) / 2] end
	return (s[n / 2] + s[n / 2 + 1]) / 2
end

-- price, kind ("live" / "last" / "tsm"), age in seconds (nil for TSM), readings it was made from
function P.price(itemID, house)
	house = house or DF.House.current()
	local list = P.readings(house)[itemID]
	local t = now()
	local from, to = P.liveRange(house)
	if list and #list > 0 then
		local recent = {}
		if from then
			for _, r in ipairs(list) do
				if r.t >= from and r.t <= to then recent[#recent + 1] = r.p end
			end
		end
		local newest = list[#list]
		if #recent > 0 then
			local m = Median(recent)
			local floor = m * (1 - (db().guard or 20) / 100)
			local sum, n = 0, 0
			for _, v in ipairs(recent) do
				if v >= floor then sum, n = sum + v, n + 1 end
			end
			return math.floor(sum / n + 0.5), "live", t - newest.t, n
		end
		return newest.p, "last", t - newest.t, 1
	end
	local tsm = _G.TSM_API and _G.TSM_API.GetCustomPriceValue
	if tsm then
		local ok, v = pcall(tsm, "DBMarket", "i:" .. itemID)
		if ok and type(v) == "number" and v > 0 then return v, "tsm", nil, 0 end
	end
	return nil
end

-- the request -----------------------------------------------------------------------
local keys
local function Keys()
	if not keys then
		keys = {}
		for _, id in ipairs(D.MAT_ORDER) do keys[#keys + 1] = C_AuctionHouse.MakeItemKey(id) end
	end
	return keys
end

local function Send()
	local house = DF.House.current()
	G.take("materials", { house = house, onTimeout = function() S.timeouts = (S.timeouts or 0) + 1 end })
	local t = GetTime()
	S.sentAt = t
	S.sent = (S.sent or 0) + 1
	if not P.bursting() then
		S.burst = nil
		S.nextAt = t + P.EVERY
	else
		local b = S.burst
		if not b or b.closed or b.house ~= house then
			-- a new average scan starts with this reading
			b = { house = house, from = now(), startT = t, n = 0, sends = 0 }
			S.burst = b
			if G.tracing then G.trace("AVERAGE SCAN starts (%s): %s of readings, the next scan %s after this one starts", house, Core.duration(P.window()), Core.duration(P.every())) end
		end
		-- (the readings keep to the scan's 15 s marks, so a reading the gate held back a moment does not cost one)
		-- (marks already past, because the scanner or a purchase held the gate, are stepped over, not sent back to back)
		b.sends = b.sends + 1
		local nextT = b.startT + b.sends * P.EVERY
		while nextT <= t + 1 do
			b.sends = b.sends + 1
			nextT = b.startT + b.sends * P.EVERY
		end
		if nextT <= b.startT + P.window() + 0.01 then
			S.nextAt = nextT
		else
			-- (this was the scan's last reading: the next scan starts `matsEvery` after this one started)
			b.last = true
			S.nextAt = b.startT + P.every()
		end
	end
	if G.tracing then G.trace("SEND materials: SearchForItemKeys, %d keys (%s)", #D.MAT_ORDER, house) end
	C_AuctionHouse.SearchForItemKeys(Keys(), SORTS)
end

-- seconds until the next reading is due (0 or less: due now); a long time with the auction house shut
function P.dueIn()
	if not S.open then return 1e9 end
	return S.nextAt - GetTime()
end

-- every frame while the auction house is open (Gate.lua): send when due, the gate is open and the browse list is free
function P.update()
	if not S.open then return end
	local b = G.busy()
	if b and b.who == "materials" and b.what.emptyAt and GetTime() - b.what.emptyAt >= P.EMPTY then
		-- the list stayed empty: none of the materials is listed here. An answer, but no reading.
		G.release("materials")
		S.answers = (S.answers or 0) + 1
		S.lastGot = 0
		if G.tracing then G.trace("ANSWER materials: the list stayed empty for %.1f s, so none of the materials is listed", P.EMPTY) end
	end
	local cur = S.burst
	if cur and cur.last and not cur.closed and not (b and b.who == "materials") then
		-- the scan's last answer is in (or given up on): its readings are now the live price, until the next scan ends
		cur.closed = true
		S.done = S.done or {}
		if (cur.n or 0) > 0 then S.done[cur.house] = { from = cur.from, to = cur.lastAt or now(), n = cur.n } end
		if G.tracing then G.trace("AVERAGE SCAN done (%s): %d readings", cur.house, cur.n or 0) end
	end
	if GetTime() < S.nextAt then return end
	if not G.listFree("materials") or not G.free() then return end
	Send()
end

-- how long ago the last average scan finished here, and how many readings it had (nil: none yet this session)
function P.lastScan(house)
	local d = S.done and S.done[house or DF.House.current()]
	if not d then return nil end
	return now() - d.to, d.n
end

-- the scans in a few words, for the window: "average of the last 1 min" / "average of a 1 min scan every 5 min"
function P.shortText()
	if not P.bursting() then return ("average of the last %s"):format(Core.duration(P.window())) end
	return ("average of a %s scan every %s"):format(Core.duration(P.window()), Core.duration(P.every()))
end

-- what the material reading is doing now, for the window (nil when the auction house is closed)
function P.scanNow()
	if not S.open then return nil end
	if not P.bursting() then return "reading every 15 s" end
	local b = S.burst
	if b and not b.closed then return ("average scan running, %d of %d readings"):format(b.n or 0, math.floor(P.window() / P.EVERY) + 1) end
	local wait = (S.nextAt or 0) - GetTime()
	if wait <= 0 then return "average scan starting" end
	return ("next average scan in %s"):format(Core.age(wait))
end

-- the live price's reach in words: "the average of the last 1 min" or "the average of a 1 min scan, a new one every 5 min"
function P.liveText()
	if not P.bursting() then return ("the average of the last %s (a reading every 15 s)"):format(Core.duration(P.window())) end
	local text = ("the average of a %s scan, a new one every %s"):format(Core.duration(P.window()), Core.duration(P.every()))
	local ago, n = P.lastScan()
	if ago then text = text .. (" (the last: %d readings, finished %s ago)"):format(n, Core.age(ago)) end
	return text
end

-- the answer: each material's lowest price and how many are listed
function P.onResults()
	local b = G.busy()
	if not b or b.who ~= "materials" then return end
	local w = b.what
	local rows = C_AuctionHouse.GetBrowseResults() or {}
	local got, mats = 0, 0
	for _, row in ipairs(rows) do
		local key = row.itemKey
		local id = key and key.itemID
		local p, q = row.minPrice, row.totalQuantity
		if id and D.MATS[id] then
			mats = mats + 1
			if not Core.IsSecret(p) and not Core.IsSecret(q) and type(p) == "number" and type(q) == "number" and p > 0 and q > 0 then
				P.note(id, p, q, w.house)
				got = got + 1
			end
		end
	end
	if mats == 0 then
		-- Not ours (someone else's search answered first: keep waiting, Gate.TIMEOUT gives up on it), or an empty list.
		-- The client can announce a list before its rows are there (quick start, "Searching"), so an empty one is waited
		-- on for P.EMPTY seconds (P.update); still empty then, none of the materials is listed.
		if #rows == 0 then w.emptyAt = w.emptyAt or GetTime() end
		if G.tracing then G.trace("ANSWER browse list, %d rows, none a material: not the materials' answer yet, still waiting", #rows) end
		return
	end
	G.release("materials")
	S.answers = (S.answers or 0) + 1
	S.lastGot = got
	if G.tracing then G.trace("ANSWER materials: %d rows, %d materials named, %d with a price", #rows, mats, got) end
	if got > 0 then AnswerArrived(w.house) end -- (an answer with no price in it is no reading: the warm-up does not count it)
end

G.add(P.update)
-- the scan settings changed: the running scan goes on under the new ones; between scans, the next one is due
-- `matsEvery` after the last one started (at once, when that is past or the scans now run into each other)
Core.onSet(function(key)
	if (key ~= "matsEvery" and key ~= "average") or not S.open then return end
	local b = S.burst
	if not P.bursting() then
		S.nextAt = math.min(S.nextAt, (S.sentAt or 0) + P.EVERY)
	elseif b and b.last then
		S.nextAt = b.startT + P.every()
	elseif b and not b.last and S.sentAt then
		S.nextAt = S.sentAt + P.EVERY
	end
end)
G.onOpen(function()
	local house = DF.House.current()
	local b = S.burst
	-- (a scan whose last reading went out before closing is finished; one cut short earlier is thrown away)
	if b and b.last and not b.closed then
		b.closed = true
		S.done = S.done or {}
		if (b.n or 0) > 0 then S.done[b.house] = { from = b.from, to = b.lastAt or now(), n = b.n } end
	end
	if b and not b.closed then S.burst, b = nil, nil end
	S.open, S.nextAt, S.openedAt = true, 0, now()
	-- a new scan starts at once, unless the last one here is recent enough that the next is not due yet and its
	-- first reading comes within the warm-up's 5 minutes of the last one (waiting longer would break the warm-up)
	local w = Warm(house)
	if P.bursting() and b and b.house == house and w.last then
		local wait = b.startT + P.every() - GetTime()
		if wait > 0 and wait + (now() - w.last) <= P.GAP then S.nextAt = b.startT + P.every() end
	end
end)
G.onClose(function() S.open = false end)
Core.on("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() P.onResults() end)

-- chat -------------------------------------------------------------------------------
local KIND = { live = "live", last = "last read", tsm = "TSM" }
function P.kindText(kind, age, n)
	if kind == "live" then return ("live, %d reading%s"):format(n or 0, n == 1 and "" or "s") end
	if kind == "last" then return ("last read %s ago"):format(Core.age(age)) end
	return KIND[kind] or "?"
end

-- how many materials have a live price here, an older one, TSM's, none
function P.counts()
	local live, last, tsm, none = 0, 0, 0, 0
	for _, id in ipairs(D.MAT_ORDER) do
		local _, kind = P.price(id)
		if kind == "live" then live = live + 1 elseif kind == "last" then last = last + 1 elseif kind == "tsm" then tsm = tsm + 1 else none = none + 1 end
	end
	return live, last, tsm, none
end

-- the warm-up in a few words: "done", "40 of 180 s"
function P.warmText(house)
	local done = P.warmState(house)
	if done then return "done" end
	local left, scan = P.warmLeft(house)
	return ("%s left%s"):format(P.clock(left), scan and ", the first average scan" or "")
end

-- one line for /df help: how many materials have a live price here, and the warm-up
function P.statusLine()
	local live, last, tsm, none = P.counts()
	return ("Materials at the %s: %d live, %d last read earlier, %d from TSM, %d with no price. Warm-up: %s."):format(
		DF.House.name(), live, last, tsm, none, P.warmText())
end

-- /df prices
Core.command("prices", function()
	Print("Material prices at the %s (%s; live: %s):", DF.House.name(),
		S.open and "the auction house is open" or "read when the auction house is open", P.liveText())
	for _, id in ipairs(D.MAT_ORDER) do
		local p, kind, age, n = P.price(id)
		Print("  %s: %s%s", D.MATS[id], p and Core.money(p) or "no price", p and (" (" .. P.kindText(kind, age, n) .. ")") or "")
	end
end, "/df prices: every material's price and where it comes from")

-- /df check: what the client calls each material's item ID (they come from Wowhead's Forever database)
Core.command("check", function()
	local wrong, unknown = 0, 0
	for _, id in ipairs(D.MAT_ORDER) do
		local name = C_Item.GetItemInfo(id)
		if not name then
			unknown = unknown + 1
			if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
		elseif name ~= D.MATS[id] then
			wrong = wrong + 1
			Print("  %d: the client says %s, the addon expects %s", id, name, D.MATS[id])
		end
	end
	Print("Check: %d materials, %d named as expected, %d differ, %d not loaded yet%s.", #D.MAT_ORDER, #D.MAT_ORDER - wrong - unknown, wrong, unknown,
		unknown > 0 and " (run /df check again in a moment)" or "")
end, "/df check: compare each material's item ID with the name the client gives")
