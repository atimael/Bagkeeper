# Bagkeeper

## 0.2.10

- Trade Goods now sort by material from low tier to high in bags and the character bank. Linen, Wool, Silk, Mageweave and Runecloth stay together, followed by higher-tier cloth, bolts and thread. Leather, hides, ore, bars and enchanting supplies each follow their own progression.
- Raw fish stay together, including fish used to make oils. Meat and eggs have separate groups. Cooked fish stays with food.
- Recipes, bags and miscellaneous items now sort from low to high level within each type.
- New items keep their glow across UI reloads and while their category is collapsed. The glow clears when you close a window that showed the item.

## 0.2.9

- Click **Sort** at the top of your bags or character bank to combine partial stacks, fill specialty bags and arrange items by category. Sorting includes hidden and collapsed categories. It keeps bags and bank separate and leaves the keyring alone. Click **Stop** to interrupt it.
- Consumables now appear in the same order in bags and bank. Food that restores health comes first, followed by mana drinks, healing potions, mana potions, other potions and everything else. Trade goods, recipes, bags and miscellaneous items are grouped by type.
- The Ammo heading now distinguishes the total number of stacks from the number of occupied quiver or pouch slots when you carry ammo in other bags.
- Labelled Waylaid Crates now appear under Trade Goods, including in saved bank views.

## 0.2.8

- Fixed: in the Blizzard theme, the frame's title band covered the title and the close button of the bag, bank and settings windows. Both now show.

## 0.2.7

- New items have a new highlight. A soft light glows inside the slot in the item's quality color, a glint crosses the icon, and a spark twinkles on the top right corner. The icon flashes once when the highlight comes on. The pink outline is gone.
- The highlight no longer covers the slot rim, so you can read the rarity of a new item. Poor and common items glow white. With **Rarity-colored rims** off, every new item glows white.

## 0.2.6

- Each theme now has its own category frames and buttons. FlareUI draws both with the FlareUI Thin edge. Forever puts a title plate above each category and uses the game's red buttons. Modern keeps its flat cards and gets bronze buttons. Blizzard uses the game's inset frame and its red panel buttons. The frames apply to the Cards category look. Lines and Plain are unchanged.
- Without FlareUI installed, the FlareUI theme keeps the flat cards and uses the bronze buttons.
- Buttons now show when they are pressed or disabled.
- Toolbar shortcuts follow the theme. In the Forever theme they now sit above the window frame, which used to cover their lower part.

## 0.2.5

- Fixed: clicks and drags on items in the bag window often did nothing, so items could not be attached to mail or moved within the bags. Since 0.2.4, item data the game loaded made the window redraw itself several times a second, and each redraw cancelled the click in progress. The window now redraws only when an item it shows needs the new data, and a redraw no longer interrupts a click or drag.

## 0.2.4

- New loot now glows the first time you open your bags. Previously, a slow item load or free-slot count could leave an older layout visible, so the glow first appeared on the next open. Opening the window now shows the current contents immediately. Items that are still loading appear with their glow once their data arrives.
- Categories no longer split between rows. If a category does not fit beside the previous one, it starts the next row. Only a category wider than the window wraps, and it stays in one box.

## 0.2.3

- New-item highlights no longer miss items whose data arrives a moment after the bag update. Bagkeeper requests the missing data and redraws when it arrives.
- The Hearthstone category, with the hearthstone and the Cozy Sleeping Bag, and the Keys category always come first. Ammo always comes last, just above the empty slots.
- The Ammo name shows how full your quiver or ammo pouch is, such as `Ammo 14/14`. **Collapse ammo** (Display tab, or click the name) shows one tile per kind of ammo with its total count.
- **Hide keys** (Display tab, formerly "Hide keyring slots") hides every key in the bag window, wherever it is.
- Items within each category sort by quality, then item level.
- A category is as wide as its items. A name that does not fit is shortened, and the header tooltip shows the full name.
- The guild bank's Bagkeeper button no longer covers the search box.

## 0.2.2

- New-item highlights use a pink outline inside the slot. Search matches use a separate inner outline. Reacquired stacks and loot received just before closing the window can now highlight on the next open.
- Bag and bank windows fit the visible rows after inventory changes. Saved heights from earlier versions no longer leave a gap above the footer.

## 0.2.1

- At a banker, use **Deposit reagents** in the bank footer or the backpack's inventory tools to move crafting reagents into your character bank.
- Added settings tabs with direct controls for display, item icons, auto-open, categories, search, profiles, the account browser, wallet and transfers.
- Each empty-slot family now starts on a separate row in the backpack and bank, including saved bank views.
- Added collapsible sections, category ordering and colors, subcategories, visual stack grouping, timed recent items and independent bank layout.
- Added guild bank tabs, cached guild inventory, guild transfers, logs and money controls. Added equipment, mail and owned auction tracking without Syndicator.
- Added grouped search expressions, a rule builder, Baganator category import/export, configurable icon markers and toolbar shortcuts.

## 0.2.0

- The Bank button can show the current character's recorded Syndicator tabs before Bagkeeper's first successful bank visit. A banker visit now retries the snapshot if character or slot data arrives late.
- Added saved searches, property filters, custom category rules, manual item assignments and collapsible category headers.
- Added an account inventory browser, holdings in tooltips, a wallet and access to recorded Syndicator locations.
- Added category and search-result transfers at the bank, mailbox, merchant and trade window.
- Added equipped bag slots, a single-group view, optional item markers and highlights, layout profiles with sharing and keyboard shortcuts.
- When both addons are enabled, the Bagkeeper button opens the compact backpack from Baganator. Its normal bag and bank controls remain available.
- A category that starts at the left edge and runs over several rows now stays in one box, with no gap or repeated name between its rows.
- Junk items show the gold coin in the corner, as in the default bags, and always, not only at a merchant.

## 0.1.3

- Fixed: new items never glowed and the saved bank was never stored, because WoW Forever reports an empty realm name. Both work again.
- Search: matching items now glow white and pulse, all in step, so they're easy to spot.
- Empty slots are split by bag type: a quiver's or ammo pouch's free slots show as "Empty · Ammo", the crafting bag's as "Empty · Reagents", and so on, since only that kind of item fits there.
- The free count in the footer now counts only regular bags, so it reads 0 when the game says your inventory is full.

## 0.1.2

- Empty slots now always start on their own row, below all item categories.
- "Space between categories" now also adds the same space vertically between rows.
