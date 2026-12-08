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
| `Data.lua` | The disenchant table (`DF.Data`): the 24 materials (`MATS`, `MAT_ORDER`), the 11 rows by required level with an item-level column for items with none (`ROWS`), the green armor and weapon splits (`GREEN`), the blue rule. `D.rowFor(minLevel, itemLevel)` picks the row; `D.outcomes(row, quality, class, itemLevel)` lists what an item gives (nil where the table has nothing: purples, blues under item level 20). Where each figure comes from is in the file's header. |
| `House.lua` | Which auction house you are at (`DF.House`): `current()` gives "faction" or "neutral", told from the zone (Stranglethorn, Tanaris, Winterspring, or the subzones Booty Bay, Gadgetzan, Everlook: neutral); `cut()` the house's cut (settings `cutFaction` 5, `cutNeutral` 15). `/df ah` shows it or sets it by hand for the session. |
| `Prices.lua` | The materials' prices (`DF.Prices`). While the auction house is open, `P.update` (an `OnUpdate` frame shown only then) sends one `SearchForItemKeys` for all materials every 15 s when the gate is open; `P.onResults` reads the answer at `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` (an answer naming none of the materials is someone else's and is left alone; one not here in 5 s is given up on). `P.note` keeps each reading per house. `P.price(itemID)` gives the price and where it came from: "live" (the average of the last `average` seconds, 60 to start with, baits left out by the guard), "last" (with its age), "tsm" (`DBMarket`), or nil. `P.warmState()`: the warm-up (buying will wait for it); a gap of more than `P.GAP` (5 minutes) between readings restarts it. `P.counts()`, `P.warmText()`: for the window. `/df prices`, `/df check`. |
| `Value.lua` | An item's disenchant value (`DF.Value`). `V.of(item)` gives `gross` (before the cut), `net` (after), `maxBuy` (net less the margin, or under the vendor price when the vendor pays more), `best` ("disenchant" or "vendor"), `kind` (the worst price source among its materials), and `parts` (each material's share); or nil and why. Items with no table row take TSM's `Destroy` (`source = "tsm"`). Asks the client for item data it has not loaded, at most once in 5 s per item. `/df value`, `/df margin`. |
| `Tooltip.lua` | The tooltip lines (`DF.Tooltip`), added through `TooltipDataProcessor.AddTooltipPostCall` on item tooltips. `T.lines(item)` builds them from `V.of`; Shift adds each material. An error is caught and said once in chat, so a tooltip never breaks. `/df tooltip on|off`. |
| `Options.lua` | The options panel in the game's Options > AddOns (`DF.Options`), built at `ADDON_LOADED` with the client's own settings list (`Settings.RegisterVerticalLayoutCategory`, one `RegisterProxySetting` per `Core.SETTINGS` entry, `CreateSlider` / `CreateCheckbox`, section headers, a button that opens the window; the calls Forever's `Blizzard_ImplementationReadme.lua` gives). Each setting reads and writes through `Core.get` / `Core.set`; a slider's in-between value goes to the nearest step; a change made elsewhere is sent to the panel (`NotifyUpdate`). `O.open()` opens the game's options at it. `/df options`. |
| `Window.lua` | The window (`DF.Window`, frame `DisenchantFlipsFrame`): the state of things (read again every second while shown), the item value slot (an item dropped or clicked onto it from the cursor; hover: its tooltip; click: `/df value`; right-click: empty), the auction house buttons (`House.set`), and a button per feature, each running the same code as its command (`Core.run`, `Core.set`). `Win.toggle()`, `show()`, `hide()`; Escape closes it (`UISpecialFrames`); where it was left is saved. |
| `Minimap.lua` | The minimap button (`DF.Minimap`), Item Sniper's layout: left-click the window, right-click the options, drag to move. Shown or hidden by the `minimap` setting. `/df minimap on|off`. |

## Saved data

One table, `DisenchantFlipsDB` (account-wide). Before 0.3.0 it was `EnchantHelperDB`, in the old addon's own file; the
new name cannot read it, so 0.3.0 started from the defaults.

| Key | What |
|---|---|
| `margin`, `warmup`, `average`, `guard`, `cutFaction`, `cutNeutral`, `tooltip` | Settings (see `DF.DEFAULTS` and `Core.SETTINGS`). `average` came in 0.2.0. |
| `minimap` | The minimap button: `show` (true / false), `angle` (degrees round the minimap, 0 = east; 225 to start with). 0.2.0. |
| `window` | Where the window was left: `point`, `relPoint`, `x`, `y` (empty: the middle of the screen). 0.2.0. |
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

**A setting.** The options panel's slider or tick box, a window button or a command → `Core.set(key, value, from)`
(range checked; `db[key]` or the setting's own `set`) → every `Core.onSet` listener: the options panel's `NotifyUpdate`
(unless the panel made the change), the window's refresh, the minimap button's show / hide. The panel's Defaults
button sets each to its `DF.DEFAULTS` value the same way.

**The window.** `/df`, the minimap button or the panel's button → `Win.show` → placed where it was left → refreshed
every second while shown (`Win.statusText`, `Win.valueText` from `V.of`, the house buttons, the on / off labels).

## Tests

`python3 tests/run.py` loads the addon into the fake client (`tests/wow_stub.lua`, Item Sniper's, additions marked
"(DF)") and runs `tests/run_tests.lua` (loading, version and changelog, the owner's rules) and the feature files:
`data_tests.lua` (the table, the houses), `prices_tests.lua` (readings, the gate, the bait guard, the 1-minute average,
fallbacks, houses, the warm-up, the commands), `value_tests.lua` (values, the vendor floor, blues and purples,
`/df value`, the tooltip), `ui_tests.lua` (the shared settings and their commands, the options panel, the window and
each of its buttons, the minimap button, settings saved by 0.1.0). The stub's (DF) settings panel follows Forever's
`Blizzard_Settings_Shared`: proxy settings, the value-type check, sliders, tick boxes, headers, buttons, Defaults.
