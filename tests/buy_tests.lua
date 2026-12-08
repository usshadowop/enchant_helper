-- Press to buy (Buy.lua, Bindings.xml): the key, the Buy button, a row's click and the wheel; what is bought and what
-- is passed over (the warm-up, TradeSkillMaster values, the limits, gold); the answers (bought, gone, none); the list
-- of what was bought.
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local Core, P, G, Sc, B, Win = DF.Core, DF.Prices, DF.Gate, DF.Scan, DF.Buy, DF.Window
local db = DisenchantFlipsDB
local ah = W.ah

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")) end
local function bids() return ah.bids or {} end
local function lastBid() return bids()[#bids()] end
-- a press of the bound key (the chat line of an idle press is said at most every few seconds: not held back here)
local function press()
	B.state.saidAt = -100
	W.chat = {}
	W.press(function() DisenchantFlips_BuyPressed("down") end)
end
local function sendsSince(t)
	local n = 0
	for _, s in ipairs(ah.sendLog or {}) do if s.t > t then n = n + 1 end end
	return n
end
-- wait for the purchase on its way to be answered
local function settle() W.run(0.3) end
local function unlist(auctionID)
	for _, rows in pairs(ah.listings) do
		for i = #rows, 1, -1 do if rows[i].auctionID == auctionID then table.remove(rows, i) end end
	end
end

-- a clean auction house, as scan_tests.lua does it
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
ah.listings, ah.pending, ah.sendLog, ah.browseLog, ah.bids = {}, {}, {}, {}, {}
ah.resend, ah.bidSilent, ah.bidDropWhenShut, ah.bidDropSays = nil, nil, nil, nil
W.throttleViolations, W.bidThrottled = nil, nil
W.violations = {}
W.tsm, W.noTSM = { Destroy = {} }, false
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
db.prices, db.warm, db.bought = {}, {}, {}
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end
Core.set("warmup", 30)
Core.set("average", 30) -- (0.8.0: buying also waits for the first average scan, this long)
Sc.state.keys, Sc.state.deals = {}, {}
Sc.forget()
W.money = 100000 -- 10 gold
local S = B.state
S.pending, S.late = nil, {}
db.sessions, db.sessionOpen = {}, nil -- (0.9.0: purchases count to the open session)
DF.Session.start(true)
-- (0.9.0) the gold every session spent
local function allSpent()
	local n = 0
	for _, s in ipairs(db.sessions) do n = n + (s.spent or 0) end
	return n
end

ah.setCommodity(10940, { { unitPrice = 144, quantity = 274 } }) -- Strange Dust
ah.setCommodity(10938, { { unitPrice = 300, quantity = 30 } })  -- Lesser Magic Essence
ah.setCommodity(10939, { { unitPrice = 504, quantity = 40 } })  -- Greater Magic Essence
ah.setCommodity(10978, { { unitPrice = 454, quantity = 12 } })  -- Small Glimmering Shard

-- gear of the second band (required level 11 to 15). With those prices, a 5% cut and a 20% margin: green armor is
-- worth 4s 22c (buy at 3s 37c or less), a green weapon 6s 29c (buy at 5s 2c or less).
local GLOVES, BRACERS, DAGGER, SHIELD, RING = 52001, 52002, 52003, 52004, 52005
W.items[GLOVES] = { name = "Buyer's Gloves", quality = 2, classID = 4, minLevel = 12, ilvl = 17, sellPrice = 150, equipLoc = "INVTYPE_HAND" }
W.items[BRACERS] = { name = "Buyer's Bracers", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 238, equipLoc = "INVTYPE_WRIST" }
W.items[DAGGER] = { name = "Buyer's Dagger", quality = 2, classID = 2, minLevel = 13, ilvl = 18, sellPrice = 300, equipLoc = "INVTYPE_WEAPON" }
W.items[SHIELD] = { name = "Vendor's Shield", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 600, equipLoc = "INVTYPE_SHIELD" }
W.items[RING] = { name = "Purple Ring", quality = 4, classID = 4, minLevel = 15, ilvl = 20, sellPrice = 100, equipLoc = "INVTYPE_FINGER" }
W.tsm.Destroy[RING] = 4000 -- (a purple has no table row: TradeSkillMaster's value, 38s after the cut)
-- (0.6.0: TradeSkillMaster's disenchant values near ours, so these deals are bought without the question first)
W.tsm.Destroy[GLOVES], W.tsm.Destroy[BRACERS], W.tsm.Destroy[DAGGER], W.tsm.Destroy[SHIELD] = 440, 440, 660, 440
ah.setItems(GLOVES, { { auctionID = 9101, buyout = 100, quantity = 1 } })                                       -- 3s 22c profit
ah.setItems(BRACERS, { { auctionID = 9102, buyout = 300, quantity = 1 }, { auctionID = 9103, buyout = 250, quantity = 1, suffix = 3, own = true } }) -- 1s 22c; your own
ah.setItems(DAGGER, { { auctionID = 9104, buyout = 450, quantity = 1 }, { auctionID = 9105, buyout = 480, quantity = 3, pieces = true } })          -- 1s 79c; 1s 49c a piece
ah.setItems(SHIELD, { { auctionID = 9106, buyout = 450, quantity = 1 } })                                       -- 1s 50c at a vendor
ah.setItems(RING, { { auctionID = 9107, buyout = 400, quantity = 1 } })                                         -- 34s by TSM's value

print("== buying: the key binding")
local xml = io.open(env.addon .. "/Bindings.xml")
local xmlText = xml and xml:read("*a") or ""
if xml then xml:close() end
check(xmlText:find('name="DISENCHANTFLIPS_BUY"', 1, true) ~= nil and xmlText:find("DisenchantFlips_BuyPressed(keystate)", 1, true) ~= nil, "Bindings.xml: a binding that runs the press")
check(xmlText:find("runOnUp", 1, true) == nil or xmlText:find('runOnUp="true"', 1, true) == nil, "not on the key's release: one keystroke, one purchase")
local toc = io.open(env.addon .. "/DisenchantFlips.toc")
local tocText = toc:read("*a")
toc:close()
check(not tocText:find("Bindings.xml", 1, true) and tocText:find("\nBuy.lua", 1, true) ~= nil, "the .toc lists Buy.lua and not Bindings.xml (the game loads that by itself)")
check(type(BINDING_NAME_DISENCHANTFLIPS_BUY) == "string" and type(BINDING_NAME_DISENCHANTFLIPS_WINDOW) == "string" and type(DisenchantFlips_BuyPressed) == "function"
	and type(DisenchantFlips_WindowPressed) == "function", "the bindings have their names in the game's key list, and their functions")
W.chat = {}
W.slash("key F8")
check(GetBindingKey("DISENCHANTFLIPS_BUY") == "F8" and B.keyText() == "F8" and lastChat("The buy key: F8", true) ~= nil, "/df key F8 binds it")
W.slash("key none")
check(B.keyText() == nil and lastChat("The buy key: none", true) ~= nil, "/df key none unbinds it")

print("== nothing is bought with the auction house shut, or before the warm-up is done")
press()
check(#bids() == 0 and lastChat("Nothing bought: the auction house is not open.", true) ~= nil, "shut: a press buys nothing, and says why")
W.fire("AUCTION_HOUSE_SHOW")
W.run(12)
check(#Sc.list() == 6, "six deals found (" .. #Sc.list() .. ")")
check(not P.warmState(), "the warm-up (30 s here) is not done")
press()
check(#bids() == 0 and lastChat("the warm-up is not done", true) ~= nil, "a press buys nothing, and says why")
check(B.why(Sc.list()[1]):find("the warm-up is not done", 1, true) ~= nil, "every deal: not bought until the warm-up is done")
Win.show()
W.run(1)
check(Win.dealRows[1].grey == true and Win.buyButton:GetText() == "Nothing to buy", "the window: rows greyed out, the button says Nothing to buy")
check(strip(Win.nextLabel:GetText()):find("^Nothing to buy: the warm%-up is not done %(0:%d%d left, the first average scan%)%.$") ~= nil, "and why: " .. strip(Win.nextLabel:GetText()))
check(Win.liveLabel.state == "warming" and Win.liveLabel:GetText():find("^Warming up 0:%d%d$") ~= nil, "the top of the window: " .. tostring(Win.liveLabel:GetText()))
check(Win.agoLabel:GetText():find("^last reading %d+ s ago$") ~= nil, "beside it: " .. tostring(Win.agoLabel:GetText()))
W.run(25)
check(P.warmState(), "the warm-up is done")
check(Win.liveLabel.state == "live" and Win.liveLabel:GetText() == "Live", "the top of the window: Live")

print("== a press buys the best deal that may be bought")
local list = Sc.list()
check(list[1].auctionID == 9107 and list[1].source == "tsm", "the most profit on the list: the purple ring, valued by TradeSkillMaster")
check(B.next().auctionID == 9101, "the press passes it over: the gloves at 1s are next")
check(Win.buyButton:GetText() == "Buy: 1s" or (W.run(1) or Win.buyButton:GetText() == "Buy: 1s"), "the window's button: Buy: 1s")
check(strip(Win.nextLabel:GetText()) == "The next press buys Buyer's Gloves for 1s: 3s 22c profit.", strip(Win.nextLabel:GetText()))
press()
check(#bids() == 1 and lastBid().auctionID == 9101 and lastBid().amount == 100 and lastBid().hw == true, "one buyout: auction 9101 at its buyout, inside the key press")
check(S.pending ~= nil and S.pending.id == 9101 and G.held(), "the purchase is on its way: nothing else is sent meanwhile")
local t = W.now
press()
check(#bids() == 1, "a press while it is on its way does nothing")
W.run(0.15)
check(sendsSince(t) == 0, "no other request went out")
check(Win.buyButton:GetText() == "Buying...", "the button says Buying...")
settle()
check(lastChat("Bought", true) ~= nil and strip(lastChat("Bought", true)):find("[Buyer's Gloves] for 1s: worth 4s 22c, 3s 22c profit. What you buy comes by mail.", 1, true) ~= nil,
	"bought: says what, for how much, and that it comes by mail: " .. strip(lastChat("Bought", true)))
local e = db.bought[1]
check(#db.bought == 1 and e.itemID == GLOVES and e.paid == 100 and e.worth == 422 and e.best == "disenchant" and e.house == "faction" and e.band == 2
	and e.auctionID == 9101 and type(e.link) == "string" and type(e.t) == "number" and e.char == "Tester-Forever-Normal", "remembered: the item, what was paid, its worth, where, when, who")
check(S.spent == 100 and S.count == 1 and S.profit == 322 and GetMoney() == 99900, "the session: 1 bought for 1s; the gold is gone from the bags")
check(S.pending == nil and not G.held() and Sc.deal(9101) == nil, "done: the deal is off the list, requests go on")
W.run(3)
check(sendsSince(t) >= 2, "the scan goes on")

print("== one keystroke, one purchase; then the next best, and the next")
W.press(function() DisenchantFlips_BuyPressed("up") end)
check(#bids() == 1, "the key's release does nothing")
press()
check(lastBid().auctionID == 9104 and lastBid().amount == 450, "the dagger at 4s 50c (1s 79c profit)")
settle()
press()
check(lastBid().auctionID == 9106, "then the shield the vendor pays 6s for (1s 50c)")
settle()
check(strip(lastChat("Bought", true)):find("worth 6s at a vendor, 1s 50c profit.", 1, true) ~= nil and db.bought[3].best == "vendor", "said and remembered as a vendor deal")
check(not lastChat("comes by mail", true), "the mail is mentioned once a session")

print("== a row of several pieces: one piece a press, the next piece under its new auction number")
ah.resend = true -- (after a buyout the server sends the item's rows again, unasked)
t = W.now
press()
check(lastBid().auctionID == 9105 and lastBid().amount == 480, "one piece of the three daggers at 4s 80c")
settle()
check(Sc.deal(10105) ~= nil and Sc.deal(9105) == nil, "the rows the server sent again are read: the next piece is a deal at once")
press()
check(lastBid().auctionID == 10105, "and the next press buys it")
settle()
ah.resend = nil
W.run(6) -- (without the server's re-send: the item is read again at the next pass)
check(Sc.deal(11105) ~= nil, "the last piece is found by the scan's own search")
check(S.count == 5 and S.spent == 100 + 450 + 450 + 480 + 480, "five bought so far")

print("== your own auction is never bought")
local own = false
for _, b in ipairs(bids()) do if b.auctionID == 9103 then own = true end end
check(not own and Sc.deal(9103) == nil, "the cheap bracers that are your own: never a deal, never bid on")

print("== the auction is gone when the buyout arrives")
local d = B.next()
check(d ~= nil and d.auctionID == 11105, "next: the last dagger")
unlist(11105) -- (somebody else was faster)
local spent, count = S.spent, S.count
press()
check(lastBid().auctionID == 11105, "the buyout is sent")
settle()
check(lastChat("Not bought:", true) ~= nil and strip(lastChat("Not bought:", true)):find("that auction is gone (ItemNotFound). Looking again.", 1, true) ~= nil, "not bought, and why: " .. strip(lastChat("Not bought:", true) or ""))
check(S.spent == spent and S.count == count and #db.bought == count, "nothing counted, nothing remembered")
check(S.pending == nil and not G.held() and Sc.deal(11105) == nil, "the deal is dropped, requests go on")

print("== no answer at all")
ah.bidSilent = true
d = B.next()
check(d ~= nil and d.auctionID == 9102, "next: the bracers at 3s")
press()
W.run(B.PENDING - 0.5)
check(S.pending ~= nil and G.held(), "waited for, for 3 s")
W.run(1)
check(S.pending == nil and not G.held() and lastChat("did not answer the buyout", true) ~= nil, "then given up on, and said")
check(S.count == count, "not counted")
ah.bidSilent = nil
W.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9102) -- (its answer after all)
check(S.count == count + 1 and db.bought[#db.bought].auctionID == 9102 and db.bought[#db.bought].paid == 300, "an answer that comes late is still counted")
unlist(9102)
W.run(6)

print("== what is not ours is left alone")
count = S.count
W.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 424242) -- (something you bought by hand in the game's own window)
check(S.count == count and #db.bought == count, "a purchase the addon did not make is not counted")
W.chat = {}
W.fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.DatabaseError)
check(lastChat("Not bought", true) == nil, "an auction house error with no purchase open is passed over")

print("== TradeSkillMaster values: listed, not bought, unless ticked")
local ring = Sc.deal(9107)
check(ring ~= nil and B.why(ring):find("leans on TradeSkillMaster", 1, true) ~= nil, "the ring: not bought, and why")
check(B.next() == nil, "nothing else is left to buy")
press()
check(#bids() == 7 and lastChat("Nothing bought: its worth leans on TradeSkillMaster", true) ~= nil, "a press buys nothing, and says why")
W.click(Win.dealRows[1])
check(#bids() == 7 and lastChat("Not bought: its worth leans on TradeSkillMaster", true) ~= nil, "a click on its row: the same")
Core.set("buyTSM", true)
check(B.next() == ring, "ticked: it is next")
Core.set("buyTSM", false)

print("== the limits")
W.run(B.LATE) -- (the purchases given up on above no longer count against the session)
ah.setItems(GLOVES, { { auctionID = 9111, buyout = 150, quantity = 1 }, { auctionID = 9112, buyout = 200, quantity = 1 }, { auctionID = 9113, buyout = 210, quantity = 1 } })
W.run(8)
local a, b, c = Sc.deal(9111), Sc.deal(9112), Sc.deal(9113)
check(a ~= nil and b ~= nil and c ~= nil, "three pairs of gloves: 1s 50c, 2s, 2s 10c")
check(Core.settingText("capItem") == "20g" and Core.settingText("capSession") == "200g" and Core.settingText("capItem", 0) == "no limit" and Core.settingText("minProfit", 150) == "1g 50s",
	"the limits as text: 20g and 200g to start with, 0 is no limit")
Core.set("capItem", 0.015)
check(B.why(a) == nil and B.why(b):find("more than the most for one item (1s 50c", 1, true) ~= nil and B.next() == a, "most for one item 1s 50c: the dearer ones are passed over")
Core.set("capItem", 20)
Core.set("capSession", (S.spent + 160) / 10000)
check(B.sessionLeft() == 160 and B.why(a) == nil and B.why(b):find("the session's limit has 1s 60c left", 1, true) ~= nil, "a session limit with 1s 60c left: only the pair at 1s 50c fits")
press()
check(lastBid().auctionID == 9111, "it is bought")
check(B.sessionLeft() == 10, "on its way, it counts against the limit already")
settle()
-- (0.9.0: 10c left is under 5% of the limit: the session is tapped out, and ends)
check(DF.Session.current() == nil and db.sessions[1].why == "limit" and lastChat("Session 1 is tapped out", true) ~= nil, "10c left: the session is tapped out, and ends by itself")
check(B.next() == nil and Win.buyButton and B.buttonText() == "Start session 2", "nothing more is bought; the Buy button reads Start session 2")
press()
check(lastBid().auctionID == 9111 and lastChat("no session is open: press Start session 2", true) ~= nil, "a key press buys nothing, and says a session must be started")
check(DF.Session.current() == nil, "a key press never starts a session")
Core.set("capSession", 0)
W.click(Win.buyButton)
check(lastBid().auctionID == 9111 and DF.Session.current() and DF.Session.current().n == 2 and lastChat("Session 2 started.", true) ~= nil, "a click on the Buy button starts session 2, and buys nothing yet")
check(B.sessionLeft() == nil and B.next() == b, "no session limit: the next pair is next")
Core.set("minProfit", 2.2)
check(B.why(b) == nil and B.why(c):find("under the least profit (2s 20c)", 1, true) ~= nil, "least profit 2s 20c: 2s 22c is bought, 2s 12c is not")
Core.set("minProfit", 0)
local gold = GetMoney()
W.money = 205
check(B.why(b) == nil and B.why(c) == "not enough gold", "2s 5c in the bags: the pair at 2s 10c is passed over")
W.money = gold
Core.set("buyTSM", true)
check(B.why({ house = "faction", best = "disenchant", kind = "tsm", age = 4000, profit = 100, buyout = 100 }):find("its material prices were read 67 min ago", 1, true) ~= nil,
	"with TradeSkillMaster values bought on, a reading of another material more than half an hour old still stops it")
Core.set("buyTSM", false)
check(B.why({ house = "faction", best = "disenchant", kind = "last", age = 4000, profit = 100, buyout = 100 }):find("its material prices were read 67 min ago", 1, true) ~= nil
	and B.why({ house = "faction", best = "disenchant", kind = "last", age = 600, profit = 100, buyout = 100 }) == nil
	and B.why({ house = "faction", best = "vendor", kind = "tsm", profit = 100, buyout = 100 }) == nil,
	"prices read more than half an hour ago: not bought; a vendor deal: whatever the prices")
W.chat = {}
W.slash("cap item 5")
W.slash("cap session 50")
check(db.capItem == 5 and db.capSession == 50 and lastChat("The most for one item: 5g", true) ~= nil and lastChat("in one session: 50g", true) ~= nil, "/df cap item 5, /df cap session 50")
W.slash("cap session 0")
check(db.capSession == 0 and lastChat("in one session: no limit", true) ~= nil, "/df cap session 0: no limit")
W.slash("minprofit 50")
check(db.minProfit == 50 and lastChat("Least profit: 50s", true) ~= nil, "/df minprofit 50")
Core.set("minProfit", 0); Core.set("capItem", 20); Core.set("capSession", 200)

print("== buying off")
W.slash("buy off")
check(db.buy == false and B.next() == nil, "/df buy off")
press()
check(lastBid().auctionID == 9111 and lastChat("Nothing bought: buying is off", true) ~= nil, "a press buys nothing, and says so")
W.chat = {}
W.slash("buy on")
check(db.buy == true and lastChat("Buying: on.", true) ~= nil and lastChat("Limits: one item 20g, a session 200g", true) ~= nil and lastChat("the next press buys", true) ~= nil,
	"/df buy on: on, the limits, what the next press buys")

print("== the Buy button, and a click on a row")
W.run(1)
check(Win.buyButton:GetText() == "Buy: 2s", "the button names the next buyout: " .. tostring(Win.buyButton:GetText()))
W.click(Win.buyButton)
check(lastBid().auctionID == 9112 and lastBid().hw == true, "a click on it buys the best deal")
settle()
W.run(1)
local row
for _, r in ipairs(Win.dealRows) do if r:IsShown() and r.deal and r.deal.auctionID == 9113 then row = r end end
check(row ~= nil and not row.grey, "the gloves at 2s 10c have a row, not greyed out")
W.tooltipLines = {}
row:GetScript("OnEnter")(row)
check(table.concat(W.tooltipLines or {}, " | "):find("Click to buy this one.", 1, true) ~= nil, "its tooltip says a click buys it")
ah.setItems(BRACERS, { { auctionID = 9121, buyout = 100, quantity = 1 } }) -- (a better deal appears)
W.run(8)
check(B.next().auctionID == 9121, "a better deal is on the list")
for _, r in ipairs(Win.dealRows) do if r:IsShown() and r.deal and r.deal.auctionID == 9113 then row = r end end
W.click(row)
check(lastBid().auctionID == 9113, "a click on a row buys that row, not the best")
settle()
local ringRow
for _, r in ipairs(Win.dealRows) do if r:IsShown() and r.deal and r.deal.auctionID == 9107 then ringRow = r end end
W.tooltipLines = {}
ringRow:GetScript("OnEnter")(ringRow)
check(ringRow.grey == true and table.concat(W.tooltipLines or {}, " | "):find("Not bought: its worth leans on TradeSkillMaster", 1, true) ~= nil, "the ring's row is greyed out, and its tooltip says why")
check(strip(Win.buyLabel:GetText()):find("Key: none (/df key F8).", 1, true) ~= nil and strip(Win.buyLabel:GetText()):find("Session 2: bought 2 for ", 1, true) ~= nil
	and strip(Win.buyLabel:GetText()):find(" of 200g.", 1, true) ~= nil, "beside the button: the key, the wheel, the session: " .. strip(Win.buyLabel:GetText()):gsub("\n", " / "))

print("== the mouse wheel")
check(next(W.overrides) == nil, "off to start with: the wheel is the game's")
W.chat = {}
W.slash("wheel on")
check(db.wheel == true and W.overrides.MOUSEWHEELUP == "DisenchantFlipsWheelButton" and W.overrides.MOUSEWHEELDOWN == "DisenchantFlipsWheelButton", "/df wheel on, at the auction house: both directions click the addon's button")
check(lastChat("every tick of the wheel is a press", true) ~= nil, "and says what that means")
W.click(B.wheelButton)
check(lastBid().auctionID == 9121, "a tick buys the best deal")
W.click(B.wheelButton)
W.click(B.wheelButton)
check(#bids() == 11, "more ticks while it is on its way buy nothing")
settle()
W.fire("AUCTION_HOUSE_CLOSED")
check(next(W.overrides) == nil, "the auction house closes: the wheel is given back")
local combat = true
local realCombat = InCombatLockdown
InCombatLockdown = function() return combat end
W.fire("AUCTION_HOUSE_SHOW")
check(next(W.overrides) == nil, "opened in combat: bindings cannot change, the wheel stays the game's")
combat = false
W.fire("PLAYER_REGEN_ENABLED")
check(W.overrides.MOUSEWHEELUP == "DisenchantFlipsWheelButton", "combat over: bound")
InCombatLockdown = realCombat
W.slash("buy off")
check(next(W.overrides) == nil, "buying off: the wheel is given back")
W.slash("buy on")
W.slash("wheel off")
check(db.wheel == false and next(W.overrides) == nil, "/df wheel off")

print("== the game's request gate")
ah.setItems(GLOVES, { { auctionID = 9131, buyout = 110, quantity = 1 }, { auctionID = 9132, buyout = 120, quantity = 1 }, { auctionID = 9133, buyout = 130, quantity = 1 } })
W.run(10)
check(B.next() ~= nil and B.next().auctionID == 9131, "three more pairs of gloves to buy")
local function untilGate(open)
	for _ = 1, 200 do
		if (C_AuctionHouse.IsThrottledMessageSystemReady() and true or false) == open and not S.pending then return true end
		W.tick(0.05)
	end
end
check(untilGate(false), "the scan has just sent a request: the game's gate is shut")
local throttled = W.bidThrottled or 0
press()
check(lastBid().auctionID == 9131 and (W.bidThrottled or 0) == throttled + 1, "the press sends its buyout all the same (as Item Sniper's does)")
settle()
check(db.bought[#db.bought].auctionID == 9131, "here it goes through")
-- should the game drop such a request and say so: the deal stays, the next press buys it
ah.bidDropWhenShut, ah.bidDropSays = true, true
W.run(6)
check(untilGate(false), "the gate is shut again")
count = S.count
press()
check(lastBid().auctionID == 9132 and S.pending ~= nil, "a buyout sent into the shut gate")
W.run(0.1)
check(S.pending == nil and not G.held() and Sc.deal(9132) ~= nil and S.count == count, "the game says it dropped it: no waiting, the deal stays")
press()
check(lastBid().t < W.now, "the same instant's second click (a wheel tick clicks twice) does not send it again")
W.run(0.3)
check(untilGate(true), "the gate opens")
press()
settle()
check(db.bought[#db.bought].auctionID == 9132 and S.count == count + 1, "the next press buys it")
-- dropped without a word: given up on after 3 s, found again
ah.bidDropSays = nil
W.run(6)
check(untilGate(false), "the gate is shut once more")
press()
check(lastBid().auctionID == 9133, "a buyout sent into the shut gate, lost without a word")
W.run(B.PENDING + 0.5)
check(S.pending == nil and lastChat("did not answer the buyout", true) ~= nil, "given up on after 3 s")
ah.bidDropWhenShut = nil
W.run(8)
check(Sc.deal(9133) ~= nil, "its item is read again: the deal is back")
check(B.why(Sc.deal(9133)) == "the auction house did not answer its buyout a moment ago" and B.next() == nil, "for half a minute it is passed over (so a press goes to the next deal)")
W.run(B.RETRY)
check(untilGate(true), "the gate opens")
press()
settle()
check(db.bought[#db.bought].auctionID == 9133, "then it is tried again, and bought")

print("== a buyout the auction house refuses is not tried again and again")
ah.setItems(GLOVES, { { auctionID = 9161, buyout = 100, quantity = 1 }, { auctionID = 9162, buyout = 200, quantity = 1 } })
W.run(8)
check(B.next() ~= nil and B.next().auctionID == 9161, "two pairs of gloves; the one at 1s is the best")
ah.bidRefuse = Enum.AuctionHouseError.BidOwn -- (the auction house will not sell it, and it stays listed)
count = S.count
press()
settle()
check(lastBid().auctionID == 9161 and strip(lastChat("Not bought:", true) or ""):find("it is your own auction (BidOwn)", 1, true) ~= nil, "refused, and said")
ah.bidRefuse = nil
W.run(8)
local refused = Sc.deal(9161)
check(refused ~= nil and B.why(refused) == "the auction house refused its buyout a moment ago (it is your own auction)", "it is still listed, and passed over: " .. tostring(refused and B.why(refused)))
check(B.next() ~= nil and B.next().auctionID == 9162, "the next press goes to the next deal")
press()
settle()
check(lastBid().auctionID == 9162 and S.count == count + 1, "which is bought")
W.run(B.REFUSED - 30)
check(Sc.deal(9161) ~= nil and B.why(Sc.deal(9161)) ~= nil, "nine and a half minutes on: still passed over")
W.run(40)
check(Sc.deal(9161) ~= nil and B.why(Sc.deal(9161)) == nil, "after ten minutes it may be tried again")
press()
settle()
check(db.bought[#db.bought].auctionID == 9161, "and is bought, now that the auction house sells it")

print("== a purchase given up on still counts against the session's limit, while its answer may come")
ah.setItems(GLOVES, { { auctionID = 9171, buyout = 300, quantity = 1 }, { auctionID = 9172, buyout = 310, quantity = 1 } })
W.run(8)
Core.set("capSession", (S.spent + 500) / 10000)
check(B.sessionLeft() == 500 and B.next().auctionID == 9171, "5s left in the session; two pairs at 3s and 3s 10c")
press()
W.fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.DatabaseError) -- (an error that was about something else)
check(S.pending == nil and B.sessionLeft() == 200, "an error ends the wait; the 3s may still have been spent, so 2s are left")
W.run(1)
check(Sc.deal(9172) ~= nil and B.why(Sc.deal(9172)):find("the session's limit has 2s left", 1, true) ~= nil, "the second pair does not fit")
settle()
check(S.count == count + 3 and B.sessionLeft() == 200, "the first purchase went through after all: counted, 2s left")
W.run(B.LATE + 1)
check(B.sessionLeft() == 200, "and it stays counted once")
Core.set("capSession", 200)

print("== the trace, and the list of what was bought")
W.slash("trace on")
DisenchantFlipsTrace.lines = {}
ah.setItems(GLOVES, { { auctionID = 9141, buyout = 140, quantity = 1 } })
W.run(8)
press()
settle()
local text = table.concat(DisenchantFlipsTrace.lines, "\n")
check(text:find("PRESS (key): buyout of auction 9141, Buyer's Gloves, for 140 (worth 422, disenchant); the game's gate is", 1, true) ~= nil, "a press is written down, with the state of the game's gate")
check(text:find("BOUGHT auction 9141, Buyer's Gloves, for 140 (worth 422)", 1, true) ~= nil, "and its answer")
W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED")
W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT")
text = table.concat(DisenchantFlipsTrace.lines, "\n")
check(text:find("GAME AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", 1, true) ~= nil and text:find("GAME AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", 1, true) ~= nil,
	"what the game says became of a request (queued, sent, dropped) is written down too")
W.slash("trace off")
W.chat = {}
W.slash("bought 3")
check(lastChat("Bought this session: " .. S.count .. " for ", true) ~= nil and lastChat("Remembered in all: " .. #db.bought, true) ~= nil, "/df bought: the session and the count")
local linesWith = 0
for _, l in ipairs(W.chat) do if l:find("Buyer's Gloves", 1, true) and l:find("faction auction house", 1, true) then linesWith = linesWith + 1 end end
check(linesWith == 3, "/df bought 3: the last three, each with its price, worth and auction house")
local keep = B.KEEP
B.KEEP = 5
ah.setItems(GLOVES, { { auctionID = 9151, buyout = 140, quantity = 1 } })
W.run(8)
press()
settle()
check(#db.bought == 5 and db.bought[5].auctionID == 9151, "only the newest purchases are kept (5 here, 1000 in the game)")
B.KEEP = keep

print("== all of it by the rules")
local allHardware = true
for _, bid in ipairs(bids()) do if not bid.hw then allHardware = false end end
check(allHardware and #W.violations == 0, "every buyout was sent inside a key press, a click or a wheel tick (" .. #bids() .. " of them)")
check((W.throttleViolations or 0) == 0, "no search or browse was sent while the game's gate was shut")
check(GetMoney() == 100000 - allSpent() + 300, "the gold spent is the gold counted (but for the purchase the fake auction house never took)")
W.fire("AUCTION_HOUSE_CLOSED")
Win.hide()
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end
W.money = nil
