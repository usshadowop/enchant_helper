# WoW addon quick start (World of Warcraft: Forever)

A base file to drop into any new addon project. It collects what was learned building Item Sniper: the client,
the addon skeleton, the API rules that are not obvious, auction house and mailbox behaviour measured in the
game, and a way of working (tests, versions, releases) that held up over 60+ releases.

**Two rules from the owner, for every addon and every chat:**
- **This game is World of Warcraft: Forever, not WoW Classic.** Its items are vanilla-era, but its client and API
  are Forever's (interface 16001, the modern `C_AuctionHouse`). Do not search for, read, cite or reason from Classic
  documentation, Classic forum posts, Classic addon guides or TradeSkillMaster's Classic data. Go by this file, the
  `forever` branch of `Gethe/wow-ui-source`, and what the owner reports from the game. When outside material is the
  only source, say it is general and unchecked for Forever.
- **Never use the whisper sound** (`SOUNDKIT.TELL_MESSAGE`) for anything: it makes the player think a whisper came in.

How sure each point is:
- **[doc]** from Blizzard's API documentation for this client.
- **[source]** read in Blizzard's UI code for this client (the `forever` branch), not seen in the game.
- **[game]** measured in the game, with traces.
- **[sim]** shown only by the fake client (section 15), not yet checked in the game.
- **[unverified]** believed but not proven on a live server.

Everything was checked on one client build, so check a new build's UI source before relying on a detail.

**Where it comes from.** Item Sniper, `usshadowop/item_sniper` on GitHub. That repository is **private**: its links
below open for the owner when signed in to GitHub, and a Claude chat can follow them only with that repository
attached to the chat. Its source is the worked example for nearly every section (section 16 lists which file
shows what).

---

## 1. The client

- **Game:** World of Warcraft: Forever. Interface number **`16001`**, client build **1.60.1** (build 70862,
  Nov 7 2026). Read the number in game with `/dump select(4, GetBuildInfo())`.
- **AddOns folder:** `World of Warcraft\_forever_\Interface\AddOns\<AddonName>\`. The folder name must equal the
  `.toc` file's name.
- **Lua 5.1.** There is no `goto` and no integer division `//`. Bit operations are in the `bit` library.
- **Reference source:** the `forever` branch of `Gethe/wow-ui-source` on GitHub. It holds Blizzard's own UI code
  and the generated API documentation (`Blizzard_APIDocumentationGenerated`). Look there before guessing a
  signature. The "HasRestrictions" and "SecretArguments" flags are in those files.
- **Other addons worth reading for this client:** auxForever (auction house; it has a working buy path),
  Point Blank Sniper (ships a Forever `.toc`), TradeSkillMaster (`TSM_API`).
- **Items and data** are Classic-era (cloth, ore, vanilla vendors). The client does not know an item until it
  has been seen or loaded (see Items, section 8).

## 2. Addon skeleton

```
MyAddon/
  MyAddon.toc
  MyAddon.lua          -- core: namespace, defaults, events, slash command
  Feature.lua          -- one file per feature, loaded after the core
  Bindings.xml         -- key bindings; loaded by the client, NEVER listed in the .toc
```

`MyAddon.toc`:

```
## Interface: 16001
## Title: My Addon
## Notes: One line on what it does.
## Author: you
## Version: 0.1.0
## SavedVariables: MyAddonDB
## SavedVariablesPerCharacter: MyAddonCharDB
## IconTexture: Interface\Icons\INV_Misc_Spyglass_03

MyAddon.lua
Feature.lua
```

- `## IconTexture` is the icon the AddOns list shows; any `Interface\Icons\...` path works.
- `## Version` can be read in code: `C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")`. Show it somewhere
  visible (a status line, `/myaddon version`) so a screenshot tells which build someone runs.
- Files load in `.toc` order, one after another, in one shared global space.

Core file pattern:

```lua
local ADDON_NAME = ...                 -- the folder name, given to every file
local MyAddon = {}
_G.MyAddon = MyAddon                   -- one global table; every other file hangs off it

local DEFAULTS = { sound = true, items = {} }
local db

local handlers = {}
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, ...) local h = handlers[event]; if h then h(...) end end)

function handlers.ADDON_LOADED(name)
	if name ~= ADDON_NAME then return end
	MyAddonDB = MyAddonDB or {}          -- SavedVariables exist only from ADDON_LOADED on
	db = MyAddonDB
	for k, v in pairs(DEFAULTS) do       -- fill in what an older build did not save
		if db[k] == nil then db[k] = type(v) == "table" and {} or v end
	end
	-- migrations: if (db.settingsVersion or 1) < 2 then ...; db.settingsVersion = 2 end
end
for event in pairs(handlers) do ev:RegisterEvent(event) end

SLASH_MYADDON1 = "/myaddon"
SlashCmdList.MYADDON = function(msg) --[[ parse msg ]] end
```

- A newer build fills in settings an older one did not save, and an older build ignores keys it does not know.
  So adding a setting never breaks anyone. Renaming one or changing what a value means needs a migration step.
- Keep separate saved tables for big or separate data (a scan log, a trace), so the user can delete them on
  their own.
- `PLAYER_LOGIN` fires after every addon has loaded. Set up the UI from saved settings there.
- `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)` tells a fresh login from a `/reload`.

## 3. Restricted functions: what needs a key press or a click

**[doc]** Functions flagged `HasRestrictions = true` run only inside a **hardware event**: a key press, key
release or mouse click, including the mouse wheel through a binding. Called from a timer or an event handler,
they do nothing. On this client that includes:

- `C_AuctionHouse.PlaceBid`
- `C_AuctionHouse.StartCommoditiesPurchase`
- `C_AuctionHouse.PostCommodity`
- `C_AuctionHouse.PostItem`
- `C_AuctionHouse.CancelAuction`

`ConfirmCommoditiesPurchase` is **not** restricted, so it can run from the quote event.

The design that follows: **the addon does everything up to the restricted call** (searching, deciding, caching
the target), and **the user's press does only that call**, at once, reading the cached decision. Do not search
inside the press.

- **[game]** A key press and its release are two separate hardware events. A binding with `runOnUp="true"` gets
  both, so one keystroke gives two tries.
- Mouse wheel ticks are the fastest legitimate input. Bind them with an override binding to a button (below).
- OS key auto-repeat does not produce repeated events. Hardware macro repeaters are a Terms of Service risk, so
  do not use or suggest them.
- A restricted action is one request; one press posts or cancels one auction.

## 4. Key bindings

`Bindings.xml` (modern format):

```xml
<Bindings>
	<Binding name="MYADDON_ACTION" category="ADDONS" runOnUp="true">
		MyAddon_ActionPressed(keystate)
	</Binding>
</Bindings>
```

```lua
BINDING_NAME_MYADDON_ACTION = "My Addon: do the thing"   -- the text in Options > Keybindings > AddOns
-- bind from code (a Settings box or slash command):
if not InCombatLockdown() then SetBinding("F9", "MYADDON_ACTION"); SaveBindings(GetCurrentBindingSet()) end
```

**Temporary bindings, e.g. the mouse wheel while a window is open:**

```lua
local owner = CreateFrame("Frame")
local btn = CreateFrame("Button", "MyAddonWheelButton", UIParent)  -- a named button; a binding clicks it
btn:SetSize(1, 1); btn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
btn:RegisterForClicks("AnyDown", "AnyUp")
btn:SetScript("OnClick", function() MyAddon_ActionPressed() end)

local function Apply()
	if InCombatLockdown() then return end              -- bindings cannot change in combat
	ClearOverrideBindings(owner)
	if wanted then
		SetOverrideBindingClick(owner, true, "MOUSEWHEELUP", "MyAddonWheelButton")
		SetOverrideBindingClick(owner, true, "MOUSEWHEELDOWN", "MyAddonWheelButton")
		SetOverrideBindingClick(owner, true, "SHIFT-MOUSEWHEELUP", "MyAddonWheelButton") -- a modifier: bind it too
	end
end
-- call Apply when the state changes, and on PLAYER_REGEN_ENABLED (leaving combat)
```

- Frames that scroll (lists, chat) still take the wheel first. Only "free" scrolling over the world or
  non-scrolling frames reaches the binding.
- Give the wheel back (`ClearOverrideBindings`) when it is no longer wanted, e.g. when the auction house closes.
- Inside the handler, `IsShiftKeyDown()`, `IsControlKeyDown()` and `IsAltKeyDown()` tell which variant fired.

## 5. The auction house (C_AuctionHouse)

### Throttle and request budget

- **[doc]** Searches are "restricted to 100 calls per minute". The gate is
  `C_AuctionHouse.IsThrottledMessageSystemReady()`, plus the event `AUCTION_HOUSE_THROTTLED_SYSTEM_READY`. Also
  watch `AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED` and `AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED`.
- **[game]** **One gate is shared by every auction house message**: searches, posting, cancelling, your auctions,
  and the purchase request itself. Mixing kinds of request gains nothing. If one part of an addon sends flat out,
  every other part (and other addons) finds the gate closed.
- **[game]** The send-to-send cadence is about 0.58 to 0.65 s: the answer takes about 0.13 to 0.17 s, and the
  gate reopens about 0.4 to 0.5 s after it.
- **[game]** There is a **budget** behind it (five traces, 3,000 requests). Each request costs one and one comes
  back per second. With some left, the next request may go about 0.5 s after the answer. With the budget empty,
  that wait is 1.0 s two times in three, so exactly one request per second gets through. Scanning flat out
  empties it within minutes; after that even a purchase waits the long second. Pace routine scanning to about
  one request per second and keep a reserve for what cannot wait.
- No event ever pushes other players' new listings. **Seeing a new listing always costs a request.**
- **Sharing the gate inside one addon** (what Item Sniper settled on): one part owns it (the scan), every other
  part asks for a turn. A part that has waited 2 to 3 s for a turn gets the next one: the scan stands back once
  (`Flip.holdScan` in Item Sniper), unless a purchase or a match needs it. A window that needs many requests in a row
  (reading and cancelling your auctions) pauses everything else while it is open. Background readers check that
  nothing else is in flight before they send.
- A whole-house browse (`SendBrowseQuery`) and `SearchForItemKeys` both answer through `GetBrowseResults()`. Item
  Sniper treats it as one list that each answer replaces **[unverified]**, and never sends one while the other's
  pages may still arrive.
- **[game]** For about 0.3 s after `COMMODITY_PURCHASE_FAILED`, the server answers every request with
  `AUCTION_HOUSE_SHOW_ERROR` 10 (DatabaseError) and no data. Wait that long. A cancelled quote also echoes one
  DatabaseError about 0.1 s later. Map error numbers to names with `Enum.AuctionHouseError`.

### Searching

- **Item keys.** `C_AuctionHouse.MakeItemKey(itemID, itemLevel, itemSuffix)`.
  - **[game]** Forever files commodities under a key that **carries the item's level** (Wool Cloth 15, Silk
    Cloth 30). The key from the ID alone (level 0) is a different, empty key: it answers "none listed" while
    thousands are up. Take the exact key from a batch answer, or build it with the item's level.
  - For gear, the cleared key with `SendSellSearchQuery` lists every random-suffix version, as Blizzard's Sell
    tab does.
- **Batch:** `C_AuctionHouse.SearchForItemKeys(keys, sorts)` takes **up to 100 keys for one throttle slot**.
  - Read the answer at `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` (also `..._ADDED`) with `GetBrowseResults()`. Each
    row has `itemKey`, `minPrice` and `totalQuantity`: the lowest price and the total listed, nothing more.
  - This is the one real speed lever: N items checked per request instead of one.
  - **[unverified]** The first answer may carry zero quantities (another author's report); ask again.
- **Detailed search of one item** (every price row, with units):
  - First time: `SendSearchQuery(itemKey, sorts, separateOwnerItems)`.
  - After that: `RefreshCommoditySearchResults(itemID)` or `RefreshItemSearchResults(itemKey)`. `SendSearchQuery`
    on a key the client already holds may answer from cache. **`Refresh*` is the call that goes back to the
    server.**
  - `sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }`.
- **Reading commodity rows:**
  - Use `GetNumCommoditySearchResults(itemID)`, then `GetCommoditySearchResultInfo(itemID, i)`. Fields:
    `unitPrice`, `quantity`, `auctionID`, `containsOwnerItem`, `numOwnerItems`, `totalNumberOfOwners`.
  - **[game]** On Forever, `COMMODITY_SEARCH_RESULTS_UPDATED` names the item **while its rows are still empty**
    (0 rows read where 42 arrived). The rows are there at **`COMMODITY_SEARCH_RESULTS_RECEIVED`**, which carries
    no item ID: remember which item you asked for. Blizzard's own list waits for RECEIVED too.
  - **[game]** A refresh empties the client's rows when it is sent, and UPDATED fires again about 0.3 s after
    the answer.
- **[doc] What other players' rows carry** (forever branch, build 1.60.1 (71139)): `CommoditySearchResultInfo` has
  `auctionID`, `quantity`, `unitPrice`, `owners` (seller names; `"player"` is you), `totalNumberOfOwners` and
  `timeLeftSeconds`, which may be nil. Blizzard's own commodity buy and sell lists show no time left at all
  (a Seller column, yes), so it is most likely empty for other players' auctions **[unverified]**.
  `ItemSearchResultInfo` (gear) always has `timeLeft`, an `Enum.AuctionHouseTimeLeftBand` (Short, Medium, Long,
  VeryLong; `C_AuctionHouse.GetTimeLeftBandInfo(band)` gives its seconds), shown in Blizzard's gear buy list.
- **[doc] `C_AuctionHouse.ReplicateItems`** exists on Forever ("in place of an 'allItem' QueryAuctionItems"):
  every auction of the house, read with `GetNumReplicateItems` / `GetReplicateItemInfo(i)` (count, buyout, owner,
  itemID, no auction number) and `GetReplicateItemTimeLeft(i)` (a band). Its cooldown and size on Forever are not
  measured; Item Sniper does not use it.
- **Gear rows:** `GetNumItemSearchResults(itemKey)` and `GetItemSearchResultInfo(itemKey, i)`, read at
  `ITEM_SEARCH_RESULTS_UPDATED` / `..._ADDED`. After your own buyout the server re-sends that item's results
  unasked; commodities get no such push.
- **Item names from keys:** `GetItemKeyInfo(itemKey)` can be nil until `ITEM_KEY_ITEM_INFO_RECEIVED`.
- **Read results inside the event, synchronously**, and cache the decision. Then a match is known in the frame
  it arrives, and the press can act on it at once.
- **[game]** At one price, listings keep an order of their own, and **buyers are served from the top down**.
  Your auction at the lowest price is not first if others' units at that price stand above yours. An empty answer
  for an item you have up is no answer: wait or ask again, never conclude from it.

### Buying

- **Commodities** (stackables: cloth, ore, herbs) are two steps:
  1. `StartCommoditiesPurchase(itemID, qty)`, which is restricted.
  2. `COMMODITY_PRICE_UPDATED(unitPrice, totalPrice)` arrives with the quote, then
     `ConfirmCommoditiesPurchase(itemID, qty)` (not restricted) or `CancelCommoditiesPurchase()`. Also handle
     `COMMODITY_PRICE_UNAVAILABLE`.
  3. Then `COMMODITY_PURCHASE_SUCCEEDED`, `COMMODITY_PURCHASED(itemID, qty)` or `COMMODITY_PURCHASE_FAILED`.

  Details:
  - The server fills from the cheapest units first.
  - **[game]** The quote comes about 0.6 s after the start, and success about 0.85 to 1.0 s after the confirm.
  - `unitPrice` in the quote is the **average** (total / qty, rounded down), not the dearest unit. Guard with
    `totalPrice`.
  - **[game]** A purchase is **all or nothing**: if anyone buys one quoted unit before the confirm is carried
    out, the whole purchase fails. Asking for slightly fewer than are there (hold back about 10%) makes it stand.
  - **[game]** The success event does not say which item it is for, and a slow purchase can overlap the next
    one. Keep a list of open purchases.
  - A purchase is a throttled message: no search goes out while its quote is on the way.
  - Your gold may cover only part; buy what it covers.
- **Gear:** `PlaceBid(auctionID, buyoutAmount)` buys the exact listing. `AUCTION_HOUSE_PURCHASE_COMPLETED(auctionID)`
  follows.
- The game's own "won" line for a commodity has name and quantity only (`ERR_AUCTION_COMMODITY_WON_S`).

### Posting

```lua
local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
local ok, valid = pcall(C_AuctionHouse.IsSellItemValid, loc, false)
local deposit = C_AuctionHouse.CalculateCommodityDeposit(itemID, duration, qty)   -- or CalculateItemDeposit(loc, duration, 1)
local needsConfirmation = C_AuctionHouse.PostCommodity(loc, duration, qty, unitPrice)   -- restricted
-- gear: C_AuctionHouse.PostItem(loc, duration, 1, bidOrNil, buyout)
```

- `duration` is 1, 2 or 3, shortest to longest: **2, 8 and 24 hours on this client**. The game's names are
  `AUCTION_DURATION_ONE/TWO/THREE` ("2 Hours"); read the hours from them rather than hard-coding them.
- A truthy return means the house wants confirmation: the price is far under what it is listed for, and the
  popup `AUCTION_HOUSE_POST_WARNING` shows. Then `ConfirmPostCommodity` / `ConfirmPostItem`, or hide the popup
  and do not post.
- `AUCTION_HOUSE_AUCTION_CREATED(auctionID)` on success, `AUCTION_HOUSE_POST_ERROR` on failure.
- **The house's cut is 5%** of a sale at your faction's house, **15% at the neutral one** (Booty Bay, Gadgetzan,
  Everlook, one shared market) **[unverified: owner and Forever guides]**. The game does not say which house is open:
  `AUCTION_HOUSE_SHOW` has no payload and `C_AuctionHouse` no call for it **[doc]**; tell it from the zone (Item
  Sniper: `House.lua`).
- The deposit comes back only with a sale; it is lost when an auction runs out or is cancelled.
- To see posts made by the game's own UI or other addons, use `hooksecurefunc(C_AuctionHouse, "PostCommodity", fn)`.
  The same works for `PostItem`, `ConfirmPost*` and `CancelAuction`. Secure hooks taint nothing.

### Your auctions and cancelling

- `C_AuctionHouse.QueryOwnedAuctions(sorts)` (one request), then `OWNED_AUCTIONS_UPDATED`, then
  `GetNumOwnedAuctions()` and `GetOwnedAuctionInfo(i)`. Fields: `auctionID`, `itemKey`, `quantity`,
  `buyoutAmount`, `bidAmount`, `status`, `timeLeftSeconds`, `timeLeft`, `bidder`.
- **`status == Enum.AuctionStatus.Sold`** means sold, with the gold on its way. **[game]** The game keeps these
  rows for about **an hour** ("Sold ... Incoming Amount"), then mails the gold. That is how to count a sale
  before its mail is taken.
- Cancelling: `C_AuctionHouse.CanCancelAuction(id)`, then `C_AuctionHouse.CancelAuction(id)` (restricted, one
  per press). The units come back by mail.
- **[game]** The game can report an auction as cancelled that nobody cancelled: right after a post of the same
  item at the same price, presumably folding the new post into the old auction. Track which cancels were really
  asked for (hook `CancelAuction`).
- **[game]** The reverse happens too: a cancel that went through without an `AUCTION_CANCELED` carrying its number
  within 5 s (the auction was gone from the next list read). Whether the event was missing or carried another
  number is not known yet. Don't rely on the event alone: when it is late, read `QueryOwnedAuctions`, and an
  auction a cancel was asked for that the list no longer has was cancelled (sold ones stay on it, as sold).
- **[sim, not yet checked in game]** A cancel need not wait for the one before to be confirmed: the gate takes the
  next like any request (about 0.65 s apart), and one list read settles all that `AUCTION_CANCELED` missed. Item
  Sniper does it this way from 1.132.0; waiting for each confirmation made a run of cancels about twice as slow.
- To find which of many stackable auctions are undercut, one `SearchForItemKeys` for all of them gives each item's
  lowest price: lower than your cheapest auction of it means somebody else is ahead. Ties need the item's own rows.

### Auction house events worth registering

`AUCTION_HOUSE_SHOW`, `AUCTION_HOUSE_CLOSED` (drop everything in flight: no answer comes once it is closed),
`AUCTION_HOUSE_THROTTLED_SYSTEM_READY`, `AUCTION_HOUSE_NEW_RESULTS_RECEIVED`, `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`,
`COMMODITY_SEARCH_RESULTS_UPDATED` / `_ADDED` / `_RECEIVED`, `ITEM_SEARCH_RESULTS_UPDATED` / `_ADDED`,
`COMMODITY_PRICE_UPDATED`, `COMMODITY_PURCHASE_SUCCEEDED` / `_FAILED`, `COMMODITY_PURCHASED`,
`AUCTION_HOUSE_PURCHASE_COMPLETED`, `AUCTION_HOUSE_AUCTION_CREATED`, `AUCTION_HOUSE_POST_ERROR`,
`AUCTION_HOUSE_SHOW_ERROR`, `OWNED_AUCTIONS_UPDATED`.

## 6. The bank

- **[doc]** Forever's bank is the tabbed one (forever branch, `Camelot/BankFrame.lua`): `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)`
  (and `.Account` for the account bank) lists the tabs bought, each with an `ID` that is a container for
  `C_Container.GetContainerNumSlots` / `GetContainerItemID` / `GetContainerItemInfo`. Not `BANK_CONTAINER` and bank
  bags as in Classic.
- An addon sees the bank only while it is open (`BANKFRAME_OPENED` to `BANKFRAME_CLOSED`); keep a reading if you need
  it later (Item Sniper: `Bank.lua`). Never let a reading that found no slots replace a good one.

## 7. The mailbox

- `GetInboxNumItems()` gives the mail count.
- `GetInboxHeaderInfo(i)` returns
  `_, _, sender, subject, money, CODAmount, daysLeft, itemCount, wasRead, wasReturned, textCreated, canReply`.
- `GetInboxInvoiceInfo(i)` returns `invoiceType, itemName, playerName, bid, buyout, deposit, consignment, ..., count`.
  `invoiceType` is `"seller"` for your sale and `"buyer"` for something you won.
- `GetInboxItem(i, attachment)` returns `name, itemID, texture, count, ...`.
- Returned auctions have no invoice. Know them by the subject: build patterns from the globals
  `AUCTION_EXPIRED_MAIL_SUBJECT` and `AUCTION_REMOVED_MAIL_SUBJECT` (format strings with `%s`). Compare
  **without case**: the client writes "Auction Expired: Item name (#)" with capitals.
- **Count when the thing arrives, not when it is asked for.** Hook what the game's mail window and its Open All
  button call: `hooksecurefunc("TakeInboxMoney", ...)`, `"TakeInboxItem"` and `"AutoLootMailItem"`. Then count a
  sale when `PLAYER_MONEY` shows the gold, and returned items when `BAG_UPDATE_DELAYED` shows them in the bags.
  A refused take (bags full) then counts nothing, a double click counts once, and three identical mails count
  three times.
- Events: `MAIL_SHOW`, `MAIL_INBOX_UPDATE`, `MAIL_CLOSED`. The inbox is only readable while the mailbox is open,
  and a mail taken with the addon off is never seen.

## 8. Items, bags, vendors, loot

- **`C_Item.GetItemInfo(id)`** returns nil until the client has the item.
  - Returns in order: `name, link, quality, itemLevel, minLevel, type, subType, stackCount, equipLoc, texture,`
    **`sellPrice` (11th)**`, classID, subclassID,` **`bindType` (14th)**`, ...`
  - Ask for it with `C_Item.RequestLoadItemDataByID(id)`; it answers with `ITEM_DATA_LOAD_RESULT(itemID, success)`.
  - **[game]** For an item already cached, `ITEM_DATA_LOAD_RESULT` fires **inside the request call**. A handler
    that asks again (e.g. for an item with no vendor price) recurses until "C stack overflow". Throttle requests
    per item (one per few seconds).
  - `C_Item.GetItemInfoInstant(linkOrIdOrName)` needs no server data; it gives the itemID from a link.
- **[game]** Resolving thousands of names in one frame stalls the game and trips **Blizzard's per-addon
  execution limit**. Spread such work over frames (a few per `OnUpdate`), and filter or sort on what is already
  known.
- **[game] The reagent bag (bag 5).** On Forever `NUM_TOTAL_EQUIPPED_BAG_SLOTS` is `NUM_BAG_SLOTS` (4) plus
  `NUM_REAGENTBAG_SLOTS`: bag 5 is the reagent bag. Its items are in your bags, but the auction house does not take them
  from there: `C_AuctionHouse.IsSellItemValid` raises an error ("bad argument #1") for such a location instead of
  answering false. Call it (and `GetItemCommodityStatus`, `GetAvailablePostCount`) in a `pcall`, take a failed call as
  a no, and post from bags 0 to `NUM_BAG_SLOTS`.
- **Bags:** use `C_Container.GetContainerNumSlots(bag)` for bags 0 to 4, `C_Container.GetContainerItemID(bag, slot)`
  and `C_Container.GetContainerItemInfo(bag, slot)` (a table with `stackCount`, `hyperlink`, `isLocked`, ...).
  Listen for `BAG_UPDATE_DELAYED` (once after a burst), not `BAG_UPDATE`. The bank is readable only while open
  (`BANKFRAME_OPENED`, `PLAYERBANKSLOTS_CHANGED`, `BANKFRAME_CLOSED`).
- **Selling to a vendor:** with the merchant window open, `C_Container.UseContainerItem(bag, slot)` sells the slot's
  stack, as a right-click does. **[doc]** It has no `HasRestrictions` in Forever's API documentation; Item Sniper
  still starts selling from a click and sells one stack every quarter second **[unverified in game]**.
- **Vendor purchases:** `hooksecurefunc("BuyMerchantItem", function(index, qty) ... end)` together with
  `GetMerchantItemInfo(index)` and `GetMerchantItemID(index)`.
- **Loot, crafting, quest rewards:** read `CHAT_MSG_LOOT` lines with patterns built from the client's globals:
  - Loot: `LOOT_ITEM_SELF`, `LOOT_ITEM_SELF_MULTIPLE`.
  - Pushed items: `LOOT_ITEM_PUSHED_SELF`, `LOOT_ITEM_PUSHED_SELF_MULTIPLE`.
  - Crafted: `LOOT_ITEM_CREATED_SELF`, `LOOT_ITEM_CREATED_SELF_MULTIPLE`.
  - `QUEST_TURNED_IN` fires when a quest is handed in.
- Soulbound items (bind on pickup, quest items) cannot be sold: check `bindType` and `C_AuctionHouse.IsSellItemValid`.

## 9. Chat

- `DEFAULT_CHAT_FRAME:AddMessage(text, r, g, b)` writes a line. It is **not a chat message type**, so the game's
  per-tab settings cannot move it. To give the addon its own tab, let the user make the tab and pick it by name;
  **do not create or change chat windows from code**, because that taints the game's chat code.
- `ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_SYSTEM", fn)` filters system lines (return true to hide). This
  taints nothing. **[source]** On Forever 1.60.1 the old name `ChatFrame_AddMessageEventFilter` lives in
  `Blizzard_DeprecatedChatInfo`, which defines it only while the CVar `loadDeprecationFallbacks` is on (off to start
  with). Use `ChatFrameUtil.AddMessageEventFilter`, falling back to the old name. The filter is not called for a line
  whose arguments addons may not read (`canaccessvalue`).
- **[source]** Forever's UI code never prints "A buyer has been found for your auction of ..." itself
  (`ChatFrameUtil.GetAuctionHouseNotificationText` is defined but unused), so it most likely comes as
  `CHAT_MSG_SYSTEM`. A won commodity is written with `ChatFrameUtil.AddSystemMessage`, which is
  `DEFAULT_CHAT_FRAME:AddMessage`. 1.59.1 assumed these are written straight into the windows; not confirmed in game.
  Item Sniper does both (the filter, and a wrapper on each chat frame's `AddMessage`, put on again if something
  replaces it); `/snipe chat test` says which way the lines really came.
- **Game text as patterns.** The globals hold format strings: `ERR_AUCTION_SOLD_S`, `ERR_AUCTION_WON_S`,
  `ERR_AUCTION_OUTBID_S`, `ERR_AUCTION_EXPIRED_S`, `ERR_AUCTION_STARTED`, `ERR_AUCTION_REMOVED`, `LOOT_ITEM_*`.
  To turn one into a pattern:
  - Escape `( ) . + - * ? [ ] ^ $` with `%`.
  - Replace `%s` with `.+` and `%d` with `%d+`.
  - **Do not anchor** with `^`: with chat timestamps on, a line starts with the time and colour codes.
  - Keep an English copy beside the client's text in case a global is missing.
- Other addons print their own lines, e.g. TradeSkillMaster: "Your auction of %s has sold for %s!".

## 10. Secret values

The client can hand an addon **secret values**: numbers or strings it may pass on but not read, compare or
print. Guard anything that comes from the game before comparing it:

```lua
local function IsSecret(v) return issecretvalue and issecretvalue(v) end
if IsSecret(price) then --[[ skip the comparison; let the server decide ]] end
```

None were seen on auction prices on this build, but code that compares prices must not error if they appear.

## 11. UI building blocks

- **Templates:** `UIPanelButtonTemplate` (button), `UICheckButtonTemplate` (tick box), `InputBoxTemplate` (edit
  box), `UIPanelCloseButton` (the X), and `BackdropTemplate` for a frame with a backdrop. Create it with
  `CreateFrame("Frame", name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)`.
- **Escape closes a window** once its name is in `UISpecialFrames`:
  `table.insert(UISpecialFrames, "MyAddonFrame")`.
- **Tooltips:** `GameTooltip:SetOwner(self, "ANCHOR_TOP")`, `:SetText(title, 1, 1, 1, 1, true)` (true = wrap),
  `:AddLine(text, r, g, b, true)`, `:Show()`, and `GameTooltip:Hide()` in `OnLeave`.
- **Long one-line text:** `fs:SetWordWrap(false)` cuts it at the frame's edge. Put the whole text in a tooltip on
  a mouse-enabled frame over it.
- **Minimap button** (the layout LibDBIcon and every other button uses):
  - A 31x31 button, strata `MEDIUM`, level 8.
  - Background `Interface\Minimap\UI-Minimap-Background` 24x24, centred.
  - Icon 18x18, centred, with `SetTexCoord(0.05, 0.95, 0.05, 0.95)` to trim its square edge.
  - Ring `Interface\Minimap\MiniMap-TrackingBorder` 50x50, anchored `TOPLEFT` to the button's `TOPLEFT`.
  - Highlight `Interface\Minimap\UI-Minimap-ZoomButton-Highlight`.
  - Place it by an angle around the minimap and save the angle.
- **Sounds:** `pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master")`. Others: `ALARM_CLOCK_WARNING_3`,
  `LOOT_WINDOW_COIN_SOUND`. **Never use `SOUNDKIT.TELL_MESSAGE`** (the whisper "pst"): it makes the player think
  a whisper came in.
- **Flash the taskbar icon:** `(C_Client and C_Client.FlashClientIcon or FlashClientIcon)()`.
- **Money text:** amounts are in copper (1g = 10000). `GetMoneyString(copper)` gives the game's own coin text.
- **Repaint on a timer, not inside hot events.** Update windows a few times a second from `OnUpdate` or
  `C_Timer`, never from inside a search answer handler.

## 12. TradeSkillMaster prices

- Call `TSM_API.GetCustomPriceValue(source, "i:" .. itemID)`. It returns copper, or nil and a reason. Check that
  `TSM_API` exists, because TSM may not be loaded. Sources include `DBMarket`, `DBRegionSaleAvg`,
  `DBRegionSaleRate`, `DBRegionSoldPerDay`, `DBMinBuyout`, and the string can be an expression (`DBMarket*0.8`).
- **[game]** TSM rounds every value to a whole number, as it does copper. A sale rate of 0.94 comes back as 1, or
  as "no value" under 0.5. To get fractions, ask for `source .. "*1000"` and divide by 1000.

## 13. Performance

- Client-side work is negligible next to the server's throttle (well under 4% of a cycle). Evaluate each server
  answer once, cache it, and keep the client in the foreground at a high frame rate.
- Do the work for a decision **before** the press, so the press only makes the call.
- Spread big loops over frames, because of the per-addon execution limit.
- Anything that adds requests slows everything else that shares the gate (section 5). Measure before and after
  (section 15, the benchmark).

## 14. Lua 5.1 traps that bit

- No `goto`: use `if` blocks or a `repeat ... until true` with `break`.
- `ipairs` stops at the first nil: `ipairs({ nil, fallback })` never sees `fallback`. Use `for k = 1, 2`.
- In patterns `%` escapes: the format `"%%s"` is the text `%s`. Escape twice when building a pattern from a
  format string.
- `#t` on a table with holes is unreliable. Keep counts yourself.
- `select("#", ...)` counts varargs including trailing nils.
- A `local function` must be defined above its first use in the file (or forward-declared with `local f`).

## 15. Testing without the game: the fake client

Item Sniper is tested with a fake WoW client written in Lua. The addon's own files run unchanged on it, under Lua 5.1
like the game, on any machine: about 2,700 checks in 20 seconds. Game time is simulated, so ten minutes at the auction
house take a second or two. Copy it for a new addon.

| File | What it is |
|---|---|
| [`tests/wow_stub.lua`](https://github.com/usshadowop/item_sniper/blob/main/tests/wow_stub.lua) | **The fake client.** `GetTime` and `time` driven by the test; frames, events and `OnUpdate` scripts; tooltips, buttons, check boxes, edit boxes, font strings; slash commands, key bindings, sounds (it counts any use of the whisper sound); items (`W.items`), bags, a vendor, the mailbox with invoices (a test fakes the bank itself, as `bank_tests.lua` does); and a throttled auction house: batch and detailed searches, commodity quotes and purchases, `PlaceBid`, posting, your auctions, cancelling. **The hardware-event rule:** `W.press(fn)` runs `fn` as a key press, and a restricted call made outside one is logged in `W.violations`. Switches model what the traces showed: `ah.real` (the server's timing: quotes, the purchase request waiting for the gate), `ah.budget` (the request budget), `ah.pageSize` (listings handed out in parts), `ah.cancelNoEvent` (a cancel with no `AUCTION_CANCELED`), and more, each described where it is defined. |
| [`tests/run.py`](https://github.com/usshadowop/item_sniper/blob/main/tests/run.py) | **Runs the tests:** `python3 tests/run.py`. Uses `lua5.1` if it is on the PATH, else the `lupa` Python package (`pip install lupa`). It also fails when the addon changed without a higher version, or the changelog and speed table do not match it. |
| [`tests/run_tests.lua`](https://github.com/usshadowop/item_sniper/blob/main/tests/run_tests.lua) | **The runner:** loads the addon the way the game does (every file the `.toc` lists, in order, each given the addon's name and namespace), fires `ADDON_LOADED` and `PLAYER_LOGIN`, then runs one test file per feature. `check(condition, text)` prints `ok` or `FAIL`. |
| [`tests/autocancel_tests.lua`](https://github.com/usshadowop/item_sniper/blob/main/tests/autocancel_tests.lua) | **A test file to copy from** (auto cancel, 1.133.0): a whole session at the auction house (posting, the listings, ten minutes of checks, a press that cancels), then each rule on its own. [`tests/auctions_tests.lua`](https://github.com/usshadowop/item_sniper/blob/main/tests/auctions_tests.lua) is a longer one (My auctions and cancelling). |
| [`tests/bench.lua`](https://github.com/usshadowop/item_sniper/blob/main/tests/bench.lua), [`tests/bench.py`](https://github.com/usshadowop/item_sniper/blob/main/tests/bench.py) | **The benchmark:** the same sniping session on any build, with the game's server timing (five minutes warm, ten measured, a wheel tick every 50 ms, a cheap lot every 10 s): `python3 tests/bench.py <addon folder> <scenario>`. One line of figures: requests a second, how fast each lot is sniped, lots missed, CPU and memory. |
| [`tests/speed.py`](https://github.com/usshadowop/item_sniper/blob/main/tests/speed.py) | **Speed against the last release:** benches this checkout and the previous release on the same machine in every scenario, says whether this build is slower anywhere, and writes its row into [`docs/SPEED.md`](https://github.com/usshadowop/item_sniper/blob/main/docs/SPEED.md). |

A test, in short:

```lua
local W = WOWSTUB                                    -- the fake client (wow_stub.lua also returns it)
W.fire("AUCTION_HOUSE_SHOW")
W.ah.listings[2589] = { { unitPrice = 950, quantity = 300 }, { unitPrice = 1000, quantity = 20, own = true } }
W.run(10)                                            -- ten seconds of game time: timers, OnUpdate, answers
W.press(function() MyAddon_ActionPressed() end)      -- a key press: restricted calls are allowed inside it
check(#W.violations == 0, "no restricted call outside a press")
check(#W.ah.cancels == 1, "the press cancelled one auction")
```

To use it for another addon:

- Copy `wow_stub.lua` and `run.py`, and write a `run_tests.lua` that loads your `.toc` (the first 20 lines of Item
  Sniper's do it) and then your test files.
- The stub has what Item Sniper calls. A function your addon calls that it lacks shows up as "attempt to call a nil
  value": add it to the stub, as close to the game as you know it, with a comment on where that knowledge came from.
- Its item table (`W.items`) holds Item Sniper's test items; add your own.
- **The fake client is only what we believe the game does.** When the game disagrees, the game wins: fix the stub to
  match, and mark facts that only the stub has shown **[sim]** (section 5 has one).

## 16. Item Sniper's files as worked examples

| For | Read |
|---|---|
| The core: saved settings and defaults, events, the slash command, the scan and the press that buys | [`ItemSniper/ItemSniper.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/ItemSniper.lua) |
| Your auctions, who is ahead in line, cancelling (overlapping cancels, settling them by the list) | [`ItemSniper/Auctions.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/Auctions.lua) |
| Posting, and background readers sharing the gate | [`ItemSniper/AutoPost.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/AutoPost.lua), [`ItemSniper/AutoCancel.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/AutoCancel.lua) |
| What sold, from the listings shrinking between readings | [`ItemSniper/QuickSell.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/QuickSell.lua) |
| The mailbox: counting sales and returns when they arrive | [`ItemSniper/Record.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/Record.lua) |
| Chat lines, filters, a tab of the addon's own | [`ItemSniper/ChatTab.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/ChatTab.lua) |
| Which auction house you are at; the bank | [`ItemSniper/House.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/House.lua), [`ItemSniper/Bank.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/Bank.lua) |
| Selling to a vendor | [`ItemSniper/VendorSell.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/VendorSell.lua) |
| A minimap button; a menu of every window (raising, collapsing) | [`ItemSniper/Minimap.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/Minimap.lua), [`ItemSniper/Windows.lua`](https://github.com/usshadowop/item_sniper/blob/main/ItemSniper/Windows.lua) |
| A map of all of it | [`docs/CODE-OVERVIEW.md`](https://github.com/usshadowop/item_sniper/blob/main/docs/CODE-OVERVIEW.md) |

## 17. Way of working that paid off

- **Tests and a benchmark against the fake client** (section 15) before every push.
- **A trace option** that writes one line per request, answer and decision into a per-character saved table.
  Most of the **[game]** facts above came from traces the player sent back.
- **Versions.** Raise `## Version:` (MAJOR.MINOR.PATCH) on every change to the addon, add a `CHANGELOG.md` entry
  in plain words (what changed, what to watch for, what was not tested in game, whether saved settings changed),
  and start the commit subject with the version. The tests can fail when the addon changed without a higher
  version.
- **Downloads for rollback:** `git archive --format=zip -o Addon.zip HEAD Addon CHANGELOG.md`. A changelog
  entry's "Build" line links the zip of its commit
  (`https://github.com/<owner>/<repo>/archive/<hash>.zip`).
- **Working with Claude chats** (Item Sniper's [`CLAUDE.md`](https://github.com/usshadowop/item_sniper/blob/main/CLAUDE.md) is the model to copy):
  - A `CLAUDE.md` at the top of the repository with the owner's rules (the two at the top of this file, versions,
    tests, speed). Every chat reads it by itself.
  - A map of the code ([`docs/CODE-OVERVIEW.md`](https://github.com/usshadowop/item_sniper/blob/main/docs/CODE-OVERVIEW.md)), where the last chat left off
    ([`docs/HANDOFF.md`](https://github.com/usshadowop/item_sniper/blob/main/docs/HANDOFF.md)), and ideas kept for later ([`docs/LATER.md`](https://github.com/usshadowop/item_sniper/blob/main/docs/LATER.md)).
  - Several chats at once, each on its own branch: each brings its branch up to the newest `main` before it reads
    code, and fast-forwards `main` after each commit, so `main` always has every finished change.
  - These sessions may not push git tags (HTTP 403), so a changelog entry's Build line names the commit instead.
  - Speed is tracked per release: every release has a row in [`docs/SPEED.md`](https://github.com/usshadowop/item_sniper/blob/main/docs/SPEED.md) from `tests/speed.py`.
- **Install for the player:** delete the old folder, copy the new one into `Interface\AddOns`, then `/reload`.
  Saved settings live in `WTF\Account\<account>\SavedVariables\<Addon>.lua`, not in the addon folder.
- **Things only a live server can settle** (Item Sniper's open questions; worth a small in-game test before
  building on them):
  - Whether a post or a purchase consumes a scan slot.
  - Whether a message sent while the gate is closed is queued or dropped.
  - Whether several `PlaceBid` calls in one press all go through.
  - Whether a held gamepad stick counts as a continuous hardware event.
  - Whether a cancel sent before the game has confirmed the one before always goes through (Item Sniper assumes so
    from 1.132.0; **[sim]** only).
