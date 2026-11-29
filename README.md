# Bagkeeper

A bag addon for **WoW Forever**. It displays items by category in a compact window styled like FlareUI. Items stay in their original bag slots.

## Features
- **Categories:** Quest, Equipment, Consumables, Trade Goods, Recipes, Bags, Ammo, Keys, Miscellaneous and Junk. Turn one off and its items go to Miscellaneous.
- **A fixed-size window:** looting, selling and moving items never resize it, and there's no scrolling.
- **Themes:** FlareUI, Forever, Modern and Blizzard.
- **Layout settings:** icon size, slot and category spacing, name size, each category on its own row, and boxes, lines or plain.
- **Columns:** drag the window's corner, or use the slider in settings.
- **Bank window:**
  - live at the banker, including bank bag slots and buying new ones;
  - a saved copy you can browse anywhere.
- **New-item glow:** new items glow until you close the window, including moves between bank and bags.
- **Inventory tools:** right-click the gear in either window, or choose **Inventory tools** in Settings. Save searches, create categories from them, manage layout profiles, switch to a single item group or show equipped bags.
- **Category headers:** click a name to fold or expand the group. Drop an item on a header to assign that item type. Under **Custom categories**, edit rule priority or clear individual assignments.
- **Item details:** item levels, rarity-colored borders, optional bound and equipment-set markers, upgrade arrows from Pawn or Simple Item Level, dimmed junk and matching-stack highlights while holding Alt.
- **Account inventory:** browse and search saved bags and banks by character and location. With Syndicator enabled, the browser also reads the equipment, mail, auctions and guild bank tabs it has recorded. Hover over a result for its tooltip or shift-click to link it.
- **Transfers:** at a banker, merchant, mailbox (Send Mail tab) or trade window, the inventory tools menu offers actions for a category or the current search results. Mail and trade actions fill the offer slots. Review the offer in the game's own window.
- **Wallet:** click the money display to open the tools menu. **Gold and currencies** lists recorded balances and available currencies. Hover the money display to see currencies tracked in the backpack.

## Install
Put the `Bagkeeper` folder in `World of Warcraft\_forever_\Interface\AddOns\`, so the path is `AddOns\Bagkeeper\Bagkeeper.toc`. For Bagkeeper's compact windows on the normal bag key, enable Bagkeeper and disable Baganator. Syndicator is optional.

If both bag addons are enabled, Baganator owns the normal bag key and live bank. Open the compact backpack with `/bk`, its own key binding, or the **Bagkeeper** button in Baganator. Right-click the compact window's gear and choose **Open Baganator** to use its full interface, including guild bank controls, category sections and third-party plugins.

## Use
- `/bagkeeper` or `/bk` opens the compact bags. The game’s Key Bindings panel also has entries for the bags, bank, search and account browser.
- `/bagkeeper config` (or the gear icon) opens the settings.
- `/bagkeeper bank` shows your saved bank anywhere.
- `/bk search <query>` highlights matches in your bags. `/bk find [query]` opens the account browser. For example, `/bk search type:herb & count>=5` selects herb stacks of five or more.
- Search by item or category name, `id:2447`, `quality:rare`, `bag:0`, `bound`, `new`, `empty`, `ilvl>=40` or `count<5`. Combine terms with `&` (and), `|` (or) and `!` (exclude). Syndicator contributes additional item keywords when loaded.
- Save, apply or share Bagkeeper settings under **Inventory tools → Profiles**. Account inventories and new-item history are separate from layout profiles.

FlareUI is optional. Without it, the FlareUI theme uses plain borders.

## License
MIT: see [LICENSE](LICENSE). Bug reports and pull requests are welcome.
