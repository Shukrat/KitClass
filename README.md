# Kit Class

The parts the class kits share, for WoW Forever. [Kit Core](https://github.com/Shukrat/KitCore) is in every kit, First Aid, Camping and Fishing included. Kit Class holds what only a class kit needs, so the other kits don't carry it and don't move to a new version when it changes.

Used by: Warlock Kit, Druid Kit and Mage Kit. Shaman and Paladin Kit to follow.

## What's in it

- **Range dot** (`Range.lua`, from v1): a dot on the top right of a kit's buttons while you have a target, white in range and red out of range, so it reads without colour. A button you can't afford darkens instead of Kit Core's red, so red only ever means range. Started in Warlock Kit, copied into Druid Kit.
- **Profiles** (`Profiles.lua`, from v3): named sets of some of a kit's settings, one picked for each of your specs (dual spec), with a window of their own to make and set them up in. Everything is a profile: the first time a character loads it, what it had becomes "<Name>'s setup", used by both its specs. Profiles, and which character's spec uses which, are shared by all your characters. The window lists the profiles (built-in ones first, numbered with the specs that use them) and shows the one picked in the kit's own cards; changes wait in a draft for Save (Cancel drops them), so any profile can be set up without touching the kit, and saving the one in use puts it on the kit (out of combat). New, Copy, Rename, Delete (asking which profile its users move to) and Reset (built-in ones). Also a Profiles page for the kit's settings window and a line for its right-click menu. Started in Warlock Kit (1.20.0).
- **Cooldown bar** (`Cooldowns.lua`, from v4): a row of icons for your longer cooldowns, each with a swipe and its time left, in the kit's gold ring. Which ones show, and their order, are set in the kit's settings (a list to tick, and a preview to drag the icons in); placed on Kit Core's grid like the other pieces (Move everything too). In a fight Forever hides your cooldowns from addons, so the bar keeps its own record from your casts, put right from the game's times out of combat. The kit's own buttons use the same record for their swipes, so they show in a fight too. A spell that finishes others' cooldowns (Cold Snap) clears theirs as you cast it. Started in Warlock Kit; Mage Kit is the first kit on the shared one.

## What's moving in next

Warlock Kit and Druid Kit each have their own copies of these, already drifting apart:

- Target bar (`TargetBar.lua`)
- DoT bars, with DoesItDie (`Dots.lua`)
- Proc timers (`Procs.lua`)
- The general part of the cast bar tick marks (`CastTicks.lua`; Wrack's checks stay in Warlock Kit)
- "Your pick" spell slots (drag a spell from your spellbook onto a slot) and Hide spells you haven't learned
- Later: raid assignments (Warlock Kit's curses, Paladin Kit's blessings, Shaman Kit's totems)

What every kit can use, class or not, goes in Kit Core instead: as of Kit Core v37, close by itself, mute reminders in inns/cities, show the line, and `U.Quiet()`.

## How a kit uses it

Each class kit's `.pkgmeta` pulls this repository into `Libs/KitClass` when a release is built, pinned to a tag, next to Kit Core and Kit Dock:

```yaml
externals:
  Libs/KitClass:
    url: https://github.com/Shukrat/KitClass
    tag: v2
```

The kit's `.toc` loads `Libs\KitClass\KitClass.xml` straight after `Libs\KitCore\KitCore.lua`. The `.xml` loads `KitClass.lua` and then each part. The kit gets Kit Class as `ns.Class` (also `_G.KitClass`).

The cooldown bar: the kit hands over its list, and gets back its bar to call:

```lua
ns.Cooldowns = ns.Class.Cooldowns.Attach(ns.kit, {
    list = {
        { key = "coldSnap", name = "Cold Snap", ids = { 12472 }, len = 600, on = true,
          resets = { "iceBlock", "frostNova" } }, -- ids: every rank, best first; len: classic's length until the game's is read
        { key = "manaGem", name = "Mana gem", label = "Mana gem", items = ns.CONJURE.gem.ranks, -- { item, spell }, lowest first
          uses = { 10058, 10057, 10052, 5405 }, len = 120, on = true },
        -- ...
    },
    tip = L["A row of icons for your longer cooldowns (...)"], -- the Show the cooldown bar tooltip
    slash = "/mk", -- the kit's slash command, for its chat lines
})
-- then: ns.Cooldowns.Apply(kit) as the kit refreshes, ns.Cooldowns.Settings(kit, S) under Timers,
-- ns.Cooldowns.Slash(kit, rest) for "cooldowns", and on the kit's buttons
-- ns.Cooldowns.PaintSpell(btn.cooldown, id) / PaintItem(btn.cooldown, id) (a drawer choice:
-- cooldown = function() return ns.Cooldowns.SpellTimes(id) end).
```

It saves into `kit.db.cd*` and `kit.cdb.cd*`, the same keys Warlock Kit's own copy uses, so Warlock Kit can move onto it and keep everyone's settings. The top of `Cooldowns.lua` has the rest.

Profiles work the same way:

```lua
ns.Class.Profiles.Attach(ns.kit, {
    keys = { "db.tbRows", "char.pinned", "char.picks.c1", ... }, -- what a profile holds ("db." the kit's, "char." the character's)
    presets = { { key = "fireDestro", name = "Fire Destruction", vals = { ... } } }, -- built-in ones
    tip = L["A profile holds ..."], title = L["Warlock Kit profiles"], icon = "Interface\\Icons\\...",
    sections = function(kit) return { { title, hint, make = function(parent, w, api) ... end } } end, -- the window's cards
    Changed = function(kit) ... end, -- after the settings in use changed
})
-- then: ns.Class.Profiles.Settings(kit, S) for the settings page,
-- ns.Class.Profiles.Menu(kit, root) in the right-click menu, and
-- ns.Class.Profiles.Toggle(kit) for a slash command.
```

A section's `make` builds its card's frame with a `Paint()` that reads the profile through `api.Get(path)` and changes it with `api.Set(path, v)` / `api.SetMany({ { path, v }, ... })`, into the draft. The top of `Profiles.lua` has the rest.

Each part works on the kit objects Kit Core makes, not on the kit's own `ns`, so one copy serves any kit. The kit attaches itself after `KitCore.NewKit` and hands over what's its own:

```lua
ns.kit = Core.NewKit({ ... })
ns.Class.Range.Attach(ns.kit, {
    tip = L["A dot on the top right of a button ..."], -- which of this kit's buttons get one
    buttons = function(kit) return ns.Assign.RangeButtons() end, -- buttons of its own, if any
})
-- then: ns.Class.Range.Update(kit) on a new target or changed slots,
-- and ns.Class.Range.Settings(kit, S) where the setting goes.
```

The kit ships the art a part uses in its own `media` folder, as with Kit Core: `range_dot` for the range dot.

Every class kit ships its own copy of Kit Class; the newest copy loaded runs for every kit (see `VERSION` at the top of `KitClass.lua`). An older copy's files stand down (`ns.kclOlder`).

Words on screen go through `KitClass.L`, keyed by their English, with Simplified and Traditional Chinese in `KitClass.lua`. A kit's own words (the tooltip it hands over) come already translated from the kit.

## Releasing a new version

1. Raise `VERSION` in `KitClass.lua`.
2. Tag the commit `v<VERSION>` (e.g. `v1`) and push the tag.
3. The Bump kits workflow (`.github/workflows/bump-kits.yml`) opens a pull request in each class kit moving its `.pkgmeta` to the new tag. Test each kit, then merge its PR. It needs a `KITS_TOKEN` secret on this repository, the same kind of token as Kit Core's (see the top of the workflow). A new kit goes in its list.

## Local development (Windows)

Clone this repository next to the kits (e.g. `C:\Users\Doug\Claude\KitClass`) and run `link-kits.bat` once. It links each class kit's `Libs\KitClass` folder to this one with a directory junction, so an edit here shows up in every class kit. It finds them by their `.toc` loading `KitClass.xml`.

## License

All rights reserved, see `LICENSE`.
