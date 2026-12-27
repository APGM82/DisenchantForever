# Changelog

## Unreleased

- Soulbound items, and items that bind when picked up, are no longer compared with the auction house: the advice is only between a vendor and disenchanting.

## 1.47

- The window that `/dis export` opens now has a link to a form, for anyone who wants to send in their counts and help correct the numbers. There is also a **Share my counts** button in the options window that opens it. The addon still sends nothing by itself.

## 1.46

- Green weapons of item level 21 to 30 now show Greater Magic Essence. They showed Astral, which is worth a lot more, so the addon could tell you to disenchant weapons that were better sold.
- Blue weapons of item level 16 to 20 show the essence and dust they give in Forever instead of a shard.
- Epics from item level 56 up do not always give a Nexus Crystal. They are marked as unconfirmed and get no price or advice for now, same as blue armour below 21, blue weapons below 16 and a few odd blues such as the Scarlet Belt.
- Blues from item level 56 up have a 0.5% chance of a Nexus Crystal.
- The advice now takes the 5% auction house cut into account, both for the item and for the materials. With close prices it could send you to the auction house when a vendor paid more.
- New switch for the Arcane Salvager: the small icon in the bottom left corner of the button, the options window or `/dis salvager`. With it on, tooltips show the materials, value and advice for disenchanting next to one. It is an estimate, only greens change, and it is off by default.
- The addon now learns from your disenchants. It counts what each one gives, by weapon or armour, quality and level range, and the tooltips lean towards it bit by bit. If the built-in numbers are clearly wrong it goes by yours, and where nothing was confirmed it shows a value after 30 disenchants and advice after 100.
- `/dis export` shows those counts as text and `/dis forget` deletes them. Nothing is sent anywhere.
- Updated the list of items the game does not let you disenchant.
- There is a new file, so restart the game after updating; a /reload is not enough.

## 1.45

- New **Gamepad mode (macro)** option, for playing on a gamepad or for anyone who would rather press a key than click the button. With it on, the addon keeps a macro called "Dis. Forever" aimed at the next item, rewriting it whenever your bags change. Put the macro on an action bar or bind it to a gamepad button. It works whether the button is shown or hidden. Also with `/dis gamepad`.
- **Create macro**, next to the option (or `/dis macro`), makes that macro if it is missing and puts it on your cursor, ready to drop on an action bar. Turning the option on makes it too.
- The macro is a general one, shared by all your characters: on a character without gamepad mode it does nothing, so it never points at a bag slot left over from another character. It waits for the end of combat, and for you to close the macro window, before it changes.
- Hiding the button now also clears the order it carried. It used to stay aimed at the last bag slot, so anything that pressed the hidden button would have hit whatever had moved into that slot since.
- `/dis status` says whether gamepad mode is on and shows what the macro holds.

## 1.44

- The button also offers the few items meant to be disenchanted for a reward of their own, such as the wax effigies for the enchanting quest at the Tower of Azora. It used to skip them. Their tooltip says they give their own items instead of listing the usual materials.
- The button remembers being hidden, per character: hiding it with /dis or the options window now lasts through a /reload or a relog.
- On characters without Enchanting the button starts hidden, and turns up by itself when the character learns it. Hiding or showing it yourself always wins.
- Showing, hiding or moving the button during combat no longer fails with "Interface action failed because of an AddOn": it happens as soon as combat ends.
- The button's tooltip pointed to /dis for the options, but /dis hides the button. It now says /dis options.

## 1.43

- Item tooltips show what disenchanting gives: each material with its chance and how many. The button's tooltip now names the item it is aimed at and shows the same.
- With Auctionator installed, each material shows its auction price, and the tooltip adds up the average value of disenchanting and says whether it beats selling to a vendor or at the auction house.
- New option to show or hide the materials, also with /dis tooltip.
- The button skips items the game will not let you disenchant, such as enchanter-made wands. It used to get stuck on them until you banned them.

## 1.42

- New look shared with the other Forever addons: the options window is dark glass with bronze lines, buttons have relief and a gold edge under the mouse, and ticks are gold.
- The disenchant button has a bronze frame and glows gold under the mouse.
- Arrows next to the ban list to scroll it up and down. The mouse wheel still works.

## 1.41

- Fixed the ban list spilling out of its box when it held more than a few items.
  It now shows five at a time; scroll with the mouse wheel to see the rest.

## 1.40 — First release

A button that always points at the next disenchantable item in your bags.

**One click per item.** The game does not let addons disenchant on their own, so
what this removes is the searching and the cursor aiming, never the click.

### What it does

- Auto-targets the next eligible item: weapons and armour of uncommon quality or better
- Counter showing how many candidates are left
- Ban list — skip an item type for good, remembered per character
- Quality filters: blues optional, epics excluded by default so a one-click
  button can never eat something valuable by accident
- Options window with checkboxes, a live count and an editable ban list
- Movable, lockable button
- `/dis status` prints a diagnosis when something misbehaves

### Languages

Translated into all ten WoW client languages: English, Spanish, German, French,
Italian, Portuguese, Russian, Korean, and Simplified and Traditional Chinese.
Anything else falls back to English. Commands are English on every client — only
the explanations are translated, so a guide or a forum answer works whatever
language you play in.

### Compatibility

Built and tested for WoW Forever 1.60.1 (`Interface: 16001`).
