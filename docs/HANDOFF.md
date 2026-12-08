# Handoff

Where the last chat left off. A chat that ends a stretch of work brings this up to date.

Written Dec 8, 2026, at **0.5.1**, by the session that built the scanner (0.4.0), press to buy (0.5.0) and the fixes
from a code review of both (0.5.1). Read
`CLAUDE.md` first (the rules), then this, then `docs/PLAN.md` (the design and the owner's decisions) and
`docs/CODE-OVERVIEW.md` (the map of the code).

## The goal, in the owner's words

"The goal of this tool is to automatically look through AH postings for dis-enchantable items and find good deals to
purchase and dis-enchant and flip."

At 0.5.1 the addon does the first half: it prices the materials live, looks through the auction house for weapons and
armor listed under what they are worth, lists them, and buys one at each press. **It does not disenchant yet, and
none of it has run in the game.**

One limit the owner has been told and accepted: the game lets no addon buy or cast by itself. `PlaceBid` needs a key
press, click or mouse-wheel tick (quick start, section 3), and Disenchant is a spell cast from a secure button. So
"automatic" means: the addon searches and prices everything by itself, and each purchase and each disenchant is one
press, as in Item Sniper.

## First things to do in the new session

1. **`main`.** There is still no `main` branch. The repository's default branch is
   `claude/enchanting-addon-quickstart-ppo2fk` (0.1.0 to 0.3.0); 0.4.0 to 0.5.1 are on `claude/great-cori-txm3tf`,
   on top of it. The owner has been asked whether to make `main` (again at the end of the 0.5.1 session); check the
   branches (`git ls-remote --heads origin`) to see whether it exists now. `CLAUDE.md`'s workflow (rebase on `main`,
   fast-forward `main` after each commit, the changelog's `main.zip` link) assumes it. Until it exists, start your
   branch from the newest of the `claude/...` branches (the one whose `.toc` has the highest version), push only to
   your own session branch and ask before pushing anywhere else.
2. **Set up the tests:** `pip install lupa` (the container has no `lua5.1`), then `python3 tests/run.py`. It must end
   `ALL TESTS PASSED` (451 checks at 0.5.1).
3. **Ask the owner what the game did** (below) before building on top. Their trace file is the best evidence: with
   `/df trace on`, everything the addon asks and the game answers is saved in
   `WTF\Account\<account>\SavedVariables\DisenchantFlips.lua` under `DisenchantFlipsTrace` at `/reload` or logout.

## Where things stand

| Version | What | In the game? |
|---|---|---|
| 0.1.0 | Live material prices (all 24 dusts, essences, shards in one `SearchForItemKeys` every 15 s while the auction house is open), disenchant values for green / blue / purple weapons and armor, tooltip lines, `/eh` commands. | Not tested |
| 0.2.0 | The window (every feature on a button), the options panel under Options > AddOns, the minimap button, the price average over 1 minute. `/eh` opens the window, `/eh help` lists commands. | Not tested |
| 0.3.0 | Renamed from Enchant Helper to **Disenchant Flips**: folder `DisenchantFlips`, saved settings `DisenchantFlipsDB` (started fresh), command `/df` (`/eh` still works), a warning when the old `EnchantHelper` folder is still installed. | Not tested |
| 0.4.0 | The scanner (`Scan.lua`), the request gate and the trace (`Gate.lua`), the Deals list in the window. | Not tested |
| 0.5.0 | Press to buy (`Buy.lua`, `Bindings.xml`): key, Buy button, row click, wheel; limits; the saved list of purchases. | Not tested |
| 0.5.1 | Fixes from a code review (below): a refused buyout no longer blocks the other deals; other characters' auctions are never deals; the session limit counts unanswered purchases; `/df scan off` lets go of the browse list; the half-hour rule holds with TSM buying on; the scan copes with the game's own window sharing the browse list and with a list announced empty first. | Not tested |

**Nothing has run in the game yet.** Only these were confirmed there, before any code: TSM's `Destroy` value reads
through `TSM_API` (1068 for Staff of Orgrimmar), three material item IDs (10940, 10939, 10978), and that TSM's odds
match the guides' 75 / 20 / 5 on one item (`docs/PLAN.md`, section 9). What the owner was asked to try, in this order:

1. `/df check`: should say "24 named as expected". A few minutes at the auction house, then `/df prices`: listed
   materials read "live".
2. The Deals list (`/df`): does it fill after the warm-up, and does a listed deal look right on the auction house
   itself? If it is empty or wrong: `/df trace on`, two minutes at the auction house, `/reload`, send the file.
3. One cheap purchase: a click on a cheap row (or `/df cap item 1` first). "Bought" in chat, the gold gone, the item
   in the mail, the deal off the list.
4. `/df key F8` and presses; whether presses are ever lost (no "Bought", then "did not answer the buyout" 3 s later).

Fix whatever they report first (a PATCH version each), before stacking the disenchant step on top.

**The code review (0.5.1).** After 0.5.0 an independent read of the code (a second agent, read-only, told to look for
ways it loses gold or gets stuck) found six real mistakes, all fixed in 0.5.1 with a test each. Worth doing again
after any change to `Buy.lua` or `Scan.lua`: the headless suite only knows what the fake client was told. What the
review could not settle is under "not proven" below.

## What the scanner and the buying rest on, and what is not proven

From Forever's own interface code (the `forever` branch of `Gethe/wow-ui-source`, 1.60.1), not from the game:

- `SendBrowseQuery({ searchString, sorts, minLevel, maxLevel, filters, itemClassFilters })`; the auction house goes by
  **required level** (`AuctionHouse_ShouldUseRequiredLevel()` is true), 0 means no limit; quality filters 8 / 9 / 10;
  `itemClassFilters = { { classID = 2 }, { classID = 4 } }` (the game's own window always names a subclass too);
  more rows with `RequestMoreBrowseResults()`, announced by `AUCTION_HOUSE_BROWSE_RESULTS_ADDED(addedRows)`.
- A browse row is one item key (item, item level, suffix). A hit is searched as the game's Buy tab does it:
  `SendSearchQuery(key, sorts, false)`, then `RefreshItemSearchResults(key)` once the client holds the key.
- `PlaceBid(auctionID, buyout)`, `AUCTION_HOUSE_PURCHASE_COMPLETED(auctionID)`, `AUCTION_HOUSE_SHOW_ERROR(error)`.

From Item Sniper (game-tested there): the press flow, one buyout per press, the 3 s wait for an answer, the wheel
through a named off-screen button registered for `AnyDown` and `AnyUp`, `Bindings.xml`, that the server re-sends an
item's rows after a buyout, that a gear row is one price with several pieces, and that **what is bought comes by
mail**.

Not proven anywhere (the trace is built to show each; `docs/PLAN.md`, section 9):

- Whether the level filter, the class filter without a subclass and the Price sort behave as the code suggests. The
  scanner copes with unsorted rows (it reads the whole band) and counts rows from outside the band's levels.
- What a random-suffix item's key and search look like.
- **Whether a buyout sent while the game's request gate is shut goes through.** The press sends at once (Item Sniper's
  does). A hint that it does: the game's own window calls `PlaceBid` from its Buyout confirmation without asking the
  gate (`Blizzard_AuctionHouseFrame.lua`; only the Sell tab checks `IsThrottledMessageSystemReady`), and Forever
  documents `AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED`, so a request with the gate shut is probably queued. From 0.5.1
  the trace writes down `..._QUEUED`, `..._SENT` and `..._DROPPED` ("GAME ..." lines), so one traced purchase settles
  it. If presses are lost, make the scan stand back while `Buy.next()` has something (a few lines in `Sc.update`),
  or have the press wait for `G.free()`.
- **What the game does to the shared browse list.** 0.5.1 assumes, without proof: a browse can be announced while its
  list is still empty (the scan then takes the first non-empty list that follows, as long as nothing was asked in
  between; the materials' reading waits `P.EMPTY` = 1 s); the game's own Buy tab fetches more rows of whatever list is
  there when scrolled (taken as the band's next rows); a search typed there replaces the list (told apart by its first
  row's key; the band is then cut short and nothing is concluded from it).
- **Which errors a refused buyout gives.** `Buy.lua`'s `HINTS` and `PASSING` tables name the ones in Forever's
  `Enum.AuctionHouseError`; which of them a buyout really meets is not known. An auction is passed over for
  `B.REFUSED` (10 min) after any error, `B.RETRY` (30 s) after the passing ones and after silence.
- An item worth more than its band's table price (a vendor deal, a TSM-valued purple) is only found while listed at or
  under that price (`Value.rowBuy`); raising the ceiling costs more pages per band.

Choices made without the owner (also in `docs/PLAN.md`, section 10, last entry, and in the 0.5.0 changelog): limits of
20 gold per item and 200 gold per session to start with; TSM-valued deals listed but not bought unless ticked; deals
on material prices older than half an hour not bought; the wheel off to start with; one keystroke, one purchase; a
"Least profit" setting (0 to start with).

## What to build next, in order

The plan's version table (`docs/PLAN.md`, section 7) has the outline; this is the working detail. Each is its own
MINOR version with a changelog entry and tests.

### 0.6.0: one-press disenchant, and the disenchant log

`docs/PLAN.md`, sections 4 and 5.

- A secure button (`SecureActionButtonTemplate`, type `macro`, `/cast Disenchant` then `/use <bag> <slot>`), pointed
  at the next item between presses; attributes cannot change in combat (`InCombatLockdown()`).
- **Bought items come by mail** (seen with Item Sniper; quick start, section 7 has the mailbox calls). So the step
  starts with taking them out of the mailbox (or telling the owner to), then finds them in the bags.
- Works from `DisenchantFlipsDB.bought` (0.5.0: `{ t, auctionID, itemID, link, paid, worth, best, kind, source, house,
  band, char }`): add a field when an entry is disenchanted or sold to a vendor, so it is done once. `best == "vendor"`
  entries go to a vendor, not the button.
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
- `DF.Prices.price(itemID)`, `warmState()`, `state.open` (auction house open).
- `DF.Gate`: every auction house request goes through it (`G.free()` / `G.paced()`, `G.take(who, what)`,
  `G.release(who)`; `G.add(fn)` to run every frame while the auction house is open; `G.onOpen` / `G.onClose`;
  `G.hold` while a purchase is on its way). `G.trace(...)` behind `if G.tracing` for anything worth showing the owner.
- `DF.Scan.list()` (the deals, the most profit first), `DF.Buy.why(d)` / `next()` / `press(how)`, `DF.Buy.state`
  (the session's `spent`, `count`, `profit`), `DisenchantFlipsDB.bought`.
- `DF.House.current()` ("faction" / "neutral") and `cut()`.
- `DF.Window`: `Win.buttons`, `Win.refresh()` (every second while shown), the layout by fixed y offsets.

## Sources

- **The client's own code and API docs:** the `forever` branch of `Gethe/wow-ui-source` (1.60.1). A sparse clone:
  `git clone --filter=blob:none --sparse -b forever https://github.com/Gethe/wow-ui-source`, then
  `git sparse-checkout add Interface/AddOns/Blizzard_APIDocumentationGenerated Interface/AddOns/Blizzard_Settings_Shared`
  (add others as needed; `Blizzard_AuctionHouseUI`, with its `Camelot` folder for Forever's own differences, shows how
  Blizzard's window searches and buys, and was the source for the scanner).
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
  current one's cut; 1-minute price average; the window and options panel; the name; the TSM comparison). Its last
  entry lists what 0.5.0 chose without them: ask.
- Rules that the tests enforce: never `SOUNDKIT.TELL_MESSAGE`; a version and changelog entry for every addon change.
- Hand over a zip after each version: `git archive --format=zip -o DisenchantFlips.zip HEAD DisenchantFlips CHANGELOG.md`
  (into the scratchpad), sent with the file tool; they unzip it into `_forever_\Interface\AddOns`.

## Open threads

- `main`: see "First things to do".
- What the game does with 0.4.0 to 0.5.1: see "Where things stand". Nothing further should be built on the scanner or
  the buying until the owner has reported on them.
- The limits and the other choices 0.5.0 made for the owner: to confirm. 0.5.1 added two more figures of the same
  kind: a refused auction is passed over for 10 minutes (half a minute when it was no fault of the auction).
- The TSM comparison (agreed earlier, still not written) can go in at any time; it would also be a cross-check on a
  material price gone wrong, which is the buying's biggest risk.
- The GitHub repository is still `usshadowop/enchant_helper`; renaming it is the owner's call (GitHub forwards old
  links).
- The disenchant table is the guides'; TSM's Forever odds agree within 1% on one item. Measured results replace it
  (0.6.0).
