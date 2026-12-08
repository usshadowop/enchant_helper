# Disenchant Flips: the code

A map of the addon for anyone changing it. `docs/PLAN.md` has why and what comes next; `CHANGELOG.md` what each
version changed.

## Files

Loaded in this order (`DisenchantFlips/DisenchantFlips.toc`); every file hangs its part off the one global table,
`DisenchantFlips` (`DF` in the code). The addon was Enchant Helper (`EnchantHelper`, `EnchantHelperDB`, `/eh`) until
0.3.0; `/eh` still works, and a copy of the old addon still installed is named in chat at login.

| File | What it does |
|---|---|
| `DisenchantFlips.lua` | The core (`DF.Core`): saved settings and their defaults (`DF.DEFAULTS`), filled in at `ADDON_LOADED` (a table default fills in its missing parts); **the settings the panel, the window and the commands share** (`Core.SETTINGS`: key, section, name, range, unit, step, tooltip), read with `Core.get`, changed with `Core.set(key, value, from)` (checks the range; tells every `Core.onSet` listener), shown with `Core.settingText`; `Core.on(event, fn)` for events (any file adds its own); `Core.command(word, fn, help)` for `/df <word>`, `Core.run(word, rest)` to run one from a button; chat (`Core.Print`), money text (`Core.money`), ages (`Core.age`), lengths of time (`Core.duration`), the secret-value guard (`Core.IsSecret`). `/df` alone opens the window; `/df help` (`Core.status`) prints the state of things and every command's help line. |
| `Data.lua` | The disenchant table (`DF.Data`): the 24 materials (`MATS`, `MAT_ORDER`), the 11 rows by required level with an item-level column for items with none (`ROWS`), the green armor and weapon splits (`GREEN`), the blue rule; slots that never disenchant (`NO_DE_SLOTS`) and items that never do (`NO_DE_ITEMS`, 0.6.0: the four wands an enchanter makes). `D.rowFor(minLevel, itemLevel)` picks the row; `D.outcomes(row, quality, class, itemLevel)` lists what an item gives (nil where the table has nothing: purples, blues under item level 20). Where each figure comes from is in the file's header. |
| `House.lua` | Which auction house you are at (`DF.House`): `current()` gives "faction" or "neutral", told from the zone (Stranglethorn, Tanaris, Winterspring, or the subzones Booty Bay, Gadgetzan, Everlook: neutral); `cut()` the house's cut (settings `cutFaction` 5, `cutNeutral` 15). `/df ah` shows it or sets it by hand for the session. |
| `Gate.lua` | One auction house request at a time, and the trace (`DF.Gate`). `G.free()`: the auction house is open, nothing of ours is in flight, the game's gate is open; `G.paced()`: that, and a second since the last request (routine requests keep to one a second). `G.take(who, what)` / `G.release(who)`: who owns the request in flight ("materials", "browse", "more", "search"); an answer not here in `G.TIMEOUT` (5 s) is given up on (`what.onTimeout`). `G.hold(seconds)` / `G.unhold()` / `G.held()`: a purchase is on its way (`Buy.lua`), nothing of ours is sent meanwhile. `G.claimList(who)` / `releaseList` / `listFree`: who holds the browse list (the scanner, while it reads a band's pages). `G.add(fn)`: run every frame while the auction house is open, in the order added (the one `OnUpdate` frame is here); `G.onOpen(fn)`, `G.onClose(fn)`. The trace: `G.trace(fmt, ...)` behind `if G.tracing`, into the saved table `DisenchantFlipsTrace` (the last 4000 lines); `/df trace on\|off\|clear\|show <n>`, setting `trace`. |
| `Prices.lua` | The materials' prices (`DF.Prices`). While the auction house is open, `P.update` (run by the gate, before the scanner) sends one `SearchForItemKeys` for all materials when the gate is free and nobody holds the browse list, on the timing of the average scans (0.7.0): a scan reads them every 15 s for `P.window()` seconds (the setting `average`, 60 to start with), and a new scan starts every `P.every()` seconds (`matsEvery`, 15 s to 15 minutes), start to start; the first when the auction house opens. `P.bursting()`: whether scans pause between them (`matsEvery` more than `average` and 15 s); if not, it reads every 15 s with no pause, as before 0.7.0. The running scan is `P.state.burst` (its readings keep to its 15 s marks); when its last answer is in it becomes `P.state.done[house]` (`from`, `to`, `n`; not saved). `P.liveRange()`: which readings make the live price; `P.onResults` reads the answer at `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` when the request in flight is the materials' (one not here in 5 s is given up on). `P.dueIn()`: seconds until the next reading (the scanner stands back for it). `P.note` keeps each reading per house. `P.price(itemID)` gives the price and where it came from: "live" (the average of the readings in `P.liveRange()`: with no pauses, the last `average` seconds; with pauses, the last finished scan while it is younger than `matsEvery` and a minute, else the running scan's so far; baits left out by the guard), "last" (with its age), "tsm" (`DBMarket`), or nil. `P.warmState()`: the warm-up (buying waits for it; done takes the `warmup` time, two readings at least, and since 0.8.0 the first average scan of the run: with pauses a finished scan in `P.state.done` no older than the run's start, with none readings for `average` seconds; `ScanLeft` works out the time left, `P.warmLeft()` the countdown); a gap of more than `P.gap()` between readings restarts it (5 minutes, or twice `matsEvery` and 30 s when that is longer), but the plain 5 minutes when the gap spans a visit to elsewhere. `P.liveState()` (0.8.0): the state at the top of the window, "Warming up m:ss" / "Live" / "Not live", and "last scan ... ago" (`P.clock` writes m:ss). `P.counts()`, `P.warmText()`, `P.shortText()`, `P.scanNow()`, `P.liveText()`, `P.lastScan()`: for the window and the commands. `/df prices`, `/df check`. |
| `Value.lua` | An item's disenchant value (`DF.Value`). `V.of(item)` gives `gross` (before the cut), `net` (after), `maxBuy` (net less the margin, or under the vendor price when the vendor pays more), `best` ("disenchant" or "vendor"), `kind` (the worst price source among its materials), and `parts` (each material's share); or nil and why. Items with no table row take TSM's `Destroy` (`source = "tsm"`). Asks the client for item data it has not loaded, at most once in 5 s per item. `V.tsmDestroy(itemID)`: TSM's own `Destroy` (or nil) and whether TSM is there; `V.tsmHasData()`: whether TSM has a `DBMarket` price for any material (read at most once a minute). `V.warning(d)` (0.6.0): the sentence a purchase asks about first, or nil: TSM has no `Destroy` for the item (`warnNoTSM`), or our value before the cut is more than `warnOverTSM`% over TSM's; never for vendor deals, TSM-valued deals, or without TSM or its data. `V.breakdown(v, buyout)` (0.7.0): the working as lines for the window's tooltips (each material: chance x count x price and its source = value; the sum, TSM's `Destroy` beside it, the cut, the margin, the vendor, what to buy at, the profit). `V.gross(outcomes)` is the sum for a list of outcomes; `V.rowBuy(row)` the most any item of a table row is worth buying at from the table (the dearest of green armor, green weapon and blue): where the scanner stops reading a band. `/df value`, `/df margin`. |
| `Ignore.lua` | The Ignore list (`DF.Ignore`, 0.6.0): items left out of the deals and never bought, by item ID, saved in `DisenchantFlipsDB.ignore`. `I.has`, `I.add(item, link, name)`, `I.remove`, `I.toggle`, `I.count`; `I.onChange(fn(itemID, ignored))` (the scanner drops the item's deals and queued searches). 0.7.0: `I.onlyIgnored` (the "Show" button: the ignored items alone), a Remove button on each ignored row, a right-click on a row opens `Menu.forItem`; `I.show(onlyIgnored)`. The menu (`DisenchantFlipsIgnoreFrame`, Escape closes it): a drop slot, 12 rows a page of `I.candidates()` (the deals now, then what is ignored, then what was unticked since it opened), a tick each, "No TSM value" beside items TSM has no `Destroy` for. `/df ignore` (the menu), `/df ignore <item>`, `/df ignore list`. |
| `Scan.lua` | The scanner (`DF.Scan`): goes round the table's 11 level bands while the auction house is open, one `SendBrowseQuery` each (required levels, green to purple, weapons and armor, cheapest first), looks at the rows up to `V.rowBuy` (more pages with `RequestMoreBrowseResults` only while under it, at most `Sc.MAX_PAGES`), searches each row listed at or under its item's buy price with the row's own key (`SendSearchQuery`, later `RefreshItemSearchResults`), and keeps every auction at or under the buy price that is not your own as a deal. `Sc.list()`: the deals, the most profit first, valued at this moment's prices (a deal over its buy price now is left out; one nobody confirmed for `Sc.FRESH`, 3 minutes, is dropped). `Sc.deal(id)`, `Sc.drop(id, recheck)`, `Sc.count()`, `Sc.statusText()`. An ignored item (`Ignore.lua`) is passed over in the rows and its deals dropped. A deal carries `gross` and `cut` too (for the warning). State in `Sc.state` (band, phase, `keys` by key text, `deals` by auction number, `stats`). `/df scan on\|off`, `/df deals`; setting `scan`. What is not checked in the game is listed in its header. |
| `Buy.lua` | Press to buy (`DF.Buy`). `B.press(how)`: one `C_AuctionHouse.PlaceBid(auctionID, buyout)` on `B.next()`, the deal with the most profit that `B.why(d)` has nothing against (buying on, auction house open, warm-up done, this house, not on a TradeSkillMaster value unless `buyTSM`, material prices no older than `B.OLD`, the limits `capItem` / `capSession` / `minProfit`, the gold). `B.buy(d)`: one named deal (a row's click). Before sending, `B.warning(d)` (`Value.warning`, unless the item was bought with "Buy anyway" this session): the press opens a question instead (`B.ask`, frame `DisenchantFlipsWarnFrame`; `B.state.warn`) and buys nothing; `B.answer("buy" | "no" | "ignore")` from its buttons (`DisenchantFlipsWarnBuy`, greyed out for `B.ASK_DELAY` = 0.75 s, buys inside its click; `...No` and Escape pass the item over this session, `B.state.noItems`; `...Ignore` puts it on the Ignore list); `B.dismiss()` puts it away unanswered (the auction house shut, the interface hidden). `B.why` also refuses ignored items and items passed over. One purchase at a time (`B.state.pending`), `G.hold` while it is on its way; `AUCTION_HOUSE_PURCHASE_COMPLETED`: remembered in `DisenchantFlipsDB.bought` and counted to the session (`spent`, `count`, `profit`); `AUCTION_HOUSE_SHOW_ERROR`: not bought, the deal dropped and its item read again; no answer in `B.PENDING` (3 s): given up on (`B.state.late` still counts a completion that comes after all); `AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED`: the deal stays. The key: the globals `DisenchantFlips_BuyPressed`, `DisenchantFlips_WindowPressed` and `BINDING_NAME_...`. The wheel: `DisenchantFlipsWheelButton` and `B.applyWheel()` (override bindings while the auction house is open; not changed in combat). `B.buttonText()`, `B.nextText()`, `B.sessionText()` for the window. `/df buy`, `/df key`, `/df wheel`, `/df cap`, `/df minprofit`, `/df bought`. |
| `Menu.lua` | The right-click menu (`DF.Menu`, 0.7.0; frame `DisenchantFlipsContextMenu`, Escape closes it): the addon's own frame at the mouse, a button a line, Cancel last. `M.open(title, entries)`, `M.close()`, `M.isOpen()`, `M.find(text)`; `M.forItem(itemID, link, name, deal)`: "Buy this one" (with a deal; `Buy.buy` inside the click, a hardware event), "Add to the Ignore list" or "Remove from the Ignore list", "Show the value math in chat" (`/df value`), "Open the Ignore list" (ignored only). Opened by a right-click on a Deals row (`Window.lua`) or an Ignore list row (`Ignore.lua`). |
| `Bindings.xml` | The key bindings (`DISENCHANTFLIPS_BUY`, `DISENCHANTFLIPS_WINDOW`). The game loads it by itself: it is not in the `.toc`. |
| `Tooltip.lua` | The tooltip lines (`DF.Tooltip`), added through `TooltipDataProcessor.AddTooltipPostCall` on item tooltips. `T.lines(item)` builds them from `V.of`; Shift adds each material. An error is caught and said once in chat, so a tooltip never breaks. `/df tooltip on|off`. |
| `Options.lua` | The options panel in the game's Options > AddOns (`DF.Options`), built at `ADDON_LOADED` with the client's own settings list (`Settings.RegisterVerticalLayoutCategory`, one `RegisterProxySetting` per `Core.SETTINGS` entry, `CreateSlider` / `CreateCheckbox`, section headers, a button that opens the window; the calls Forever's `Blizzard_ImplementationReadme.lua` gives). Each setting reads and writes through `Core.get` / `Core.set`; a slider's in-between value goes to the nearest step; a change made elsewhere is sent to the panel (`NotifyUpdate`). `O.open()` opens the game's options at it. `/df options`. |
| `Window.lua` | The window (`DF.Window`, frame `DisenchantFlipsFrame`): beside the title, `Win.liveLabel` and `Win.agoLabel` (0.8.0, from `P.liveState()`: "Warming up 2:45" orange, "Live" green, "Not live" grey, then "last scan 3 min ago"); the state of things (read again every second while shown), the item value slot (an item dropped or clicked onto it from the cursor; hover: its tooltip; click: `/df value`; right-click: empty), the auction house buttons (`House.set`), a button per feature, each running the same code as its command (`Core.run`, `Core.set`), the Deals list (`Win.showDeals`: the scan's state, then up to 8 rows of `Sc.list()` with buyout, worth and profit; a row `Buy.why` has something against is grey; hover: the item's tooltip, why, and `V.breakdown` with the prices of now; click: `Buy.buy`; right-click: `Menu.forItem` (0.7.0; 0.6.0 ignored at once); a deal the press would ask about is marked "(check)"), the Ignore list button and the average scan button (`Win.matsText`, `Win.nextMatsEvery`: always, 2, 5, 10, 15 minutes; right-click back), and the Buy button (`DisenchantFlipsBuyButton`: `Buy.press`) with what the next press does and what the session spent. `Win.toggle()`, `show()`, `hide()`; Escape closes it (`UISpecialFrames`); where it was left is saved. |
| `Minimap.lua` | The minimap button (`DF.Minimap`), Item Sniper's layout: left-click the window, right-click the options, drag to move. Shown or hidden by the `minimap` setting. `/df minimap on|off`. |

## Saved data

Two tables (account-wide): `DisenchantFlipsDB`, below, and `DisenchantFlipsTrace` (0.4.0: `lines`, `t0`, `dropped`; the
trace, written only while `/df trace on`). Before 0.3.0 the first it was `EnchantHelperDB`, in the old addon's own file; the
new name cannot read it, so 0.3.0 started from the defaults.

| Key | What |
|---|---|
| `margin`, `warmup`, `scan`, `buy`, `wheel`, `capItem`, `capSession`, `minProfit`, `buyTSM`, `warnNoTSM`, `warnOverTSM`, `matsEvery`, `average`, `guard`, `cutFaction`, `cutNeutral`, `tooltip`, `trace` | Settings (see `DF.DEFAULTS` and `Core.SETTINGS`). `average` came in 0.2.0; `scan` and `trace` in 0.4.0; `buy`, `wheel`, `capItem` and `capSession` (gold), `minProfit` (silver) and `buyTSM` in 0.5.0; `warnNoTSM` (on), `warnOverTSM` (%, 200; 0 = never) and `matsEvery` (seconds, 15) in 0.6.0. 0.7.0 kept the keys but changed what `average` and `matsEvery` mean: the length of an average scan, and the time from one scan's start to the next. |
| `ignore` | The Ignore list (0.6.0): `[itemID] = { name, link, t = time() }`. |
| `bought` | What was bought (0.5.0), oldest first, the last 1000: `{ t = time(), auctionID, itemID, link, name, quality, paid, worth, best ("disenchant" / "vendor"), kind, source, house, band, char }`. The disenchant step and the ledger will read it. |
| `minimap` | The minimap button: `show` (true / false), `angle` (degrees round the minimap, 0 = east; 225 to start with). 0.2.0. |
| `window` | Where the window was left: `point`, `relPoint`, `x`, `y` (empty: the middle of the screen). 0.2.0. |
| `prices[house][itemID]` | A material's readings at a house ("faction" / "neutral"): `{ t = time(), p = lowest price, q = listed }`, the last 40. |
| `warm[house]` | The warm-up: `since` (the start of the unbroken run of readings), `last` (the newest), `n` (readings in the run, 0.6.0). |
| `settingsVersion` | For migrations (1). |

## Main flows

**A request.** Every auction house request of the addon goes through `Gate.lua`: `AUCTION_HOUSE_SHOW` → the gate's
frame runs `P.update`, then `Sc.update`, every frame → whoever has something due checks `G.free()` (the materials) or
`G.paced()` (the scanner), calls `G.take`, sends → its answer's event → `G.release`. The materials go first whenever
their time is up (the next 15 s mark of a scan, or the next scan's start); the scanner sends nothing in the 0.7 s before that, and holds the browse list (which both answers
come through) only while it reads one band's pages; switched off (`/df scan off`) it lets go of the list and of its
request in flight at once (`StandDown`).

**A material's price.** Auction house opens (`AUCTION_HOUSE_SHOW`) → `P.update` sends `SearchForItemKeys` with all 24
keys (level-0 keys; the answer carries each item's real key) → `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` → `P.onResults`
notes each material listed (`minPrice`, `totalQuantity`) under the house you are at → every 15 s again until the scan's
`average` seconds are up → a new scan `matsEvery` after this one started (at once again when they run into each other)
until `AUCTION_HOUSE_CLOSED`. Closing in the middle of a scan throws it away; opening again starts one at once, unless
the last whole scan here is recent enough that the next is not due yet. `P.price` then answers from the readings, or falls back. A list with none of the materials in
it is not the answer (someone else's search); an empty list is waited on for `P.EMPTY` (1 s) for its rows, then taken
as "nothing listed". Only an answer with at least one price counts as a reading for the warm-up.

**An item's value.** `V.of(link)` → `C_Item.GetItemInfo` (quality, item level, required level, vendor price, class) →
not a weapon or armor of green, blue or purple quality: no value → `D.rowFor` → `D.outcomes` → each material's
`P.price` → sum, the cut of the house you are at, the margin, the vendor floor.

**A deal.** `Sc.update` → the next band whose `V.rowBuy` is above 0 → `SendBrowseQuery` →
`AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` → `GetBrowseResults`: one row per item key (`itemKey`, `minPrice`,
`totalQuantity`) → 40 rows a frame, cheapest first, until `minPrice` passes the band's `V.rowBuy` → a row at or under
`V.of(itemID).maxBuy` is a hit (unless its lowest price and count are as they were when it was searched less than a
minute ago) → more pages while the last row is still under the band's price (`RequestMoreBrowseResults`,
`AUCTION_HOUSE_BROWSE_RESULTS_ADDED`) → each hit: `SendSearchQuery(key)` → `ITEM_SEARCH_RESULTS_UPDATED` →
`Sc.readKey`: every `GetItemSearchResultInfo` with a buyout at or under `maxBuy`, not `containsOwnerItem` or
`containsAccountItem` (the auction house does not sell you your account's own), into `Sc.state.deals[auctionID]` → the
next band. A key no longer among a band's rows, or listed over its buy price, loses its deals; a band answered with
no rows, or whose list another search replaced, proves nothing gone. A setting that moves prices (margin, cuts,
average, `matsEvery`, bait guard) has every hit read again. An item on the Ignore list is never a hit.

The browse list and its events are shared with the game's own auction house window, so a browse event can come with
no answer of ours awaited (`OnBrowseUnasked` in `Scan.lua`): rows added unasked while a band is read are the band's
next rows (the game's Buy tab fetched them); a non-empty list right after our browse was answered empty, with nothing
sent since, is that browse's late answer; a list whose first row's key differs is another search's (`S.foreign`): no
more pages of it, and the band ends without concluding anything.

**A purchase.** A key press (`Bindings.xml` → `DisenchantFlips_BuyPressed`), the window's Buy button, a wheel tick
(`DisenchantFlipsWheelButton`) → `B.press` → `B.next()` (`Sc.list()`, the first deal `B.why` passes) → `B.warning(d)`: if it has something, the
question opens and nothing more happens until a click on "Buy anyway" (`B.answer`, which checks the deal and `B.why`
again, inside the click) →
`G.hold(3)` and `C_AuctionHouse.PlaceBid(auctionID, buyout)`, inside the press → `AUCTION_HOUSE_PURCHASE_COMPLETED`
→ into `db.bought`, the session's totals, `Sc.drop(id, true)` (the item is read again at the next pass; the server's
own re-send of its rows, `ITEM_SEARCH_RESULTS_UPDATED`, is read at once) → `G.unhold()`. A click on a row: `B.buy(d)`,
the same from there.

A purchase that does not complete: `AUCTION_HOUSE_SHOW_ERROR` or 3 s of silence ends the wait; the auction goes into
`B.state.refused` and `B.why` passes it over (10 minutes, `B.REFUSED`; 30 s, `B.RETRY`, after silence or an error that
was no fault of the auction), so the next press takes the next deal. It also goes into `B.state.late` for a minute
(`B.LATE`): its price still counts against the session's limit (`B.sessionLeft`), and a completion that arrives late
is recorded. `AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED` ends the wait without a refusal: the deal stays for the next
press.

**The tooltip.** Hovering an item → the game fills `GameTooltip` → the post-call → `T.add` → `T.lines` → `V.of`.

**A setting.** The options panel's slider or tick box, a window button or a command → `Core.set(key, value, from)`
(range checked; `db[key]` or the setting's own `set`) → every `Core.onSet` listener: the options panel's `NotifyUpdate`
(unless the panel made the change), the window's refresh, the minimap button's show / hide. The panel's Defaults
button sets each to its `DF.DEFAULTS` value the same way.

**The window.** `/df`, the minimap button or the panel's button → `Win.show` → placed where it was left → refreshed
every second while shown (`Win.statusText`, `Win.valueText` from `V.of`, the house buttons, the on / off labels, the
Deals list from `Sc.list()`).

## Tests

`python3 tests/run.py` loads the addon into the fake client (`tests/wow_stub.lua`, Item Sniper's, additions marked
"(DF)") and runs `tests/run_tests.lua` (loading, version and changelog, the owner's rules) and the feature files:
`data_tests.lua` (the table, the houses), `prices_tests.lua` (readings, the gate, the bait guard, the 1-minute average,
fallbacks, houses, the warm-up, the commands), `value_tests.lua` (values, the vendor floor, blues and purples,
`/df value`, the tooltip), `scan_tests.lua` (the band browses and their filters, hits and deals, what is skipped, one
request at a time and a second apart, the materials' 15 s, the early stop and the pages, a hit not searched twice in a
minute, deals that go and come, the margin, unanswered requests, the trace, the Deals list, `/df scan`, closing and
another house), `buy_tests.lua` (the bindings file and `/df key`; nothing bought before the warm-up; a press buys the
best deal, one at a time, inside a hardware event; rows of several pieces; your own auctions; gone, unanswered and late
answers; TradeSkillMaster values; the limits; buying off; the Buy button and row clicks; the wheel and combat; the
game's gate shut at the press; the trace; `/df bought`), `ignore_tests.lua` (0.6.0: the wands; which deals are asked
about; the question and its three answers, Escape, the delay on Buy anyway, put away when the auction house shuts or
the interface is hidden; the Ignore list, its menu, the drop slot, a row's right-click, `/df ignore`; `matsEvery`,
`/df matscan`), `menu_tests.lua` (0.7.0: the value math and its lines adding up, the tooltips, the right-click menu
and each entry, buying from it, Remove and the ignored-only view, average scans always and with pauses, the price held
between scans, away from the auction house, the settings and the window's button), `ui_tests.lua` (the shared settings and their commands, the options panel, the window and
each of its buttons, the minimap button, settings saved by 0.1.0). The stub's (DF) settings panel follows Forever's
`Blizzard_Settings_Shared`: proxy settings, the value-type check, sliders, tick boxes, headers, buttons, Defaults. Its (DF) auction house answers
a filtered `SendBrowseQuery` as Forever's documentation describes it (one row per item, item level and suffix; required
levels with 0 as no limit; quality and class filters; pages; `..._ADDED` for more rows) with switches for the things
not yet seen in the game (`ah.browseIgnoresLevels`, `browseUnsorted`, `browseSilent`, `browseMoreUpdated`,
`browsePageSize`), and keeps item search rows per key. Its (DF) frames run `OnShow` / `OnHide` and have `IsVisible`; `W.escape()` hides what
`UISpecialFrames` names, as the Escape key does. Its `PlaceBid` takes the gate, takes the gold (`PLAYER_MONEY`)
and has switches of its own (`ah.resend`, `bidSilent`, `bidDropWhenShut`, `bidDropSays`).
