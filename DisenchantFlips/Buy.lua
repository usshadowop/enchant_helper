--[[
	Disenchant Flips  -  press to buy (loaded after Scan.lua; see the .toc)

	The game lets no addon buy by itself: C_AuctionHouse.PlaceBid runs only inside a key press, a mouse click or a
	wheel tick (quick start, section 3). So the scanner finds and prices the deals (Scan.lua), and each press buys one:
	the deal with the most profit that may be bought right now. As in Item Sniper, the press does nothing but that one
	call, on what is already cached.

	A press comes from:
	* the key bound to "Disenchant Flips: buy the best deal" (Bindings.xml; Esc > Options > Keybindings > AddOns, or
	  /df key F8);
	* the Buy button in the window, or a click on a row of the Deals list (that buys the row clicked);
	* the mouse wheel while the auction house is open, when "Mouse wheel buys" is ticked (off to start with): each
	  tick is a press. The wheel is bound to a button of ours while the auction house is open and given back when it
	  closes; bindings cannot change in combat, so a change waits for its end.

	A deal is bought only when (Buy.why says which of these stands in the way):
	* buying is on, the auction house is open, and its warm-up is done (Prices.warmState);
	* the deal was found at this auction house, was seen in the last 3 minutes, and its buyout is still at or under its
	  buy price at this moment's material prices (Scan.refresh);
	* its worth comes from the auction house's own prices: live ones, or readings no older than half an hour. A deal
	  whose worth leans on TradeSkillMaster is listed but not bought, unless "Buy on TradeSkillMaster values" is ticked
	  (the owner's rule: live auction house data beats TSM's). The vendor's price is certain, so a deal the vendor pays
	  more for is bought whatever the material prices come from;
	* its profit is at least "Least profit", its buyout at most "Most for one item", and with it the session's spending
	  stays within "Most per session" (since login or /reload; 0 turns a limit off);
	* you have the gold.
	Your own auctions, and those of other characters on your account, never become deals (Scan.readKey).
	An auction whose buyout the auction house refused is passed over for 10 minutes (half a minute when the refusal
	was no fault of the auction: busy, no answer, not enough gold), so the next press goes to the next deal.

	One purchase at a time: a press while one is on its way does nothing. While it is on its way nothing else of ours
	is sent (Gate.hold). Its answer is AUCTION_HOUSE_PURCHASE_COMPLETED(auctionID): remembered in the saved list
	(DisenchantFlipsDB.bought: the link, what was paid, what it was worth, where, when) and counted to the session.
	AUCTION_HOUSE_SHOW_ERROR while it is open: not bought (gone, most likely); the deal is dropped and its item read
	again. No answer in 3 seconds: given up on, read again; should its completion still come it is counted.
	The press does not wait for the game's request gate (Item Sniper's does not either); if the game says it dropped
	the request (AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED), the deal stays for the next press.

	What is bought comes by mail (seen in the game with Item Sniper).

	0.6.0, the owner's ask: a warning before buying an item that TradeSkillMaster has no disenchant value for at all
	(some greens cannot be disenchanted), or whose value here is far over TSM's (Value.warning; the settings warnNoTSM
	and warnOverTSM). The press that would buy it opens a question instead (B.ask): Buy anyway (that click buys it, a
	click being a press too; the item is not asked about again this session), Don't buy (the item is passed over this
	session; Escape does the same), or Ignore item (put on the Ignore list for good, Ignore.lua). Items on the Ignore
	list are never bought.

	Not checked in the game yet: all of it. The call and the events are Item Sniper's, which buys gear this way.
	/df trace on writes down every press with the state of the game's request gate, and every answer.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local P, G, Sc, H, V, I, Se = DF.Prices, DF.Gate, DF.Scan, DF.House, DF.Value, DF.Ignore, DF.Session

local B = {}
DF.Buy = B

B.PENDING = 3      -- seconds before an unanswered purchase is given up on (Item Sniper's)
B.OLD = 1800       -- seconds: a deal resting on material prices read longer ago than this is not bought
B.KEEP = 1000      -- purchases remembered (the oldest go)
B.SAY = 3          -- seconds between two "nothing bought" lines in chat (the wheel ticks fast)
B.REFUSED = 600    -- seconds an auction is passed over after the auction house refused its buyout
B.RETRY = 30       -- seconds, when the refusal was no fault of the auction (busy, no answer, not enough gold)
B.LATE = 60        -- seconds a purchase given up on still counts: against the session's limit, and if its answer comes
B.BINDING = "DISENCHANTFLIPS_BUY"

local S = {
	pending = nil,   -- the purchase on its way: { id, at, price, how, deal }
	late = {},       -- auction number -> a purchase given up on (its completion may still come)
	refused = {},    -- auction number -> { untilAt, why }: not bid on again before then
	warn = nil,      -- the question open before a purchase (0.6.0): { auctionID, itemID, text }
	okItems = {},    -- item ID -> true: "Buy anyway" this session, not asked about again
	noItems = {},    -- item ID -> true: "Don't buy" this session
	spent = 0, count = 0, profit = 0, -- the open session (Session.lua keeps it; 0.9.0: until it is tapped out or ended)
	presses = 0, idle = 0, saidAt = -100,
}
B.state = S

local function IsNum(x) return type(x) == "number" and not Core.IsSecret(x) end

-- the limits ------------------------------------------------------------------------------
-- a money setting in copper (the settings are in gold or silver); nil when it is 0: no limit
local function Copper(key, unit)
	local v = tonumber(Core.get(key)) or 0
	if v <= 0 then return nil end
	return math.floor(v * unit + 0.5)
end
function B.capItem() return Copper("capItem", 10000) end
function B.capSession() return Copper("capSession", 10000) end
function B.minProfit() return Copper("minProfit", 100) or 0 end

-- what the session's limit has left; nil: no limit. The purchase on its way counts, and so does one given up on
-- (an error, no answer) for as long as its completion may still come: it may have gone through all the same.
function B.sessionLeft()
	local cap = B.capSession()
	if not cap then return nil end
	local open, now = S.pending and S.pending.price or 0, GetTime()
	for _, p in pairs(S.late) do
		if now - p.at <= B.LATE then open = open + p.price end
	end
	return cap - S.spent - open
end

-- an auction the auction house would not sell a moment ago: why, while it is still passed over
local function Refused(auctionID)
	local r = S.refused[auctionID]
	if not r then return nil end
	if GetTime() >= r.untilAt then
		S.refused[auctionID] = nil
		return nil
	end
	return r.why
end
local function Refuse(auctionID, seconds, why)
	S.refused[auctionID] = { untilAt = GetTime() + seconds, why = why }
end

-- (0.9.0) between sessions nothing is bought
local function NoSession()
	return ("no session is open: press Start session %d (the Buy button, or /df session start)"):format(Se.nextNumber())
end

-- why a deal is not bought right now; nil when it may be. The deal is one from Scan.list() (valued a moment ago).
function B.why(d)
	if not Core.get("buy") then return "buying is off (/df buy on)" end
	if not G.isOpen() then return "the auction house is not open" end
	if not Se.current() then return NoSession() end
	if not P.warmState() then return "the warm-up is not done (" .. P.warmText() .. ")" end
	if d.house ~= H.current() then return "it was found at the other auction house" end
	if d.stale then return "it has not been seen for too long" end
	if I.has(d.itemID) then return "it is on your Ignore list (/df ignore)" end
	if S.noItems[d.itemID] then return "you chose not to buy it after its warning (this session; /df ignore to leave it out for good)" end
	if d.over then return "it is no longer under its buy price" end
	if d.best ~= "vendor" then
		if (d.source == "tsm" or d.kind == "tsm") and not Core.get("buyTSM") then
			return "its worth leans on TradeSkillMaster (listed, not bought)"
		end
		-- (age: the oldest reading among its materials, whatever the others' prices come from)
		if (d.age or 0) > B.OLD then return "its material prices were read " .. Core.age(d.age) .. " ago" end
	end
	local refused = Refused(d.auctionID)
	if refused then return refused end
	local least = B.minProfit()
	if d.profit < least then return ("its profit is under the least profit (%s)"):format(Core.money(least)) end
	local capItem = B.capItem()
	if capItem and d.buyout > capItem then return ("it costs more than the most for one item (%s; /df cap item)"):format(Core.money(capItem)) end
	local left = B.sessionLeft()
	if left and d.buyout > left then
		return ("the session's limit has %s left of %s (/df cap session)"):format(Core.money(math.max(0, left)), Core.money(B.capSession()))
	end
	local gold = GetMoney()
	if IsNum(gold) and d.buyout > gold then return "not enough gold" end
	return nil
end

-- the deal the next press buys: the most profit first. Or nil and why not: the one reason when every deal has the
-- same, else the commonest
function B.next()
	local list = Sc.list()
	local counts, order = {}, {}
	for _, d in ipairs(list) do
		local why = B.why(d)
		if not why then return d end
		if not counts[why] then
			counts[why] = 0
			order[#order + 1] = why
		end
		counts[why] = counts[why] + 1
	end
	if #list == 0 then
		if not Core.get("buy") then return nil, "buying is off (/df buy on)" end
		if not G.isOpen() then return nil, "the auction house is not open" end
		if not Se.current() then return nil, NoSession() end
		if not P.warmState() then return nil, "the warm-up is not done (" .. P.warmText() .. "), and no deals yet" end
		return nil, "no deals at the moment"
	end
	if #order == 1 then return nil, order[1] end
	local top = order[1]
	for _, why in ipairs(order) do if counts[why] > counts[top] then top = why end end
	return nil, ("none of the %d deals may be bought: for %d, %s; hover the others in the window for why"):format(#list, counts[top], top)
end

-- purchases -------------------------------------------------------------------------------
local function DealName(d) return d.link or d.name or ("item " .. tostring(d.itemID)) end

-- an unanswered purchase is given up on; old leftovers go
local function Expire()
	local now = GetTime()
	local p = S.pending
	if p and now - p.at > B.PENDING then
		S.pending = nil
		S.late[p.id] = p
		G.unhold()
		Sc.drop(p.id, true)
		Refuse(p.id, B.RETRY, "the auction house did not answer its buyout a moment ago")
		if G.tracing then G.trace("no answer to the buyout of auction %s in %d s: given up on, its item is read again", G.tv(p.id), B.PENDING) end
		Print("The auction house did not answer the buyout of %s. Looking again.", DealName(p.deal))
	end
	for id, l in pairs(S.late) do
		if now - l.at > B.LATE then S.late[id] = nil end
	end
	for id, r in pairs(S.refused) do
		if now >= r.untilAt then S.refused[id] = nil end
	end
end

-- inside a key press, click or wheel tick: the one restricted call
local function Send(d, how)
	local cur = Se.current()
	S.pending = { id = d.auctionID, at = GetTime(), price = d.buyout, how = how, session = cur and cur.n,
		deal = { itemID = d.itemID, link = d.link, name = d.name, quality = d.quality, worth = d.worth, profit = d.profit, best = d.best,
			kind = d.kind, source = d.source, house = d.house, band = d.band } }
	S.late[d.auctionID] = nil -- (an earlier try at this auction that was given up on: this one stands for it now)
	G.hold(B.PENDING) -- nothing else of ours goes out until it is answered
	if G.tracing then
		local busy = G.busy()
		G.trace("PRESS (%s): buyout of auction %s, %s, for %s (worth %s, %s); the game's gate is %s, our request in flight: %s, %.2f s since our last request",
			how, G.tv(d.auctionID), tostring(d.name), G.tv(d.buyout), G.tv(d.worth), tostring(d.best),
			C_AuctionHouse.IsThrottledMessageSystemReady() and "open" or "shut", busy and busy.who or "none", G.sinceSend())
	end
	C_AuctionHouse.PlaceBid(d.auctionID, d.buyout)
	if DF.Window then DF.Window.refresh() end
	return true
end

-- the warning before a purchase (0.6.0) ---------------------------------------------------
-- what the question says about a deal, or nil when it is bought without one
function B.warning(d)
	if not d or S.okItems[d.itemID] then return nil end
	return V.warning(d)
end

local warnFrame -- (made below, with the window's other frames' look)

-- open the question for a deal instead of buying it
function B.ask(d, text)
	S.warn = { auctionID = d.auctionID, itemID = d.itemID, link = d.link, name = d.name, buyout = d.buyout, profit = d.profit, text = text }
	if G.tracing then G.trace("ASK before auction %s, %s: %s", G.tv(d.auctionID), tostring(d.name), text) end
	if warnFrame then warnFrame.show(S.warn) end
	if DF.Window then DF.Window.refresh() end
end

local function CloseQuestion()
	S.warn = nil
	if warnFrame then warnFrame:Hide() end
	if DF.Window then DF.Window.refresh() end
end

-- put the question away unanswered (the auction house shut, the interface hidden): the item is asked about again
function B.dismiss()
	if not S.warn then return end
	CloseQuestion()
end

-- seconds the "Buy anyway" button waits after the question opens: a second click of a quick double click on the Buy
-- button or a row (the question can open under the pointer) does not buy before the warning was read
B.ASK_DELAY = 0.75

-- the answers. "Buy anyway" runs inside the click on its button, a press: it may buy.
function B.answer(choice)
	local w = S.warn
	if not w then return false end
	CloseQuestion()
	local name = w.link or w.name or ("item " .. tostring(w.itemID))
	if choice == "ignore" then
		I.add(w.itemID, w.link, w.name)
		Print("Ignoring %s: never a deal, never bought. Untick it in the Ignore list (/df ignore) to bring it back.", name)
		return false
	elseif choice ~= "buy" then
		S.noItems[w.itemID] = true
		Print("Not buying %s this session.", name)
		return false
	end
	S.presses = S.presses + 1
	Expire()
	if S.pending then Print("Not bought: a purchase is on its way.") return false end
	local d = Sc.deal(w.auctionID)
	if not d then Print("Not bought: %s is no longer on the list.", name) return false end
	Sc.refresh(d)
	local why = B.why(d)
	if why then Print("Not bought: %s.", why) return false end
	-- (not asked about again this session once the answer has bought one; a refused answer leaves it asked about)
	local sent = Send(d, "warning")
	if sent then S.okItems[w.itemID] = true end
	return sent
end

-- a press of the key, the Buy button or a wheel tick: the best deal that may be bought. True when a buyout was sent.
function B.press(how)
	how = how or "key"
	S.presses = S.presses + 1
	Expire()
	if S.warn then
		-- (a question is open: the press waits for its answer)
		S.idle = S.idle + 1
		local now = GetTime()
		if now - S.saidAt >= B.SAY then
			S.saidAt = now
			Print("Answer the question about %s first.", S.warn.link or S.warn.name or "the last deal")
		end
		if warnFrame then
			if not warnFrame:IsShown() then warnFrame.show(S.warn) end
			if not warnFrame:IsVisible() then
				-- (the interface is hidden, Alt-Z: the question cannot be seen or answered; put it away)
				Print("Nothing bought: the question about %s cannot be seen with the interface hidden.", S.warn.link or S.warn.name or "the last deal")
				B.dismiss()
			end
		end
		return false
	end
	if S.pending or (S.droppedAt and GetTime() - S.droppedAt < 0.3) then
		-- (one purchase at a time; and not the same press again when the game dropped its buyout on the spot: a wheel
		--  tick clicks twice)
		S.idle = S.idle + 1
		return false
	end
	if how == "button" and not Se.current() then
		-- (0.9.0: between sessions the Buy button reads "Start session N", and its click starts it; a key or a wheel
		--  tick never does, so a press held on after the limit cannot start the next session by itself)
		Se.start()
		return false
	end
	local d, why = B.next()
	if not d then
		S.idle = S.idle + 1
		local now = GetTime()
		if now - S.saidAt >= B.SAY then
			S.saidAt = now
			Print("Nothing bought: %s.", why)
			if G.tracing then G.trace("PRESS (%s): nothing bought: %s (%d presses so far that bought nothing)", how, why, S.idle) end
		end
		return false
	end
	local warning = B.warning(d)
	if warning then B.ask(d, warning) return false end
	return Send(d, how)
end

-- a click on a row of the Deals list: that deal. True, or false and why not.
function B.buy(d, how)
	S.presses = S.presses + 1
	Expire()
	if S.pending then return false, "a purchase is on its way" end
	if S.warn then return false, "answer the question about " .. (S.warn.link or S.warn.name or "the last deal") .. " first" end
	d = d and Sc.deal(d.auctionID) -- (as the scanner holds it now: a row of the window may show a reading a second old)
	if not d then return false, "that auction is no longer on the list" end
	Sc.refresh(d)
	local why = B.why(d)
	if why then return false, why end
	local warning = B.warning(d)
	if warning then B.ask(d, warning) return true end -- (true: the row's click was taken; the question says the rest)
	return Send(d, how or "row")
end

-- what was bought, remembered (the disenchant step and the ledger read this)
local function Record(p)
	local db = Core.db()
	db.bought = db.bought or {}
	local d = p.deal
	local list = db.bought
	list[#list + 1] = { t = time(), auctionID = p.id, itemID = d.itemID, link = d.link, name = d.name, quality = d.quality, paid = p.price, worth = d.worth,
		best = d.best, kind = d.kind, source = d.source, house = d.house, band = d.band,
		char = tostring(UnitName and UnitName("player") or "?") .. "-" .. tostring(GetRealmName and GetRealmName() or "?"), session = p.session }
	while #list > B.KEEP do table.remove(list, 1) end
	local cur = Se.current()
	if cur and p.session == cur.n then
		S.spent, S.count, S.profit = S.spent + p.price, S.count + 1, S.profit + (d.worth - p.price)
	end
	Se.addPurchase(list[#list]) -- (its session's figures; a session this tapped out ends)
end

Core.on("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
	local p
	if IsNum(auctionID) then
		if S.pending and S.pending.id == auctionID then
			p, S.pending = S.pending, nil
			G.unhold()
		elseif S.late[auctionID] then
			p, S.late[auctionID] = S.late[auctionID], nil
		end
	end
	if not p then
		-- (something bought by hand in the game's own window: not ours)
		if G.tracing then G.trace("AUCTION_HOUSE_PURCHASE_COMPLETED %s: not a purchase of ours", G.tv(auctionID)) end
		return
	end
	S.refused[p.id] = nil
	Record(p)
	Sc.drop(p.id, true) -- (its item is read again: a row of several pieces goes on under another auction number)
	local d = p.deal
	if G.tracing then G.trace("BOUGHT auction %s, %s, for %s (worth %s), %.2f s after the press", G.tv(p.id), tostring(d.name), G.tv(p.price), G.tv(d.worth), GetTime() - p.at) end
	Print("|cff00ff00Bought|r %s for %s: worth %s%s, %s profit.%s", DealName(d), Core.money(p.price), Core.money(d.worth), d.best == "vendor" and " at a vendor" or "",
		Core.money(d.worth - p.price), S.count == 1 and " What you buy comes by mail." or "")
	if DF.Window then DF.Window.refresh() end
end)

local errorNames
local HINTS = {
	ItemNotFound = "that auction is gone",
	NotEnoughMoney = "not enough gold",
	HigherBid = "someone bid more",
	BidIncrement = "the bid was too low",
	BidOwn = "it is your own auction",
	DatabaseError = "the auction house was busy",
	IsBusy = "the auction house was busy",
	Unavailable = "the auction house is not available",
}
-- refusals that are no fault of the auction: tried again soon
local PASSING = { NotEnoughMoney = true, DatabaseError = true, IsBusy = true, Unavailable = true }
Core.on("AUCTION_HOUSE_SHOW_ERROR", function(err)
	local p = S.pending
	if not p then
		if G.tracing then G.trace("AUCTION_HOUSE_SHOW_ERROR %s with no purchase of ours open: passed over", G.tv(err)) end
		return
	end
	if not errorNames then
		errorNames = {}
		for name, value in pairs(Enum.AuctionHouseError or {}) do errorNames[value] = name end
	end
	local name = IsNum(err) and errorNames[err] or tostring(err)
	S.pending = nil
	S.late[p.id] = p -- (the error may have been about something else: should its completion still come, it is counted)
	G.unhold()
	Sc.drop(p.id, true)
	-- not the same auction again at the next press: a refusal that lasts would take every press, and nothing else
	-- would be bought
	Refuse(p.id, PASSING[name] and B.RETRY or B.REFUSED, ("the auction house refused its buyout a moment ago (%s)"):format(HINTS[name] or name))
	if G.tracing then G.trace("NOT BOUGHT auction %s: auction house error %s (%s), %.2f s after the press", G.tv(p.id), G.tv(err), name, GetTime() - p.at) end
	Print("|cffff4444Not bought:|r %s, %s (%s). Looking again.", DealName(p.deal), HINTS[name] or "the auction house refused", name)
	if DF.Window then DF.Window.refresh() end
end)

-- The game says it dropped a request (its gate was shut). With a purchase on its way that is most likely the buyout:
-- the wait for it ends at once, and the deal stays on the list for the next press. Should it have gone through all
-- the same, its completion is still counted.
Core.on("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
	local p = S.pending
	if not p then return end
	S.pending = nil
	S.late[p.id] = p
	S.droppedAt = GetTime()
	G.unhold()
	if G.tracing then G.trace("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED %.2f s after the press: the buyout of auction %s was most likely not sent; the deal stays", GetTime() - p.at, G.tv(p.id)) end
	if DF.Window then DF.Window.refresh() end
end)

G.add(function() if S.pending then Expire() end end)
G.onClose(function()
	if S.pending then
		-- (the auction house was shut on a purchase: its completion may still come)
		S.late[S.pending.id], S.pending = S.pending, nil
	end
	-- (a question open when the auction house shuts is put away unanswered: nothing remembered about the item)
	if S.warn then B.dismiss() end
end)

-- the key and the wheel ---------------------------------------------------------------------
BINDING_HEADER_DISENCHANTFLIPS = "Disenchant Flips"
BINDING_NAME_DISENCHANTFLIPS_BUY = "Disenchant Flips: buy the best deal"
BINDING_NAME_DISENCHANTFLIPS_WINDOW = "Disenchant Flips: open or close the window"

-- the key binding's body (Bindings.xml): one keystroke, one press
function DisenchantFlips_BuyPressed(keystate)
	if keystate == "up" then return end
	if not Core.db() then return end
	B.press("key")
end
function DisenchantFlips_WindowPressed()
	if DF.Window then DF.Window.toggle() end
end

-- the key bound to the press, as text; nil when there is none
function B.keyText()
	local k1, k2 = GetBindingKey(B.BINDING)
	return k1 or k2
end

-- The wheel: a wheel tick is a hardware event, so it may buy. While the auction house is open the wheel is bound to
-- click this button (shown, off the screen); frames that scroll (lists, chat) still take the wheel first, so only
-- scrolling over the world or a plain frame buys. Given back when the auction house closes.
local wheelButton = CreateFrame("Button", "DisenchantFlipsWheelButton", UIParent)
wheelButton:SetSize(1, 1)
wheelButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
wheelButton:RegisterForClicks("AnyDown", "AnyUp")
wheelButton:SetScript("OnClick", function() B.press("wheel") end)
B.wheelButton = wheelButton

function B.wheelOn() return Core.get("wheel") and Core.get("buy") and G.isOpen() and true or false end

function B.applyWheel()
	if not SetOverrideBindingClick or not ClearOverrideBindings then return end
	if InCombatLockdown() then
		S.wheelDue = true -- (bindings cannot change in combat: at its end)
		return
	end
	S.wheelDue = nil
	ClearOverrideBindings(wheelButton)
	S.wheelBound = B.wheelOn()
	if S.wheelBound then
		SetOverrideBindingClick(wheelButton, true, "MOUSEWHEELUP", "DisenchantFlipsWheelButton")
		SetOverrideBindingClick(wheelButton, true, "MOUSEWHEELDOWN", "DisenchantFlipsWheelButton")
	end
end
G.onOpen(function() B.applyWheel() end)
G.onClose(function() B.applyWheel() end)
Core.on("PLAYER_REGEN_ENABLED", function() if S.wheelDue then B.applyWheel() end end)
Core.onSet(function(key) if key == "wheel" or key == "buy" then B.applyWheel() end end)

-- for the window ------------------------------------------------------------------------------
function B.buttonText()
	if S.pending then return "Buying..." end
	if S.warn then return "Answer the question" end
	if not Se.current() then return "Start session " .. Se.nextNumber() end
	local d = B.next()
	if d then return "Buy: " .. Core.money(d.buyout) end
	return "Nothing to buy"
end

local function PlainName(d)
	return (type(d.link) == "string" and d.link:match("%[(.-)%]")) or d.name or ("item " .. tostring(d.itemID))
end

-- what the next press does, or why it does nothing
function B.nextText()
	if S.pending then return "Buying " .. PlainName(S.pending.deal) .. "..." end
	if S.warn then return "Waiting for your answer about " .. PlainName(S.warn) .. "." end
	local d, why = B.next()
	if d then
		local ask = B.warning(d) and " It asks first: TradeSkillMaster's value says to check it." or ""
		return ("The next press buys %s for %s: %s profit.%s"):format(PlainName(d), Core.money(d.buyout), Core.money(d.profit), ask)
	end
	return "Nothing to buy: " .. why .. "."
end

-- the key, the wheel and what the session has spent
function B.sessionText()
	local cap = B.capSession()
	local cur = Se.current()
	if not cur then
		local last = Se.last()
		return ("Key: %s.\nNo session open%s."):format(B.keyText() or "none (/df key F8)",
			last and (": session " .. last.n .. (last.why == "limit" and " is tapped out" or " ended")) or "")
	end
	return ("Key: %s.\nSession %d: bought %d for %s%s."):format(B.keyText() or "none (/df key F8)", cur.n,
		S.count, Core.money(S.spent), cap and (" of " .. Core.money(cap)) or "")
end

-- the question's frame ---------------------------------------------------------------------------
-- Its own small frame, not the game's StaticPopup (an addon's use of the shared popups can spread taint to the
-- game's own dialogs). Three buttons; Escape or the X is "Don't buy".
do
	local W, PAD = 360, 14
	local f = CreateFrame("Frame", "DisenchantFlipsWarnFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	f:SetSize(W, 150)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetClampedToScreen(true)
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	f:Hide()
	if f.SetBackdrop then
		f:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
			tile = true, tileSize = 16, edgeSize = 20,
			insets = { left = 5, right = 5, top = 5, bottom = 5 },
		})
		f:SetBackdropColor(0, 0, 0, 0.95)
	end
	if UISpecialFrames then table.insert(UISpecialFrames, "DisenchantFlipsWarnFrame") end
	local head = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	head:SetPoint("TOPLEFT", PAD, -14)
	head:SetWidth(W - 2 * PAD)
	head:SetJustifyH("LEFT")
	f.head = head
	local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	body:SetPoint("TOPLEFT", PAD, -36)
	body:SetWidth(W - 2 * PAD)
	body:SetJustifyH("LEFT")
	body:SetJustifyV("TOP")
	f.body = body
	local BW = math.floor((W - 2 * PAD - 2 * 6) / 3)
	local function Btn(key, text, i, tip, choice)
		local b = CreateFrame("Button", "DisenchantFlipsWarn" .. key, f, "UIPanelButtonTemplate")
		b:SetSize(BW, 24)
		b:SetPoint("BOTTOMLEFT", PAD + (i - 1) * (BW + 6), 14)
		b:SetText(text)
		b:SetScript("OnClick", function()
			-- (a click is a press: "Buy anyway" may buy, but not in the first moment after the question opened)
			if choice == "buy" and GetTime() - (f.shownAt or 0) < B.ASK_DELAY then return end
			B.answer(choice)
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(text, 1, 1, 1)
			GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f[key] = b
	end
	Btn("Buy", "Buy anyway", 1, "Buy it now. This item is not asked about again until you log out or reload.", "buy")
	Btn("No", "Don't buy", 2, "Pass it over: this item is not bought this session. The next press goes to the next deal.", "no")
	Btn("Ignore", "Ignore item", 3, "Put it on the Ignore list: never a deal, never bought, until you untick it (/df ignore).", "ignore")
	-- (Escape, or hidden any other way while the question is open: "Don't buy")
	f:SetScript("OnHide", function() if S.warn then B.answer("no") end end)
	-- (Buy anyway is greyed out for the first moment; see B.ASK_DELAY)
	f:SetScript("OnUpdate", function(self)
		if self.Buy and not self.Buy:IsEnabled() and GetTime() - (self.shownAt or 0) >= B.ASK_DELAY then self.Buy:Enable() end
	end)
	function f.show(w)
		f.shownAt = GetTime()
		if f.Buy then f.Buy:Disable() end
		head:SetText(("Buy %s for %s?"):format(w.link or w.name or ("item " .. tostring(w.itemID)), Core.money(w.buyout)))
		body:SetText(w.text .. (w.profit and ("\n\nProfit by this addon's value: %s."):format(Core.money(w.profit)) or ""))
		f:Show()
		if f.Raise then f:Raise() end
	end
	warnFrame = f
	B.warnFrame = f
end

-- the commands ----------------------------------------------------------------------------------
local function OnOff(rest)
	local w = (rest or ""):lower():match("^%s*(%S*)")
	if w == "on" then return true elseif w == "off" then return false end
	return nil
end

-- /df buy [on | off]
Core.command("buy", function(rest)
	local v = OnOff(rest)
	if v ~= nil then Core.set("buy", v) end
	local d, why = B.next()
	Print("Buying: %s. A press buys the best deal: %s; the Buy button in the window; %s.", Core.get("buy") and "on" or "off",
		B.keyText() and ("the key " .. B.keyText()) or "a key you bind (/df key F8, or Esc > Options > Keybindings > AddOns)",
		Core.get("wheel") and "a tick of the mouse wheel while the auction house is open" or "the mouse wheel if you turn it on (/df wheel on)")
	Print("  Limits: one item %s, a session %s, least profit %s. TradeSkillMaster values: %s.", B.capItem() and Core.money(B.capItem()) or "no limit",
		B.capSession() and Core.money(B.capSession()) or "no limit", Core.money(B.minProfit()), Core.get("buyTSM") and "bought on" or "listed, not bought")
	Print("  This session: %d bought for %s, %s expected profit. Now: %s.", S.count, Core.money(S.spent), Core.money(S.profit),
		d and ("the next press buys %s for %s"):format(DealName(d), Core.money(d.buyout)) or why)
end, "/df buy on|off: a press (key, Buy button, mouse wheel) buys the best deal; /df buy alone says how things stand")

-- /df key [<key> | none]
Core.command("key", function(rest)
	local key = (rest or ""):upper():gsub("%s+", "")
	if key == "" then
		Print("The buy key: %s.", B.keyText() or "none. /df key F8 binds one (or Esc > Options > Keybindings > AddOns)")
	elseif InCombatLockdown() then
		Print("Key bindings cannot change in combat.")
	elseif key == "NONE" or key == "OFF" then
		local k = B.keyText()
		while k do
			SetBinding(k)
			k = B.keyText()
		end
		SaveBindings(GetCurrentBindingSet())
		Print("The buy key: none.")
	elseif SetBinding(key, B.BINDING) then
		SaveBindings(GetCurrentBindingSet())
		Print("The buy key: %s. Each press buys the best deal on the list.", key)
	else
		Print("Could not bind '%s'.", key)
	end
	if DF.Window then DF.Window.refresh() end
end, "/df key <key>: the key that buys (also in Esc > Options > Keybindings > AddOns); /df key none unbinds it")

-- /df wheel [on | off]
Core.command("wheel", function(rest)
	local v = OnOff(rest)
	if v ~= nil then Core.set("wheel", v) end
	Print("Mouse wheel buys: %s.%s", Core.get("wheel") and "on" or "off",
		Core.get("wheel") and " While the auction house is open every tick of the wheel is a press, and the wheel does not zoom the camera." or " /df wheel on: every tick buys while the auction house is open.")
end, "/df wheel on|off: every tick of the mouse wheel is a press while the auction house is open")

-- /df cap [item | session] [<gold>]
Core.command("cap", function(rest)
	local which, amount = (rest or ""):lower():match("^%s*(%a*)%s*(%S*)")
	local key = (which == "item" and "capItem") or (which == "session" and "capSession") or nil
	if key and amount ~= "" then
		local n = tonumber((amount:gsub("g$", "")))
		local ok, why = false, "a number of gold, 0 for no limit"
		if n then ok, why = Core.set(key, n) end
		if not ok then Print("%s", tostring(why)) end
	end
	Print("The most for one item: %s (/df cap item <gold>). The most in one session: %s, %s spent so far (/df cap session <gold>). 0: no limit.",
		B.capItem() and Core.money(B.capItem()) or "no limit", B.capSession() and Core.money(B.capSession()) or "no limit", Core.money(S.spent))
end, "/df cap item <gold>, /df cap session <gold>: the most a press may spend on one item, and in one session (0: no limit)")

-- /df minprofit [<silver>]
Core.command("minprofit", function(rest)
	local n = tonumber((rest or ""):match("^%s*(%d+%.?%d*)"))
	if n then
		local ok, why = Core.set("minProfit", n)
		if not ok then Print("%s", tostring(why)) end
	end
	Print("Least profit: %s. A deal that makes less is listed, not bought (/df minprofit <silver>).", Core.money(B.minProfit()))
end, "/df minprofit <silver>: a deal that makes less than this is not bought")

-- /df bought [<how many>]
Core.command("bought", function(rest)
	local list = Core.db().bought or {}
	local n = tonumber((rest or ""):match("%d+")) or 10
	Print("Bought this session: %d for %s, %s expected profit. Remembered in all: %d.", S.count, Core.money(S.spent), Core.money(S.profit), #list)
	for i = math.max(1, #list - n + 1), #list do
		local e = list[i]
		Print("  %s  %s for %s, worth %s%s (%s)", date and date("%m-%d %H:%M", e.t) or tostring(e.t), e.link or e.name or ("item " .. tostring(e.itemID)), Core.money(e.paid),
			Core.money(e.worth), e.best == "vendor" and " at a vendor" or "", e.house == "neutral" and "neutral auction house" or "faction auction house")
	end
end, "/df bought [n]: what was bought, the last n (10)")
