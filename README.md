# Kit Class

The parts the class kits share, for WoW Forever. [Kit Core](https://github.com/Shukrat/KitCore) is in every kit, First Aid, Camping and Fishing included. Kit Class holds what only a class kit needs, so the other kits don't carry it and don't move to a new version when it changes.

Used by: Warlock Kit and Druid Kit. Shaman, Mage and Paladin Kit to follow.

## What's in it

- **Range dot** (`Range.lua`, from v1): a dot on the top right of a kit's buttons while you have a target, white in range and red out of range, so it reads without colour. A button you can't afford darkens instead of Kit Core's red, so red only ever means range. Started in Warlock Kit, copied into Druid Kit.
- **Profiles** (`Profiles.lua`, from v3): named sets of some of a kit's settings, one picked for each of your specs (dual spec). Everything is a profile: the first time a character loads it, what it had becomes "<Name>'s setup", used by both its specs. Profiles, and which character's spec uses which, are shared by all your characters. From v4 (needs Kit Core v43) they're set up in the kit's own settings window, not a window of their own: a chip in the window's header names the profile the settings are for, and picking another sets that one up without touching the kit, saved as you change it (no Save or Cancel), with a violet line across the top while it's not the one in use. Settings a profile holds carry the profile mark (a bookmark) and its name; the rest are shared. The Profiles page lists this character's specs and every profile, with New, Edit, Copy, Rename, Delete (asking which profile its users move to) and Reset (built-in ones). The profile in use can't change in combat; any other can. Also a line for the kit's right-click menu. Started in Warlock Kit (1.20.0).

## What's moving in next

Warlock Kit and Druid Kit each have their own copies of these, already drifting apart:

- Target bar (`TargetBar.lua`)
- DoT bars, with DoesItDie (`Dots.lua`)
- Cooldown bar (`Cooldowns.lua`)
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
    tag: v4
```

The kit's `.toc` loads `Libs\KitClass\KitClass.xml` straight after `Libs\KitCore\KitCore.lua`. The `.xml` loads `KitClass.lua` and then each part. The kit gets Kit Class as `ns.Class` (also `_G.KitClass`).

Profiles work the same way:

```lua
ns.Class.Profiles.Attach(ns.kit, {
    keys = { "db.tbRows", "char.pinned", "char.picks.c1", ... }, -- what a profile holds ("db." the kit's, "char." the character's)
    presets = { { key = "fireDestro", name = "Fire Destruction", vals = { ... } } }, -- built-in ones
    tip = L["A profile holds ..."],
    editPage = L["Buttons"], -- the settings page Edit goes to, where most of what a profile holds is
    Changed = function(kit) ... end, -- after the settings in use changed
})
-- then: ns.Class.Profiles.Settings(kit, S) for the Profiles page,
-- ns.Class.Profiles.Menu(kit, root) in the right-click menu, and
-- ns.Class.Profiles.ShowPage(kit) for a slash command.
```

The kit's ordinary settings (checkboxes, sliders, the buttons table) whose table and key a profile holds edit the profile being edited by themselves: Kit Class points them there with Kit Core's `C.optRedirect` and locks the one in use in combat with `C.optLocked`. A card whose settings are all a profile's gets `tag = ns.Class.Profiles.TagFn(kit)` on its `S.Subheader` (or `S.Custom`) for the profile mark. A frame of the kit's own reads and changes the profile through `ns.Class.Profiles.EditApi(kit)`: `api.Get(path)`, `api.Set(path, v)`, `api.SetMany({ { path, v }, ... })`, saved at once. The top of `Profiles.lua` has the rest.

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
