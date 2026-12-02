# Enchant Helper: the code

A map of the addon for anyone changing it. `docs/PLAN.md` has why and what comes next; `CHANGELOG.md` what each
version changed.

## Files

Loaded in this order (`EnchantHelper/EnchantHelper.toc`); every file hangs its part off the one global table,
`EnchantHelper` (`EH` in the code).

| File | What it does |
|---|---|
| `EnchantHelper.lua` | The core (`EH.Core`): saved settings and their defaults (`EH.DEFAULTS`), filled in at `ADDON_LOADED`; `Core.on(event, fn)` for events (any file adds its own); `Core.command(word, fn, help)` for `/eh <word>`; chat (`Core.Print`), money text (`Core.money`), ages (`Core.age`), the secret-value guard (`Core.IsSecret`). `/eh` alone prints the state of things and every command's help line. |
| `Data.lua` | The disenchant table (`EH.Data`): the 24 materials (`MATS`, `MAT_ORDER`), the 11 rows by required level with an item-level column for items with none (`ROWS`), the green armor and weapon splits (`GREEN`), the blue rule. `D.rowFor(minLevel, itemLevel)` picks the row; `D.outcomes(row, quality, class, itemLevel)` lists what an item gives (nil where the table has nothing: purples, blues under item level 20). Where each figure comes from is in the file's header. |
| `House.lua` | Which auction house you are at (`EH.House`): `current()` gives "faction" or "neutral", told from the zone (Stranglethorn, Tanaris, Winterspring, or the subzones Booty Bay, Gadgetzan, Everlook: neutral); `cut()` the house's cut (settings `cutFaction` 5, `cutNeutral` 15). `/eh ah` shows it or sets it by hand for the session. |
| `Prices.lua` | The materials' prices (`EH.Prices`). While the auction house is open, `P.update` (an `OnUpdate` frame shown only then) sends one `SearchForItemKeys` for all materials every 15 s when the gate is open; `P.onResults` reads the answer at `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` (an answer naming none of the materials is someone else's and is left alone; one not here in 5 s is given up on). `P.note` keeps each reading per house. `P.price(itemID)` gives the price and where it came from: "live" (the last 5 minutes, baits left out by the guard), "last" (with its age), "tsm" (`DBMarket`), or nil. `P.warmState()`: the warm-up (buying waits for it from 0.3.0). `/eh prices`, `/eh check`. |
| `Value.lua` | An item's disenchant value (`EH.Value`). `V.of(item)` gives `gross` (before the cut), `net` (after), `maxBuy` (net less the margin, or under the vendor price when the vendor pays more), `best` ("disenchant" or "vendor"), `kind` (the worst price source among its materials), and `parts` (each material's share); or nil and why. Items with no table row take TSM's `Destroy` (`source = "tsm"`). Asks the client for item data it has not loaded, at most once in 5 s per item. `/eh value`, `/eh margin`. |
| `Tooltip.lua` | The tooltip lines (`EH.Tooltip`), added through `TooltipDataProcessor.AddTooltipPostCall` on item tooltips. `T.lines(item)` builds them from `V.of`; Shift adds each material. An error is caught and said once in chat, so a tooltip never breaks. `/eh tooltip on|off`. |

## Saved data

One table, `EnchantHelperDB` (account-wide):

| Key | What |
|---|---|
| `margin`, `warmup`, `guard`, `cutFaction`, `cutNeutral`, `tooltip` | Settings (see `EH.DEFAULTS`). |
| `prices[house][itemID]` | A material's readings at a house ("faction" / "neutral"): `{ t = time(), p = lowest price, q = listed }`, the last 40. |
| `warm[house]` | The warm-up: `since` (the start of the unbroken run of readings), `last` (the newest). |
| `settingsVersion` | For migrations (1). |

## Main flows

**A material's price.** Auction house opens (`AUCTION_HOUSE_SHOW`) → `P.update` sends `SearchForItemKeys` with all 24
keys (level-0 keys; the answer carries each item's real key) → `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` → `P.onResults`
notes each material listed (`minPrice`, `totalQuantity`) under the house you are at → every 15 s again until
`AUCTION_HOUSE_CLOSED`. `P.price` then answers from the readings, or falls back.

**An item's value.** `V.of(link)` → `C_Item.GetItemInfo` (quality, item level, required level, vendor price, class) →
not a weapon or armor of green, blue or purple quality: no value → `D.rowFor` → `D.outcomes` → each material's
`P.price` → sum, the cut of the house you are at, the margin, the vendor floor.

**The tooltip.** Hovering an item → the game fills `GameTooltip` → the post-call → `T.add` → `T.lines` → `V.of`.

## Tests

`python3 tests/run.py` loads the addon into the fake client (`tests/wow_stub.lua`, Item Sniper's, additions marked
"(EH)") and runs `tests/run_tests.lua` (loading, version and changelog, the owner's rules) and the feature files:
`data_tests.lua` (the table, the houses), `prices_tests.lua` (readings, the gate, the bait guard, fallbacks, houses, the
warm-up, the commands), `value_tests.lua` (values, the vendor floor, blues and purples, `/eh value`, the tooltip).
