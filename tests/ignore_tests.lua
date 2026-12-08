-- 0.6.0, the owner's asks: the warning before buying (no TradeSkillMaster disenchant value, or far over it), the greens
-- that cannot be disenchanted (Data.NO_DE_ITEMS), the Ignore list and its menu (Ignore.lua), and how often the
-- materials are read (the setting matsEvery).
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local Core, P, G, Sc, B, Win, V, D, I = DF.Core, DF.Prices, DF.Gate, DF.Scan, DF.Buy, DF.Window, DF.Value, DF.Data, DF.Ignore
local db = DisenchantFlipsDB
local ah = W.ah

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")) end
local function bids() return ah.bids or {} end
local function lastBid() return bids()[#bids()] end
local function press()
	B.state.saidAt = -100
	W.chat = {}
	W.press(function() DisenchantFlips_BuyPressed("down") end)
end
local function settle() W.run(0.3) end
local function dealOf(itemID)
	for _, d in ipairs(Sc.list()) do if d.itemID == itemID then return d end end
end
local function rowOf(itemID)
	for _, row in ipairs(I.rows) do if row:IsShown() and row.entry and row.entry.itemID == itemID then return row end end
end

-- a clean auction house, as buy_tests.lua does it
W.fire("AUCTION_HOUSE_CLOSED")
W.run(1)
ah.listings, ah.pending, ah.sendLog, ah.browseLog, ah.bids = {}, {}, {}, {}, {}
ah.resend, ah.bidSilent, ah.bidDropWhenShut, ah.bidDropSays = nil, nil, nil, nil
W.throttleViolations, W.bidThrottled = nil, nil
W.violations = {}
W.tsm, W.noTSM = { Destroy = {}, DBMarket = { [10940] = 150 } }, false -- (TSM has prices for this game: a dust)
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
local ODD, PRICEY, FINE, VEND, WAND = 53001, 53002, 53003, 53004, 11288
W.items[ODD] = { name = "Odd Gloves", quality = 2, classID = 4, minLevel = 12, ilvl = 17, sellPrice = 150, equipLoc = "INVTYPE_HAND" }
W.items[PRICEY] = { name = "Pricey Bracers", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 150, equipLoc = "INVTYPE_WRIST" }
W.items[FINE] = { name = "Fine Belt", quality = 2, classID = 4, minLevel = 13, ilvl = 18, sellPrice = 150, equipLoc = "INVTYPE_WAIST" }
W.items[VEND] = { name = "Heavy Shield", quality = 2, classID = 4, minLevel = 14, ilvl = 19, sellPrice = 600, equipLoc = "INVTYPE_SHIELD" }
W.items[WAND] = { name = "Greater Magic Wand", quality = 2, classID = 2, minLevel = 13, ilvl = 18, sellPrice = 300, equipLoc = "INVTYPE_RANGEDRIGHT" }
-- ODD: TradeSkillMaster has no disenchant value; PRICEY: TSM says 1s (ours is 4s 44c, 344% over); FINE: TSM near
-- ours; VEND: no TSM value, but the vendor pays 6s (certain: never asked about)
W.tsm.Destroy[PRICEY], W.tsm.Destroy[FINE] = 100, 440
ah.setItems(ODD, { { auctionID = 9201, buyout = 100, quantity = 1 } })    -- 3s 22c profit
ah.setItems(PRICEY, { { auctionID = 9202, buyout = 150, quantity = 1 } }) -- 2s 72c
ah.setItems(FINE, { { auctionID = 9203, buyout = 200, quantity = 1 } })   -- 2s 22c
ah.setItems(VEND, { { auctionID = 9204, buyout = 450, quantity = 1 } })   -- 1s 50c at a vendor
ah.setItems(WAND, { { auctionID = 9205, buyout = 1, quantity = 1 } })     -- 1 copper: would be the best deal of all

print("== greens that cannot be disenchanted (the enchanter's wands)")
check(D.NO_DE_ITEMS[11287] and D.NO_DE_ITEMS[11288] and D.NO_DE_ITEMS[11289] and D.NO_DE_ITEMS[11290], "the four wands an enchanter makes are listed")
local v, why = V.of(WAND)
check(v == nil and why == "cannot be disenchanted", "a Greater Magic Wand has no value: " .. tostring(why))
check(V.disenchantable(V.item(ODD)) and not V.disenchantable(V.item(WAND)), "other greens still can be")

W.fire("AUCTION_HOUSE_SHOW")
W.run(40)
check(P.warmState(), "the warm-up is done")
check(dealOf(WAND) == nil and Sc.deal(9205) == nil, "the wand at 1 copper is never a deal")
check(dealOf(ODD) and dealOf(PRICEY) and dealOf(FINE) and dealOf(VEND) and #Sc.list() == 4, "the four others are (" .. #Sc.list() .. ")")

print("== which deals are asked about first")
check(V.tsmDestroy(ODD) == nil and select(2, V.tsmDestroy(ODD)) == true and V.tsmDestroy(FINE) == 440, "TradeSkillMaster's own disenchant value, or none")
local w = B.warning(dealOf(ODD))
check(w and w:find("TradeSkillMaster has no disenchant value for it at all", 1, true) ~= nil, "no TSM value: asked about")
w = B.warning(dealOf(PRICEY))
check(w and strip(w):find("4s 44c before the cut, is 344% over TradeSkillMaster's 1s", 1, true) ~= nil, "far over TSM's value: asked about: " .. strip(w or ""))
check(B.warning(dealOf(FINE)) == nil, "TSM's value near ours: not asked about")
check(B.warning(dealOf(VEND)) == nil, "a vendor deal (certain): not asked about, with no TSM value")
check(V.warning({ itemID = ODD, best = "disenchant", source = "tsm" }) == nil, "a deal valued by TSM itself: not asked about")
Core.set("warnOverTSM", 400)
check(B.warning(dealOf(PRICEY)) == nil, "the threshold at 400%: 344% over is not asked about")
Core.set("warnOverTSM", 0)
check(B.warning(dealOf(PRICEY)) == nil and Core.settingText("warnOverTSM") == "never", "at 0: never")
Core.set("warnOverTSM", 200)
Core.set("warnNoTSM", false)
check(B.warning(dealOf(ODD)) == nil, "Warn: no TSM disenchant value off: not asked about")
Core.set("warnNoTSM", true)
W.noTSM = true
check(B.warning(dealOf(ODD)) == nil and B.warning(dealOf(PRICEY)) == nil, "TradeSkillMaster not loaded: nothing to compare with, nothing asked")
W.noTSM = false
W.tsm.DBMarket = {}
V.forgetTSMData()
check(B.warning(dealOf(ODD)) == nil and B.warning(dealOf(PRICEY)) ~= nil, "TradeSkillMaster with no prices for this game: no value means nothing, not asked about (far over still is)")
W.tsm.DBMarket = { [10940] = 150 }
V.forgetTSMData()
Win.show()
W.run(1)
check(strip(Win.dealName(dealOf(ODD))):find("(check)", 1, true) and not strip(Win.dealName(dealOf(FINE))):find("(check)", 1, true), "the window marks a deal it asks about (check)")
check(strip(Win.nextLabel:GetText()):find("Odd Gloves for 1s: 3s 22c profit. It asks first", 1, true) ~= nil, "and says the next press asks first: " .. strip(Win.nextLabel:GetText()))

print("== a press opens the question instead of buying")
local frame = B.warnFrame
press()
check(#bids() == 0 and S.warn and S.warn.auctionID == 9201 and frame:IsShown(), "no buyout: the question is open")
check(strip(frame.head:GetText()) == "Buy [Odd Gloves] for 1s?" and strip(frame.body:GetText()):find("Some greens cannot be disenchanted", 1, true) ~= nil, "it says what and why: " .. strip(frame.head:GetText()))
W.run(0.5)
check(Win.buyButton:GetText() == "Answer the question" and strip(Win.nextLabel:GetText()) == "Waiting for your answer about Odd Gloves.", "the window waits for the answer")
press()
check(#bids() == 0 and lastChat("Answer the question about", true) ~= nil, "another press buys nothing while it is open, and says so")
local ok, rwhy = B.buy(dealOf(FINE), "row")
check(not ok and rwhy:find("answer the question", 1, true) ~= nil, "a row's click neither: " .. tostring(rwhy))

print("== Don't buy: the item is passed over this session")
W.click(_G.DisenchantFlipsWarnNo)
check(not frame:IsShown() and S.warn == nil and S.noItems[ODD] and #bids() == 0, "closed, nothing bought, remembered")
check(lastChat("Not buying", true) ~= nil and B.why(dealOf(ODD)):find("you chose not to buy it", 1, true) ~= nil, "said, and the deal says why it is not bought")
check(B.next().auctionID == 9202, "the next press goes to the next deal")

print("== Escape: the same as Don't buy")
press()
check(S.warn and S.warn.itemID == PRICEY and frame:IsShown() and #bids() == 0, "the bracers far over TSM's value: asked about")
check(strip(frame.body:GetText()):find("344% over", 1, true) ~= nil, "the question says how far over")
check(W.escape() >= 1 and not frame:IsShown() and S.warn == nil and S.noItems[PRICEY], "Escape closes it, and passes the item over")
Win.show() -- (Escape closed the window too, as in the game)

print("== no question for the rest")
press()
check(#bids() == 1 and lastBid().auctionID == 9203 and lastBid().hw, "the belt (TSM's value near ours) is bought at once")
settle()
press()
check(#bids() == 2 and lastBid().auctionID == 9204, "and the vendor deal")
settle()
check(S.count == 2, "two bought")

print("== Buy anyway: that click buys it, and the item is not asked about again")
S.noItems = {}
W.run(8)
press()
check(S.warn and S.warn.itemID == ODD, "the gloves: asked about again (a new session's choice)")
check(not _G.DisenchantFlipsWarnBuy:IsEnabled(), "Buy anyway is greyed out for the first moment")
W.click(_G.DisenchantFlipsWarnBuy)
check(#bids() == 2 and S.warn ~= nil, "a click on it then (the second of a quick double click) buys nothing")
W.run(1)
check(_G.DisenchantFlipsWarnBuy:IsEnabled(), "then it can be clicked")
W.click(_G.DisenchantFlipsWarnBuy)
check(#bids() == 3 and lastBid().auctionID == 9201 and lastBid().amount == 100 and lastBid().hw == true, "the buyout is sent inside the click on Buy anyway")
check(not frame:IsShown() and S.warn == nil and S.okItems[ODD], "the question is closed")
settle()
check(S.count == 3 and db.bought[#db.bought].itemID == ODD, "bought, counted and remembered")
ah.setItems(ODD, { { auctionID = 9211, buyout = 110, quantity = 1 } })
W.run(8)
check(B.warning(dealOf(ODD)) == nil, "another one: no question this session")
press()
check(lastBid().auctionID == 9211, "bought at a press")
settle()

print("== Buy anyway when the deal is gone meanwhile")
ah.setItems(PRICEY, { { auctionID = 9212, buyout = 150, quantity = 1 } })
S.noItems = {}
W.run(8)
press()
check(S.warn and S.warn.auctionID == 9212, "asked about the bracers")
W.run(1)
ah.setItems(PRICEY, {}) -- (somebody else bought it while the question was open)
W.run(8)
check(Sc.deal(9212) == nil, "the scan, going on meanwhile, finds it gone")
local n = #bids()
W.click(_G.DisenchantFlipsWarnBuy)
check(#bids() == n and lastChat("is no longer on the list", true) ~= nil, "not bought, and why")

ah.setItems(PRICEY, { { auctionID = 9213, buyout = 150, quantity = 1 } })
W.run(8)
press()
check(S.warn and S.warn.auctionID == 9213 and not S.okItems[PRICEY] and #bids() == n, "an answer that bought nothing is not remembered: the next one is asked about")
B.dismiss()

print("== a question put away unanswered: the auction house shut, the interface hidden")
W.fire("AUCTION_HOUSE_CLOSED")
check(S.warn == nil and not frame:IsShown() and not S.noItems[PRICEY] and not S.okItems[PRICEY], "the auction house shut: the question is put away, nothing remembered")
W.fire("AUCTION_HOUSE_SHOW")
W.run(8)
press()
check(S.warn and S.warn.itemID == PRICEY and frame:IsShown(), "asked again at the next press")
UIParent:Hide()
press()
check(S.warn == nil and lastChat("cannot be seen with the interface hidden", true) ~= nil and #bids() == n, "the interface hidden (Alt-Z): put away, nothing bought, said")
UIParent:Show()

print("== Ignore item: on the Ignore list for good")
ah.setItems(PRICEY, { { auctionID = 9214, buyout = 150, quantity = 1 } })
W.run(8)
n = #bids()
press()
check(S.warn and S.warn.itemID == PRICEY, "asked about the bracers again")
W.click(_G.DisenchantFlipsWarnIgnore)
check(I.has(PRICEY) and db.ignore[PRICEY] and db.ignore[PRICEY].name == "Pricey Bracers" and type(db.ignore[PRICEY].t) == "number", "the item is on the list, kept in the saved settings")
check(not frame:IsShown() and S.warn == nil and #bids() == n and lastChat("Ignoring", true) ~= nil, "closed, nothing bought, said")
check(dealOf(PRICEY) == nil, "its deals are gone at once")
W.run(8)
check(dealOf(PRICEY) == nil and Sc.deal(9214) == nil, "and found no more by the scan")

print("== the Ignore menu")
W.slash("ignore")
check(I.frame:IsShown(), "/df ignore opens it")
check(Win.buttons.ignore:GetText() == "Ignore list (1)", "the window's button counts what is ignored: " .. Win.buttons.ignore:GetText())
ah.setItems(ODD, { { auctionID = 9221, buyout = 100, quantity = 1 } })
ah.setItems(FINE, { { auctionID = 9223, buyout = 200, quantity = 1 } })
W.run(8)
I.refresh()
local list = I.candidates()
check(#list == 3 and list[#list].itemID == PRICEY and list[#list].ignored, "it lists the deals now, then what is ignored (" .. #list .. ")")
local oddRow, prRow = rowOf(ODD), rowOf(PRICEY)
check(oddRow and not oddRow.tick:GetChecked() and strip(oddRow.note:GetText()) == "No TSM value", "the gloves: not ticked, marked No TSM value")
check(prRow and prRow.tick:GetChecked() and strip(prRow.note:GetText()) == "", "the bracers: ticked")
check(strip(I.pageLabel:GetText()) == "1 ignored. Page 1 of 1.", strip(I.pageLabel:GetText()))
W.click(oddRow)
check(I.has(ODD) and rowOf(ODD).tick:GetChecked() and dealOf(ODD) == nil, "a click on a row ticks it: ignored, its deal gone")
W.click(rowOf(PRICEY).tick)
check(not I.has(PRICEY) and rowOf(PRICEY) and not rowOf(PRICEY).tick:GetChecked(), "a click on a tick unticks it: no longer ignored, still listed (unticked) while the menu is open")
W.click(rowOf(PRICEY))
check(I.has(PRICEY) and rowOf(PRICEY).tick:GetChecked(), "so a slip is undone with another click")
W.click(rowOf(PRICEY))
check(not I.has(PRICEY), "unticked again")
ah.setItems(PRICEY, { { auctionID = 9232, buyout = 150, quantity = 1 } })
W.run(8)
check(dealOf(PRICEY) ~= nil, "and its auctions are deals again at the next pass")
W.cursor = { kind = "item", id = FINE, link = W.link(FINE) }
W.click(I.slot)
check(I.has(FINE) and W.cursor == nil and dealOf(FINE) == nil, "an item dropped on the slot is ignored")
check(W.escape() >= 1 and not I.frame:IsShown(), "Escape closes the menu")
Win.show()
W.click(Win.buttons.ignore)
check(I.frame:IsShown(), "the window's Ignore list button opens it")
W.click(Win.buttons.ignore)
check(not I.frame:IsShown(), "and closes it")

print("== a right-click on a deal's row ignores its item")
W.run(1)
local prDealRow
for _, row in ipairs(Win.dealRows) do if row.deal and row.deal.itemID == PRICEY then prDealRow = row end end
n = #bids()
check(prDealRow ~= nil, "the bracers are on the window's Deals list")
W.chat = {}
W.click(prDealRow, "RightButton")
check(I.has(PRICEY) and #bids() == n and lastChat("Ignoring", true) ~= nil and dealOf(PRICEY) == nil, "ignored, not bought, said")

print("== /df ignore <item> and /df ignore list")
W.chat = {}
W.slash("ignore list")
check(lastChat("3 item(s) ignored", true) ~= nil, "the list in chat")
W.slash("ignore " .. ODD)
check(not I.has(ODD) and lastChat("is no longer ignored", true) ~= nil, "/df ignore <ID> takes one off")
W.slash("ignore " .. W.link(ODD))
check(I.has(ODD) and lastChat("is ignored now", true) ~= nil, "/df ignore <link> puts one on")
check(B.why({ itemID = ODD, house = DF.House.current() }):find("Ignore list", 1, true) ~= nil, "a press never buys an ignored item")
I.remove(ODD); I.remove(PRICEY); I.remove(FINE)
check(I.count() == 0, "all taken off")

print("== how often the materials are read")
check(db.matsEvery == 15 and P.every() == 15 and P.window() == 60 and P.gap() == 300, "every 15 s to start with; the average over 1 min; a gap of 5 min restarts the warm-up")
W.chat = {}
W.slash("matscan 5m")
check(db.matsEvery == 300 and lastChat("Materials are read every 5 min", true) ~= nil, "/df matscan 5m: every 5 minutes")
check(P.window() == 330 and P.gap() == 630, "the live average reaches back past one reading; the warm-up's gap grows with it")
W.slash("matscan 2:30")
check(db.matsEvery == 150, "/df matscan 2:30")
W.slash("matscan 45")
check(db.matsEvery == 45, "/df matscan 45")
W.slash("matscan 5")
check(db.matsEvery == 45 and lastChat("15 s to 15 min", true) ~= nil, "under 15 s: refused, and why")
Core.set("matsEvery", 15)
W.run(1)
check(Win.buttons.matsEvery:GetText() == "Materials every 15 s", Win.buttons.matsEvery:GetText())
W.click(Win.buttons.matsEvery)
check(db.matsEvery == 30 and Win.buttons.matsEvery:GetText() == "Materials every 30 s", "a click: the next step, 30 s")
W.click(Win.buttons.matsEvery, "RightButton")
check(db.matsEvery == 15, "a right-click: back to 15 s")
W.click(Win.buttons.matsEvery, "RightButton")
check(db.matsEvery == 600, "below 15 s: round to 10 min")
W.click(Win.buttons.matsEvery)
check(db.matsEvery == 15, "past 10 min: round to 15 s")

Core.set("matsEvery", 300)
W.run(20)
local sent = P.state.sent
W.run(120)
check(P.state.sent == sent, "every 5 minutes: no reading in 2 minutes")
W.run(200)
check(P.state.sent == sent + 1, "then one")
check(P.warmState(), "5 minutes between readings does not restart the warm-up")
Core.set("matsEvery", 15)
check(P.state.nextAt <= P.state.sentAt + 15 + 0.01, "made shorter: the next reading is due 15 s after the last one")
sent = P.state.sent
W.run(20)
check(P.state.sent > sent, "and comes")

print("== the warm-up with readings far apart")
Core.set("matsEvery", 300)
W.run(20)
check(P.warmState(), "still done")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(400)
W.fire("AUCTION_HOUSE_SHOW")
check(not P.warmState(), "away from the auction house for over 5 minutes: it starts again, though readings are 5 minutes apart")
W.run(40)
check(not P.warmState(), "past the 30 s warm-up with one reading: not done (two readings at least)")
W.run(300)
check(P.warmState(), "done at the second reading")
Core.set("matsEvery", 15)

print("== all of it by the rules")
local allHardware = true
for _, bid in ipairs(bids()) do if not bid.hw then allHardware = false end end
check(allHardware and #W.violations == 0, "every buyout was sent inside a key press or a click (" .. #bids() .. " of them)")
check((W.throttleViolations or 0) == 0, "no search or browse was sent while the game's gate was shut")
W.fire("AUCTION_HOUSE_CLOSED")
Win.hide()
I.hide()
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end
db.ignore = {}
S.okItems, S.noItems, S.warn = {}, {}, nil
W.money = nil
