# Disenchant Flips: plan

> **RETIRED on 2026-12-09. Do not update or add anything in this repository.** Disenchant Flips is now part of
> Item Sniper (its Enchant feature, from Item Sniper 1.134.0), and all work is in `usshadowop/item_sniper`. This
> repository is kept as it is, at Disenchant Flips 0.10.0, for the record only.

An auction house addon for **World of Warcraft: Forever** that finds weapons and armor (green, blue and purple) listed
for less than their disenchant is worth, buys them at a key press, disenchants them, and keeps track of what it made.

Status: 0.10.0 built (live material prices, disenchant values, the tooltip lines; the window, the options panel, the
minimap button; the new name; the scanner and the Deals list; press to buy, and 0.5.1's fixes to it from a code review;
0.6.0: the warning before buying, the wands that cannot be disenchanted left out, the Ignore list, how often the
materials are read; 0.7.0: the right-click menu, removing from the Ignore list, the value math in the window's tooltips,
average scans of the materials; 0.8.0: no buying before the first average scan, the "Warming up" / "Live" state at the
top of the window; 0.9.0: numbered sessions, the Sessions & disenchant window with one-press disenchant, the
disenchant log and the item's own drop rates, material sales matched to sessions, profit per session, which took in
the ledger once planned for 0.10.0; 0.10.0: disenchant materials also read from the bags, sold auctions read from the
Auctions tab as gold on its way, materials added by hand). Selling the materials, and the TSM comparison, are next.
The owner's screenshot (Dec 8, 2026) shows the Deals list filled in the game; 0.9.0 has been used there once (session 1, Dec 8: seven disenchants, none of their materials read, which 0.10.0 fixes); buying works there; 0.6.0 to 0.8.0 and 0.10.0 are not checked there feature by feature. `docs/HANDOFF.md` has the working detail. The addon is `DisenchantFlips`
(folder, `.toc`, global table); its command is `/df`. It was called Enchant Helper (command `/eh`) until 0.3.0.

Tags as in `WOW-ADDON-QUICKSTART.md`: **[doc]** Blizzard's API documentation for this client (`forever` branch of
`Gethe/wow-ui-source`, 1.60.1 (71139)), **[guides]** third-party Forever guides, general and not checked in the game,
**[unverified]** believed, not proven. The two owner rules at the top of the quick start hold here too: Forever, not
Classic; never the whisper sound. A third for this addon: **live auction house data beats TSM.** TSM's figures are
always older than a fresh reading, so prices come from the auction house itself, and TSM only fills a gap.

---

## 1. The buy rule

The first idea was "buy any green whose disenchant value is higher than its AvgMin". The direction is right, with two
changes:

1. **Compare the disenchant value with the auction's buyout, not with the green's AvgMin.**
   - You pay the buyout of the auction you buy. An item whose AvgMin is under its disenchant value can be listed
     above it right now; one whose AvgMin is above it can have one cheap auction up.
   - Greens hardly have an AvgMin to read. Most green items have 0 to 3 auctions, often of different random suffixes.
     Item Sniper's AvgMinListed needs a reading of the item every 15 s for 5 minutes; with thousands of green items
     and about one request a second, that cannot be done.
2. **AvgMin belongs on the materials.** Dusts, essences and shards are commodities, about 27 items in all, so one
   `SearchForItemKeys` (up to 100 keys per request) reads every material's lowest price. An AvgMinListed over those
   readings, with Item Sniper's bait guard, gives a material price that one cheap bait listing cannot move.

```
material price   = AvgMinListed(material) x (1 - house cut)        -- 5% at your faction's house, 15% at a neutral one
disenchant value = sum over outcomes of (chance x average count x material price)
max buy          = disenchant value x (1 - margin)                 -- margin covers bad rolls, undercuts, unsold mats
buy an auction when 0 < buyout <= max buy, and it is not your own
```

Example with **made-up prices** (Dream Dust 1g, Greater Nether Essence 3g, Large Radiant Shard 4g), a green weapon
with required level 41 to 45: `0.20 x 1.5 x 1g + 0.75 x 1.5 x 3g + 0.05 x 1 x 4g = 3.88g`; after the 5% cut 3.68g;
with a 20% margin, buy at 2.94g or less.

**"Auto buy" still takes a key press.** `C_AuctionHouse.PlaceBid` has `HasRestrictions` **[doc]**: it works only
inside a key press, click or mouse wheel tick. As in Item Sniper, the addon finds and prices the deals by itself,
and each press (a bound key or a wheel tick while the auction house is open) buys the best one it has cached.

**The vendor price is a floor.** Some greens sell to a vendor for more than they disenchant into. Seen in the game:
Staff of Orgrimmar, disenchant value 10s 68c, vendor 16s 14c. So an item is worth the higher of its disenchant value
(after the cut) and its vendor price, and the disenchant button skips items the vendor pays more for. The vendor price
is certain, so it needs no margin.

Later, optional: an item whose own market price is far above its disenchant value is better resold than disenchanted.
Flag it as "flip, don't disenchant" instead of buying it for mats.

**TradeSkillMaster already has a disenchant value.** Its price source `Destroy` is "the value of the items you would
receive by destroying it, on average". It values the materials with `DBMarket` by default (a 14-day average), and
TSM's Tooltip Settings can change that. TSM ships a Forever version (v4.15.10, Nov 29 2026).
- The addon can ask for it as Item Sniper asks for `DBMarket`: `TSM_API.GetCustomPriceValue("Destroy", "i:" .. itemID)`.
- TSM's documentation does not say where its disenchant odds come from, or whether they are Forever's.
- Its code is not public: no GitHub repository, and the download sits behind CurseForge. Its licence would not let us
  copy its tables anyway.
- **TSM's data is always older than a live reading** (owner's rule). Buying runs only on our own figure: the odds
  table with the materials' live prices. One `SearchForItemKeys` reads every material, so keeping them fresh costs
  one request every half minute or so.
- Away from the auction house, the tooltip uses the last live reading and says how old it is. TSM's `Destroy` fills
  in only for an item we have no reading for, marked as TSM's. Beside our figure it is a cross-check, nothing more.

**Warm-up: a few minutes of scanning before anything is bought** (owner's idea).
- **When the auction house opens:** the addon reads every material every 15 seconds (one request each time) and starts
  the band browses.
- **Buying waits** until the materials have a few minutes of readings (3 minutes to start with; a setting). Deals found
  in the meantime are listed but greyed out, priced from what is known so far.
- **Readings are saved per house** between visits.
  - A gap of more than 5 minutes between readings starts the warm-up again, as in Item Sniper's AvgMinListed.
  - A quick trip to the mailbox does not start it again.
- **Each material's price, first that exists:**
  1. The average of the last minute's readings (a setting, "Price average"; the owner's choice, 0.2.0: 0.1.0 used 5
     minutes), with Item Sniper's bait guard, so one odd listing cannot move it.
  2. The last live reading, with its age.
  3. TSM's `DBMarket`, marked as TSM's. For a material nobody has listed, for one.
  4. None: an item that needs it gets no disenchant value and is not bought.
- **TSM's `Destroy`** stands in for our whole figure only for an item our table has no row for. Blues under item level
  20 are one example, where the sources disagree.

## 2. Disenchanting in Forever

From Forever guides **[guides]**; none of it is from Blizzard, and the sources disagree in places (noted).

- **Disenchant** comes with Apprentice Enchanting. It is in the Professions window (K), not the spellbook. Guides give
  macros with `/cast Disenchant`, so the spell name works in a macro.
- **Skill 1 disenchants any item.** No per-level skill requirement (all sources agree; one says the game files have
  no skill value on any row).
- **What can be disenchanted:** green, blue and purple weapons and armor. Rings, necks, trinkets, cloaks and shields
  count as armor. Not grey or white items, bags, consumables or materials. No source names exceptions.
- **It cannot be undone:** Item Restoration is off on Forever.
- **Green results**, keyed on the **required level**. One source says the game sorts by **item level**, but finds the
  two give the same row for 96.6% of items. Items with no required level use the item-level column.
  - **Armor:** dust about 75%, essence about 20%, a shard 3 to 5%.
  - **Weapons:** essence about 75%, dust about 20%, a shard 3 to 5%.
- **Where the percentages come from.** Blizzard publishes none, and Forever's API has no call that gives them. Its
  API documentation mentions disenchanting only in `C_SpellBook.ContainsAnyDisenchantSpell` and the loot-roll enums
  **[doc]**. What exists:
  - **Recorded disenchants with sample sizes** (maxdps.com, per material). Strange Dust came from 77% of 196 green
    armor items, item level 5 to 25.
  - **Wowhead's Forever loot counts**, per item (used by timesaver.gg). The EnchantQuex addon's author says those are
    Classic observations relabeled with Forever item levels, so they are wrong where items changed.
  - **Rules of thumb:** 75 / 20 / 5 (wow-professions, forevergoldcraft, forevermastery).
  - **Other Forever addons:**
    - EnchantQuex: per band, scraped from Wowhead's Classic observations, no licence.
    - Unmaker (j1d2/wow-addons, Apache-2.0): uses the player's own results once a group has 5 disenchants. It
      reports a blue weapon of item level 18 that gave 3 Greater Magic Essence where the guides say a shard.
  - None of it is a measured Forever table. That is why section 5 measures our own.

| Required level | Item level | Dust (avg) | Essence (avg) | Shard |
|---|---|---|---|---|
| 1-10 | 5-15 | Strange Dust 1-2 (1.5) | Lesser Magic Essence 1-2 (1.5) | none |
| 11-15 | 16-20 | Strange Dust 2-3 (2.5) | Greater Magic Essence 1-2 (1.5) | Small Glimmering Shard |
| 16-20 | 21-25 | Strange Dust 4-6 (5) | Lesser Astral Essence 1-2 (1.5) | Small Glimmering Shard |
| 21-25 | 26-30 | Soul Dust 1-2 (1.5) | Greater Astral Essence 1-2 (1.5) | Large Glimmering Shard |
| 26-30 | 31-35 | Soul Dust 2-5 (3.5) | Lesser Mystic Essence 1-2 (1.5) | Small Glowing Shard |
| 31-35 | 36-40 | Vision Dust 1-2 (1.5) | Greater Mystic Essence 1-2 (1.5) | Large Glowing Shard |
| 36-40 | 41-45 | Vision Dust 2-5 (3.5) | Lesser Nether Essence 1-2 (1.5) | Small Radiant Shard |
| 41-45 | 46-50 | Dream Dust 1-2 (1.5) | Greater Nether Essence 1-2 (1.5) | Large Radiant Shard |
| 46-50 | 51-55 | Dream Dust 2-5 (3.5) | Lesser Eternal Essence 1-2 (1.5) | Small Brilliant Shard |
| 51-55 | 56-60 | Illusion Dust 1-2 (1.5) | Greater Eternal Essence 1-2 (1.5) | Large Brilliant Shard (+ Nexus Crystal, chance not given) |
| 56-60 | 61+ | Illusion Dust 2-5 (3.5) | Greater Eternal Essence 1-3 (2) | Large Brilliant Shard (+ Nexus Crystal, chance not given) |

- **Blue:** one shard of its row, every time; a Nexus Crystal about 0.5% (one source: only required 51 to 60).
  Forever has blues from item level 5, which have no shard listed.
- **Purple:** shards up to required level 50, a Nexus Crystal above that.
- The table goes into the addon as data (`Data.lua`), not code, and is replaced by measured figures (section 5).

## 3. Finding the deals

Checked against the API documentation **[doc]**:

- `C_AuctionHouse.SendBrowseQuery(query)`. The query has `searchString`, `sorts`, `minLevel`, `maxLevel`, `filters`
  (`Enum.AuctionHouseFilter.UncommonQuality` = 8, `RareQuality` = 9) and `itemClassFilters`
  (`{ classID = 2 }` weapons, `{ classID = 4 }` armor).
- The answer, `GetBrowseResults()`: one row per item key with `itemKey`, `minPrice` (the lowest buyout),
  `totalQuantity` and `containsOwnerItem`. More pages come with `RequestMoreBrowseResults()` until
  `HasFullBrowseResults()`.
- Sorting by `Enum.AuctionHouseSortOrder.Price` (0) ascending puts the cheapest first.
- `SendSellSearchQuery(itemKey, sorts, false)`, with the key's level and suffix cleared, lists every suffix version
  of one item. `GetItemSearchResultInfo` gives each row's `auctionID`, `buyoutAmount` (one piece),
  `quantity`, `containsOwnerItem` and `itemLink`.
- `PlaceBid(auctionID, buyoutAmount)` buys one piece (restricted); then `AUCTION_HOUSE_PURCHASE_COMPLETED`.

**The scan:**

- **One browse per required-level band**, weapons and armor of every quality that disenchants (green, blue, purple:
  the owner's choice), cheapest first.
  - Read rows until `minPrice` is over the band's highest max buy; every row at or under its own max buy is a hit.
  - The class comes from `C_Item.GetItemInfoInstant(itemID)`, which needs no server data. The band comes from the
    query.
  - 11 bands is about 11 requests a round, 11 to 15 seconds at one request a second. A band whose materials are
    worth too little to pay out is skipped.
- **A hit gets a detailed search.** Its auctions at or under max buy are cached, best profit first, ready for the
  press. **As built (0.4.0):** the search is of the browse row's own key (`SendSearchQuery(key, sorts, false)`, and
  `RefreshItemSearchResults(key)` once the client holds the key), which is what the game's own Buy tab sends when a row
  is clicked **[doc: Blizzard_AuctionHouseUI]**. A browse row is one item, item level and suffix, so each suffix version
  is its own row and its own search; `SendSellSearchQuery` with a cleared key is not needed.
- **As built (0.4.0), from the client's own code [doc]:**
  - The auction house goes by **required level** on Forever (`AuctionHouse_ShouldUseRequiredLevel()` returns true in
    `Blizzard_AuctionHouseUI/Camelot`), and its level boxes send 0 when empty, so 0 is "no limit": the first band asks
    0 to 10, the last 56 to 0.
  - `AuctionHouseItemClassFilter` is `{ classID, subClassID?, inventoryType? }`. The addon sends `{ classID = 2 }` and
    `{ classID = 4 }`; the game's own window always names a subclass, so class alone is by the documentation only.
  - More rows of a browse arrive with `AUCTION_HOUSE_BROWSE_RESULTS_ADDED(addedBrowseResults)`.
  - A band is read up to `Value.rowBuy`: the dearest of green armor, green weapon and blue from its table row, after
    the cut and the margin. An item worth more than that for another reason (the vendor pays more; TSM's `Destroy` for a
    purple or a low blue) is found only while it is listed at or under that price.
  - A hit whose row has the same lowest price and count as when it was searched is searched again after a minute, not
    every round; a setting that moves prices has every hit read again.
- **Not `ReplicateItems`** for now: its cooldown and size on Forever are not measured, and its rows carry no auction
  number to buy with.
- **Disenchant Flips runs by itself** (the owner's choice): a separate addon, not used at the same time as Item Sniper,
  so the request gate (quick start, section 5) is its own. It still asks the gate before every request, because the
  game's own auction house window uses it too.

## 4. Disenchanting what was bought

- **An addon cannot cast a spell by itself.** One press of a secure action button
  (`SecureActionButtonTemplate`, type `macro`, `/cast Disenchant` then `/use <bag> <slot>`) disenchants one item. The
  button is pointed at the next item between presses. Secure attributes cannot change in combat.
- **Only items the addon bought for disenchanting** (remembered by link), never equipped gear, and never another green
  unless the player ticks it. Disenchanting cannot be undone.
- A key binding and a "Disenchant next (N left)" button in the window.

## 5. Measuring what disenchanting really gives

The guides disagree (required level or item level, chances given as "about"), so the addon measures:

- After each Disenchant cast (`UNIT_SPELLCAST_SUCCEEDED`), read what it gave (the loot lines, `LOOT_ITEM_SELF` /
  `_MULTIPLE` patterns) and log the item, its required and item level, class and the materials.
- Per band and class, once there are enough results (50, say), use the measured chances and counts in place of the
  guide table. `/df detable` shows both.
- This turns the guide table into **[game]** facts, as Item Sniper's traces did.

## 6. Selling the materials

Item Sniper already posts commodities (auto post, bait guard, undercuts), and can sell the mats on another visit.
Disenchant Flips runs on its own, so it may get its own posting later; until then it only reads the materials' prices.

## 7. Building it, version by version

Each step is its own version (`## Version:`, `CHANGELOG.md`), with tests on the fake client copied from Item Sniper.
The numbers after the newest built one move up when something is added in between.

| Version | What |
|---|---|
| 0.1.0 (built) | Skeleton (`.toc`, core, saved settings, `/df`). The disenchant table as data. Material prices: one `SearchForItemKeys` for all materials while the auction house is open, AvgMinListed over the readings, the house cut by zone. A tooltip line on any green or blue: "Disenchant: ~3g 68s after cut", from live material prices (the last reading and its age away from the auction house; TSM's `Destroy`, marked as such, only where there is none). `/df value <item>`. |
| 0.2.0 (built) | The owner's asks: **the Disenchant Flips window**, every feature on a button (an item's value by dropping it on a slot, material prices, the item ID check, which house counts, tooltip lines, minimap button); **an options panel** in the game's Options > AddOns (every setting as a slider or tick box); a **minimap button**; the material price average over **1 minute** (a setting). |
| 0.3.0 (built) | **Renamed to Disenchant Flips** (the owner's choice): folder, `.toc`, global table, saved settings, `/df`. |
| 0.4.0 (built) | The scanner and a **Deals** list in the window: band browses, detailed searches of hits, a list (item, buyout, worth, profit). Nothing is bought yet. A trace (`/df trace on`). The request gate shared by the scanner and the materials' reading (`Gate.lua`). |
| 0.5.0 (built) | **Press to buy:** a key binding, the window's Buy button, a click on a deal's row, and the mouse wheel while the auction house is open (off to start with); `PlaceBid` on the best cached deal, one at a time, only after the warm-up; limits per item (20g to start with) and per session (200g), a least profit; deals valued by TSM listed, not bought, unless ticked; never your own auctions; a saved list of what was bought. |
| 0.6.0 (built) | The owner's asks: **a warning before buying** an item TradeSkillMaster has no disenchant value for (and, the builder's addition, one whose value here is far over TSM's), with Buy anyway / Don't buy / Ignore item; **the enchanter's wands** (which cannot be disenchanted) left out; **the Ignore list** and its menu; **how often the materials are read** (15 s to 15 minutes). |
| 0.7.0 (built) | The owner's asks: **a right-click menu** on the deals and the Ignore list (buy it, ignore it or take it off, the math in chat, the Ignore list); **Remove** and an "ignored only" view in the Ignore list; **the value math** on the window's tooltips; **average scans**: the materials read for the average's length, a new scan every so often (the settings `average` and `matsEvery`). |
| 0.8.0 (built) | The owner's ask: **no buying until the first average scan is done**; "Warming up 2:45" counting down at the top of the window, then "Live", with how long ago the last average scan finished beside it. |
| 0.9.0 (built) | The owner's asks: **numbered sessions** (tapped out under 5% of the session limit left, or End session; Start session for the next); **the Sessions & disenchant window** with **one-press disenchant** of what a session bought (a secure button and its key); **the disenchant log** (what each disenchant gave, per session and per item: **own drop rates**, which replace the table for an item after `ownRates` disenchants, 0 = never); **the value** of the materials made at today's prices, **sales** read from the mail matched to the sessions oldest first, **profit** so far and potential; the mouse wheel as a tick box on the main window. This took in the ledger (was 0.10.0). |
| 0.10.0 (built) | The owner's report and ask: disenchant materials were not read in the game (the reading stopped at the loot window's close; now 2 s past it, and the bags' gain is read too); **sold, gold on its way** read from the Auctions tab (`OWNED_AUCTIONS_UPDATED`, sold rows) into the potential profit until the mail's gold is taken; `/df addmats` to add a session's materials by hand. |
| 0.11.0 | Not set yet. Candidates: profit per band and per day across sessions; selling the materials; the TSM comparison. |
| any time | **The comparison with TSM** (the owner's yes): for an item, TSM's `Destroy` beside ours with TSM's own material prices (a gap there is the disenchant table) and ours with live prices (a gap there is the prices); by required level and by item level where they give different rows; and the same for every weapon and armor piece in the bags at once. |
| later | Using measured tables by default; posting the materials. |

## 8. Repository setup (from the quick start)

- `CLAUDE.md` with the owner's rules (Forever, not Classic; no whisper sound; versions and changelog; tests before
  every push; keep `main` in sync).
- `CHANGELOG.md`, `docs/CODE-OVERVIEW.md` once there is code, `docs/HANDOFF.md`.
- `tests/`: `wow_stub.lua` and `run.py` copied from Item Sniper, a `run_tests.lua` that loads this `.toc`. The stub
  needs browse filters and the Price sort, gear auctions, and a Disenchant cast with its loot.

## 9. Check in the game first

Small tests before building on them:

1. Does `SendBrowseQuery` with `minLevel` / `maxLevel` filter by **required level**? Do the quality and class filters
   work? Does the Price sort come back cheapest first? **The client's code says required level, and 0 for no limit
   [doc]; the scanner (0.4.0) is built on that. Still to see in the game:** `/df trace on` writes the first rows of
   each band with their quality, item level and required level, counts the rows from outside the levels asked, and
   says when rows are not cheapest first (the scanner then reads every row of the band instead of stopping early).
2. Does one browse row's `minPrice` cover every random-suffix version of the item? **By the documentation a row is one
   item key (item, item level, suffix), so no: one row per version. The trace shows each row's key.** Does a search of
   that key list only that version, and does `{ classID = 2 }` with no subclass return every weapon?
3. Does `/cast Disenchant` with `/use <bag> <slot>` from a secure button disenchant the item? What is the spell's ID?
4. A few dozen disenchants logged: required level or item level, and the real chances.
5. `/dump TSM_API.GetCustomPriceValue("Destroy", "i:<itemID of a green>")`: does TSM's Forever version give a value, and
   is it near ours? **Partly answered [game]:** TSM's tooltip shows a "Disenchant Value" on Forever. Buccaneer's
   Bracers of Spirit (green cloth wrist, requires level 14): 4s 40c, against a min buyout of 4s 99c, region sale average
   3s 79c, vendor 2s 38c. Staff of Orgrimmar (green two-hand staff, soulbound, no required level): 10s 68c, vendor
   16s 14c. **[game]** `TSM_API.GetCustomPriceValue("Destroy", ...)` returns the same: 1068 (copper) for the staff, so
   an addon can read it. **Answered [game]:** TSM's odds are the guides' 75 / 20 / 5. With TSM's `DBMarket` of Strange
   Dust 144c, Greater Magic Essence 504c and Small Glimmering Shard 454c, the table gives the bracers 4s 44c, against
   TSM's 4s 40c (within 1%; the prices were read at different times). All three item IDs were confirmed in the game.

6. **Buying (0.5.0), to see in the game:** does a buyout sent while the game's request gate is still shut (the scan's
   last request less than about half a second ago) go through, wait, or get dropped? The press sends it at once, as
   Item Sniper's does; the trace writes the gate's state at every press and what came back. If such presses are lost,
   the scan must stand back while there is something to buy. Also: that bought gear comes by mail (seen with Item
   Sniper), and what a row of several pieces looks like after one piece is bought.
7. **Sharing the browse list (0.5.1), to see in the game:** does the game announce a browse list while it is still
   empty (the scan then takes the rows that follow; the materials' reading waits a second for them)? What does the
   game's own Buy tab do to the list while the scan runs (the scan takes rows it fetches as its own, and stands back
   from a list a typed search replaced)? Which error does a buyout of another character's auction give, should one
   ever get that far (such auctions are left out by `containsAccountItem`)?

## 10. The owner's decisions

- **Margin:** 20% under the disenchant value after the cut (a setting, `/df margin`).
- **Qualities:** all of them that disenchant: green, blue and purple. Purples and blues under item level 20 use TSM's
  `Destroy` until measured results exist (the sources give no counts or disagree).
- **Item Sniper:** Disenchant Flips is a separate addon that runs by itself, not at the same time.
- **Which house:** both. The math uses the house you are at: its cut (5% or 15%) and its own material readings.
- **Price average** (Dec 8, 2026): a material's live price is the average of the last **1 minute** of readings, not 5
  (a setting). The warm-up's 5-minute gap stays, so a trip to the mailbox does not restart it.
- **The window and the options** (Dec 8, 2026): a window with every feature as a button, and the settings in the
  game's Options > AddOns menu. Both came in 0.2.0, with the minimap button, ahead of the scanner.
- **The name** (Dec 8, 2026): **Disenchant Flips**, command `/df`. The GitHub repository keeps its name,
  `enchant_helper`, until the owner renames it (GitHub sends the old links on).
- **TSM comparison** (Dec 8, 2026): agreed (how our disenchant value compares with TSM's, item by item). The owner then
  restated the goal ("automatically look through AH postings for dis-enchantable items and find good deals to purchase
  and dis-enchant and flip"), so the scanner goes first unless the owner says otherwise.
- **Not decided by the owner (0.5.0, the builder's choices, to confirm or change):** the limits a press works within
  start at 20 gold for one item and 200 gold per session; deals whose worth leans on TSM are listed but not bought
  unless "Buy on TradeSkillMaster values" is ticked (from the rule that live data beats TSM's); a deal resting on
  material prices more than half an hour old is not bought; the mouse wheel starts off; one keystroke is one purchase
  (the key's release is not a second press).
- **0.6.0, the owner's asks** (Dec 8, 2026): "If an item does not have a TSM disenchant value at all pop up a warning
  about this before purchasing. Some greens can't be disenchanted. See if you can find a list and remove those from the
  tool all together. Also give me a menu called ignore that pops up where I can select items to ignore if needed." And:
  "an option that lets me set how often the raw material scan occurs ... like 5 minutes between scans". Built as asked.
  **Not decided by the owner (0.6.0, the builder's choices, to confirm or change):** a second warning when the value
  here is more than 200% over TSM's (the screenshot's Firestarter: 45s here, 11s at TSM; 0 turns it off); "Buy anyway"
  holds for that item until logout or /reload; "Don't buy" passes the item over until then; with TSM installed but
  holding no prices for Forever's materials, "no TSM value" warns about nothing.
- **0.7.0, the owner's asks** (Dec 8, 2026): "Have right click pop up a context menu that lets me add an item to the
  ignore list. Let me open the ignore list and remove items that are currently added as well. In the tooltip in the
  disenchant flips window give me a math breakdown ... Also let's start the session by doing an average scan that scans
  for whatever length of time our average is defined as ... It will scan mats for 1 minute to generate an Avg then use
  that in its math. Then every x number of minutes based on our scan time value we set it will scan for that long to
  generate a new avg." Built as asked: `average` is the length of a scan, `matsEvery` the time from one scan's start to
  the next; with `matsEvery` no longer than the scan and 15 s, the scans run into each other (the old behaviour, still
  the default). One-press disenchant moves to 0.8.0, the ledger to 0.9.0. **Not decided by the owner (0.7.0, the
  builder's choices):** "Buy this one" in the menu; a finished scan's price counts as live for `matsEvery` and a minute
  after it ended, then as older; the warm-up (3 minutes) still holds with scans far apart; the math shows on the
  window's tooltips only, not on the game's own item tooltips.
- **0.8.0, the owner's ask** (Dec 8, 2026): "don't allow buying until the initial average scan is done. And show like
  'warming up' at the top with a timer countdown. Then change warming up to live. And next to it show last average scan
  done x time ago." Built as asked: buying needs the Warm-up setting and the first average scan of the current run of
  readings (with pauses: a finished scan; with no pauses: readings for the scan length); the countdown is the later of
  the two. One-press disenchant moves to 0.9.0, the ledger to 0.10.0. **Not decided by the owner (0.8.0, the builder's
  choices):** the Warm-up setting still applies on top (his is 3 minutes; 0 or 1 minute makes buying start with the
  first scan); "Not live" with the auction house shut; with no pauses the label says "last reading ... ago".
- **0.9.0, the owner's ask** (Dec 8, 2026): numbered sessions that end when "tapped out at my max limit" or with "an end
  session button"; "queue everything up to disenchant in a disenchant window"; "take the mats that created and make a
  potential value output from current market prices. Then as we sell, actual value output or profit calculation";
  "keep track of what is generated from what items so we can make our own % tables ... after say 25 destructions"; and
  "put the mouse wheel buys as a checkbox on the main window". Three assumptions the owner approved ("those are safe
  assumptions, build it"): a sale goes to the sessions that made that material, oldest first; one press per disenchant
  (the game allows no more); bought items have to be taken out of the mail first. **Not decided by the owner (0.9.0,
  the builder's choices):** own rates show beside the table and replace it only once `ownRates` is set (0 to start with,
  the owner did not answer whether 25 should switch over by itself); "tapped out" is under 5% of the session limit left;
  only a click on the Buy button (or either window's button, or `/df session start`) starts the next session, never the
  key or the wheel; session 1 opens by itself; purchases from before 0.9.0 have no session and are not queued; a sale
  counts only when its gold is taken from the mail while the addon is loaded; a disenchant whose loot lines were not
  seen counts to the session but not to the item's rates.
- **0.10.0, the owner's report and ask** (Dec 8, 2026): session 1 showed seven disenchants and no materials; "Can we read
  their sold entries from the auctions menu since even though I don't have them in my inv yet they are sold and will be
  coming". **Not decided by the owner (0.10.0, the builder's choices):** the bags' gain is used only when no loot line
  reads; sold auctions are read only when the game's own Auctions tab asks for the list (the addon sends no request of
  its own); their money is the row's `buyoutAmount` as the tab shows it; they count in the potential profit, not the
  profit, until the mail's gold is taken; `/df addmats <n> auctions` adds listed and sold auctions alike, so it is for
  a one-time catch-up.
