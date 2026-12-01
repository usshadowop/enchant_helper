# WoW addon quick start (World of Warcraft: Forever)

A base file to drop into any new addon project. It collects what was learned building Item Sniper: the client,
the addon skeleton, the API rules that are not obvious, auction house and mailbox behaviour measured in the
game, and a way of working (tests, versions, releases) that held up over 60+ releases.

How sure each point is:
- **[doc]** from Blizzard's API documentation or UI source for this client.
- **[game]** measured in the game, with traces.
- **[unverified]** believed but not proven on a live server.

Everything was checked on one client build, so check a new build's UI source before relying on a detail.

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
  has been seen or loaded (see Items, section 7).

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

- `duration` is 1, 2 or 3, shortest to longest. The game's names are `AUCTION_DURATION_ONE/TWO/THREE`
  (1 = "2 Hours" here).
- A truthy return means the house wants confirmation: the price is far under what it is listed for, and the
  popup `AUCTION_HOUSE_POST_WARNING` shows. Then `ConfirmPostCommodity` / `ConfirmPostItem`, or hide the popup
  and do not post.
- `AUCTION_HOUSE_AUCTION_CREATED(auctionID)` on success, `AUCTION_HOUSE_POST_ERROR` on failure.
- **The house's cut is 5%** of a sale at your faction's house, **15% at the neutral one** (Booty Bay, Gadgetzan,
  Everlook, one shared market) **[unverified: owner and Forever guides]**. The game does not say which house is open:
  `AUCTION_HOUSE_SHOW` has no payload and `C_AuctionHouse` no call for it **[doc]**; tell it from the zone (`House.lua`). The deposit comes back only with a sale; it is lost when an auction runs out
  or is cancelled.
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

## The bank

- **[doc]** Forever's bank is the tabbed one (forever branch, `Camelot/BankFrame.lua`): `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)`
  (and `.Account` for the account bank) lists the tabs bought, each with an `ID` that is a container for
  `C_Container.GetContainerNumSlots` / `GetContainerItemID` / `GetContainerItemInfo`. Not `BANK_CONTAINER` and bank
  bags as in Classic.
- An addon sees the bank only while it is open (`BANKFRAME_OPENED` to `BANKFRAME_CLOSED`); keep a reading if you need
  it later (Item Sniper: `Bank.lua`). Never let a reading that found no slots replace a good one.

## 6. The mailbox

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

## 7. Items, bags, vendors, loot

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

## 8. Chat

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

## 9. Secret values

The client can hand an addon **secret values**: numbers or strings it may pass on but not read, compare or
print. Guard anything that comes from the game before comparing it:

```lua
local function IsSecret(v) return issecretvalue and issecretvalue(v) end
if IsSecret(price) then --[[ skip the comparison; let the server decide ]] end
```

None were seen on auction prices on this build, but code that compares prices must not error if they appear.

## 10. UI building blocks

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

## 11. TradeSkillMaster prices

- Call `TSM_API.GetCustomPriceValue(source, "i:" .. itemID)`. It returns copper, or nil and a reason. Check that
  `TSM_API` exists, because TSM may not be loaded. Sources include `DBMarket`, `DBRegionSaleAvg`,
  `DBRegionSaleRate`, `DBRegionSoldPerDay`, `DBMinBuyout`, and the string can be an expression (`DBMarket*0.8`).
- **[game]** TSM rounds every value to a whole number, as it does copper. A sale rate of 0.94 comes back as 1, or
  as "no value" under 0.5. To get fractions, ask for `source .. "*1000"` and divide by 1000.

## 12. Performance

- Client-side work is negligible next to the server's throttle (well under 4% of a cycle). Evaluate each server
  answer once, cache it, and keep the client in the foreground at a high frame rate.
- Do the work for a decision **before** the press, so the press only makes the call.
- Spread big loops over frames, because of the per-addon execution limit.
- Anything that adds requests slows everything else that shares the gate (section 5). Measure before and after
  (section 14).

## 13. Lua 5.1 traps that bit

- No `goto`: use `if` blocks or a `repeat ... until true` with `break`.
- `ipairs` stops at the first nil: `ipairs({ nil, fallback })` never sees `fallback`. Use `for k = 1, 2`.
- In patterns `%` escapes: the format `"%%s"` is the text `%s`. Escape twice when building a pattern from a
  format string.
- `#t` on a table with holes is unreliable. Keep counts yourself.
- `select("#", ...)` counts varargs including trailing nils.
- A `local function` must be defined above its first use in the file (or forward-declared with `local f`).

## 14. Way of working that paid off

- **A headless test harness.** Run the addon under plain Lua 5.1 against a stub of the client
  (`lua5.1` or Python's `lupa`).
  - The stub fakes frames, events, timers (`GetTime` driven by the test), a throttled auction house with
    quotes, the mailbox and bags.
  - It also enforces the hardware-event rule: a test marks a press, and any restricted call outside one is
    logged as a violation.
  - One test file per feature, all run by one runner. Item Sniper's `tests/wow_stub.lua` and `tests/run.py` can
    be copied as a start.
- **A benchmark** for anything speed-critical: the same simulated session run against the old build and the new
  one (`git archive <commit> Addon | tar -x -C /tmp/old`).
- **A trace option** that writes one line per request, answer and decision into a per-character saved table.
  Most of the **[game]** facts above came from traces the player sent back.
- **Versions.** Raise `## Version:` (MAJOR.MINOR.PATCH) on every change to the addon, add a `CHANGELOG.md` entry
  in plain words (what changed, what to watch for, what was not tested in game, whether saved settings changed),
  and start the commit subject with the version. The tests can fail when the addon changed without a higher
  version.
- **Downloads for rollback:** `git archive --format=zip -o Addon.zip HEAD Addon CHANGELOG.md`. A changelog
  entry's "Build" line links the zip of its commit
  (`https://github.com/<owner>/<repo>/archive/<hash>.zip`).
- **Install for the player:** delete the old folder, copy the new one into `Interface\AddOns`, then `/reload`.
  Saved settings live in `WTF\Account\<account>\SavedVariables\<Addon>.lua`, not in the addon folder.
- **Things only a live server can settle** (Item Sniper's open questions; worth a small in-game test before
  building on them):
  - Whether a post or a purchase consumes a scan slot.
  - Whether a message sent while the gate is closed is queued or dropped.
  - Whether several `PlaceBid` calls in one press all go through.
  - Whether a held gamepad stick counts as a continuous hardware event.
