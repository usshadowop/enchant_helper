# Handoff

> **RETIRED on 2026-12-09. Do not update or add anything in this repository.** Disenchant Flips is now part of
> Item Sniper (its Enchant feature, from Item Sniper 1.134.0), and all work is in `usshadowop/item_sniper`. This
> repository is kept as it is, at Disenchant Flips 0.10.0, for the record only.

Where the last chat left off. A chat that ends a stretch of work brings this up to date.

Written Dec 8, 2026, at **0.10.0**; a review and the owner's new direction added Dec 9, and later that day the move into Item Sniper (the next two sections). 0.4.0 to 0.5.1 (the scanner, press to buy, the review fixes) came from one session;
0.6.0 to 0.9.0 (the owner's asks, below) from another, on branch `claude/disenchanter-warnings-ignore-scan-timer-z2zny8`,
which also made `main` at the owner's word ("go ahead and push them live"). Read
`CLAUDE.md` first (the rules), then this ("Start here" below sums up 0.6.0 to 0.9.0), then `docs/PLAN.md` (the design and the owner's decisions) and
`docs/CODE-OVERVIEW.md` (the map of the code).

## Dec 9, later: Disenchant Flips is folded into Item Sniper 1.134.0. Work goes on there.

The owner asked for it ("lets fold that into our current item sniper addon"), and it is done: the scanner, the buying,
the disenchanting and the report are now Item Sniper's Enchant feature (`usshadowop/item_sniper`, files
`ItemSniper/Enchant*.lua`, an Enchant window, a Disenchant window, and a Dis-enchants tab on its selling window).
This repository stays as it is, at **0.10.0**, for the record and for going back; nothing new is built here.

- The owner should remove (or disable) the `DisenchantFlips` folder in `Interface\AddOns`: both addons would scan.
- Nothing was carried over from its saved data; the owner's settings became Item Sniper's defaults for the feature.
- What the review below found is fixed there, not here: the essence bound (a Greater is three Lesser: the owner
  confirmed it in game), a press that works nothing out, three ways to read what a disenchant gave, the queue matched
  to the bag item by its link's name, prices at the purchase's own auction house.
- Where to read on: Item Sniper's `docs/HANDOFF.md` ("1.134.0: Disenchant Flips folded in") and
  `docs/CODE-OVERVIEW.md` ("Enchant").
- The owner closed this chat on Dec 9 with "going to open and work exclusively in the item sniper repo now". Item
  Sniper was at 1.135.1 then; its handoff opens with "Start here", which lists what the owner was asked for and has
  not sent yet (whether the disenchant table is right for weapons, a trace of two disenchants).

## Dec 9: a review of 0.6.0 to 0.10.0, and the owner's new direction

Written by the session that built 0.4.0 to 0.5.1, asked by the owner to check the other session's work. No code was
changed. Read in full: `Disenchant.lua`, `Session.lua`, `Data.lua`, and what changed in `Buy.lua`, `Value.lua`,
`Scan.lua` and `Prices.lua`. Only looked through for calls that buy, cast or touch protected frames: `Ignore.lua`,
`Menu.lua`, `DisenchantWindow.lua`, `Window.lua`. The suite passes (733 checks).

What it found, the most costly first:

1. **The values are not proven, and one screenshot says they can be four times too high.** Firestarter: 45s 32c here,
   11s 92c at TradeSkillMaster, and 1740 deals on the list at an 8% margin. A material's price is the average of its
   lowest listing over a scan (`Prices.price`); nothing bounds it. One essence with a single dear listing would do
   this to every weapon of its band. A guess to check in the game, from how the game has worked in general and not
   seen on Forever: a Greater essence may split into three Lesser, so it cannot be worth more than three times the
   Lesser. The 200% warning (`Value.warning`) only catches the worst of it. **Ask the owner for the math tooltip of one
   such deal (0.7.0 shows each material's price and TSM's value side by side), and what session 1's seven
   disenchants really gave.** Nothing should be bought on these values before that.
2. **The disenchant button holds up against the game's own code.** `Blizzard_FrameXML/SecureTemplates.lua` on the
   `forever` branch (`OnActionButtonClick`): after the spell action, the bag slot is used only when
   `SpellCanTargetItem()`; so a cast that does not start equips nothing. Two edges left: with another spell already
   waiting for an item (an enchant on the cursor) and Disenchant not starting, that spell would go onto the bought
   item (a `SpellIsTargeting()` check at the top of `PreClick` would close it); and the queue finds an item by its
   item ID, so an unbound item of the same ID that the addon did not buy can be the one disenchanted.
3. **Counting a sale from the mail rests on event order** (`Session.lua`, `PLAYER_MONEY`): it needs the mail to show
   its gold gone by the time the money arrives. If the money event comes first, the sale waits, and is dropped after
   10 s or set against the next mail. Item Sniper's `Record.lua` counts sales in a way the game has confirmed.
4. **A press does more work than it should.** `B.next()` calls `Sc.list()`, which values and sorts every deal again
   (1740 of them in the screenshot), then asks TSM. Item Sniper's press reads a match worked out when the answer
   came. Not wrong, but slower than a snipe should be.
5. **The scan keeps to one request a second** (`Gate.PACE`). Item Sniper knows the game's real budget (a request 0.5 s
   after an answer while any of 75 are left, one back per second) and keeps a reserve for purchases.

**The owner's new direction (Dec 9): fold Disenchant Flips into Item Sniper.** In their words: a new enchant window,
a new tab on the selling window called Dis-enchants for a disenchant report, and the flow find, buy, disenchant,
theoretical profit, sell, actual profit, which items made money; "buying speed is always the most important thing".
That work happens in `usshadowop/item_sniper` (this session can push there). Findings 3 to 5 go away with the merge
(Item Sniper's mailbox record, press and request budget take their place); 1 and 2 come along and must be settled.
Questions put to the owner, not answered yet: whether the disenchant scan and the sniper run one at a time or share
the auction house; whether disenchant purchases join Item Sniper's runs or keep sessions of their own; the tooltip
and the seven disenchants from point 1. Until they answer, nothing new should be built here on top of 0.10.0.

## Start here: what the Dec 8 session built (0.6.0 to 0.10.0), and how

One session built five versions in a row from the owner's asks and reports, on branch
`claude/disenchanter-warnings-ignore-scan-timer-z2zny8`, each pushed there and fast-forwarded onto `main` (commits
`49f4592` 0.6.0, `1eba135` 0.7.0, `ba7bf26` 0.8.0, `71ba530` 0.9.0, then 0.10.0). Every one passes the headless suite
(`python3 tests/run.py`, 733 checks at 0.10.0). **What the game has shown (the owner's screenshot, Dec 8, at 0.9.0):**
session 1 bought 7 items for 4g 99s 99c and the disenchant button disenchanted all 7 (counted through the cast GUID,
so the secure button and `UNIT_SPELLCAST_*` work), but no material was read, so its potential profit was only the
spend. 0.10.0 fixes that (below). Nothing else has been checked in the game feature by feature. The sections "For Fable" below
go into each version file by file; this one is the overview.

Other branches: `claude/enchanting-addon-quickstart-ppo2fk` (0.1.0 to 0.4.0, the plan and the quick start) and
`claude/great-cori-txm3tf` (0.5.0 and 0.5.1, press to buy and its review fixes). Both are behind `main`; nothing on
them is missing from it.

### What each version added

| Version | The owner's ask | How it was built (main files and functions) |
|---|---|---|
| 0.6.0 | Warn before buying an item TSM has no disenchant value for, or one far over TSM's; leave out the enchanter's wands; an Ignore list; a setting for how often the materials are read. | `Buy.lua`: `B.warning`, `B.ask`, `B.answer`, `B.dismiss` and a question frame (Buy anyway / Don't buy / Ignore item; the button greyed for 0.75 s). `Value.warning` (over-TSM test, `warnOverTSM` %). `Data.NO_DE_ITEMS` (wands 11287 to 11290). New `Ignore.lua` (the list window, hooked into `Scan.lua`'s `Look` and `Sc.list`). `Prices.lua`: `matsEvery`, `P.every`, `P.window`, `P.gap`. |
| 0.7.0 | A right-click menu with Ignore; remove items from the Ignore list; the disenchant math in the tooltip; an average scan at the start and again on the scan timer. | New `Menu.lua` (the addon's own frame, not `UIDropDownMenu`: Buy this one, Ignore, the value math, the list). `Ignore.lua`: Remove per row, "Show: ignored only". `Value.breakdown` (each material's chance x count x price, then the cut, margin and profit). `Prices.lua`: average scans (below). |
| 0.8.0 | No buying until the first average scan is done; "Warming up" then "Live" at the top of the window. | `Prices.lua`: `ScanLeft`, `P.warmState`, `P.warmLeft`, `P.liveState`. `Window.lua`: `ShowLive` (the labels beside the title, "last scan ... ago"). |
| 0.10.0 | Report: 7 disenchants, no materials read. Ask: count sold auctions ("Sold ... Incoming Amount") before their mail. | `Disenchant.lua`: the reading goes on 2 s past `LOOT_CLOSED` (the likely cause: the lines come after the window closes with auto loot); `De.matCounts` and the bags' gain (`aim.before`, `BAG_UPDATE_DELAYED`) when no loot line reads; unread lines printed. `Session.lua`: `Se.readOwned` on `OWNED_AUCTIONS_UPDATED` → `db.pending`, `Se.pendingShares`, used up by `Se.sale`; `Se.addMats` and `/df addmats`, `Rematch`; a stale taken mail dropped first. `DisenchantWindow.lua`: 50 px taller. |
| 0.9.0 | Numbered sessions ending at the gold limit or with End session; a disenchant window that queues the session's items; the mats' value at current prices, then real sales and profit; what each item gave, for own drop rates; the mouse wheel as a tick box. | New `Session.lua`, `Disenchant.lua`, `DisenchantWindow.lua` (below). `Buy.lua`: purchases carry their session, nothing is bought with none open, `B.sessionText`. `Value.lua`: `source = "own"`. `Window.lua`: Sessions & disenchant and End / Start session buttons, the Mouse wheel buys tick box (`DisenchantFlipsWheelBox`, writes `Core.set("wheel", ...)`). |

### The scan and average model (0.7.0, 0.8.0)

- `average` (default 60 s) is how long one average scan lasts; `matsEvery` is the time from one scan's start to the
  next. A scan sends one materials reading (one `SearchForItemKeys` for all 24 dusts, essences and shards) at each 15 s
  mark from its start, `startT + sends * 15`; marks missed while the request gate was shut are stepped over, never sent
  back to back.
- After the mark past `average` the scan is marked last, the next one is due at `startT + matsEvery`, and it closes into
  `S.done[house]` (`from`, `to`, `n`) once no reading is in flight. With `matsEvery <= average + 15` there are no
  pauses and it behaves as 0.5.1 did (a reading every 15 s, a running average; `S.burst` stays nil).
- The live price (`P.price`) is the average of the readings between `from` and `to` of the last finished scan while it
  is younger than `matsEvery + 60` s; otherwise the running scan's so far while the auction house is open; otherwise
  the last reading with its age shown. A bait guard (`guard`, 20%) drops readings far under the median.
- Buying needs the `warmup` time (180 s) and two readings (0.6.0), and since 0.8.0 the first finished average scan of
  the current run of readings (`warm[house].since`). `S.done` is not saved, so after `/reload` a scan has to finish
  first.

### Sessions and profit (0.9.0, `Session.lua`)

- A session is `{ n, start, stop, why, spent, count, profit, de, mats = { [matID] = count }, sold = { [matID] = { count, money } } }`
  in `DisenchantFlipsDB.sessions`; `sessionOpen` holds the open one's number. `Buy.state` mirrors the open session
  (`Se.sync`), so the limit and the counts carry across logins.
- `Se.start` opens the next number; only a click (`B.press("button")`) starts one, never a key or a wheel tick.
  `Se.addPurchase` counts each purchase to its session and ends it (`Se.finish("limit")`) when less than 5%
  (`Se.TAPPED`) of `capSession` is left; End session calls `Se.finish("button")`.
- `Se.addDisenchant` adds each disenchant's materials to the purchase's own session (`entry.session`).
- **Sales, oldest first.** Hooks on `TakeInboxMoney` and `AutoLootMailItem` read the auction invoice
  (`GetInboxInvoiceInfo`: seller, a material, its count as the 11th value). The sale waits up to `Se.WAIT` (10 s) for
  `PLAYER_MONEY` to bring at least its gold and for the mail to show the gold gone (`Se.mailTaken`), so other gold
  cannot stand in for it. `Se.sale(matID, count, money)` then walks the sessions from the first: each takes as many as
  it made of that material and has not yet sold, at the sale's price per piece, until the count is used up; anything
  left over is kept as `other`. Each sale is logged in `DisenchantFlipsDB.sales` (the last 500).
- `Se.figures(n)`: spent, sold money, the unsold materials valued at today's live prices after the cut (`matsValue`,
  with `unpriced` counted apart), what is still to disenchant at its expected worth (`leftWorth`).
  **Potential** = sold + matsValue + leftWorth - spent; **profit** = sold - spent. Shown in the disenchant window and
  by `/df session [n]`, `/df sales`.

### The disenchant button (0.9.0, `Disenchant.lua`)

- One secure button, `DisenchantFlipsDisenchantButton` (`SecureActionButtonTemplate, UIPanelButtonTemplate`), shown in
  the disenchant window and bindable with `/df dekey <key>` (`SetBindingClick`). One press is one disenchant; the game
  allows no more (no addon casts by itself).
- Type `spell` (`Disenchant`, spell 13262) with `target-bag` / `target-slot`. Forever's `SecureTemplates.lua` puts the
  spell on that slot only when the spell is waiting for an item (`SpellCanTargetItem()`), so a failed cast never uses
  or equips the item. A first build used a macro (`/cast Disenchant` + `/use bag slot`); a review showed a failed
  `/cast` would let `/use` equip the bought item, so it was changed before shipping.
- `PreClick` (out of combat only) aims at the queue's first item: the session's purchases (`De.queue`) not yet
  disenchanted, worth more disenchanted than at a vendor, not ignored, unbound, in the bags. It keeps an aim for `De.AIM` (15 s) while the slot still holds that item, so the
  key's down and up halves agree, and drops it if no cast started within `De.START` (1.5 s). Nothing while a cast runs,
  in combat (the button is emptied at `PLAYER_REGEN_DISABLED`), or when the character does not know Disenchant.
- The result: `UNIT_SPELLCAST_START` within 1.5 s of the press notes the cast GUID; `..._SUCCEEDED` with that GUID
  starts a reading of `CHAT_MSG_LOOT` (patterns built from `LOOT_ITEM_SELF(_MULTIPLE)` and
  `LOOT_ITEM_PUSHED_SELF(_MULTIPLE)`, numbered `%1$s` forms handled, English fallbacks). The reading ends 2 s after the
  last line, at 10 s with none, or at `LOOT_CLOSED` when auto loot is off (60 s at most). Only materials count. It
  marks the purchase `de`, records its `mats`, prints "Disenchanted X: mat xN", and adds to `detable`.
- **Own drop rates.** `DisenchantFlipsDB.detable[itemID] = { n, mats = { [matID] = { n, c } }, name, link, quality, minLevel, itemLevel, class }`:
  how many times the item was disenchanted, and per material how many of those gave it and how many pieces in all.
  `De.outcomes(itemID)` turns it into chances and counts. `/df detable [item]` lists it; the value tooltip shows it
  beside the guide table. With `ownRates` > 0 (Options, "Use my drop rates after"; 0 = never) an item disenchanted that
  many times is valued from its own results (`Value.of`, `source = "own"`), which also changes what is bought.

### Saved data added (all in `DisenchantFlipsDB`; nothing older changed meaning)

`ignore` (0.6.0: `[itemID] = { name, link, t }`), `warnNoTSM`, `warnOverTSM`, `matsEvery` (0.6.0), `sessions`,
`sessionOpen`, `sales`, `detable`, `ownRates` (0.9.0). Purchases in `bought` gained `session`, `de` (when disenchanted) and `mats` (what it gave)
(0.9.0). Purchases from before 0.9.0 have no session and are not queued.

### The reviews

A second agent read each version before it shipped, looking for ways it loses gold, buys the wrong thing or gets stuck.
0.6.0: six findings fixed (warm-up with far readings, a double click buying unread, the question left open when the
auction house shut, the question hidden with Alt-Z, TSM with no Forever data, `matsEvery` not marking hits dirty).
0.7.0: six fixed (listed in its section). 0.9.0: the macro that could equip, a hand-cast taken for a press, the loot
window with auto loot off, other gold counted as a sale, numbered loot strings, moving the window in combat. 0.8.0 had
no second read.

### Not tested in the game, the riskiest first

1. That spamming the disenchant key never equips anything and never disenchants an item that was not queued (seven
   single presses worked).
2. That 0.10.0 reads the materials: by the loot lines (the chat line lists them) or by the bags (it ends "(read from
   your bags)": then the lines still do not match, and the printed unread line shows why).
3. That the Auctions tab's sold rows are read, and whether a sold row's `buyoutAmount` is the whole incoming amount
   or a unit price (a stack of several would show it).
4. That a material sale is counted: the invoice still readable inside the `TakeInboxMoney` hook, and the 11th value
   of `GetInboxInvoiceInfo` being the count.
5. "Buy this one" in the right-click menu really buying (it relies on the menu's click being a hardware event).
6. The Warming up / Live labels and the average scan line; the window's widths.

### Known limits and open questions

- A session with more than 5% of its limit left but less than any deal costs stays open until End session; a purchase
  given up on in the last minute of one session still counts against the next one's limit for that minute.
- Sales go oldest first, so a session's profit can move when an older session's materials sell later.
- Items must be taken out of the mailbox before they can be disenchanted; the addon does not empty the mailbox.
- Sold auctions are read only when the game's own Auctions tab asks for the list; the addon sends no request.
- `/df addmats <n> auctions` adds everything up, listed and sold: a one-time catch-up for session 1, not for routine use.
- The bags' gain can mistake materials that arrive in the same 2 s from elsewhere (a mail taken, a trade) for the
  disenchant's; it is used only when no loot line reads.
- For the owner: the 200% over-TSM default; whether Buy anyway should hold until logout or for one auction; whether
  "Buy this one" belongs in the menu; whether own rates should replace the table sooner (default 0, never); what 0.11.0
  should be (`What to build next`, below).

## The goal, in the owner's words

"The goal of this tool is to automatically look through AH postings for dis-enchantable items and find good deals to
purchase and dis-enchant and flip."

At 0.6.0 the addon does the first half: it prices the materials live, looks through the auction house for weapons and
armor listed under what they are worth, lists them, and buys one at each press. **It does not disenchant yet, and
the owner has only shown the Deals list filled in the game (a screenshot, Dec 8); buying and 0.6.0 are not
tested there.**

One limit the owner has been told and accepted: the game lets no addon buy or cast by itself. `PlaceBid` needs a key
press, click or mouse-wheel tick (quick start, section 3), and Disenchant is a spell cast from a secure button. So
"automatic" means: the addon searches and prices everything by itself, and each purchase and each disenchant is one
press, as in Item Sniper.

## For Fable: review 0.10.0 ("Start here", its row), then 0.9.0, then 0.8.0, then 0.7.0, then 0.6.0

### 0.9.0 (the owner's asks: numbered sessions, a disenchant window, profit, own drop rates, the wheel tick box)

Checked on the test client (712 checks) and read once by a second agent (its findings fixed: the button, a cast by hand
taken for a press's, the loot window, other gold standing in for a sale, numbered `%1$s` loot strings, moving the
window in combat). Two it raised were left: a session with more than 5% left but less than any deal stays open until
End session (by design: the owner ends it), and a purchase given up on in the last session still counts against the
next one's limit for a minute. It is the biggest change since
0.5.0 and the first that casts: read it before building on it. What to read:

1. **`Disenchant.lua`, the secure button.** `DisenchantFlipsDisenchantButton`, `SecureActionButtonTemplate, UIPanelButtonTemplate`,
   type `spell` with `target-bag` / `target-slot`, registered for `AnyUp` and `AnyDown` (Forever's
   `SecureActionButton_OnClick` acts on one of the two by `ActionButtonUseKeyDown`; its `OnActionButtonClick` uses the
   bag slot only when `SpellCanTargetItem()`; both checked in the `forever` source). A first build used a macro
   (`/cast` + `/use bag slot`); a review by a second agent showed that a `/cast` that fails (cooldown, spell unknown)
   leaves `/use` to equip the bought item and swap the player's own gear into that slot, so it was changed before
   shipping. `PreClick` keeps an aim only while the slot still holds that item and the cast started within 1.5 s;
   nothing while a cast runs, in combat, or without Disenchant. Check in the game that spamming the key never equips.
2. **The loot lines.** With auto loot off, a disenchant opens a loot window: the reading then lasts until
   `LOOT_CLOSED` (60 s at most). `De.parseLoot` builds patterns from `LOOT_ITEM_SELF(_MULTIPLE)` and `LOOT_ITEM_PUSHED_SELF(_MULTIPLE)`,
   English copies as a fallback. Disenchant loot in Forever may come as a loot window (auto loot) or pushed; both
   should print a line. Only materials (`D.MATS`) count, for `De.WAIT` s after the cast, ending 2 s after the last.
3. **`Session.lua`.** Sessions replace the login-to-logout session of 0.5.0: `Buy.state` spent / count / profit now
   mirror the open session (`Se.sync`) and carry over logins. Tapped out at under 5% left. Nothing is bought with no
   session open; only `B.press("button")` (a click) starts one. Sales: the `TakeInboxMoney` / `AutoLootMailItem` hooks
   and `PLAYER_MONEY`; the gold must arrive within 10 s and cover the sale. Not proven: that the invoice is still
   readable in the hook (it should be: the game answers later), and the 11th value of `GetInboxInvoiceInfo` (the
   count) in Forever (`Blizzard_MailFrame/MailFrame.lua` on the `forever` branch reads it so).
4. **`Value.lua`**: `source = "own"` when `ownRates` > 0 and the item has that many disenchants; the breakdown shows own
   results beside the table otherwise. `Scan.lua` values deals with `V.of`, so own rates also move what is bought.
5. **`DisenchantWindow.lua`**: re-parents the secure button at load (out of combat); not opened or closed in combat.

**Builder's choices to confirm with the owner:** PLAN.md section 10, the 0.9.0 entry.

### 0.8.0 (the owner's ask: no buying before the first average scan; "Warming up" / "Live" at the top)

Checked only on the test client (633 checks); no second read by another agent yet. What to read:

1. **`Prices.lua`, `ScanLeft` and `P.warmState`.** Buying now needs the `warmup` time *and* the first average scan of
   the current run of readings (`warm[house].since`). With no pauses (`not P.bursting()`): the run must have lasted
   `average` seconds. With pauses: `S.done[house].to >= w.since` (a scan finished inside this run), else the running
   scan's `startT + average`, else the next scan's start plus `average`. `S.done` is not saved, so after a `/reload`
   the next scan has to finish first (by design: the owner asked for a first scan). Worth checking: a run broken and
   restarted while `S.done` holds a scan from before the break (the `>= w.since` test should refuse it); the rounding
   in `P.warmLeft` (`math.max(1, left)` so the label never reads 0:00 while still warming).
2. **`P.liveState`** and **`Window.lua` `ShowLive`**: the labels beside the title. `agoText` is anchored both to the
   state's right and to the version's left so it cuts off with "..." rather than run over the version; the widths are
   not checked in the game.
3. **Tests:** `menu_tests.lua` ("0.8.0: no buying until ..."), `buy_tests.lua` (the labels, no pauses). Three test files
   now set `average` to 30 or wait past 60 s, since buying needs the first scan.

**Builder's choices to confirm with the owner:** the Warm-up setting still applies on top (his is 180 s, so buying
starts 3 minutes in; 0 or 60 makes it start with the first scan); "Not live" when the auction house is shut; with no
pauses the label reads "last reading ... ago".

### 0.7.0

The owner asked for notes for Fable to review. 0.7.0 came the same day as 0.6.0, built on it, checked only on the test
client (621 checks); a second read by another agent found six things (the warm-up broken while waiting for a far
scan on return, missed readings sent back to back, a finished scan dated to the reopen, `/reload` and the docs, the
button repeating "always", the 0.6.0 meaning of `matsEvery`), all fixed. The owner's words: "Have right click pop up a context menu that lets me add an item to the ignore
list. Let me open the ignore list and remove items that are currently added as well. In the tooltip in the disenchant
flips window give me a math breakdown ... Also let's start the session by doing an average scan that scans for whatever
length of time our average is defined as ... then every x number of minutes based on our scan time value we set it
will scan for that long to generate a new avg." What to review, in order of risk:

1. **`Prices.lua`, the average scans** (`P.bursting`, `P.liveRange`, `Send`, the close of a scan in `P.update`,
   `G.onOpen` (a scan whose last reading went out is kept; one cut short is thrown away; back waits for the next scan's time only when its first reading would land within `P.GAP` of the last reading, else one starts at once), the `Core.onSet` listener, `P.lastScan`, `P.liveText`, `P.shortText`, `P.scanNow`). `average` is now the
   length of one scan; `matsEvery` the time from one scan's start to the next. While `matsEvery <= average + 15` the
   behaviour is 0.5.1's (a reading every 15 s, a running average; `S.burst` stays nil). Longer: `S.burst` holds the
   running scan; its readings keep to its 15 s marks (`startT + sends * 15`; marks already past when the gate frees are
   stepped over, so held-back readings are never sent back to back); after the mark past `average` it is marked `last`, the next scan is due at `startT + matsEvery`, and it is
   closed into `S.done[house]` (`from`, `to`, `n`) once no materials request is in flight. The live price
   (`P.price`) averages the readings between `from` and `to`: the last finished scan's while it is younger than
   `matsEvery + 60 s`, otherwise the running scan's so far (only while the auction house is open), otherwise none, so
   the last price read counts with its age. `S.done` is not saved: after `/reload` the first scan's readings so far are
   the price. Points to check: a scan whose last answer never comes (the gate's timeout releases it, so the close still
   happens); the warm-up (`P.gap()` grows with `matsEvery`, so the pause does not break it; buying waits for the
   `warmup` setting, 180 s, and two readings); a change of either setting during a scan (it goes on under the new
   ones). `P.window()` no longer stretches past one reading (0.6.0's `every + 30`); in the running mode it is just
   `average`.
2. **`Menu.lua`, the right-click menu**: the addon's own frame (not `UIDropDownMenu` or `MenuUtil`, which were not
   checked on Forever and would bring the game's own code into it). "Buy this one" calls `Buy.buy(d, "row")` inside the
   click on the menu's own button, so it is a hardware event as a row click is; check that the game agrees. It is
   placed with `GetCursorPosition() / UIParent:GetEffectiveScale()`, at `FULLSCREEN_DIALOG`, clamped to the screen;
   in `UISpecialFrames` for Escape.
3. **`Value.breakdown`**: the lines must add up to `V.of`'s numbers (the test checks the parts sum to `gross`). The
   deal row's tooltip runs `V.of` again with the prices of now, so it can differ from the row's worth, which was
   worked out when the deal was found; said in the changelog.
4. **`Ignore.lua`**: the "Show: ignored only" view (`I.onlyIgnored`, `I.candidates(onlyIgnored)`, `I.show(onlyIgnored)`),
   the Remove button per row, and the right-click on a row. Right-clicking a deal row no longer ignores at once (0.6.0
   did): `tests/ignore_tests.lua` now goes through the menu.

The stub gained `Frame:GetEffectiveScale` (DF). The 0.7.0 tests are in `tests/menu_tests.lua`.

**What the owner should check in the game** (also in the 0.7.0 changelog): the menu opens at the mouse on a deal's
right-click and every entry works ("Buy this one" really buys); the Ignore list's Remove buttons and "Show: ignored
only"; the math lines on a deal's tooltip (do they fit on screen? There are about 12 lines); with "New average scan
every" at 5 minutes, the window's state line counts "average scan running, n of 5 readings", then "next average scan
in ...", and `/df prices` says "the average of a 1 min scan, a new one every 5 min".

**Open questions for the owner (0.7.0):** whether "Buy this one" belongs in the menu; whether the math should also show
on the game's own tooltips (bags, the auction house), not only in the window (it does not now: too long there).

## For Fable: 0.6.0

The owner asked for this note ("leave some info for Fable to review"). 0.6.0 was built in one sitting and checked
only on the test client. What to review, in order of risk:

1. **`Buy.lua`, the question before a purchase** (`B.warning`, `B.ask`, `B.answer`, `B.dismiss`, the frame at the end
   of the file). It must never buy anything but the auction the question named, and only inside the click on "Buy
   anyway" (a hardware event). `B.answer("buy")` looks the deal up again by auction number and runs `B.why` again.
   The button is greyed out for `B.ASK_DELAY` (0.75 s) so a double click cannot buy unread. `okItems` is set only when
   the buyout was sent. A second read by another agent found six things, all fixed before commit (warm-up with far
   readings, the double-click, the question left open when the auction house shut, the question hidden with Alt-Z,
   TSM with no Forever data, `matsEvery` not marking hits dirty).
2. **`Value.warning`**: the over-TSM comparison uses our `gross` (before the cut) against TSM's `Destroy`, which has no
   cut. The 200% default is the builder's guess from one screenshot (Firestarter: 45s 32c here against TSM's 11s 92c).
   Why our value and TSM's differ that much on that item is open: required level against item level for the row
   (the TSM comparison, below, would settle it), or a material price.
3. **`Data.NO_DE_ITEMS`**: only the four enchanter wands (11287 Lesser Magic Wand, 11288 Greater Magic Wand, 11289
   Lesser Mystic Wand, 11290 Greater Mystic Wand). Source: warcraft.wiki.gg's Disenchanting page ("Wands crafted by an
   Enchanter cannot be disenchanted") and each wand's own page there; general, **not checked on Forever**. Wowhead
   (which has `/forever/` pages) refused the fetch, so the IDs could not be checked against Forever's own database. No
   other list of greens that cannot be disenchanted was found; quest rewards and reputation gear can usually be
   disenchanted. The Ignore list and the no-TSM warning cover whatever else the game refuses.
4. **`Prices.lua`, `matsEvery`** (reworked in 0.7.0, above): `P.every()`, `P.window()` (0.6.0: never shorter than one reading and 30 s), `P.gap()`
   (twice the reading time and 30 s, but the plain 5 minutes across a visit elsewhere, `S.openedAt`), and the warm-up's
   new rule of two readings at least (`warm[house].n`).
5. **`Ignore.lua`** and its hooks in `Scan.lua` (`readKey`, `Look`, `Sc.list`, the `I.onChange` listener).

The stub (`tests/wow_stub.lua`) gained, marked (DF): `OnShow` / `OnHide` run on Show / Hide, `IsVisible`, and
`W.escape()`. The tests for all of 0.6.0 are in `tests/ignore_tests.lua`.

**What the owner should check in the game** (also in the 0.6.0 changelog): the question opens on a deal with no TSM
value (Buy anyway buys it, Don't buy and Escape pass it over, Ignore item lists it); no Greater Magic Wands on the
Deals list; the Ignore list's menu, its ticks, the drop slot, a right-click on a deal row; `/df matscan 5m` or the
window's "Materials every" button, then `/df prices` (it should say every 5 min).

**Open questions for the owner:** the 200% over-TSM default; whether "Buy anyway" should hold for the item until
logout (as now) or only for that one auction; whether TSM's "no value" ever fires on items that do disenchant on
Forever (then the warning is noise there).

## First things to do in the new session

1. **`main`.** `main` was made from 0.6.0 on Dec 8 at the owner's word, on top of 0.5.1
   (`claude/great-cori-txm3tf`, which sits on `claude/enchanting-addon-quickstart-ppo2fk`). From now on
   `CLAUDE.md`'s workflow holds as written: rebase on `main`, fast-forward `main` after each commit. If `main` is
   somehow missing (`git ls-remote --heads origin`), start from the branch whose `.toc` has the highest version and
   ask before pushing anywhere but your own branch.
2. **Set up the tests:** `pip install lupa` (the container has no `lua5.1`), then `python3 tests/run.py`. It must end
   `ALL TESTS PASSED` (733 checks at 0.10.0).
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
| 0.6.0 | The owner's asks: a question before buying an item TSM has no disenchant value for (or one far over TSM's value), the enchanter's wands left out, the Ignore list and its menu, how often the materials are read (`matsEvery`). See "For Fable" above. | Not tested |
| 0.7.0 | The owner's asks: the right-click menu (`Menu.lua`), Remove and "ignored only" in the Ignore list, the value math in the window's tooltips (`Value.breakdown`), average scans of the materials (`average` long, a new one every `matsEvery`). See "For Fable" above. | Not tested |
| 0.8.0 | The owner's ask: no buying until the first average scan is done; "Warming up m:ss" then "Live" beside the title, and "last scan ... ago". See "For Fable" above. | Not tested |
| 0.10.0 | The owner's report and ask: disenchant materials read (2 s past the loot window; the bags' gain as a second way), sold auctions from the Auctions tab as gold on its way, `/df addmats`. See "Start here" above. | Not tested |
| 0.9.0 | The owner's asks: numbered sessions (`Session.lua`), the Sessions & disenchant window (`DisenchantWindow.lua`) with one-press disenchant and the log (`Disenchant.lua`), own drop rates (`ownRates`), sales from the mail, profit per session, the mouse wheel tick box. See "For Fable" above. | Session 1: 7 bought and disenchanted by the button; no material read (fixed in 0.10.0) |
| 0.5.1 | Fixes from a code review (below): a refused buyout no longer blocks the other deals; other characters' auctions are never deals; the session limit counts unanswered purchases; `/df scan off` lets go of the browse list; the half-hour rule holds with TSM buying on; the scan copes with the game's own window sharing the browse list and with a list announced empty first. | Not tested |

**Only the Deals list has been seen in the game** (the owner's screenshot at 0.5.1: Greater Magic Wands and Firestarter
among the deals). Before that, only these were confirmed there, before any code: TSM's `Destroy` value reads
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

### 0.11.0: not set yet

0.9.0 built the one-press disenchant, the log and the ledger (per session); 0.10.0 fixed the log and added sales on
their way. Candidates, to ask the owner: profit per
level band and per day across sessions; selling the materials (posting; Item Sniper can do it meanwhile); the TSM
comparison below; taking bought items out of the mail by itself (Item Sniper's mailbox code; quick start, section 7).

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
- The disenchant table is the guides'; TSM's Forever odds agree within 1% on one item. Measured results (0.9.0,
  `db.detable`) replace it per item once `ownRates` is set; the owner did not say whether 25 should be the default.
- 0.9.0's own choices to confirm: `docs/PLAN.md`, section 10, the 0.9.0 entry; and in the game, that spamming the
  disenchant key never equips an item ("For Fable", 0.9.0, point 1).
- 0.7.0's own choices to confirm: "Buy this one" in the right-click menu; the last scan's price counting as live for
  `matsEvery` and a minute more after it ended; buying still waiting for the 3-minute warm-up with scans far apart.
- 0.6.0's own choices to confirm (`docs/PLAN.md`, section 10, last entry): the 200% over-TSM warning, how long "Buy
  anyway" and "Don't buy" hold, no warning when TSM has no Forever data.
