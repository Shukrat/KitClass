local addonName, ns = ...
if ns.kclOlder then return end -- (a newer Kit Class is loaded: it runs this)

---------------------------------------------------------------------------
-- Profiles (from v3, first in Warlock Kit): named sets of some of a kit's
-- settings, one picked for each of your specs (dual spec). From v4 they're
-- set up in the kit's own settings window (see "Profiles in the kit's
-- settings window" below), not a window of their own.
--
-- A kit lists the settings a profile holds, and can ship built-in ones:
--   KitClass.Profiles.Attach(kit, {
--     keys    = { "db.tbRows", "char.pinned", "char.picks.c1", ... },
--     presets = { { key = "fireDestro", name = "Fire Destruction",
--                   vals = { ["db.tbRows"] = { ... } } }, ... },
--     tip     = "what a profile holds", in the kit's own words,
--     editPage = the title of the settings page that Edit (on the Profiles
--               page) goes to, where most of what a profile holds is.
--     Changed = fn(kit): after the settings in use changed (a swap, a save).
--     loose = { [path] = true }: tables where false means the same as not
--               there (char.pinned always is).
--   })
-- after Kit Core's NewKit. "db." is in the kit's settings, "char." in this
-- character's; a table is copied whole. A preset's settings it doesn't give
-- are the kit's defaults.
--
-- Everything is a profile: there are no "own settings" any more. The first
-- time a character loads this, what it had becomes a profile of its own,
-- "<Name>'s setup", used by both its specs. Profiles and who uses which
-- (db.specUse["Name-Realm"] = { name, [1] = id, [2] = id }) are shared by
-- all your characters, so the window can say who uses a profile and a
-- delete can move them all to another one.
--
-- The settings in use stay where the kit keeps them (db, cdb), so the kit
-- reads them as always; cdb.profileInUse says whose they are. Changes made
-- on the kit itself (a drawer pick, pinning, the settings window) go to the
-- profile in use: it's saved from the kit's tables at a swap and at logout.
-- At login the character's profile is put in again (another character may
-- have changed it, or the shared part, since). A swap seen in combat waits
-- for the end of the fight.
--
-- The settings window edits any profile, in use or not (P.Edit), saved as
-- you change it: the one in use is the kit's own settings, as always; any
-- other is changed where it's kept, without touching the kit. The one in
-- use can't change in combat; any other can.
--
-- P.EditApi(kit), for a kit's own frames in the settings window:
--   api.Get(path)      the value shown, the profile being edited's (a setting
--                      it doesn't set reads as the kit's default; don't
--                      change a table it gives: copy it, then Set)
--   api.Set(path, v)   saved into that profile at once
--   api.SetMany({ { path, v }, ... })   several at once (a v can be nil)
--   api.Repaint()      paint the settings again
--   api.kit, api.Id(), api.InUse(), api.Locked(), api.Copy(t), api.UI (the
--   helpers below), api.Tip(owner, title, text), api.Anchor() (the window)
---------------------------------------------------------------------------

local K = ns.Class
local Loc = K.L
local P = K.Profiles or {}
K.Profiles = P
P.kits = P.kits or {} -- [kit] = its opts

local PRESET = "preset:"
local GOLD = { 0.78, 0.64, 0.3 }
local WHITE8 = "Interface\\Buttons\\WHITE8X8"
local issecret = issecretvalue or function() return false end

local function O(kit) return P.kits[kit] end

---------------------------------------------------------------------------
-- Values
---------------------------------------------------------------------------

local function Copy(v)
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = Copy(x) end
    return c
end
P.Copy = Copy

-- Nothing there: nil, false or an empty table all read the same to a kit
-- as a whole setting.
local function Empty(v) return v == nil or v == false or (type(v) == "table" and next(v) == nil) end

-- The same setting? A setting that's nil, false or {} counts as one. Inside
-- a table, false and nil differ (the target bar's tbSpots: false is
-- hidden, nil shown), unless loose: tables where false is just "not on"
-- (Kit Core's pinned table holds false for every slot that isn't).
local function Same(a, b, loose, inner)
    if not inner or loose then
        if Empty(a) and Empty(b) then return true end
    elseif a == nil and b == nil then
        return true
    end
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Same(v, b[k], loose, true) then return false end end
    for k, v in pairs(b) do if a[k] == nil and not Same(nil, v, loose, true) then return false end end
    return true
end
P.Same = Same

-- Settings whose tables are loose (above): Kit Core's pins, and any the kit
-- names (opts.loose = { path = true }).
local LOOSE = { ["char.pinned"] = true }
local function Loose(kit, path)
    local o = P.kits[kit]
    return LOOSE[path] or (o and o.loose and o.loose[path]) or false
end

-- Where a key lives: the table holding it, and its last part
-- ("db.tbRows": db, "tbRows"). make: make tables on the way.
local function Where(root, path, make)
    local parts = {}
    for p in path:gmatch("[^%.]+") do parts[#parts + 1] = p end
    local t = root[parts[1]]
    if type(t) ~= "table" or #parts < 2 then return nil end
    for i = 2, #parts - 1 do
        local nxt = t[parts[i]]
        if type(nxt) ~= "table" then
            if not make then return nil end
            nxt = {}
            t[parts[i]] = nxt
        end
        t = nxt
    end
    return t, parts[#parts]
end

-- t[key] = v, but a table goes into the one already there, in place (so
-- anything holding it sees the change; nil there empties it).
local function Put(t, key, v)
    local cur = t[key]
    if type(cur) == "table" and (v == nil or type(v) == "table") then
        for k in pairs(cur) do cur[k] = nil end
        for k, x in pairs(v or {}) do cur[k] = Copy(x) end
    else
        t[key] = Copy(v)
    end
end

-- The kit's default for a key, if it has one.
local function Default(kit, path)
    local C = _G.KitCore
    local root = path:match("^(%a+)%.")
    local list = root == "db" and { kit.cfg.defaults or {}, C and C.BASE_DEFAULTS or {} }
        or { kit.cfg.charDefaults or {}, C and C.BASE_CHAR or {} }
    for _, d in ipairs(list) do
        local t, key = Where({ [root] = d }, path)
        if t and t[key] ~= nil then return Copy(t[key]) end
    end
    return nil
end

-- A value as it counts: one not set is the kit's default.
local function Resolved(kit, path, v)
    if v == nil then return Default(kit, path) end
    return v
end
-- Two values for a key the same, as they count.
local function SameAt(kit, path, a, b)
    return Same(Resolved(kit, path, a), Resolved(kit, path, b), Loose(kit, path))
end

local function Live(kit) return { db = kit.db, char = kit.cdb } end
local function Keys(kit) return O(kit).keys or {} end

-- The settings in use as { [key] = { v = value } }. only: "db" or "char".
function P.Snap(kit, only)
    local vals, live = {}, Live(kit)
    for _, path in ipairs(Keys(kit)) do
        if not only or path:sub(1, #only + 1) == only .. "." then
            local t, key = Where(live, path)
            local e = {}
            if t then e.v = Copy(t[key]) end
            vals[path] = e
        end
    end
    return vals
end

-- Saved settings put in use (the keys they have; one not set takes the
-- kit's default).
function P.Apply(kit, vals)
    if not vals then return end
    local live = Live(kit)
    for _, path in ipairs(Keys(kit)) do
        local e = vals[path]
        if e then
            local t, key = Where(live, path, true)
            if t then
                local v = e.v
                if v == nil then v = Default(kit, path) end
                Put(t, key, v)
            end
        end
    end
end

local function SameVals(kit, a, b)
    for _, path in ipairs(Keys(kit)) do
        if not SameAt(kit, path, a and a[path] and a[path].v, b and b[path] and b[path].v) then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- The profiles
---------------------------------------------------------------------------

local function Preset(kit, id)
    if type(id) ~= "string" or id:sub(1, #PRESET) ~= PRESET then return nil end
    local key = id:sub(#PRESET + 1)
    for _, p in ipairs(O(kit).presets or {}) do
        if p.key == key then return p end
    end
    return nil
end

-- A built-in profile as it came (or, with no preset, a new one): every key,
-- the kit's default where it gives none.
local function Shipped(kit, preset)
    local vals = {}
    for _, path in ipairs(Keys(kit)) do
        local v = preset and preset.vals and preset.vals[path]
        if v == nil then v = Default(kit, path) end
        vals[path] = { v = Copy(v) }
    end
    return vals
end
P.Defaults = function(kit) return Shipped(kit, nil) end

function P.Exists(kit, id)
    if Preset(kit, id) then return true end
    local p = id and kit.db.profiles and kit.db.profiles[id]
    return p and p.name and true or false
end

function P.Builtin(kit, id) return Preset(kit, id) ~= nil end

function P.Name(kit, id)
    local preset = Preset(kit, id)
    if preset then return preset.name end
    local p = id and kit.db.profiles and kit.db.profiles[id]
    return p and p.name or "?"
end

-- The built-in ones in the kit's order, then yours by name:
-- { { id, name, builtin }, ... }.
function P.List(kit)
    local list = {}
    for _, p in ipairs(O(kit).presets or {}) do list[#list + 1] = { id = PRESET .. p.key, name = p.name, builtin = true } end
    local mine = {}
    for id, p in pairs(kit.db.profiles or {}) do
        if p.name then mine[#mine + 1] = { id = id, name = p.name } end
    end
    table.sort(mine, function(x, y) return x.name:lower() < y.name:lower() end)
    for _, e in ipairs(mine) do list[#list + 1] = e end
    return list
end

-- A profile's saved settings (not to be changed: copy them).
local function Stored(kit, id)
    local p = kit.db.profiles and kit.db.profiles[id]
    if p and p.vals then return p.vals end
    local preset = Preset(kit, id)
    if preset then return Shipped(kit, preset) end
    return p and {} or nil
end
P.Stored = Stored

local function Store(kit, id, vals)
    if not P.Exists(kit, id) then return end
    local db = kit.db
    db.profiles = db.profiles or {}
    local preset = Preset(kit, id)
    if preset and SameVals(kit, vals, Shipped(kit, preset)) then
        db.profiles[id] = nil -- (as it came: nothing to keep)
        return
    end
    local p = db.profiles[id] or {}
    p.vals = vals
    db.profiles[id] = p
end

-- A built-in profile changed from how it came.
function P.Changed(kit, id)
    local preset = Preset(kit, id)
    if not preset then return false end
    if id == kit.cdb.profileInUse and O(kit).live then
        return not SameVals(kit, P.Snap(kit), Shipped(kit, preset))
    end
    local p = kit.db.profiles and kit.db.profiles[id]
    return (p and p.vals and not SameVals(kit, p.vals, Shipped(kit, preset))) and true or false
end

local function NameTaken(kit, name, except)
    name = name:lower()
    for _, e in ipairs(P.List(kit)) do
        if e.id ~= except and e.name:lower() == name then return true end
    end
    return false
end

-- base, or base 2, base 3...
local function Unique(kit, base)
    if not NameTaken(kit, base) then return base end
    local i = 2
    while NameTaken(kit, base .. " " .. i) do i = i + 1 end
    return base .. " " .. i
end
P.Unique = Unique

local function NewId(kit)
    local db = kit.db
    db.profiles = db.profiles or {}
    db.profileNext = (db.profileNext or 0) + 1
    local id = "p" .. db.profileNext
    while db.profiles[id] do
        db.profileNext = db.profileNext + 1
        id = "p" .. db.profileNext
    end
    return id
end

---------------------------------------------------------------------------
-- Specs, and who uses what
---------------------------------------------------------------------------

local function Num(v)
    if type(v) == "number" and not issecret(v) then return v end
    return nil
end

-- The game's way of saying which spec is active (1 or 2), if it has one.
local function GroupAPI()
    return GetActiveTalentGroup or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) or nil
end
function P.HasDualSpec() return GroupAPI() ~= nil end

-- The spec in use: 1 or 2 (1 without dual spec). nil while the game has
-- dual spec but can't say yet.
function P.ActiveGroup()
    local f = GroupAPI()
    if not f then return 1 end
    local ok, g = pcall(f)
    g = ok and Num(g) or nil
    if g and g >= 1 then return g end
    return nil
end
local function Group(kit) return P.ActiveGroup() or kit.cdb.profileGroup or 1 end
P.Group = Group

local function Me()
    local name = UnitName and UnitName("player") or nil
    local realm = GetRealmName and GetRealmName() or ""
    return (name or "?") .. "-" .. (realm or ""), name or "?"
end

local function Uses(kit)
    kit.db.specUse = kit.db.specUse or {}
    return kit.db.specUse
end

local function MyUse(kit)
    local key, name = Me()
    local u = Uses(kit)
    u[key] = u[key] or { name = name }
    return u[key]
end

-- The profile spec g of this character uses (one deleted since: the
-- other spec's, or the first there is).
function P.SpecOf(kit, g)
    local use = MyUse(kit)
    local id = use[g]
    if id and P.Exists(kit, id) then return id end
    local other = use[g == 1 and 2 or 1]
    id = (other and P.Exists(kit, other)) and other or (P.List(kit)[1] or {}).id
    use[g] = id
    return id
end

-- Who uses a profile, on any of your characters: { { key, name, g, me }, ... }
-- (this character first).
function P.Users(kit, id)
    local myKey = Me()
    local out = {}
    for key, u in pairs(Uses(kit)) do
        for g = 1, 2 do
            if u[g] == id then out[#out + 1] = { key = key, name = u.name or key, g = g, me = key == myKey } end
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.name ~= b.name then return a.name < b.name end
        return a.g < b.g
    end)
    return out
end

local function UserText(u)
    if P.HasDualSpec() then return (Loc["%s, Spec %d"]):format(u.name, u.g) end
    return u.name
end

---------------------------------------------------------------------------
-- Putting profiles in use
---------------------------------------------------------------------------

local function Redraw(kit)
    local function Try(fn) local ok, err = pcall(fn) if not ok and geterrorhandler then geterrorhandler()(err) end end
    Try(function() kit:Refresh(false) end)
    if kit.PaintOptions then Try(function() kit:PaintOptions() end) end
    if kit.SettingsChanged then Try(function() kit:SettingsChanged() end) end
    local o = O(kit)
    if o.Changed then Try(function() o.Changed(kit) end) end
    if P.Paint then P.Paint(kit) end
end

-- First time on profiles for this character: what it had becomes a
-- profile of its own, used by both its specs. (Test builds of 1.20.0 kept
-- "own settings" beside profiles: those are taken over too.)
local function Migrate(kit)
    local db, cdb = kit.db, kit.cdb
    local key, name = Me()
    if db.specUse and db.specUse[key] then return end
    db.profiles = db.profiles or {}
    -- The shared part as it was before any character moved over: the first
    -- one keeps it for the rest (by then it may be that one's profile's).
    if not db.profileLegacy then db.profileLegacy = db.ownShared or P.Snap(kit, "db") end
    local vals = Copy(db.profileLegacy)
    local own = (cdb.profileInUse and cdb.ownVals) or P.Snap(kit, "char")
    for path, e in pairs(own) do vals[path] = Copy(e) end
    for _, path in ipairs(Keys(kit)) do vals[path] = vals[path] or {} end
    local id = NewId(kit)
    db.profiles[id] = { name = Unique(kit, (Loc["%s's setup"]):format(name)), vals = vals }
    local use = { name = name }
    local old = cdb.specProfile
    for g = 1, 2 do
        local o = old and old[g]
        use[g] = (o and P.Exists(kit, o)) and o or id
    end
    Uses(kit)[key] = use
    cdb.specProfile, cdb.ownVals, cdb.profileInUse = nil, nil, nil
    db.ownShared = nil
end

-- Settings a kit has added to its profiles since one was saved: until now
-- they were the same whichever profile was in use, so each saved profile
-- takes them as they are (and putting it in changes nothing).
local function FillNew(kit)
    local snap
    for _, p in pairs(kit.db.profiles or {}) do
        if type(p) == "table" and type(p.vals) == "table" then
            for _, path in ipairs(Keys(kit)) do
                if p.vals[path] == nil then
                    snap = snap or P.Snap(kit)
                    p.vals[path] = Copy(snap[path])
                end
            end
        end
    end
end
P.FillNew = FillNew

-- At login, before the kit builds: this character's profile in.
function P.Load(kit)
    local o = O(kit)
    if not o or o.loaded then return end
    o.loaded = true
    Migrate(kit)
    FillNew(kit)
    local g = Group(kit)
    local id = P.SpecOf(kit, g)
    P.Apply(kit, Stored(kit, id))
    kit.cdb.profileInUse, kit.cdb.profileGroup = id, g
    o.live = true
    P.Hook(kit) -- (v4: the settings window's rows can edit another profile)
end

-- Put profile `to` in use, saving the one that was. noStore: the one that
-- was is gone (deleted).
function P.Switch(kit, to, noStore)
    local from = kit.cdb.profileInUse
    if from and not noStore and P.Exists(kit, from) then Store(kit, from, P.Snap(kit)) end
    P.Apply(kit, Stored(kit, to))
    kit.cdb.profileInUse = to
    Redraw(kit)
end

-- Is the active spec on the profile it should be? event: what asked.
function P.Check(kit, event)
    local o = O(kit)
    if not (o and o.live) then return end
    local cdb = kit.cdb
    if event == "PLAYER_LOGOUT" then
        Store(kit, cdb.profileInUse, P.Snap(kit))
        return
    end
    local g = P.ActiveGroup()
    if not g then
        -- At login the game may not say yet: look again a little later.
        if event == "PLAYER_ENTERING_WORLD" and not o.settled and C_Timer and C_Timer.After then
            for _, t in ipairs({ 3, 10 }) do C_Timer.After(t, function() P.Check(kit, "later") end) end
        end
        return
    end
    local settled = o.settled
    o.settled = true
    cdb.profileGroup = g
    local want = P.SpecOf(kit, g)
    if want == cdb.profileInUse then o.pending = nil return end
    if InCombatLockdown() then o.pending = true return end
    o.pending = nil
    P.Switch(kit, want)
    if settled then
        kit:Print((Loc["%s: now using %s."]):format((Loc["Spec %d"]):format(g), P.Name(kit, want)))
    end
end

-- Spec g of this character uses id from now on.
function P.SetSpec(kit, g, id)
    if not P.Exists(kit, id) then return end
    MyUse(kit)[g] = id
    local o = O(kit)
    if o.live and g == Group(kit) and id ~= kit.cdb.profileInUse then
        if InCombatLockdown() then
            o.pending = true
            kit:Print(Loc["The profile changes once you're out of combat."], true)
        else
            P.Switch(kit, id)
        end
    end
    if P.Paint then P.Paint(kit) end
end

-- A new profile (vals: its settings; the kit's defaults without). Returns its id.
function P.New(kit, name, vals)
    local id = NewId(kit)
    kit.db.profiles[id] = { name = name, vals = Copy(vals or Shipped(kit, nil)) }
    return id
end

-- nil, or why not.
function P.Rename(kit, id, name)
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local p = kit.db.profiles and kit.db.profiles[id]
    if not (p and p.name) then return Loc["Built-in profiles keep their names."] end
    if name == "" then return Loc["A profile needs a name."] end
    if NameTaken(kit, name, id) then return (Loc["There's already a profile called %s."]):format(name) end
    p.name = name
    if P.Paint then P.Paint(kit) end
    return nil
end

-- Delete one of yours; every spec on it (any character) moves to `to`.
function P.Delete(kit, id, to)
    if P.Builtin(kit, id) or not P.Exists(kit, id) then return end
    if not to or to == id or not P.Exists(kit, to) then return end
    local inUse = kit.cdb.profileInUse == id
    if inUse and InCombatLockdown() then kit:Print(Loc["The profile in use can only change out of combat."], true) return end
    for _, u in pairs(Uses(kit)) do
        for g = 1, 2 do if u[g] == id then u[g] = to end end
    end
    kit.db.profiles[id] = nil
    if inUse then P.Switch(kit, P.SpecOf(kit, Group(kit)), true)
    elseif P.Paint then P.Paint(kit) end
    return true
end

-- A built-in profile back to how it came.
function P.Reset(kit, id)
    local preset = Preset(kit, id)
    if not preset then return end
    local inUse = kit.cdb.profileInUse == id
    if inUse and InCombatLockdown() then kit:Print(Loc["The profile in use can only change out of combat."], true) return end
    if kit.db.profiles then kit.db.profiles[id] = nil end
    if inUse then
        P.Apply(kit, Shipped(kit, preset))
        Redraw(kit)
    elseif P.Paint then P.Paint(kit) end
    return true
end

-- Save settings into a profile: the one in use goes on the kit (out of
-- combat only). Returns true once saved.
function P.Save(kit, id, changes)
    if not P.Exists(kit, id) then return end
    if kit.cdb.profileInUse == id and O(kit).live then
        if InCombatLockdown() then kit:Print(Loc["The profile in use can only change out of combat."], true) return end
        P.Apply(kit, changes)
        Store(kit, id, P.Snap(kit))
        Redraw(kit)
    else
        local vals = Copy(Stored(kit, id) or {})
        for path, e in pairs(changes) do vals[path] = Copy(e) end
        Store(kit, id, vals)
        if P.Paint then P.Paint(kit) end
    end
    return true
end

-- A profile's settings as they are now: the kit's own for the one in use.
function P.Values(kit, id)
    if id == kit.cdb.profileInUse and O(kit).live then return P.Snap(kit) end
    return Copy(Stored(kit, id) or {})
end

---------------------------------------------------------------------------
-- Hooking in
---------------------------------------------------------------------------

local EVENTS = { "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE", "PLAYER_LOGOUT", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }

function P.Attach(kit, opts)
    P.kits[kit] = opts
    -- Load just before the kit builds (PLAYER_LOGIN), so it builds with
    -- this character's profile in.
    local build = kit.Build
    kit.Build = function(self, ...)
        local ok, err = pcall(P.Load, self)
        if not ok and geterrorhandler then geterrorhandler()(err) end
        return build(self, ...)
    end
    -- A change made on the kit itself (a drawer pick, pinning) shows in the
    -- settings window too while it's open (once, a moment after a run of
    -- refreshes).
    local refresh = kit.Refresh
    kit.Refresh = function(self, ...)
        local r = { refresh(self, ...) }
        local o = O(self)
        local ui = self.optionsUI
        if o and ui and ui.frame and ui.frame:IsShown() and not o.queued and C_Timer and C_Timer.After then
            o.queued = true
            C_Timer.After(0.2, function()
                o.queued = nil
                P.Paint(self)
            end)
        end
        return unpack(r)
    end
    -- (v4) The settings window: the profile chip by its title, and every
    -- time it opens, back on the profile in use.
    kit.OptionsHeaderExtra = function(k, win, title) P.HeaderChip(k, win, title) end
    local shown = kit.OptionsShown
    kit.OptionsShown = function(k)
        if shown then shown(k) end
        P.editing[k] = nil
        O(k).renaming, O(k).renameErr = nil, nil
        P.Paint(k)
    end
    if not P.events then
        P.events = CreateFrame("Frame")
        for _, e in ipairs(EVENTS) do pcall(P.events.RegisterEvent, P.events, e) end
    end
    P.events:SetScript("OnEvent", function(_, event)
        for k in pairs(P.kits) do
            if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
                if event == "PLAYER_REGEN_ENABLED" and O(k).pending then P.Check(k, event) end
                if P.Paint then P.Paint(k) end -- (Save waits out a fight for the profile in use)
            else
                P.Check(k, event)
            end
        end
    end)
end

---------------------------------------------------------------------------
-- The look (the kits' panels: dark, with the gold tooltip edge)
---------------------------------------------------------------------------

local UI = {}
P.UI = UI

function UI.Panel(kind, name, parent)
    local ok, f = pcall(CreateFrame, kind or "Frame", name, parent, "BackdropTemplate")
    if not ok or not f then f = CreateFrame(kind or "Frame", name, parent) end
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = WHITE8, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.03, 0.05, 0.96)
        f:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
    else
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(0.04, 0.03, 0.05, 0.96)
    end
    return f
end

-- A thin gold line round a frame.
function UI.GoldEdge(f, a)
    local lines = {}
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then t:SetWidth(1) else t:SetHeight(1) end
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], a or 0.6)
        lines[#lines + 1] = t
    end
    return lines
end

-- A dark well with the gold edge.
function UI.Well(f, a)
    local t = f:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(0, 0, 0, a or 0.6)
    UI.GoldEdge(f, 0.55)
    return t
end

-- A small dark button with a gold edge and gold words. b:SetOn(false)
-- greys it and stops clicks.
function UI.GoldButton(parent, text, h, w)
    local b = CreateFrame("Button", nil, parent)
    UI.Well(b, 0.55)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b:SetSize(w or math.max(64, math.floor(b.text:GetStringWidth() + 24)), h or 22)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.15)
    function b.SetOn(on)
        b:SetEnabled(on and true or false)
        b:SetAlpha(on and 1 or 0.4)
    end
    return b
end

-- A tick box (16 square).
function UI.TickBox(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(16, 16)
    UI.Well(box, 0.7)
    box.tick = box:CreateTexture(nil, "OVERLAY")
    box.tick:SetPoint("CENTER", 1, 0)
    box.tick:SetSize(22, 22)
    box.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    box.tick:SetVertexColor(1, 0.85, 0.4)
    return box
end

-- A tick box with words beside it: get() and set(on). row.Paint().
function UI.Check(parent, label, get, set, tip, anchor)
    local row = CreateFrame("Button", nil, parent)
    local box = UI.TickBox(row)
    box:SetPoint("LEFT", 0, 0)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    row.label:SetText(label)
    row:SetSize(math.floor(row.label:GetStringWidth() + 30), 20)
    function row.Paint() box.tick:SetShown(get() and true or false) end
    row:SetScript("OnClick", function() set(not get()) end)
    if tip then
        row:SetScript("OnEnter", function(self) UI.Tip(self, label, tip, anchor) end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    row.Paint()
    return row
end

-- A tooltip beside the window (anchor()), level with what it's for.
function UI.Tip(owner, title, text, anchor)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    local win = anchor and anchor()
    if win and win:IsShown() then
        GameTooltip:SetPoint("TOP", owner, "TOP", 0, 4)
        GameTooltip:SetPoint("LEFT", win, "RIGHT", 4, 0)
    else
        GameTooltip:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 0, 0)
    end
    GameTooltip:SetText(title, 1, 0.82, 0)
    if text and text ~= "" then GameTooltip:AddLine(text, 0.9, 0.9, 0.9, true) end
    GameTooltip:Show()
end

-- A menu of choices from a button (the game's menus; without them, a
-- click steps to the next choice). fill(root) adds root:CreateRadio(...)
-- and the like.
function UI.OpenMenu(owner, fill)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root) fill(root) end)
        return
    end
    local radios = {}
    local fake = {}
    function fake:CreateRadio(_, isSel, set, data) radios[#radios + 1] = { isSel, set, data } end
    function fake:CreateButton() return fake end
    function fake:CreateDivider() end
    function fake:CreateTitle() end
    fill(fake)
    if #radios == 0 then return end
    local at = 0
    for i, r in ipairs(radios) do if r[1](r[3]) then at = i end end
    local nxt = radios[at % #radios + 1]
    nxt[2](nxt[3])
end

-- A button that shows a choice and opens its menu: text() for its words.
function UI.Dropdown(parent, w, text, fill)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 22)
    UI.Well(b, 0.7)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetPoint("RIGHT", -20, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetRotation(-math.pi / 2)
    arrow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.12)
    function b.Paint() b.text:SetText(text()) end
    b:SetScript("OnClick", function(self) UI.OpenMenu(self, fill) end)
    b.Paint()
    return b
end

-- A scrolling area: sf (put it where it goes), child (fill it, set its
-- height), sf.Update() after the height changes.
function UI.Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(10, 10)
    sf:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetWidth(6)
    bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 4, 0)
    if bar.SetOrientation then bar:SetOrientation("VERTICAL") end
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0, 0, 0, 0.5)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.6)
    thumb:SetSize(6, 40)
    if bar.SetThumbTexture then bar:SetThumbTexture(thumb) end
    bar:SetMinMaxValues(0, 0)
    bar:SetValue(0)
    bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local v = math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * 40))
        bar:SetValue(v)
    end)
    -- (sf.w, sf.h: its size when the layout knows it, which the first
    -- paint of a window that's just been shown may not ask the game for)
    function sf.Size()
        local w, h = sf:GetWidth(), sf:GetHeight()
        if not w or w < 2 then w = sf.w or 10 end
        if not h or h < 2 then h = sf.h or 10 end
        return w, h
    end
    function sf.Update()
        local w, view = sf.Size()
        child:SetWidth(w)
        local range = math.max(0, child:GetHeight() - view)
        bar:SetMinMaxValues(0, range)
        thumb:SetHeight(math.max(20, view * view / math.max(view, child:GetHeight())))
        bar:SetShown(range > 1)
        local v = math.min(bar:GetValue() or 0, range)
        bar:SetValue(v)
        sf:SetVerticalScroll(v)
    end
    sf.bar, sf.child = bar, child
    return sf, child
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local WIN_W, WIN_H = 860, 640
local HEAD_H, STRIP_H, LIST_W, FOOT_H, PAD = 40, 40, 200, 46, 14
local ROW_H = 22
local CARD_PAD, CARD_GAP = 12, 12

---------------------------------------------------------------------------
-- Profiles in the kit's settings window (v4)
--
-- No window of their own any more. The settings window has a chip by its
-- title saying which profile it's editing: the one in use whenever it
-- opens. Picking another in the chip edits that one instead: the settings
-- it holds (Buttons, the little kit, the target bar's DoTs) read and save
-- straight into it, as you change them, and your kit stays as it is; a
-- line across the top of every page says so, with the way back. Cards a
-- profile holds carry its name (Kit Core v43's tag); everything else is
-- shared. The profile in use can't change in combat (its settings lock till
-- the fight's over); any other can. The Profiles page has which profile
-- each spec uses and the list to edit, copy, rename, delete or reset them.
--
-- The kit's settings point at the profile being edited through Kit Core's
-- C.optRedirect (its tables: db, cdb, cdb.picks, cdb.pinned) and lock
-- through C.optLocked. Its own frames (the little kit, the target bar's
-- list) use P.EditApi(kit): Get, Set, SetMany, Repaint, Id, InUse, kit,
-- Copy, UI, Tip, Anchor, as the window's api was.
---------------------------------------------------------------------------

P.editing = P.editing or {} -- [kit] = the profile the settings window edits (nil: the one in use)

local function KeySet(kit)
    local o = O(kit)
    if not o.keySet then
        o.keySet = {}
        for _, path in ipairs(Keys(kit)) do o.keySet[path] = true end
    end
    return o.keySet
end
P.IsKey = function(kit, path) return KeySet(kit)[path] and true or false end

-- The profile the settings window is editing.
function P.EditId(kit)
    local id = P.editing[kit]
    if id and P.Exists(kit, id) and id ~= kit.cdb.profileInUse then return id end
    P.editing[kit] = nil
    return kit.cdb.profileInUse
end
-- Editing one that isn't in use (its settings aren't the kit's).
function P.EditingOther(kit)
    local o = O(kit)
    return (o and o.live and P.EditId(kit) ~= kit.cdb.profileInUse) and true or false
end

local function StoredGet(kit, id, path)
    local vals = Stored(kit, id) or {}
    local e = vals[path]
    return Resolved(kit, path, e and e.v)
end
local function StoredSet(kit, id, path, v)
    local vals = Copy(Stored(kit, id) or {})
    vals[path] = { v = Copy(v) }
    Store(kit, id, vals)
end
local function LiveGet(kit, path)
    local t, key = Where(Live(kit), path)
    return Resolved(kit, path, t and t[key])
end
local function LiveSet(kit, path, v)
    local t, key = Where(Live(kit), path, true)
    if t then Put(t, key, v) end
end

-- The in-use profile's settings can't change in combat (the kit's buttons
-- can't move then); the window says so and greys them.
local function LockedNow(kit) return InCombatLockdown() and not P.EditingOther(kit) end

-- Kit Core's hooks for the settings window's own rows.
local function Hook(kit)
    local C = _G.KitCore
    if not (C and C.optRedirect) then return end
    local function For(root, sub)
        local function PathOf(key)
            if sub == "pinned" then return "char.pinned" end
            return root .. "." .. (sub and (sub .. ".") or "") .. tostring(key)
        end
        C.optRedirect[sub == "picks" and kit.cdb.picks or sub == "pinned" and kit.cdb.pinned or (root == "db" and kit.db or kit.cdb)] = function(key)
            if not P.EditingOther(kit) then return nil end
            local path = PathOf(key)
            if not KeySet(kit)[path] then return nil end
            local id = P.EditId(kit)
            if sub == "pinned" then
                return function()
                    local t = StoredGet(kit, id, path)
                    return type(t) == "table" and t[key] or nil
                end, function(v)
                    local t = Copy(StoredGet(kit, id, path))
                    if type(t) ~= "table" then t = {} end
                    t[key] = v and true or nil
                    StoredSet(kit, id, path, t)
                    P.Paint(kit)
                end
            end
            return function() return StoredGet(kit, id, path) end,
                function(v) StoredSet(kit, id, path, v) P.Paint(kit) end
        end
        C.optLocked[sub == "picks" and kit.cdb.picks or sub == "pinned" and kit.cdb.pinned or (root == "db" and kit.db or kit.cdb)] = function(key)
            return LockedNow(kit) and KeySet(kit)[PathOf(key)] and true or false
        end
    end
    For("db")
    For("char")
    if type(kit.cdb.picks) == "table" then For("char", "picks") end
    if type(kit.cdb.pinned) == "table" then For("char", "pinned") end
end
P.Hook = Hook

-- What the kit's own frames in the settings use (the little kit, the
-- target bar's list): the profile being edited, saved as it changes.
function P.EditApi(kit)
    local o = O(kit)
    if o.api then return o.api end
    local api = { kit = kit, Copy = Copy, UI = UI }
    o.api = api
    function api.Anchor() return kit.optionsUI and kit.optionsUI.frame or nil end
    function api.Id() return P.EditId(kit) end
    function api.InUse() return not P.EditingOther(kit) end
    function api.Locked() return LockedNow(kit) end
    function api.Get(path)
        if P.EditingOther(kit) then return StoredGet(kit, P.EditId(kit), path) end
        return LiveGet(kit, path)
    end
    local function SetOne(path, v)
        if P.EditingOther(kit) then
            StoredSet(kit, P.EditId(kit), path, v)
        else
            LiveSet(kit, path, v)
        end
    end
    local function Done()
        if P.EditingOther(kit) then P.Paint(kit) else Redraw(kit) end
    end
    local function Blocked()
        if LockedNow(kit) then
            kit:Print(Loc["The profile in use can only change out of combat."], true)
            P.Paint(kit)
            return true
        end
    end
    function api.Set(path, v)
        if Blocked() then return end
        SetOne(path, v)
        Done()
    end
    function api.SetMany(list)
        if Blocked() then return end
        for _, pv in ipairs(list) do SetOne(pv[1], pv[2]) end
        Done()
    end
    function api.Tip(owner, t, text) UI.Tip(owner, t, text, api.Anchor) end
    function api.Repaint() P.Paint(kit) end
    return api
end

-- The settings window edits `id` (nil or the one in use: back to it).
function P.Edit(kit, id)
    if id == kit.cdb.profileInUse or not (id and P.Exists(kit, id)) then id = nil end
    P.editing[kit] = id
    P.Paint(kit)
end

-- "In use · Spec 1", "Spec 2", "Built-in"... for the chip and the list.
local function Status(kit, id)
    local bits = {}
    if id == kit.cdb.profileInUse then bits[#bits + 1] = Loc["in use"] end
    local myKey = Me()
    for _, u in ipairs(P.Users(kit, id)) do
        if u.key == myKey and P.HasDualSpec() then bits[#bits + 1] = (Loc["Spec %d"]):format(u.g) end
    end
    if #bits == 0 then bits[1] = P.Builtin(kit, id) and Loc["built-in"] or Loc["not in use"] end
    return table.concat(bits, " · ")
end

-- The chip by the settings window's title (Kit Core v43 calls this).
local function HeaderChip(kit, win, title)
    local C = _G.KitCore
    local o = O(kit)
    if not (o and o.live) then return end
    local b = CreateFrame("Button", nil, win)
    b:SetHeight(22)
    b:SetPoint("LEFT", title, "RIGHT", 14, 0)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local edge = {}
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
        local t = b:CreateTexture(nil, "BORDER")
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then t:SetWidth(1) else t:SetHeight(1) end
        edge[#edge + 1] = t
    end
    local mark = C and C.MarkIcon and C.MarkIcon(b, 11)
    if mark then mark:SetPoint("LEFT", 7, 0) end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 22, 0)
    b.text:SetWordWrap(false)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -5, 0)
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetRotation(-math.pi / 2)
    arrow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.1)
    function b.Paint()
        local id = P.EditId(kit)
        local other = P.EditingOther(kit)
        b.text:SetText(("|cffa89f8e%s|r %s |cffa89f8e· %s|r"):format(other and Loc["Editing"] or Loc["Profile"], P.Name(kit, id), Status(kit, id)))
        b:SetWidth(math.min(250, math.floor(b.text:GetStringWidth()) + 42))
        b.text:SetWidth(b:GetWidth() - 42)
        if other then
            bg:SetColorTexture(0.141, 0.102, 0.2, 0.95)
            for _, t in ipairs(edge) do t:SetColorTexture(0.73, 0.64, 0.92, 1) end
        else
            bg:SetColorTexture(0, 0, 0, 0.7)
            for _, t in ipairs(edge) do t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.6) end
        end
    end
    b:SetScript("OnClick", function(self)
        UI.OpenMenu(self, function(root)
            if root.CreateTitle then root:CreateTitle(Loc["Edit a profile"]) end
            for _, e in ipairs(P.List(kit)) do
                root:CreateRadio(e.name .. "  |cffa89f8e" .. Status(kit, e.id) .. "|r",
                    function() return P.EditId(kit) == e.id end,
                    function() P.Edit(kit, e.id) end)
            end
            root:CreateDivider()
            root:CreateButton(Loc["New profile"], function()
                local id = P.New(kit, Unique(kit, Loc["New profile"]))
                P.Edit(kit, id)
                P.ShowPage(kit)
                o.renaming = id
                P.Paint(kit)
            end)
            root:CreateButton(Loc["Manage profiles and specs"], function() P.ShowPage(kit) end)
        end)
    end)
    b:SetScript("OnEnter", function(self)
        UI.Tip(self, Loc["Profile"], Loc["Which profile these settings are for. It starts on the one you're using. Pick another to set it up without touching your kit."], function() return win end)
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    o.chip = b
    b.Paint()
end
P.HeaderChip = HeaderChip

-- Repaint everything profiles show: the chip, the line across the top,
-- the settings in view.
function P.Paint(kit)
    local o = O(kit)
    if not o then return end
    if o.chip then o.chip.Paint() end
    if kit.OptionsStrip and kit.optionsUI then
        if P.EditingOther(kit) then
            local inUse = P.Name(kit, kit.cdb.profileInUse)
            kit:OptionsStrip((Loc["Editing %s. Your kit is using %s, so nothing on screen changes. Settings with the profile mark save to %s; the rest are shared."]):format(
                P.Name(kit, P.EditId(kit)), inUse, P.Name(kit, P.EditId(kit))),
                (Loc["Back to %s"]):format(inUse), function() P.Edit(kit, nil) end)
        else
            kit:OptionsStrip(nil)
        end
    end
    if o.painting then return end
    o.painting = true
    if kit.PaintOptions and kit.optionsUI and kit.optionsUI.frame and kit.optionsUI.frame:IsShown() then
        local ok, err = pcall(kit.PaintOptions, kit)
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
    o.painting = nil
end

-- Show the Profiles page.
function P.ShowPage(kit)
    if kit.OpenOptions then kit:OpenOptions(Loc["Profiles"]) end
end

-- (Old names, kept for kits that still call them: the settings window.)
function P.Open(kit) P.ShowPage(kit) end
function P.Toggle(kit) P.ShowPage(kit) end

-- The tag a kit puts on a card a profile holds (Kit Core v43): the name of
-- the profile being edited.
function P.TagFn(kit)
    return function()
        local o = O(kit)
        if not (o and o.live) then return nil end
        return P.Name(kit, P.EditId(kit))
    end
end

---------------------------------------------------------------------------
-- The Profiles page and the kit's right-click menu
---------------------------------------------------------------------------

-- A small dark button with gold words, as the settings window's.
local function SmallButton(parent, text)
    local b = UI.GoldButton(parent, text, 20)
    b:SetWidth(math.max(48, math.floor(b.text:GetStringWidth() + 18)))
    return b
end

-- The list of profiles: a row each (name, kind, who uses it, buttons), and
-- under a row, while it's asked for, renaming or what deleting it means.
local function ListFrame(kit, parent, w)
    local o = O(kit)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(w)
    local rows = {}
    local ask -- { id, kind = "delete"/"reset", to }
    local ROW = 40
    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(w, ROW)
        r.line = r:CreateTexture(nil, "BORDER")
        r.line:SetPoint("BOTTOMLEFT")
        r.line:SetPoint("BOTTOMRIGHT")
        r.line:SetHeight(1)
        r.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.12)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("TOPLEFT", 2, -6)
        r.name:SetWidth(170)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.kind = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.kind:SetPoint("TOPLEFT", 2, -22)
        r.who = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.who:SetPoint("LEFT", 180, 0)
        r.who:SetWidth(math.max(80, w - 180 - 236))
        r.who:SetJustifyH("LEFT")
        r.edit = SmallButton(r, Loc["Edit"])
        r.copy = SmallButton(r, Loc["Copy"])
        r.rename = SmallButton(r, Loc["Rename"])
        r.last = SmallButton(r, Loc["Delete"])
        r.last:SetPoint("RIGHT", -2, 0)
        r.rename:SetPoint("RIGHT", r.last, "LEFT", -4, 0)
        r.copy:SetPoint("RIGHT", r.rename, "LEFT", -4, 0)
        r.edit:SetPoint("RIGHT", r.copy, "LEFT", -4, 0)
        r.nameEdit = CreateFrame("EditBox", nil, r)
        r.nameEdit:SetSize(170, 20)
        r.nameEdit:SetPoint("TOPLEFT", -2, -3)
        r.nameEdit:SetAutoFocus(false)
        r.nameEdit:SetFontObject("GameFontHighlight")
        r.nameEdit:SetTextInsets(4, 4, 0, 0)
        r.nameEdit:SetMaxLetters(32)
        UI.Well(r.nameEdit, 0.8)
        r.nameEdit:Hide()
        rows[i] = r
        return r
    end
    -- Under a row: the question for delete or reset, or a rename's problem.
    local q = CreateFrame("Frame", nil, f)
    q:SetSize(w, 56)
    q.text = q:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    q.text:SetPoint("TOPLEFT", 10, -6)
    q.text:SetWidth(w - 20)
    q.text:SetJustifyH("LEFT")
    q.drop = UI.Dropdown(q, 180, function() return ask and ask.to and P.Name(kit, ask.to) or "" end, function(root)
        for _, e in ipairs(P.List(kit)) do
            if not ask or e.id ~= ask.id then
                root:CreateRadio(e.name, function() return ask and ask.to == e.id end, function() if ask then ask.to = e.id q.drop.Paint() end end)
            end
        end
    end)
    q.yes = SmallButton(q, Loc["Delete"])
    q.no = SmallButton(q, Loc["Keep it"])
    q.no:SetScript("OnClick", function() ask = nil P.Paint(kit) end)
    q.yes:SetScript("OnClick", function()
        if not ask then return end
        local a = ask
        ask = nil
        if a.kind == "delete" then
            if P.EditId(kit) == a.id then P.editing[kit] = nil end
            P.Delete(kit, a.id, a.to)
        else
            P.Reset(kit, a.id)
        end
        P.Paint(kit)
    end)
    q:Hide()

    local function EndRename(r, id, keep)
        if o.renaming ~= id then return end
        if keep then
            local err = P.Rename(kit, id, r.nameEdit:GetText())
            if err then
                o.renameErr = err
                P.Paint(kit)
                r.nameEdit:SetFocus()
                return
            end
        end
        o.renaming, o.renameErr = nil, nil
        r.nameEdit:ClearFocus()
        r.nameEdit:Hide()
        P.Paint(kit)
    end

    function f.Paint()
        local list = P.List(kit)
        local y = 0
        for _, r in pairs(rows) do r:Hide() end
        q:Hide()
        if ask and not P.Exists(kit, ask.id) then ask = nil end
        for i, e in ipairs(list) do
            local r = Row(i)
            local id = e.id
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:Show()
            local inUse = id == kit.cdb.profileInUse
            local editing = id == P.EditId(kit)
            r.name:SetText(e.name)
            r.name:SetFontObject(editing and "GameFontNormal" or "GameFontHighlight")
            local kindText = e.builtin and Loc["Built-in"] or Loc["Yours"]
            if e.builtin and P.Changed(kit, id) then kindText = kindText .. " · " .. Loc["changed"] end
            if editing then kindText = kindText .. " · " .. Loc["editing now"] end
            r.kind:SetText(kindText)
            local users = P.Users(kit, id)
            local names = {}
            for _, u in ipairs(users) do names[#names + 1] = UserText(u) end
            r.who:SetText(#names > 0 and table.concat(names, ", ") or Loc["Nobody"])
            if inUse then r.who:SetText(r.who:GetText() .. "  |cffffd25a" .. Loc["In use now"] .. "|r") end
            r.edit:SetShown(not editing)
            r.edit:SetScript("OnClick", function()
                P.Edit(kit, id)
                if o.editPage and kit.OpenOptions then kit:OpenOptions(o.editPage) end
            end)
            r.copy:SetScript("OnClick", function()
                local nid = P.New(kit, Unique(kit, (Loc["%s copy"]):format(e.name)), P.Values(kit, id))
                o.renaming = nid
                P.Paint(kit)
            end)
            r.rename:SetShown(not e.builtin)
            r.rename:SetScript("OnClick", function()
                o.renaming, o.renameErr = id, nil
                P.Paint(kit)
            end)
            r.last.text:SetText(e.builtin and Loc["Reset"] or Loc["Delete"])
            r.last:SetWidth(math.max(48, math.floor(r.last.text:GetStringWidth() + 18)))
            r.last:SetAlpha((e.builtin and not P.Changed(kit, id)) and 0.4 or 1)
            r.last:SetScript("OnClick", function()
                if inUse and InCombatLockdown() then
                    kit:Print(Loc["The profile in use can only change out of combat."], true)
                    return
                end
                if e.builtin then
                    if not P.Changed(kit, id) then return end
                    ask = { id = id, kind = "reset" }
                else
                    local to
                    for _, x in ipairs(list) do if x.id ~= id then to = x.id break end end
                    ask = { id = id, kind = "delete", to = to }
                end
                P.Paint(kit)
            end)
            -- Renaming: the name becomes a box.
            if o.renaming == id and not e.builtin then
                r.name:Hide()
                r.nameEdit:Show()
                if not r.nameEdit:HasFocus() then
                    r.nameEdit:SetText(e.name)
                    r.nameEdit:SetFocus()
                    r.nameEdit:HighlightText()
                end
                r.nameEdit:SetScript("OnEnterPressed", function() EndRename(r, id, true) end)
                r.nameEdit:SetScript("OnEscapePressed", function() EndRename(r, id, false) end)
                r.nameEdit:SetScript("OnEditFocusLost", function() if o.renaming == id and not o.renameErr then EndRename(r, id, true) end end)
                if o.renameErr then r.kind:SetText("|cffff6b5c" .. o.renameErr .. "|r") end
            else
                r.name:Show()
                r.nameEdit:Hide()
            end
            y = y + ROW
            if ask and ask.id == id then
                q:ClearAllPoints()
                q:SetPoint("TOPLEFT", 0, -y)
                if ask.kind == "delete" then
                    local hasUsers = #users > 0
                    q.text:SetText(hasUsers and (Loc["Delete %s for all your characters? %s use it. They switch to:"]):format(e.name, table.concat(names, Loc[" and "]))
                        or (Loc["Delete %s for all your characters?"]):format(e.name))
                    q.drop:SetShown(hasUsers)
                    q.yes.text:SetText(Loc["Delete"])
                else
                    q.text:SetText((Loc["Put %s back to how it came? Your changes to it are lost."]):format(e.name))
                    q.drop:Hide()
                    q.yes.text:SetText(Loc["Reset"])
                end
                local qy = 6 + math.ceil(q.text:GetStringHeight()) + 6
                q.drop:ClearAllPoints()
                q.drop:SetPoint("TOPLEFT", 10, -qy)
                if q.drop:IsShown() then q.drop.Paint() end
                q.no:ClearAllPoints()
                q.no:SetPoint("TOPRIGHT", -2, -qy)
                q.yes:ClearAllPoints()
                q.yes:SetPoint("RIGHT", q.no, "LEFT", -6, 0)
                q:SetHeight(qy + 28)
                q:Show()
                y = y + q:GetHeight()
            end
        end
        f:SetHeight(math.max(1, y))
    end
    o.listFrame = f
    f.Paint()
    return f
end

-- The Profiles page (in the kit's "Kit" group).
function P.Settings(kit, S)
    local o = O(kit)
    if not (o and S.window and S.Custom) then
        S.Header(Loc["Profiles"])
        return
    end
    S.Header(Loc["Profiles"], {
        desc = o.tip or Loc["A profile holds some of the kit's settings. Everything else is shared by every profile."],
        actions = { { text = Loc["New profile"], tip = Loc["A new profile with the kit's starting settings, to name and set up. Your kit isn't touched."],
            fn = function()
                local id = P.New(kit, Unique(kit, Loc["New profile"]))
                o.renaming = id
                P.Paint(kit)
            end } },
    })
    S.Subheader(Loc["This character's specs"])
    local specTip = Loc["Each spec uses one profile, and it comes in when you swap specs. In combat the swap waits until the fight's over."]
    S.Custom(Loc["Your specs"], specTip, function(parent, w)
        local f = CreateFrame("Frame", nil, parent)
        f:SetWidth(w)
        local drops = {}
        for g = 1, 2 do
            local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            local drop = UI.Dropdown(f, 200, function() return P.Name(kit, P.SpecOf(kit, g)) end, function(root)
                for _, e in ipairs(P.List(kit)) do
                    root:CreateRadio(e.name, function() return P.SpecOf(kit, g) == e.id end,
                        function() P.SetSpec(kit, g, e.id) end)
                end
            end)
            local pill = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            pill:SetText(Loc["In use now"])
            drops[g] = { label = label, drop = drop, pill = pill }
        end
        local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        note:SetWidth(w)
        note:SetJustifyH("LEFT")
        note:SetText(specTip)
        function f.Paint()
            local dual = P.HasDualSpec()
            local g = Group(kit)
            local y = 0
            for i, d in ipairs(drops) do
                local show = i == 1 or dual
                d.label:SetShown(show)
                d.drop:SetShown(show)
                d.pill:SetShown(show and (i == g or not dual))
                if show then
                    d.label:ClearAllPoints()
                    d.label:SetPoint("TOPLEFT", 0, -(y + 5))
                    d.label:SetText(dual and (Loc["Spec %d"]):format(i) or Loc["Profile"])
                    d.drop:ClearAllPoints()
                    d.drop:SetPoint("TOPLEFT", 80, -y)
                    d.drop.Paint()
                    d.pill:ClearAllPoints()
                    d.pill:SetPoint("LEFT", d.drop, "RIGHT", 10, 0)
                    y = y + 28
                end
            end
            note:ClearAllPoints()
            note:SetPoint("TOPLEFT", 0, -(y + 2))
            f:SetHeight(y + 4 + math.ceil(note:GetStringHeight()))
        end
        f.Paint()
        return f
    end)
    S.Subheader(Loc["All profiles"])
    S.Custom(Loc["All profiles"], Loc["Every profile, shared by all your characters. Edit sets the settings window to that profile; Copy makes a new one from it."],
        function(parent, w) return ListFrame(kit, parent, w) end)
end

-- A line in the kit's right-click menu: the profile of the spec you're in,
-- to change it there and then, and the way to the Profiles page.
function P.Menu(kit, root)
    local o = O(kit)
    if not (o and o.live) then return end
    local g = Group(kit)
    local sub = root:CreateButton((Loc["Profile: %s"]):format(P.Name(kit, P.SpecOf(kit, g))))
    if sub.CreateTitle then
        sub:CreateTitle(P.HasDualSpec() and (Loc["Spec %d uses"]):format(g) or Loc["Profile"])
    end
    for _, e in ipairs(P.List(kit)) do
        sub:CreateRadio(e.name, function() return P.SpecOf(kit, g) == e.id end,
            function() P.SetSpec(kit, g, e.id) end)
    end
    sub:CreateDivider()
    sub:CreateButton(Loc["Profiles..."], function() P.ShowPage(kit) end)
end
