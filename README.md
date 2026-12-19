# Bagkeeper

A bag addon for **WoW Forever**. It displays items by category in a compact window styled like FlareUI. Opening a window leaves every item in its original slot.

## Features
- **Sort** at the top of either window moves items in that storage only. It combines compatible stacks up to the item limit, fills available specialty slots such as ammo pouches, then arranges items by category within each bag type. It includes hidden and collapsed categories and leaves the keyring alone. Sorting the bank requires a visit to a banker. Click **Stop** to interrupt sorting. Closing the window or entering combat also stops further moves.
- **Trade Goods** stay together by material in bags and bank, from low tier to high. Cloth runs from Linen through Wool, Silk, Mageweave and Runecloth before bolts and thread. Raw fish, including fish used for oils, stay together. Meat, eggs, leather, hides, ore, bars and enchanting supplies each have their own order. Recipes, bags and miscellaneous items also run from low to high level within each type.
- **Consumables** appear in the same order in both windows. Health food comes first, followed by mana drinks, healing potions, mana potions, other potions and everything else. Within each group, higher quality comes first, then higher item level. Cooked fish stays with food.
- **Categories:** Hearthstone, Keys, Quest, Equipment, Consumables, Trade Goods, Recipes, Bags, Miscellaneous, Junk and Ammo. The hearthstone (with the Cozy Sleeping Bag) and keys always come first and ammo always comes last, just above the empty slots. A category is as wide as its items: a name that does not fit is cut short, and its header's tooltip shows it in full. A category is never split between rows: one that does not fit beside the previous one starts the next row. Turn a category off and its items go to Miscellaneous. Each empty-slot family starts on its own row.
- **Ammo** shows how full your quiver or ammo pouch is. If you also carry ammo in regular bags, `Ammo 11 · Pouch 1/16` means 11 stacks in total, one of them in the pouch. Hover over the heading to see how many stacks are in other bags. **Collapse ammo** (Display tab, or click the name) shows one tile per kind of ammo with its total count.
- **Hide keys** (Display tab) removes keys from the bag window.
- **Window size:** the width follows your column setting. The footer sits beneath the last visible row.
- **Themes:** FlareUI, Forever, Modern and Blizzard. Each theme has its own window frame, category frames and buttons.
- **Layout settings:** icon size, slot and category spacing, name size, each category on its own row, and boxes, lines or plain.
- **Columns:** drag the window's corner, or use the slider in settings.
- **Bank window:**
  - live at the banker, including bank bag slots and buying new ones;
  - a saved copy you can browse anywhere.
- **New-item glow** lights up new items in their quality color, including items moved between bags and bank. The glow lasts until you close a window that showed the item. Reloading the UI with that window open keeps the glow, as does leaving the item's category collapsed.
- **Settings tabs:** click the gear to open General, Display, Item icons, Auto-open, Categories, Search, Profiles, Account, Wallet or Transfers. Right-click the gear for actions at your current location.
- **Categories:** add search rules, assign items, arrange categories into collapsible sections, move or color labels, split categories by type, quality, equipment slot or expansion, and hide a category in bags or bank. Import or export Baganator category codes from the Categories tab.
- **Display:** configure the bag and bank layouts, visually group identical stacks, show recent items, select toolbar shortcuts, and choose interactions that open the backpack.
- **Item details:** item levels, rarity-colored borders, optional bound and equipment-set markers, upgrade arrows from Pawn or Simple Item Level, dimmed junk and matching-stack highlights while holding Alt.
- **Account inventory:** browse and search saved bags and banks by character and location. Bagkeeper also records equipment, loaded mail attachments, owned auctions and accessible guild tabs. Syndicator can supply existing records. Hover over a result for its tooltip or shift-click to link it.
- **Transfers:** at a banker, merchant, mailbox (Send Mail tab), trade window or guild bank, use the Transfers tab or right-click the gear to act on displayed items, a category or search matches. Use **Deposit reagents** in the live character bank to deposit crafting reagents. Mail and trade actions fill the offer slots. Review the offer in the game's own window.
- **Wallet:** click the money display to open the Wallet tab with recorded balances and currencies. Hover the money display to see currencies tracked in the backpack.

## Install
Put the `Bagkeeper` folder in `World of Warcraft\_forever_\Interface\AddOns\`, so the path is `AddOns\Bagkeeper\Bagkeeper.toc`. For Bagkeeper's compact windows on the normal bag key, enable Bagkeeper and disable Baganator. Syndicator is optional.

If both bag addons are enabled, Baganator owns the normal bag key and live bank. Open the compact backpack with `/bk`, its own key binding, or the **Bagkeeper** button in Baganator. The Account tab includes **Open Baganator**.

## Use
- `/bagkeeper` or `/bk` opens the compact bags. The game’s Key Bindings panel also has entries for the bags, bank, search and account browser.
- `/bagkeeper config` (or the gear icon) opens the settings.
- `/bagkeeper bank` shows your saved bank anywhere. `/bk guild` opens the guild bank and `/bk wallet` opens balances. `/bk tools` opens the Display tab.
- `/bk search <query>` highlights matches in your bags. `/bk find [query]` opens the account browser. For example, `/bk search type:herb & count>=5` selects herb stacks of five or more.
- Search by item or category name, `id:2447`, `quality:rare`, `bag:0`, `bound`, `new`, `empty`, `ilvl>=40` or `count<5`. Combine terms with `&` (and), `|` (or) and `!` (exclude). Syndicator contributes additional item keywords when loaded.
- Save, apply or share Bagkeeper settings on the **Profiles** tab. Account inventories and new-item history are separate from layout profiles.

FlareUI is optional. Without it, the FlareUI theme uses plain borders.

## License
MIT: see [LICENSE](LICENSE). Bug reports and pull requests are welcome.
