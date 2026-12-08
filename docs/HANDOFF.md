# Handoff

Where the last chat left off. A chat that ends a stretch of work brings this up to date.

Written Dec 8, 2026, at **0.3.0** (commit `914b5f3`), for the next session, which builds the rest of the features.
Read `CLAUDE.md` first (the rules), then this, then `docs/PLAN.md` (the design and the owner's decisions) and
`docs/CODE-OVERVIEW.md` (the map of the code).

## The goal, in the owner's words

"The goal of this tool is to automatically look through AH postings for dis-enchantable items and find good deals to
purchase and dis-enchant and flip."

What 0.3.0 does today is the groundwork only: it prices the materials live and works out what any weapon or armor is
worth disenchanted. **It does not search the auction house for items, buy, or disenchant yet.** That is the work ahead.

One limit the owner has been told and accepted: the game lets no addon buy or cast by itself. `PlaceBid` needs a key
press, click or mouse-wheel tick (quick start, section 3), and Disenchant is a spell cast from a secure button. So
"automatic" means: the addon searches and prices everything by itself, and each purchase and each disenchant is one
press, as in Item Sniper.

## First things to do in the new session

1. **Ask the owner about `main`.** There is still no `main` branch. The repository's default branch is
   `claude/enchanting-addon-quickstart-ppo2fk` (all work so far, 0.1.0 to 0.3.0). The owner was asked three times
   whether to make `main` from it and has not answered. `CLAUDE.md`'s workflow (rebase on `main`, fast-forward `main`
   after each commit, the changelog's `main.zip` link) assumes `main`. Until the owner says yes, push only to your own
   session branch and ask before pushing anywhere else. If they say yes: `git push origin <your HEAD>:refs/heads/main`
   once your branch is on top of `claude/enchanting-addon-quickstart-ppo2fk`, then follow `CLAUDE.md` as written.
2. **Start your branch from `claude/enchanting-addon-quickstart-ppo2fk`** (fetch it; check `## Version: 0.3.0` in
   `DisenchantFlips/DisenchantFlips.toc`).
3. **Set up the tests:** `pip install lupa` (the container has no `lua5.1`), then `python3 tests/run.py`. It must end
   `ALL TESTS PASSED` (about 200 checks at 0.3.0).
4. **Confirm the order with the owner in one line** (see "What to build" below): the scanner first, unless they say
   the TSM comparison first.

## Where things stand

| Version | What | In the game? |
|---|---|---|
| 0.1.0 | Live material prices (all 24 dusts, essences, shards in one `SearchForItemKeys` every 15 s while the auction house is open), disenchant values for green / blue / purple weapons and armor, tooltip lines, `/eh` commands. | Not tested |
| 0.2.0 | The window (every feature on a button), the options panel under Options > AddOns, the minimap button, the price average over 1 minute. `/eh` opens the window, `/eh help` lists commands. | Not tested |
| 0.3.0 | Renamed from Enchant Helper to **Disenchant Flips**: folder `DisenchantFlips`, saved settings `DisenchantFlipsDB` (started fresh), command `/df` (`/eh` still works), a warning when the old `EnchantHelper` folder is still installed. | Not tested |

**Nothing has run in the game yet.** Only these were confirmed there, before any code: TSM's `Destroy` value reads
through `TSM_API` (1068 for Staff of Orgrimmar), three material item IDs (10940, 10939, 10978), and that TSM's odds
match the guides' 75 / 20 / 5 on one item (`docs/PLAN.md`, section 9). Ask the owner to try the current build early:

1. `/df check`: should say "24 named as expected".
2. A few minutes at the auction house, then `/df prices`: listed materials read "live".
3. Hover greens: our "Disenchant (after 5% cut)" line next to TSM's "Disenchant Value" (ours is after the cut, TSM's
   before it, so ours reads about 5% lower at the faction house).
4. Esc > Options > AddOns > Disenchant Flips: sliders and tick boxes work. The window (`/df`): drop an item on the slot.

Fix whatever they report first (a PATCH version each), before stacking buying on top.

## What to build, in order

The plan's version table (`docs/PLAN.md`, section 7) has the outline; this is the working detail. Each is its own
MINOR version with a changelog entry and tests. The numbers below assume the scanner goes first.

### 0.4.0: the scanner and the Deals list (finds deals, buys nothing)

Design: `docs/PLAN.md`, section 3. API facts: quick start, section 5 ("Searching", "Throttle and request budget").

- **When:** only while the auction house is open (`AUCTION_HOUSE_SHOW` / `_CLOSED`), alongside the material reading
  in `Prices.lua`.
- **One request in flight at a time, and the gate before every one** (`C_AuctionHouse.IsThrottledMessageSystemReady()`).
  The material reading and the scanner share the gate and the browse-results event. Today `P.onResults` takes any
  answer that names a material as its own and leaves others alone; the scanner must do the same the other way round.
  Best: a small request arbiter (one owner of the in-flight request, a queue, the materials' reading every 15 s first).
- **One browse per level band:** the 11 rows of `Data.lua` (`D.ROWS[i].req`, required level). Query:
  `searchString = ""`, `sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }`,
  `minLevel` / `maxLevel` = the band, `filters` = Uncommon (8), Rare (9), Epic (10) quality
  (`Enum.AuctionHouseFilter`), `itemClassFilters` = weapons (class 2) and armor (class 4). Check the exact shape of
  `itemClassFilters` and the filter enum in the forever branch's
  `Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua` and `AuctionHouseSharedDocumentation.lua`.
- **Reading the answer:** `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` (and `_ADDED` for more), `GetBrowseResults()`, rows
  `{ itemKey, minPrice, totalQuantity, containsOwnerItem }`, cheapest first. Page with `RequestMoreBrowseResults()`
  until `HasFullBrowseResults()` or until `minPrice` is over the highest buy price any item in that band can have.
- **A hit:** `minPrice <= V.of(itemID).maxBuy`. Items the client has not loaded give `nil, "loading"` from `V.of`; it
  asks the client and the item is looked at again on the next round.
- **A hit's auctions:** a detailed search of the item (`SendSellSearchQuery` with the key's level and suffix cleared
  lists every random-suffix version, as the quick start says; answer at `ITEM_SEARCH_RESULTS_UPDATED`;
  `GetItemSearchResultInfo` gives `auctionID`, `buyoutAmount`, `containsOwnerItem`, `itemLink`). Keep every auction at
  or under the buy price: `{ auctionID, link, buyout, worth, profit = worth - buyout, band, seen = time }`. Never your
  own (`containsOwnerItem`).
- **The Deals list** in the window (`Window.lua`): item, buyout, value after the cut, profit, sorted by profit; greyed
  out until the warm-up is done (`Prices.warmState()`). Make the window taller or give the list its own section.
  A status line: scanning band N of 11, deals found, last round's time.
- **Not `ReplicateItems`** (`docs/PLAN.md`, section 3).
- **Fake client work:** `tests/wow_stub.lua`'s `SendBrowseQuery` today only does a name search or the whole house;
  teach it `minLevel` / `maxLevel` (by the item's required level), the quality and class filters, and the Price sort.
  Gear listings with random suffixes exist in the stub already (`ah.setItems`). Mark additions "(DF)".
- **Tests:** a hit found and its auctions cached; items over the buy price skipped; your own auctions skipped; the
  gate respected; never two requests at once; the material reading keeps its 15 s; paging stops early; nothing sent
  with the auction house shut.
- **Open questions only the game answers** (`docs/PLAN.md`, section 9, items 1 and 2): do `minLevel` / `maxLevel`
  filter by required level? Do items with no required level (Staff of Orgrimmar) show up, and in which band? Does one
  browse row's `minPrice` cover every suffix? Add a trace (`/df trace on`: every request and answer in chat or a saved
  log) so the owner can show what the game does.

### 0.5.0: press to buy

Quick start, sections 3 (restricted calls), 4 (key bindings, the mouse wheel) and 5 ("Buying"); Item Sniper does
exactly this.

- A key binding (`Bindings.xml`, which the client loads by itself: **never list it in the `.toc`**) and the mouse
  wheel while the auction house is open (`SetOverrideBindingClick` on a button; quick start, section 4).
- Each press: `C_AuctionHouse.PlaceBid(auctionID, buyout)` on the best cached deal, only when the warm-up is done, the
  deal is fresh, you have the gold, and it is under the caps (a spending cap per session and per item: new
  settings, in the options panel). Never your own auctions.
- `AUCTION_HOUSE_PURCHASE_COMPLETED`, and the error cases (the auction is gone, someone bought it first): drop the
  deal and move on. Quick start, section 5 "Buying", has what Item Sniper learned.
- Remember every purchase (saved): link, price paid, value at the time, house, time. The disenchant step uses this.
- Find out where bought items arrive on Forever (the bags or the mailbox; quick start, sections 5 and 7). If the
  mailbox, the disenchant step needs them taken out first.

### 0.6.0: one-press disenchant, and the disenchant log

`docs/PLAN.md`, sections 4 and 5.

- A secure button (`SecureActionButtonTemplate`, type `macro`, `/cast Disenchant` then `/use <bag> <slot>`), pointed
  at the next item between presses; attributes cannot change in combat (`InCombatLockdown()`).
- Only items the addon bought for disenchanting (matched by link), never equipped gear, never an item the vendor pays
  more for. Disenchanting cannot be undone (Item Restoration is off on Forever).
- A key binding, and a "Disenchant next (N left)" button in the window.
- The log: after each cast (`UNIT_SPELLCAST_SUCCEEDED`), read what it gave from the loot lines (`LOOT_ITEM_SELF` /
  `_MULTIPLE` patterns; quick start, section 9), and save item, required level, item level, class, quality and
  materials. Once a group has enough results (50, say), the measured chances replace the guide table
  (`Data.lua`); `/df detable` shows both. This also answers "required level or item level".

### 0.7.0: the ledger

Gold spent against the materials it gave, valued at their prices; profit per band and per day. In the window.

### The TSM comparison (small; the owner agreed to it)

Designed in the last session, not written. For an item: TSM's `Destroy` beside (a) ours with TSM's own `DBMarket`
material prices (a gap there is the disenchant table) and (b) ours with live prices (a gap there is the prices), all
before the cut, since TSM's figure has no cut. Where required level and item level give different rows, also (a) by
the other rule: whichever matches TSM shows TSM's rule. `/df tsm <item>`, a line in the window's item slot, and
`/df tsm bags` for every weapon and armor piece in the bags at once, flagging items more than 5% apart and counting
which row rule matched. Needs `Value.of` to take a price source and a row rule (`D.rowFor` gets a `by` argument), and
`Prices` a `tsmPrice(itemID)`.

### Later

Selling the materials (posting; Item Sniper can do it meanwhile); measured tables by default; "flip, don't
disenchant" for items worth more resold than disenchanted (`docs/PLAN.md`, section 1).

## How the code is laid out

`docs/CODE-OVERVIEW.md` has the full map. The parts the next features plug into:

- `Core.on(event, fn)` for events, `Core.command(word, fn, help)` for `/df <word>`, `Core.run(word)` to call a command
  from a button, `Core.SETTINGS` + `Core.set(key, value)` for a new setting (it then shows in the options panel and
  can have a window button: add it to `Core.SETTINGS` with a section, range, unit, step and tooltip).
- `DF.Value.of(item)` → `gross`, `net`, `maxBuy`, `best` ("disenchant" / "vendor"), `worth`, `kind` (price source).
- `DF.Prices.price(itemID)`, `warmState()`, `state.open` (auction house open), the request pattern in `P.update`.
- `DF.House.current()` ("faction" / "neutral") and `cut()`.
- `DF.Window`: `Win.buttons`, `Win.refresh()` (every second while shown), the layout by fixed y offsets.

## Sources

- **The client's own code and API docs:** the `forever` branch of `Gethe/wow-ui-source` (1.60.1). A sparse clone:
  `git clone --filter=blob:none --sparse -b forever https://github.com/Gethe/wow-ui-source`, then
  `git sparse-checkout add Interface/AddOns/Blizzard_APIDocumentationGenerated Interface/AddOns/Blizzard_Settings_Shared`
  (add others as needed, e.g. `Blizzard_AuctionHouseUI` to see how Blizzard's own window searches and buys).
- **Item Sniper** (`usshadowop/item_sniper`, private; attach it with the `add_repo` tool): working, game-tested code for
  the press-to-buy flow, the mouse wheel, `Bindings.xml`, `PlaceBid` handling, the mailbox, posting. Its
  `docs/WOW-ADDON-QUICKSTART.md` is the source of ours; section 16 lists which of its files show what.
- **Forever only.** No Classic sources (`CLAUDE.md`, the owner's first rule; they have had to correct this before).

## The owner

- Plays Forever, uses TSM, also runs Item Sniper (never at the same time as this addon). Tests in the game and reports
  with screenshots and `/dump` output.
- Types fast; read past the typos. Answers in short numbered lists. Wants plain words: what changed, what to try,
  what is not tested.
- Decisions so far: `docs/PLAN.md`, section 10 (margin 20%; all qualities; separate addon; both houses with the
  current one's cut; 1-minute price average; the window and options panel; the name; the TSM comparison).
- Rules that the tests enforce: never `SOUNDKIT.TELL_MESSAGE`; a version and changelog entry for every addon change.
- Hand over a zip after each version: `git archive --format=zip -o DisenchantFlips.zip HEAD DisenchantFlips CHANGELOG.md`
  (into the scratchpad), sent with the file tool; they unzip it into `_forever_\Interface\AddOns`.

## Open threads

- `main`: see "First things to do".
- The order: scanner first (the owner's goal) or the TSM comparison first (agreed earlier). Recommended: the scanner.
- The GitHub repository is still `usshadowop/enchant_helper`; renaming it is the owner's call (GitHub forwards old
  links).
- The disenchant table is the guides'; TSM's Forever odds agree within 1% on one item. Measured results replace it
  (0.6.0).
