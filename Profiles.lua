local addonName, ns = ...
if ns.kclOlder then return end -- (a newer Kit Class is loaded: it runs this)

---------------------------------------------------------------------------
-- Profiles (from v3, first in Warlock Kit): named sets of some of a kit's
-- settings, one picked for each of your specs (dual spec), and a window of
-- their own to make and set them up in.
--
-- A kit lists the settings a profile holds, and can ship built-in ones:
--   KitClass.Profiles.Attach(kit, {
--     keys    = { "db.tbRows", "char.pinned", "char.picks.c1", ... },
--     presets = { { key = "fireDestro", name = "Fire Destruction",
--                   vals = { ["db.tbRows"] = { ... } } }, ... },
--     tip     = "what a profile holds", in the kit's own words,
--     title   = the window's title, icon = its icon (a texture),
--     sections = fn(kit) -> { { title, hint, make = fn(parent, w, api) }, ... }:
--               the window's editor, the kit's own. make builds a frame w
--               wide with its height set and a Paint() that reads the
--               profile through api (below) and can change its height.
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
-- (db.specUse[character] = { name, [1] = id, [2] = id }) are shared by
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
-- The window edits any profile, in use or not, without touching the kit:
-- changes wait in a draft until Save (Cancel drops them). Saving the
-- profile in use puts it on the kit, out of combat only; any other profile
-- can be saved in combat too. A draft lives until it's saved or dropped,
-- closing the window included, so nothing's lost by closing it.
--
-- api, for the kit's sections:
--   api.Get(path)      the value shown: the draft's, else the profile's
--                      (don't change a table it gives: copy it, then Set)
--   api.Set(path, v)   into the draft (back to the profile's: out of it)
--   api.SetMany({ { path, v }, ... })   several at once (a v can be nil)
--   api.Repaint()      paint the window again (a card that changed what it
--                      shows, or its height, without changing the profile)
--   api.kit, api.Id(), api.InUse(), api.Copy(t), api.UI (the helpers below),
--   api.Tip(owner, title, text), api.Anchor() (the window, for tooltips)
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

-- This character: its key in db.specUse, its name, and the key it had before
-- v5. That was "Name-Realm", but on Forever UnitName gives only the first
-- name and the realm is blank, so two warlocks with the same first name were
-- one entry. Now it's the GUID, as Kit Core v50 keeps it (cdb.who).
local function Me(kit)
    local name = UnitName and UnitName("player") or nil
    local realm = GetRealmName and GetRealmName() or ""
    local old = (name or "?") .. "-" .. (realm or "")
    local id = kit.cdb.who or (kit.Dock and kit.Dock.Who and kit.Dock.Who())
    if not id then
        id = UnitGUID and UnitGUID("player")
        if id and issecretvalue and issecretvalue(id) then id = nil end
    end
    return id or old, name or "?", old
end

local function Uses(kit)
    kit.db.specUse = kit.db.specUse or {}
    return kit.db.specUse
end

local function MyUse(kit)
    local key, name = Me(kit)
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
    local myKey, _, old = Me(kit)
    local out = {}
    for key, u in pairs(Uses(kit)) do
        for g = 1, 2 do
            if u[g] == id and (key ~= old or key == myKey) then out[#out + 1] = { key = key, name = u.name or key, g = g, me = key == myKey } end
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
    local key, name, old = Me(kit)
    if db.specUse and db.specUse[key] then return end
    -- (v5) Already on profiles under the old key: its picks carry over, with
    -- the profile it was really using for the spec it was in, since another
    -- character may have changed the entry they shared. The old entry stays
    -- for the rest of them.
    local was = db.specUse and db.specUse[old]
    if was and cdb.profileInUse then
        local use = { name = name, was[1], was[2] }
        if P.Exists(kit, cdb.profileInUse) then use[cdb.profileGroup or 1] = cdb.profileInUse end
        db.specUse[key] = use
        return
    end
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
    -- window too while it's open (once, a moment after a run of refreshes).
    local refresh = kit.Refresh
    kit.Refresh = function(self, ...)
        local r = { refresh(self, ...) }
        local w = O(self) and O(self).win
        if w and w:IsShown() and not w.queued and C_Timer and C_Timer.After then
            w.queued = true
            C_Timer.After(0.2, function()
                w.queued = nil
                if w:IsShown() then w.Paint() end
            end)
        end
        return unpack(r)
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

local function Badge(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(14, 14)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    UI.GoldEdge(f, 0.8)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.text:SetPoint("CENTER", 0, 0)
    function f.Set(n, live)
        f.text:SetText(tostring(n))
        if live then
            f.bg:SetColorTexture(1, 0.82, 0, 1)
            f.text:SetTextColor(0.06, 0.05, 0.07)
        else
            f.bg:SetColorTexture(0, 0, 0, 0.6)
            f.text:SetTextColor(1, 0.82, 0)
        end
    end
    return f
end

local function Build(kit)
    local o = O(kit)
    local win = UI.Panel("Frame", (kit.prefix or "Kit") .. "ProfilesWindow", UIParent)
    win:SetSize(WIN_W, WIN_H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, win:GetName()) end -- (Esc closes it; a draft stays)
    local W = { sel = nil, draft = {}, kit = kit }
    win.state = W
    local function Anchor() return win end

    -- Head: icon, title, close. Dragged by it.
    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", 4, -4)
    head:SetPoint("TOPRIGHT", -4, -4)
    head:SetHeight(HEAD_H - 4)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() win:StartMoving() end)
    head:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", 8, 0)
    icon:SetTexture(o.icon or "Interface\\Icons\\INV_Misc_Book_09")
    local title = head:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(o.title or ((Loc["%s profiles"]):format(kit.name or "")))
    local close = CreateFrame("Button", nil, head, "UIPanelCloseButton")
    close:SetPoint("RIGHT", 0, 0)
    close:SetScript("OnClick", function() win:Hide() end)
    local headLine = win:CreateTexture(nil, "BORDER")
    headLine:SetPoint("TOPLEFT", 4, -HEAD_H)
    headLine:SetPoint("TOPRIGHT", -4, -HEAD_H)
    headLine:SetHeight(1)
    headLine:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)

    -- The strip: which profile each of your specs uses.
    local strip = CreateFrame("Frame", nil, win)
    strip:SetPoint("TOPLEFT", 4, -HEAD_H - 1)
    strip:SetPoint("TOPRIGHT", -4, -HEAD_H - 1)
    strip:SetHeight(STRIP_H)
    local stripBg = strip:CreateTexture(nil, "BACKGROUND")
    stripBg:SetAllPoints()
    stripBg:SetColorTexture(0, 0, 0, 0.35)
    local specs = {}
    local x = PAD
    for g = 1, 2 do
        local s = {}
        s.label = strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s.label:SetPoint("LEFT", x, 0)
        s.label:SetText(P.HasDualSpec() and (Loc["Spec %d"]):format(g) or Loc["Profile"])
        s.drop = UI.Dropdown(strip, 180, function() return P.Name(kit, P.SpecOf(kit, g)) end, function(root)
            for _, e in ipairs(P.List(kit)) do
                root:CreateRadio(e.name, function() return P.SpecOf(kit, g) == e.id end,
                    function() P.SetSpec(kit, g, e.id) end)
            end
        end)
        s.drop:SetPoint("LEFT", s.label, "RIGHT", 8, 0)
        s.tag = CreateFrame("Frame", nil, strip)
        s.tag:SetSize(46, 14)
        s.tag:SetPoint("LEFT", s.drop, "RIGHT", 6, 0)
        local tb = s.tag:CreateTexture(nil, "BACKGROUND")
        tb:SetAllPoints()
        tb:SetColorTexture(1, 0.82, 0, 1)
        local tt = s.tag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tt:SetPoint("CENTER")
        tt:SetText(Loc["active"])
        tt:SetTextColor(0.06, 0.05, 0.07)
        s.tag:SetScript("OnEnter", function(self) UI.Tip(self, Loc["active"], Loc["The spec you're in now."], Anchor) end)
        s.tag:SetScript("OnLeave", function() GameTooltip:Hide() end)
        s.tag:EnableMouse(true)
        specs[g] = s
        x = x + 300
    end
    local stripHint = strip:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    stripHint:SetPoint("RIGHT", -PAD, 0)
    stripHint:SetWidth(200)
    stripHint:SetJustifyH("RIGHT")
    stripHint:SetText(Loc["Each spec uses one profile. It comes in when you swap specs."])

    local top = HEAD_H + 1 + STRIP_H

    -- The list, down the left.
    local left = CreateFrame("Frame", nil, win)
    left:SetPoint("TOPLEFT", 4, -top)
    left:SetPoint("BOTTOMLEFT", 4, 4)
    left:SetWidth(LIST_W)
    local leftBg = left:CreateTexture(nil, "BACKGROUND")
    leftBg:SetAllPoints()
    leftBg:SetColorTexture(0, 0, 0, 0.3)
    local leftLine = left:CreateTexture(nil, "BORDER")
    leftLine:SetPoint("TOPRIGHT")
    leftLine:SetPoint("BOTTOMRIGHT")
    leftLine:SetWidth(1)
    leftLine:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.25)
    local newBtn = UI.GoldButton(left, Loc["+ New"], 22, 84)
    newBtn:SetPoint("BOTTOMLEFT", 10, 10)
    local copyBtn = UI.GoldButton(left, Loc["Copy"], 22, 84)
    copyBtn:SetPoint("BOTTOMRIGHT", -10, 10)
    local listHint = left:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    listHint:SetPoint("BOTTOMLEFT", 12, 40)
    listHint:SetPoint("BOTTOMRIGHT", -12, 40)
    listHint:SetJustifyH("LEFT")
    listHint:SetText(Loc["Numbers show which of your specs use a profile; gold is the spec you're in."])
    local lsf, lchild = UI.Scroll(left)
    lsf:SetPoint("TOPLEFT", 0, -6)
    lsf:SetPoint("BOTTOMRIGHT", -10, 82)
    lsf.w, lsf.h = LIST_W - 10, WIN_H - top - 4 - 6 - 82
    local heads, rows = {}, {}
    local function Head(i)
        if not heads[i] then
            local h = lchild:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            heads[i] = h
        end
        return heads[i]
    end
    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Button", nil, lchild)
        r:SetHeight(ROW_H)
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetColorTexture(1, 0.82, 0, 0.1)
        r.bar = r:CreateTexture(nil, "BORDER")
        r.bar:SetPoint("TOPLEFT")
        r.bar:SetPoint("BOTTOMLEFT")
        r.bar:SetWidth(2)
        r.bar:SetColorTexture(1, 0.82, 0, 1)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.08)
        r.b2 = Badge(r)
        r.b2:SetPoint("RIGHT", -6, 0)
        r.b1 = Badge(r)
        r.b1:SetPoint("RIGHT", r.b2, "LEFT", -3, 0)
        r.changed = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.changed:SetText(Loc["changed"])
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", 12, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        rows[i] = r
        return r
    end

    -- The right: the profile, its settings, Save and Cancel.
    local right = CreateFrame("Frame", nil, win)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", PAD, -10)
    right:SetPoint("BOTTOMRIGHT", -PAD, 4)
    local nameText = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    nameText:SetPoint("TOPLEFT", 0, -4)
    nameText:SetJustifyH("LEFT")
    local nameEdit = CreateFrame("EditBox", nil, right)
    nameEdit:SetSize(260, 24)
    nameEdit:SetPoint("TOPLEFT", -4, 0)
    nameEdit:SetAutoFocus(false)
    nameEdit:SetFontObject("GameFontNormalLarge")
    nameEdit:SetTextInsets(6, 6, 0, 0)
    nameEdit:SetMaxLetters(32)
    UI.Well(nameEdit, 0.7)
    nameEdit:Hide()
    local builtTag = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    builtTag:SetText(Loc["Built-in"])
    local resetBtn = UI.GoldButton(right, Loc["Reset"], 22)
    resetBtn:SetPoint("TOPRIGHT", 0, -2)
    local deleteBtn = UI.GoldButton(right, Loc["Delete"], 22)
    deleteBtn:SetPoint("TOPRIGHT", 0, -2)
    local renameBtn = UI.GoldButton(right, Loc["Rename"], 22)
    renameBtn:SetPoint("RIGHT", deleteBtn, "LEFT", -6, 0)
    local nameErr = right:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
    nameErr:SetPoint("TOPLEFT", 0, -30)
    nameErr:SetJustifyH("LEFT")
    local usedBy = right:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    usedBy:SetPoint("TOPLEFT", 0, -34)
    usedBy:SetPoint("RIGHT", 0, 0)
    usedBy:SetJustifyH("LEFT")
    local status = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", usedBy, "BOTTOMLEFT", 0, -4)
    status:SetPoint("RIGHT", 0, 0)
    status:SetJustifyH("LEFT")

    -- Foot: the draft, Cancel and Save.
    local foot = CreateFrame("Frame", nil, right)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(FOOT_H)
    local footLine = foot:CreateTexture(nil, "BORDER")
    footLine:SetPoint("TOPLEFT")
    footLine:SetPoint("TOPRIGHT")
    footLine:SetHeight(1)
    footLine:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.25)
    local saveBtn = UI.GoldButton(foot, Loc["Save"], 24, 90)
    saveBtn:SetPoint("RIGHT", 0, -2)
    local cancelBtn = UI.GoldButton(foot, Loc["Cancel"], 24, 90)
    cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)
    local footNote = foot:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footNote:SetPoint("LEFT", 0, -2)
    footNote:SetPoint("RIGHT", cancelBtn, "LEFT", -10, 0)
    footNote:SetJustifyH("LEFT")

    -- The kit's sections, in cards, scrolling.
    local sf, child = UI.Scroll(right)
    sf:SetPoint("TOPLEFT", 0, -78)
    sf:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", -12, 8)
    sf.w = WIN_W - 4 - LIST_W - 2 * PAD - 12
    sf.h = (WIN_H - top - 10 - 4) - 78 - (FOOT_H + 8)
    local cards = {}

    -- What the sections see.
    local api = { kit = kit, Copy = Copy, UI = UI, Anchor = Anchor }
    local Paint
    local function Base() return P.Values(kit, W.sel) end
    function api.Id() return W.sel end
    function api.InUse() return W.sel == kit.cdb.profileInUse end
    -- (a setting the profile doesn't set reads as the kit's default)
    function api.Get(path)
        local e = W.draft[path]
        if e then return Resolved(kit, path, e.v) end
        local b = W.base and W.base[path]
        return Resolved(kit, path, b and b.v)
    end
    local function SetOne(base, path, v)
        local b = base[path]
        if SameAt(kit, path, v, b and b.v) then W.draft[path] = nil else W.draft[path] = { v = Copy(v) } end
    end
    function api.Set(path, v)
        SetOne(Base(), path, v)
        Paint()
    end
    function api.SetMany(list)
        local base = Base()
        for _, pv in ipairs(list) do SetOne(base, pv[1], pv[2]) end
        Paint()
    end
    function api.Tip(owner, t, text) UI.Tip(owner, t, text, Anchor) end
    -- Paint the whole window again (a section that changed what it shows,
    -- or its height, without changing the profile).
    function api.Repaint() Paint() end
    for i, s in ipairs(o.sections and o.sections(kit) or {}) do
        local card = CreateFrame("Frame", nil, child)
        local bg = card:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.3)
        UI.GoldEdge(card, 0.25)
        card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        card.title:SetPoint("TOPLEFT", CARD_PAD, -CARD_PAD + 2)
        card.title:SetText(s.title or "")
        card.hint = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        card.hint:SetPoint("LEFT", card.title, "RIGHT", 10, 0)
        card.hint:SetPoint("RIGHT", card, "RIGHT", -CARD_PAD, 0)
        card.hint:SetJustifyH("LEFT")
        card.hint:SetWordWrap(false)
        card.hint:SetText(s.hint or "")
        cards[i] = card
        card.make = s.make
    end

    -- A question over the window: text, an optional dropdown, and buttons
    -- ({ label, fn }; Esc or a click outside is the last one).
    local veil = CreateFrame("Frame", nil, win)
    veil:SetAllPoints()
    veil:SetFrameLevel(win:GetFrameLevel() + 50)
    veil:EnableMouse(true)
    local veilBg = veil:CreateTexture(nil, "BACKGROUND")
    veilBg:SetAllPoints()
    veilBg:SetColorTexture(0, 0, 0, 0.55)
    veil:Hide()
    local box = UI.Panel("Frame", nil, veil)
    box:SetPoint("CENTER", 0, 40)
    box:SetSize(380, 120)
    box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    box.text:SetPoint("TOPLEFT", 16, -16)
    box.text:SetWidth(348)
    box.text:SetJustifyH("LEFT")
    box.sub = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.sub:SetJustifyH("LEFT")
    box.sub:SetWidth(348)
    box.btns = {}
    local askDrop, askPick
    box.drop = UI.Dropdown(box, 200, function() return askPick and P.Name(kit, askPick) or "" end, function(root)
        for _, e in ipairs(P.List(kit)) do
            if e.id ~= W.sel then
                root:CreateRadio(e.name, function() return askPick == e.id end,
                    function() askPick = e.id box.drop.Paint() end)
            end
        end
    end)
    local function Ask(text, sub, buttons, withDrop)
        box.text:SetText(text)
        local y = 16 + math.ceil(box.text:GetStringHeight()) + 10
        box.sub:ClearAllPoints()
        box.sub:SetPoint("TOPLEFT", 16, -y)
        box.sub:SetText(sub or "")
        box.sub:SetShown(sub ~= nil)
        if sub then y = y + math.ceil(box.sub:GetStringHeight()) + 8 end
        box.drop:ClearAllPoints()
        box.drop:SetPoint("TOPLEFT", 16, -y)
        box.drop:SetShown(withDrop and true or false)
        if withDrop then
            box.drop.Paint()
            y = y + 30
        end
        for _, b in ipairs(box.btns) do b:Hide() end
        local prev
        for i = #buttons, 1, -1 do
            local spec = buttons[i]
            local b = box.btns[i] or UI.GoldButton(box, "", 22, 96)
            box.btns[i] = b
            b.text:SetText(spec[1])
            b:ClearAllPoints()
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("BOTTOMRIGHT", -16, 14) end
            b:SetScript("OnClick", function() veil:Hide() spec[2]() end)
            b:Show()
            prev = b
        end
        box:SetHeight(y + 50)
        veil.cancel = buttons[#buttons][2]
        veil:Show()
    end
    veil:SetScript("OnMouseDown", function() veil:Hide() if veil.cancel then veil.cancel() end end)
    box:EnableMouse(true)
    win:SetScript("OnHide", function()
        veil:Hide()
        if nameEdit:IsShown() then nameEdit:ClearFocus() nameEdit:Hide() W.renaming = false end
    end)

    -- With a draft, first ask whether to save it.
    local function Dirty() return next(W.draft) ~= nil end
    local function Save()
        if not Dirty() then return true end
        if P.Save(kit, W.sel, W.draft) then
            W.draft = {}
            Paint()
            return true
        end
        return false
    end
    local function Guard(fn)
        if not Dirty() then fn() return end
        Ask((Loc["Save your changes to %s?"]):format(P.Name(kit, W.sel)), nil, {
            { Loc["Save"], function() if Save() then fn() end end },
            { Loc["Don't save"], function() W.draft = {} fn() end },
            { Loc["Cancel"], function() end },
        })
    end
    local function Select(id)
        W.sel, W.draft, W.renaming, W.nameErr = id, {}, false, nil
        nameEdit:Hide()
        sf.bar:SetValue(0)
        Paint()
    end
    W.Select = function(id) Guard(function() Select(id) end) end

    local function StartRename()
        W.renaming, W.nameErr = true, nil
        nameEdit:SetText(P.Name(kit, W.sel))
        nameEdit:Show()
        nameEdit:SetFocus()
        nameEdit:HighlightText()
        Paint()
    end
    local function EndRename(keep)
        if not W.renaming then return end
        if keep then
            local err = P.Rename(kit, W.sel, nameEdit:GetText())
            if err then
                W.nameErr = err
                Paint()
                nameEdit:SetFocus()
                return
            end
        end
        W.renaming, W.nameErr = false, nil
        nameEdit:ClearFocus()
        nameEdit:Hide()
        Paint()
    end
    nameEdit:SetScript("OnEnterPressed", function() EndRename(true) end)
    nameEdit:SetScript("OnEscapePressed", function() EndRename(false) end)
    nameEdit:SetScript("OnEditFocusLost", function() if W.renaming and not W.nameErr then EndRename(true) end end)
    renameBtn:SetScript("OnClick", StartRename)

    newBtn:SetScript("OnClick", function()
        Guard(function()
            local id = P.New(kit, Unique(kit, Loc["New profile"]))
            Select(id)
            StartRename()
        end)
    end)
    newBtn:SetScript("OnEnter", function(self) UI.Tip(self, Loc["New profile"], Loc["A new profile with the kit's starting settings. Name it, set it up, Save. Your kit isn't touched."], Anchor) end)
    newBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    copyBtn:SetScript("OnClick", function()
        Guard(function()
            local id = P.New(kit, Unique(kit, (Loc["%s copy"]):format(P.Name(kit, W.sel))), P.Values(kit, W.sel))
            Select(id)
            StartRename()
        end)
    end)
    copyBtn:SetScript("OnEnter", function(self) UI.Tip(self, Loc["Copy"], Loc["A new profile with the same settings as the one shown."], Anchor) end)
    copyBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    deleteBtn:SetScript("OnClick", function()
        local id = W.sel
        if id == kit.cdb.profileInUse and InCombatLockdown() then
            kit:Print(Loc["The profile in use can only change out of combat."], true)
            return
        end
        local users = P.Users(kit, id)
        local names = {}
        for _, u in ipairs(users) do names[#names + 1] = UserText(u) end
        askPick = nil
        for _, e in ipairs(P.List(kit)) do if e.id ~= id then askPick = e.id break end end
        local sub = #users > 0 and (Loc["%s use it. They switch to:"]):format(table.concat(names, Loc[" and "])) or nil
        Ask((Loc["Delete %s for all your characters?"]):format(P.Name(kit, id)), sub, {
            { Loc["Delete"], function()
                if P.Delete(kit, id, askPick) then
                    W.draft = {}
                    Select(P.SpecOf(kit, Group(kit)))
                end
            end },
            { Loc["Keep it"], function() end },
        }, #users > 0)
    end)
    resetBtn:SetScript("OnClick", function()
        local id = W.sel
        if not P.Changed(kit, id) and not Dirty() then return end
        Ask((Loc["Put %s back to how it came? Your changes to it are lost."]):format(P.Name(kit, id)), nil, {
            { Loc["Reset"], function() if P.Reset(kit, id) then W.draft = {} Paint() end end },
            { Loc["Keep it"], function() end },
        })
    end)
    resetBtn:SetScript("OnEnter", function(self) UI.Tip(self, Loc["Reset"], Loc["Put this built-in profile back to how it came."], Anchor) end)
    resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    saveBtn:SetScript("OnClick", function() Save() end)
    cancelBtn:SetScript("OnClick", function() W.draft = {} Paint() end)

    function Paint()
        if not win:IsShown() then return end
        if not (W.sel and P.Exists(kit, W.sel)) then
            W.sel, W.draft = P.SpecOf(kit, Group(kit)), {}
        end
        W.base = Base()
        -- (draft entries the profile has come round to aren't changes any more)
        for path, e in pairs(W.draft) do
            local b = W.base[path]
            if SameAt(kit, path, e.v, b and b.v) then W.draft[path] = nil end
        end
        local g = Group(kit)
        local dual = P.HasDualSpec()
        local inUse = kit.cdb.profileInUse
        for i, s in ipairs(specs) do
            local show = i == 1 or dual
            s.label:SetShown(show)
            s.drop:SetShown(show)
            s.drop.Paint()
            s.tag:SetShown(show and dual and i == g)
        end

        -- The list.
        local y, ri, hi = -4, 0, 0
        local list = P.List(kit)
        local lw = lsf.Size()
        local lastBuiltin
        for _, e in ipairs(list) do
            if e.builtin ~= lastBuiltin then
                lastBuiltin = e.builtin
                hi = hi + 1
                local h = Head(hi)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 12, y - 6)
                h:SetText(e.builtin and Loc["BUILT-IN"] or Loc["YOURS"])
                h:Show()
                y = y - 24
            end
            ri = ri + 1
            local r = Row(ri)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:SetWidth(lw)
            local sel = e.id == W.sel
            r.sel:SetShown(sel)
            r.bar:SetShown(sel)
            r.name:SetText(e.name)
            if sel then r.name:SetTextColor(1, 0.82, 0) else r.name:SetTextColor(0.85, 0.82, 0.74) end
            local b = {}
            for gg = 1, dual and 2 or 1 do
                if P.SpecOf(kit, gg) == e.id then b[#b + 1] = gg end
            end
            r.b1:Hide() r.b2:Hide()
            local slots = { r.b2, r.b1 }
            for i = #b, 1, -1 do
                local badge = slots[#b - i + 1]
                badge.Set(b[i], b[i] == g)
                badge:Show()
            end
            local rightEdge = (#b == 2 and r.b1) or (#b == 1 and r.b2) or nil
            local ch = e.builtin and P.Changed(kit, e.id)
            r.changed:SetShown(ch and true or false)
            r.changed:ClearAllPoints()
            if rightEdge then r.changed:SetPoint("RIGHT", rightEdge, "LEFT", -4, 0) else r.changed:SetPoint("RIGHT", -6, 0) end
            r.name:ClearAllPoints()
            r.name:SetPoint("LEFT", 12, 0)
            r.name:SetPoint("RIGHT", ch and r.changed or rightEdge or r, ch and "LEFT" or (rightEdge and "LEFT" or "RIGHT"), -4, 0)
            r:SetScript("OnClick", function() if e.id ~= W.sel then W.Select(e.id) end end)
            r:Show()
            y = y - ROW_H
        end
        for i = ri + 1, #rows do rows[i]:Hide() end
        for i = hi + 1, #heads do heads[i]:Hide() end
        lchild:SetHeight(-y + 6)
        lsf.Update()

        -- The profile's head.
        local builtin = P.Builtin(kit, W.sel)
        nameText:SetText(P.Name(kit, W.sel))
        nameText:SetShown(not W.renaming)
        builtTag:ClearAllPoints()
        builtTag:SetPoint("LEFT", nameText, "RIGHT", 10, 0)
        builtTag:SetShown(builtin and not W.renaming)
        renameBtn:SetShown(not builtin and not W.renaming)
        deleteBtn:SetShown(not builtin and not W.renaming)
        resetBtn:SetShown(builtin)
        resetBtn.SetOn(P.Changed(kit, W.sel) or Dirty())
        nameErr:SetText(W.nameErr or "")
        nameErr:SetShown(W.nameErr ~= nil)
        local users = P.Users(kit, W.sel)
        if #users > 0 then
            local names = {}
            for _, u in ipairs(users) do names[#names + 1] = UserText(u) end
            usedBy:SetText((Loc["Used by %s"]):format(table.concat(names, " · ")))
        else
            usedBy:SetText(Loc["Not used by a spec yet. Pick it for one at the top."])
        end
        usedBy:SetShown(W.nameErr == nil)
        local live = W.sel == inUse
        if live and InCombatLockdown() then
            status:SetText(Loc["On your kit now. In combat: saving waits until the fight's over."])
            status:SetTextColor(1, 0.45, 0.4)
        elseif live then
            status:SetText(Loc["On your kit now: saving puts your changes on it, and picks you make on the kit save here too."])
            status:SetTextColor(0.89, 0.81, 0.56)
        else
            status:SetText(Loc["Not on your kit right now: saving changes the profile only."])
            status:SetTextColor(0.64, 0.61, 0.53)
        end

        -- The sections.
        local cw = sf.Size()
        local cy = 0
        for _, card in ipairs(cards) do
            -- (moved only when its spot changes: a card re-anchored while
            -- one of its sliders is being dragged can drop the drag)
            if card.atY ~= cy then
                card.atY = cy
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", 0, -cy)
            end
            card:SetWidth(cw)
            if not card.body and card.make then
                card.body = card.make(card, cw - 2 * CARD_PAD, api)
                card.body:SetPoint("TOPLEFT", CARD_PAD, -CARD_PAD - 20)
            end
            if card.body and card.body.Paint then card.body.Paint() end
            local h = CARD_PAD + 20 + (card.body and card.body:GetHeight() or 0) + CARD_PAD
            card:SetHeight(h)
            cy = cy + h + CARD_GAP
        end
        child:SetHeight(math.max(1, cy - CARD_GAP))
        sf.Update()

        -- The foot.
        local dirty = Dirty()
        local blocked = live and InCombatLockdown()
        saveBtn.SetOn(dirty and not blocked)
        cancelBtn.SetOn(dirty)
        if dirty and blocked then
            footNote:SetText(Loc["Unsaved changes. Save once you're out of combat."])
        elseif dirty then
            footNote:SetText(Loc["Unsaved changes."])
        else
            footNote:SetText("")
        end
    end
    win.Paint = Paint
    win:SetScript("OnShow", function() Paint() end)
    return win
end

-- Open the window on a profile (the one in use without).
function P.Open(kit, id)
    local o = O(kit)
    if not (o and o.live) then return end
    o.win = o.win or Build(kit)
    local win = o.win
    win:Show()
    win:Raise()
    if id then win.state.Select(id)
    elseif not win.state.sel then win.state.sel = kit.cdb.profileInUse win.Paint() end
end

function P.Toggle(kit)
    local o = O(kit)
    if o and o.win and o.win:IsShown() then o.win:Hide() else P.Open(kit) end
end

function P.Paint(kit)
    local o = O(kit)
    if o and o.win and o.win:IsShown() then o.win.Paint() end
    if o and o.settingsFrame and o.settingsFrame:IsVisible() then o.settingsFrame.Paint() end
end

---------------------------------------------------------------------------
-- The kit's settings window and right-click menu
---------------------------------------------------------------------------

-- The Profiles page: which profile each spec uses, and the way to the window.
function P.Settings(kit, S)
    local o = O(kit)
    S.Header(Loc["Profiles"])
    if not (S.window and S.Custom) then return end
    local tip = (o.tip and (o.tip .. " ") or "") .. Loc["Each spec uses one profile, and it comes in when you swap specs. Profiles are shared by all your characters."]
    S.Custom(Loc["Your specs"], tip, function(parent, w)
        local f = CreateFrame("Frame", nil, parent)
        f:SetWidth(w)
        local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        note:SetPoint("TOPLEFT", 0, 0)
        note:SetWidth(w)
        note:SetJustifyH("LEFT")
        note:SetText(tip)
        local drops = {}
        for g = 1, 2 do
            local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            local drop = UI.Dropdown(f, 200, function() return P.Name(kit, P.SpecOf(kit, g)) end, function(root)
                for _, e in ipairs(P.List(kit)) do
                    root:CreateRadio(e.name, function() return P.SpecOf(kit, g) == e.id end,
                        function() P.SetSpec(kit, g, e.id) end)
                end
            end)
            drops[g] = { label = label, drop = drop }
        end
        local open = UI.GoldButton(f, Loc["Open the profile window"], 24)
        open:SetScript("OnClick", function() P.Open(kit) end)
        local more = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        more:SetWidth(w)
        more:SetJustifyH("LEFT")
        more:SetText(Loc["Make, copy, rename and set up profiles there, in use or not. Also in the kit's right-click menu."])
        function f.Paint()
            local dual = P.HasDualSpec()
            local g = Group(kit)
            local y = math.ceil(note:GetStringHeight()) + 12
            for i, d in ipairs(drops) do
                local show = i == 1 or dual
                d.label:SetShown(show)
                d.drop:SetShown(show)
                if show then
                    d.label:ClearAllPoints()
                    d.label:SetPoint("TOPLEFT", 0, -(y + 5))
                    d.label:SetText(dual and ((Loc["Spec %d"]):format(i) .. ((i == g) and (" (" .. Loc["active"] .. ")") or "")) or Loc["Profile"])
                    d.drop:ClearAllPoints()
                    d.drop:SetPoint("TOPLEFT", 110, -y)
                    d.drop.Paint()
                    y = y + 30
                end
            end
            open:ClearAllPoints()
            open:SetPoint("TOPLEFT", 0, -(y + 4))
            more:ClearAllPoints()
            more:SetPoint("TOPLEFT", 0, -(y + 36))
            f:SetHeight(y + 36 + math.ceil(more:GetStringHeight()) + 4)
        end
        o.settingsFrame = f
        f.Paint()
        return f
    end)
end

-- A line in the kit's right-click menu: the profile of the spec you're in,
-- to change it there and then, and the way to the window.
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
    sub:CreateButton(Loc["Profiles..."], function() P.Open(kit) end)
end
