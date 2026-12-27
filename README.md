# Disenchant Forever

**A button that always points at the next disenchantable item in your bags.**

Levelling a crafting profession means making hundreds of items you immediately
want gone. The stock way to disenchant is: open the spellbook or click the
spell, then find the item, then click it. Every single time.

Disenchant Forever collapses that into one click. The button shows the next
item it will destroy, and re-aims itself the moment the previous one is gone.

## One click per item — and why it cannot be fewer

The game deliberately stops addons from disenchanting on their own: only a real
click from you can cast a spell on an item. No addon can get around this, and
any that claims otherwise is lying to you.

What *can* be removed is the hunting and the aiming, and that is exactly what
this does. The button carries a ready-made `/cast Disenchant` + `/use <bag>
<slot>` pointed at the next candidate, and rebuilds it after every change to
your bags.

## Features

- **Auto-aim.** Always targeted at the next disenchantable item: weapons and
  armour of uncommon quality or better, plus the few other items that are meant
  to be disenchanted for a reward of their own, such as the wax effigies of the
  enchanting quest at the Tower of Azora. Whites and greys are skipped, because
  they cannot be disenchanted at all, and so are the few items the game will
  not let you disenchant, such as enchanter-made wands.
- **Counter.** Shows how many candidates are left, so you know when you are done.
- **Ban list.** The red X banishes an item, and it never comes up again —
  neither that one nor any others of the same kind. Remembered between
  sessions, stored per character.
- **Quality filters.** Blues can be toggled off. **Epics are excluded by
  default**, so a one-click button can never eat something valuable by
  accident; turn them on deliberately if you want them.
- **What it turns into.** Hover over any weapon or armour and the tooltip
  lists what disenchanting it gives: each material, its chance and how many.
  The button's own tooltip names the item it is aimed at and shows the same.
  Items with a reward of their own say so instead, since only the server knows
  what they give. One switch in the options window (or `/dis tooltip`) turns
  the materials off everywhere.
- **Sell or disenchant?** With [Auctionator](https://www.curseforge.com/wow/addons/auctionator)
  installed, each material shows its auction price, the tooltip adds up the
  average value of disenchanting, and it tells you whether that beats selling
  the item to a vendor or at the auction house, once the 5% auction house cut
  is taken off. Soulbound items are only compared with the vendor.
  Without Auctionator you still
  see the materials, just without prices. On WoW Forever, Auctionator itself
  only prices disenchanting for much later expansions, so it shows nothing
  here.
- **Arcane Salvager.** Click the small icon in the bottom left corner and the
  tooltips count the Arcane Salvager: the materials, the average value and the advice
  all change to what you would get next to one. Handy to decide whether an
  item is worth saving for it. It only touches greens, and it is off until you
  turn it on.
- **Learns as you go.** Every disenchant you make is counted, and the numbers
  in the tooltips slowly lean towards what you really get. See
  [below](#learning-from-your-disenchants).
- **Movable and lockable.** Right-click drag to move, so the left click stays
  free for the thing you actually came for.
- **Only where it makes sense.** On characters without Enchanting the button
  starts hidden, and it turns up by itself the moment one learns it. Hide or
  show it yourself and that choice is remembered for that character.
- **Gamepad and macros.** One option keeps a macro aimed at the next item,
  for an action bar or a gamepad button, with the button shown or hidden.
  See below.
- **Combat-safe.** The game forbids changing, showing, hiding or moving a secure
  button mid-fight, so whatever you ask for then is applied the moment you
  leave combat.
- **A diagnosis command**, for when something misbehaves and you would rather
  see facts than guess.

## Options window

Everything can be driven from a window: checkboxes for the button, gamepad
mode, the quality filters, the disenchanting materials and the Arcane Salvager, a live count of what is left,
and the ban list with a cross on each row so you can let a single item back in.
Open it with the small gear on the button, or with `/dis options`.

The window is built from plain frames and textures rather than Blizzard's
widget templates, so a template that happens not to exist on a given client
cannot stop the addon from loading.

## Gamepad and macros

The addon can keep a macro aimed at the next item, so you can disenchant from
an action bar or a gamepad button, with the button shown or hidden.

1. Tick **Gamepad mode (macro)** in the options window, or type
   `/dis gamepad`. That makes a general macro called *Dis. Forever*.
2. Press **Create macro** next to it, or type `/dis macro`, to get the macro
   on your cursor. Drop it on an action bar and bind it to a gamepad button
   like any other.
3. Hide the button if you like, with `/dis`. The macro keeps working.

From then on the addon rewrites the macro whenever your bags change, with
the same `/cast Disenchant` + `/use <bag> <slot>` the button carries. With
nothing left to disenchant it does nothing. The game does not let addons edit
macros in combat, so it catches up as soon as combat ends; it also waits for
you to close the macro window, so it never writes over what you are typing.

The macro is shared by all your characters. On one without gamepad mode it
does nothing, so it never points at a bag slot left over from another
character.

It is still one press per item: the game wants a key press or a click for
every single disenchant, gamepad or not.

## Commands

Responds to `/dis`, `/disenchant` and `/di`.

**The commands are English on every client.** Only the explanations are
translated, never the word you type — so a guide, a forum answer or a
screenshot from another player works whatever language you play in.

| Command | What it does |
| --- | --- |
| `/dis` | Show or hide the button, remembered per character |
| `/dis options` | Open the options window |
| `/dis ban` | Ban the item shown — same as the red X |
| `/dis list` | See what is banned |
| `/dis clear` | Empty the ban list |
| `/dis blues` | Include or exclude blue items |
| `/dis epics` | Include or exclude epics (off by default) |
| `/dis tooltip` | Show or hide the disenchanting materials |
| `/dis salvager` | Count the Arcane Salvager, or stop counting it |
| `/dis export` | Copy what the addon has learned |
| `/dis forget` | Delete what the addon has learned |
| `/dis lock` / `/dis reset` | Fix the button in place, or put it back |
| `/dis gamepad` | Gamepad mode: a macro that follows the next item |
| `/dis macro` | Make that macro if missing and put it on your cursor |
| `/dis status` | Report what the addon can see, for diagnosis |

## Languages

Translated into **all ten WoW client languages**: English, Spanish, German,
French, Italian, Portuguese, Russian, Korean, and Simplified and Traditional
Chinese. That covers the interface, the tooltips, the options window and the
chat messages, as well as the description shown in the AddOns list.

A client in a language that is not on the list falls back to English rather
than showing something half-translated.

Translations live in their own file, one block per language, so adding one is
text only — no code to touch.

The output of `/dis status` deliberately stays in English: it exists to be
pasted into a bug report, and it is more use to whoever reads it that way.

The internals never depend on language at all. Items are identified by class
and item ID, and the spell by its ID — never by name — so the addon works the
same on any client, translated or not.

## Compatibility

Built and tested for **World of Warcraft: Forever**, build 1.60.1
(`Interface: 16001`).

Note that Forever runs Classic content on a modern interface codebase, so
several APIs live where retail keeps them rather than where Classic did. This
addon resolves each one wherever it exists instead of assuming, and says so
plainly if something is missing rather than failing silently.

## Where the disenchanting numbers come from

The game client knows which bracket an item falls into (by item level,
quality and weapon or armour) but not what each bracket gives: that lives on
the server. The brackets come straight from the WoW Forever client. The
materials, chances and amounts come from
[vmangos](https://github.com/vmangos/core), which reproduces Classic 1.12, and
were checked against [cmangos](https://github.com/cmangos/classic-db). The two
disagree in only two small places.

They were also checked against the disenchants recorded on Wowhead for WoW
Forever, and where Forever does something else the addon follows Forever:
green weapons of item level 21 to 30 give Greater Magic Essence and never
Astral, and low blue weapons give essence and dust instead of a shard.

Some things are still not clear enough to put a price on: blue armour below
item level 21, blue weapons below 16, epics from 56 up, and a few dozen odd
blues that behave like greens. The tooltip marks those as unconfirmed and
gives no advice on them.

The Arcane Salvager is an estimate, since the game never says how much it
adds. Going by what players have recorded, each stack of dust or essence from
a green can come one bigger, which is half a unit more on average. Shards
stay the same.

Items the client marks as impossible to disenchant (PvP rank rewards and
enchanter-made wands, for example) show nothing, and the button skips them.
The game does not expose that mark to addons, so the list ships with the addon
and is regenerated from the client data after each patch with
`herramientas/actualizar_datos.py`.

## Learning from your disenchants

The addon counts what each disenchant gives, for all your characters
together. It keeps the kind of item (weapon or armour), its quality and its
level range, and whether you were near an Arcane Salvager. It does not keep
which item it was.

Where the built-in numbers are well known, yours only nudge them, so a lucky
evening will not fool the tooltip. If your results clearly cannot come from
those numbers, the addon drops them and goes by yours. Where nothing is
confirmed yet, you get a value after 30 disenchants and advice after 100.

When it cannot tell for sure what gave what (two items gone at once, a fight,
the salvager buff running out halfway) it leaves that one out.

The addon sends nothing anywhere: it all stays on your computer.

Some items still show as unconfirmed. If you disenchant a lot and want to
help, type `/dis export` (or press **Share my counts** in the options window), copy
the text and paste it in
[this form](https://forms.gle/FH7qB6KA5ituWatt8). It only has counts and a random
code, no names or realms. Epics from item level 56 up and blues below 21 help
the most.

## Installation

1. Extract the `DisenchantForever` folder into
   `World of Warcraft\_forever_\Interface\AddOns\`
2. Restart the game completely — a reload is not enough for a new addon.
3. Make sure it is ticked in the AddOns list on the character screen.

## Notes

- You need the Enchanting profession. Obviously. Characters without it start
  with the button hidden, though item tooltips still show what things
  disenchant into; `/dis` brings the button out anyway.
- If a confirmation box appears when destroying an item, you have to accept it
  yourself. That one is not something an addon is allowed to touch either.

## License

MIT — see [LICENSE](LICENSE).
