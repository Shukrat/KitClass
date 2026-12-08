local addonName, ns = ...
if ns.kclOlder then return end -- (a newer Kit Class is loaded: it runs this)

---------------------------------------------------------------------------
-- Cooldown bar (from Warlock Kit, where it started): a row of icons for a
-- class's longer cooldowns (Warlock Kit's Soul Fire, Inferno and soulstone,
-- Mage Kit's Presence of Mind, Ice Block and mana gem...), each with a swipe
-- and its time left, in the kit's round gold ring.
--
-- Two ways to show them (Show the icons): only while they're cooling down,
-- an icon coming in as you use the spell and going (with a flash) once it's
-- ready again; or always, ready ones bright and cooling ones swiped. Which
-- cooldowns, and their order, are yours: in the settings (Which cooldowns)
-- tick them in the list and drag the icons in the bar's preview beside it.
-- "Soonest ready first" sorts them by time left instead. The test bar
-- (Move) shows just what the bar will, and only moves.
--
-- In combat Forever hides your cooldowns from addons (the times are
-- secret), so the bar doesn't read them there: it keeps its own record.
-- Casting one of these spells (your own casts can always be read) starts
-- its timer for the length the kit last read for it out of combat (talents
-- included: Decimation's shorter Soul Fire, say), or classic's length until
-- it has. A spell that finishes others' cooldowns (Cold Snap) clears theirs
-- as you cast it. Out of combat, and as each fight ends, the record is put
-- right from the game's own times, so a cooldown used before a /reload, a
-- login or anything the kit missed is right again as soon as it can look.
-- The record is kept over a /reload.
--
-- Off to start (Show the cooldown bar). Placed on Kit Core's grid like the
-- target bar: "Show a test bar to move it" in the settings, Move
-- everything, or the kit's "cooldowns move" slash command.
--
-- The kit's own buttons use the same record for their swipes in a fight
-- (CD.PaintSpell, CD.PaintItem, and CD.SpellTimes for a drawer's choices),
-- bar on or off.
--
-- Everything goes by spell and item ID, so it works in any game language.
--
-- A kit uses it with KitClass.Cooldowns.Attach(kit, opts) after Kit Core's
-- NewKit, which gives back the kit's bar (CD below). The kit then calls
-- CD.Apply(kit) as it refreshes, CD.Settings(kit, S) where the settings go
-- and CD.Slash(kit, rest) for its slash command. opts:
--   list   the cooldowns, in the bar's starting order: {
--            key     the kit's name for it (kept in the saved settings)
--            name    English, used until the game has the spell's name
--            label   its name as shown, in the kit's words (an item's)
--            ids     a spell: every rank's ID, best first
--            items   or an item (a soulstone, a mana gem): every rank as
--                    { item = item ID, spell = the spell that makes it },
--                    lowest first; the best you carry (or can make) shows
--            uses    an item's: the spells it casts when used (the kit
--                    learns any other the first time it sees one used)
--            len     the cooldown in seconds as classic has it, until the
--                    kit has read the real one
--            on      on the bar to start with
--            resets  keys whose cooldowns this one finishes (Cold Snap)
--          }
--   tip    the "Show the cooldown bar" tooltip, in the kit's words (its
--          cooldowns by name); a general one otherwise
--   slash  the kit's slash command ("/wk"), for its chat lines
-- Saved in kit.db.cd* (the bar's settings) and kit.cdb.cd* (the record),
-- the same keys Warlock Kit's own copy uses, so a kit moving onto this one
-- keeps its settings. The art is the kit's own media (ring_slot_*,
-- circle_mask, glow_ring, glow_square), as the kits ship it.
---------------------------------------------------------------------------

local K = ns.Class
local L = K.L
local CDS = K.Cooldowns or {}
K.Cooldowns = CDS
CDS.kits = CDS.kits or {} -- [kit] = its bar

local issecret = issecretvalue or function() return false end

-- Kit Core's helpers, the newest loaded (looked up as they're used).
local U = setmetatable({}, { __index = function(_, k) local u = K.U() return u and u[k] end })

local GCD = 1.6      -- this long or shorter is the global cooldown, not the spell's own
local GRACE = 1.5    -- a cooldown the kit just started isn't cleared by the game saying "ready" this soon after
local FLASH = 0.8    -- how long the ready flash lasts
local FADE = 0.2     -- icons fade in and out over this
local GLOW_MUL = 1.6 -- the flash's size against the icon (as the kit's reminder glows)
local HOME = { 0, -230 }
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local GOLD = { 0.78, 0.64, 0.3, 0.9 } -- the kits' gold edge (each kit's ns.EDGE_COLOR)
local BOX_PAD = 8

-- The settings' Which cooldowns: the list and the preview under it.
local PV_LINE = 22   -- a line of the list
local PV_GAP = 12    -- between the list's two columns
local PV_SEC = 10    -- between the list and the preview under it
local PV_PAD = 10    -- inside the preview's box, round the bar
local PV_HEAD = 18   -- the words over the list and the box
local PV_MAX = 260   -- the box grows for a column of icons, up to this tall

local function Whole(v, lo, hi, def)
    v = tonumber(v)
    if not v then return def end
    return math.max(lo, math.min(hi, math.floor(v + 0.5)))
end

local function Num(v) return type(v) == "number" and not issecret(v) and v or nil end

-- The game's times, when it shows them: start, duration, enable. Nil when a
-- fight hides them (or there's nothing to read).
local function Open(s, d, e)
    if issecret(s) or issecret(d) or issecret(e) then return nil end
    if type(s) ~= "number" or type(d) ~= "number" then return nil end
    return s, d, e
end

local function Fmt(left)
    if left < 3 then return ("%.1f"):format(left) end
    if left < 60 then return tostring(math.ceil(left)) end
    local m = math.floor(left / 60 + 0.5)
    if m < 60 then return m .. "m" end
    return math.floor(left / 3600 + 0.5) .. "h"
end

local function Span(o, n) return n * o.size + math.max(0, n - 1) * o.gap end

-- Each icon's middle from the bar's middle: n icons in a bar with room for
-- N, from its middle, start or end.
local function Spot(o, i, n, N)
    local full, used = Span(o, N), Span(o, n)
    local from = (o.grow == "start" and 0) or (o.grow == "end" and (full - used)) or (full - used) / 2
    local along = -full / 2 + from + (i - 1) * (o.size + o.gap) + o.size / 2
    if o.column then return 0, -along end
    return along, 0
end

-- Which of n spots a point (in the bar's units, from its middle) is over.
local function SpotAt(o, x, y, n)
    local along = o.column and -y or x
    local full = Span(o, n)
    local i = math.floor((along + full / 2 + o.gap / 2) / (o.size + o.gap)) + 1
    return math.max(1, math.min(n, i))
end

local function GoldLines(f, a)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then t:SetWidth(1) else t:SetHeight(1) end
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], a)
    end
end

-- The cursor in a frame's own units, from its middle.
local function CursorIn(frame)
    local cx, cy = frame:GetCenter()
    local s = frame:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    return mx / s - (cx or 0), my / s - (cy or 0)
end

-- A dark panel with the gold tooltip edge, like the kits' drawers.
local function Panel(kind, name, parent)
    local ok, f = pcall(CreateFrame, kind or "Frame", name, parent, "BackdropTemplate")
    if not ok or not f then f = CreateFrame(kind or "Frame", name, parent) end
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.03, 0.04, 0.06, 0.92)
        f:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], GOLD[4])
    else
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(0.03, 0.04, 0.06, 0.92)
    end
    return f
end

---------------------------------------------------------------------------
-- One kit's bar. Everything below is the kit's own (its list, record, bar
-- and settings), so one copy of this file serves any kit.
---------------------------------------------------------------------------

local function New(kit, cfg)
    local CD = {}
    local LIST = cfg.list or {}
    local BY = {}
    for i, def in ipairs(LIST) do
        def.index = i
        BY[def.key] = def
    end
    CD.LIST = LIST
    local SLASH = cfg.slash or ("/" .. tostring(kit.key or "kit"))
    local MOVER = tostring(kit.key or kit.prefix or "kit") .. "_cooldowns" -- (Kit Core's grid, as the kit's own pieces)

    -- What the kit knows and has seen (rebuilt by Scan).
    local best = {}    -- [key] = the spell ID you know (best rank), or an item's ID
    local useOf = {}   -- [spell ID cast] = key
    local itemKey = {} -- [an item's ID, every rank] = key (soulstones, mana gems)
    local cooling = {} -- [key] = true while it was cooling at the last look (for the ready flash)
    local flashAt = {} -- [key] = when it came ready
    local lastCast     -- { id, t }: your last cast, for learning an item's use spell
    local rec          -- [key] = { start, duration }: kit.cdb.cdRec, the kit's own record

    local holder, driver, icons, lookSig
    local testing = {}
    CD.testing = testing

    local function Opts()
        local db = kit.db
        local grow = db.cdGrow
        if grow ~= "start" and grow ~= "end" then grow = "middle" end
        return {
            show = db.cdShow == true,
            always = db.cdMode == "always",
            soonest = db.cdSort == "soonest",
            flash = db.cdFlash ~= false,
            size = Whole(db.cdSize, 20, 64, 32),
            gap = Whole(db.cdGap, 0, 24, 4),
            square = db.cdShape == "square",
            border = db.cdBorder ~= false,
            column = db.cdLayout == "column",
            grow = grow,
            swipe = db.cdSwipe ~= false,
            time = db.cdTime ~= false,
            scale = Whole(db.cdScale, 50, 200, 100) / 100,
        }
    end

    -- The game's own name for it, in the player's language (English until
    -- the game has it).
    local function Label(def)
        if def.label then return def.label end
        local n = U.SpellName(best[def.key] or (def.ids and def.ids[1]))
        if type(n) ~= "string" or n == "" or issecret(n) then return def.name end
        return n
    end
    CD.Label = function(key) return BY[key] and Label(BY[key]) end

    local function Wanted(db, key)
        local v = db.cdOn and db.cdOn[key]
        if v == nil then v = BY[key].on end
        return v and true or false
    end

    -- Your order: the keys you've set, then any others in the list's order.
    local function Order(db)
        local out, seen = {}, {}
        for _, k in ipairs(type(db.cdOrder) == "table" and db.cdOrder or {}) do
            if BY[k] and not seen[k] then out[#out + 1] = k seen[k] = true end
        end
        for _, def in ipairs(LIST) do
            if not seen[def.key] then out[#out + 1] = def.key end
        end
        return out
    end

    -- The ones the bar can show, in your order: ticked, and known (the test
    -- bar and the settings' preview show just these, as the bar will).
    local function OnBar(db)
        local out = {}
        for _, key in ipairs(Order(db)) do
            if best[key] and Wanted(db, key) then out[#out + 1] = key end
        end
        return out
    end

    -----------------------------------------------------------------------
    -- What you know, and the game's own times (when it shows them)
    -----------------------------------------------------------------------

    -- An item's best rank you carry, else the best you can make.
    local function ItemOf(def)
        local owned, canMake
        for i = #def.items, 1, -1 do
            local r = def.items[i]
            if not owned and U.ItemCount(r.item) > 0 then owned = r.item end
            if not canMake and r.spell and U.Known(r.spell) then canMake = r.item end
        end
        return owned or canMake
    end

    local function Scan()
        wipe(useOf)
        wipe(itemKey)
        for _, def in ipairs(LIST) do
            best[def.key] = nil
            if def.items then
                best[def.key] = ItemOf(def)
                for _, id in ipairs(def.uses or {}) do useOf[id] = def.key end
                for _, r in ipairs(def.items) do itemKey[r.item] = def.key end
            else
                for _, id in ipairs(def.ids or {}) do
                    useOf[id] = def.key
                    if not best[def.key] and U.Known(id) then best[def.key] = id end
                end
            end
        end
        local learned = kit.cdb and kit.cdb.cdUses
        if type(learned) == "table" then
            for id, key in pairs(learned) do if BY[key] then useOf[id] = key end end
        end
    end

    local function IconOf(def)
        if def.items then
            local item = best[def.key] or (def.items[#def.items] and def.items[#def.items].item)
            return U.ItemIcon(item)
        end
        return U.SpellIcon(best[def.key] or def.ids[1])
    end

    -- The game's cooldown for it: start and duration (0, 0: ready), or nil
    -- when it won't say (a fight hides it) or there's nothing to ask about.
    local function Read(def)
        local id = best[def.key]
        if not id then return nil end
        local ok, s, d, e
        if def.items then ok, s, d, e = pcall(U.ItemCooldown, id)
        else ok, s, d, e = pcall(U.SpellCooldown, id) end
        if not ok then return nil end
        if issecret(e) then return nil end
        s, d = Num(s), Num(d)
        if not (s and d) then return nil end
        if e == false or e == 0 then return nil end -- (a cooldown that hasn't started yet)
        if d <= GCD or s <= 0 then return 0, 0 end
        return s, d
    end

    local function Lens()
        kit.cdb.cdLen = type(kit.cdb.cdLen) == "table" and kit.cdb.cdLen or {}
        return kit.cdb.cdLen
    end

    -- Put the record right from the game, where it shows its times.
    local function Sync()
        if not (kit.cdb and rec) then return end
        local now = GetTime()
        local lens = Lens()
        for _, def in ipairs(LIST) do
            local s, d = Read(def)
            if s then
                local r = rec[def.key]
                if d > 0 then
                    -- An item gone on cooldown just as you cast something the
                    -- kit doesn't know: that's the item's use spell.
                    if def.items and lastCast and not useOf[lastCast.id] and math.abs(s - lastCast.t) < 0.5
                        and not (r and math.abs(r[1] - s) < 0.5) then
                        kit.cdb.cdUses = type(kit.cdb.cdUses) == "table" and kit.cdb.cdUses or {}
                        kit.cdb.cdUses[lastCast.id] = def.key
                        useOf[lastCast.id] = def.key
                    end
                    rec[def.key] = { s, d }
                    lens[def.key] = math.floor(d * 10 + 0.5) / 10
                elseif r and now - r[1] > GRACE then
                    rec[def.key] = nil
                end
            end
        end
    end
    CD.Sync = function() Sync() end

    -- Seconds left on it (0: ready), and its whole length.
    local function Left(key, now)
        local r = rec and rec[key]
        if not r then return 0, 0 end
        local left = r[1] + r[2] - now
        if left <= 0 then
            rec[key] = nil
            return 0, 0
        end
        return left, r[2]
    end
    CD.Left = function(key) return Left(key, GetTime()) end

    -----------------------------------------------------------------------
    -- The kit's buttons: their cooldowns in a fight too
    --
    -- Each button's swipe shows the game's own cooldown wherever the game
    -- shows it. In a fight it hides the times (secret), and a swipe set
    -- from them never showed, so there a button goes by the kit's own
    -- record, as the bar does: your cast starts it, for the length last
    -- read out of a fight. The bar's cooldowns (its items too) use the
    -- bar's record (bar on or off). Any other spell on a button (a spell of
    -- your own on a slot...) gets a record of its own once the kit has
    -- read its length: right after you cast it out of a fight, or as a
    -- fight you cast it in ends while it's still cooling. Until then it
    -- shows in a fight only if it was already cooling as the fight began.
    -- Lengths and the record are kept per character, over a /reload too.
    -----------------------------------------------------------------------

    local spellRec    -- [spell ID] = { start, duration }: kit.cdb.cdSpellRec
    local castAt = {} -- [spell ID] = when you last cast it (this session)
    local fought = {} -- [spell ID] = true: cast in this fight, read again as it ends

    local function SpellLens()
        kit.cdb.cdSpellLen = type(kit.cdb.cdSpellLen) == "table" and kit.cdb.cdSpellLen or {}
        return kit.cdb.cdSpellLen
    end

    -- The version of a spell in your spellbook (the rank a button casts),
    -- from any rank's ID; the same ID when the game won't say.
    local function BookRank(id)
        local name = U.SpellName(id)
        if type(name) ~= "string" or issecret(name) then return id end
        local have = U.SpellByName(name)
        if type(have) ~= "number" or issecret(have) then return id end
        return have
    end

    -- Keep a spell's record right from the game's own times (a spell that's
    -- not the bar's: the bar's Sync keeps those). A cooldown that started
    -- as you cast it is that spell's length.
    local function KeepSpell(id, s, d, e)
        if useOf[id] or not (kit.cdb and spellRec) then return end
        if d > GCD and s > 0 and e ~= 0 and e ~= false then
            local at = castAt[id]
            if at and math.abs(s - at) < 0.5 then SpellLens()[id] = math.floor(d * 10 + 0.5) / 10 end
            local r = spellRec[id]
            if not (r and r[1] == s and r[2] == d) then spellRec[id] = { s, d } end
        elseif spellRec[id] and GetTime() - spellRec[id][1] > GRACE then
            spellRec[id] = nil
        end
    end

    -- What the kit's record says: start, duration while it's cooling; 0, 0
    -- when it knows it's ready; nil when it can't say.
    local function FromRecord(key)
        if not (key and rec) then return nil end
        local left, total = Left(key, GetTime())
        if left > 0 then return rec[key][1], total end
        return 0, 0
    end

    -- A spell's cooldown for a button: start, duration (and enable, from
    -- the game); 0, 0 when it's ready; nil when the kit can't say (a fight
    -- hides it and the kit has never read its length).
    function CD.SpellTimes(id)
        if type(id) ~= "number" then return nil end
        local s, d, e = U.SpellCooldown(id)
        local gs, gd, ge = Open(s, d, e)
        if gs then
            KeepSpell(id, gs, gd, ge)
            return gs, gd, ge
        end
        if useOf[id] then return FromRecord(useOf[id]) end
        local r = spellRec and spellRec[id]
        if r then
            if r[1] + r[2] > GetTime() then return r[1], r[2] end
            spellRec[id] = nil
        end
        if kit.cdb and SpellLens()[id] then return 0, 0 end
        return nil
    end

    -- An item's (a soulstone, a mana gem) the same way.
    function CD.ItemTimes(id)
        if type(id) ~= "number" then return nil end
        local ok, s, d, e = pcall(U.ItemCooldown, id)
        if ok then
            local gs, gd, ge = Open(s, d, e)
            if gs then return gs, gd, ge end
        end
        return FromRecord(itemKey[id])
    end

    -- A button's swipe (cd: its Cooldown frame), for a spell or an item.
    -- When the kit can't say, a swipe already running for the same spell
    -- goes on by itself; one for another spell (a slot given a new pick) is
    -- cleared.
    local function Paint(cd, what, s, d, e)
        if not cd then return end
        if s == nil then
            if cd.kclFor ~= what then cd:Clear() cd.kclFor = nil end
            return
        end
        cd.kclFor = what
        U.SetCooldown(cd, s, d, e)
    end
    function CD.PaintSpell(cd, id) Paint(cd, "s" .. tostring(id), CD.SpellTimes(id)) end
    function CD.PaintItem(cd, id) Paint(cd, "i" .. tostring(id), CD.ItemTimes(id)) end

    -- The buttons again (a cooldown started or put right): the kit repaints.
    local function Repaint()
        if kit.built and kit.PaintAll then kit:PaintAll() end
    end

    -- Your cast (UNIT_SPELLCAST_SUCCEEDED): one of the bar's starts its
    -- timer (and clears any it finishes); any other spell with a length
    -- the kit knows starts its button's.
    function CD.OnCast(_, spellID)
        if not (kit.cdb and rec) or not spellID or issecret(spellID) then return end
        local now = GetTime()
        lastCast = { id = spellID, t = now }
        local key = useOf[spellID]
        if key then
            local def = BY[key]
            rec[key] = { now, Lens()[key] or def.len }
            -- (Cold Snap: the ones it finishes are ready now)
            for _, k in ipairs(def.resets or {}) do rec[k] = nil end
            Repaint()
            -- (the game's own times, if it shows them: a moment later)
            if C_Timer then C_Timer.After(0.2, function() Sync() Repaint() end) end
            return
        end
        if not spellRec then return end
        local ids = { spellID }
        local book = BookRank(spellID)
        if book ~= spellID then ids[2] = book end
        local lens, fight, started = SpellLens(), InCombatLockdown(), false
        for _, id in ipairs(ids) do
            castAt[id] = now
            if fight then fought[id] = true end
            if lens[id] then
                spellRec[id] = { now, lens[id] }
                started = true
            end
        end
        if started then Repaint() end
        -- Out of a fight: read the game's times a moment later (its length,
        -- the first time; anything a talent changed).
        if not fight and C_Timer then
            C_Timer.After(0.2, function()
                local any = false
                for _, id in ipairs(ids) do
                    CD.SpellTimes(id)
                    if spellRec[id] or lens[id] then any = true end
                end
                if any then Repaint() end
            end)
        end
    end

    -- A fight over: the spells cast in it, read now the game shows their
    -- times (a length learned, the record put right), and the buttons again.
    local function AfterFight()
        if not spellRec then return end
        for id in pairs(fought) do CD.SpellTimes(id) end
        wipe(fought)
        Repaint()
    end

    -----------------------------------------------------------------------
    -- One icon
    -----------------------------------------------------------------------

    local function RingArt(size)
        for _, s in ipairs({ 32, 48, 64, 96, 128 }) do
            if size <= s then return kit.media .. "ring_slot_" .. s end
        end
        return kit.media .. "ring_slot_256"
    end

    -- Build an icon in f: the icon, round in the kit's gold ring or square
    -- in a thin gold edge, a swipe over it, its time and the ready flash
    -- round it.
    local function Dress(f, o)
        local sz = o.size
        f:SetSize(sz, sz)
        f:EnableMouse(false)
        local base = CreateFrame("Frame", nil, f)
        base:SetAllPoints(f)
        local top = CreateFrame("Frame", nil, f)
        top:SetAllPoints(f)
        local icon = base:CreateTexture(nil, "ARTWORK")
        if o.square then
            local edge = base:CreateTexture(nil, "BACKGROUND", nil, -8)
            edge:SetAllPoints(f)
            edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], GOLD[4])
            local back = base:CreateTexture(nil, "BACKGROUND", nil, -7)
            back:SetPoint("TOPLEFT", 1, -1)
            back:SetPoint("BOTTOMRIGHT", -1, 1)
            back:SetColorTexture(0.04, 0.03, 0.05, 0.9)
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            if not o.border then
                edge:SetAlpha(0)
                back:SetAlpha(0)
                icon:SetAllPoints(f)
            end
        else
            local isz = o.border and (sz - 4) or sz
            icon:SetSize(isz, isz)
            icon:SetPoint("CENTER")
            local ok, mask = pcall(base.CreateMaskTexture, base)
            if ok and mask then
                mask:SetTexture(kit.media .. "circle_mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                mask:SetAllPoints(icon)
                icon:AddMaskTexture(mask)
            else
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            local ring = top:CreateTexture(nil, "OVERLAY")
            ring:SetTexture(RingArt(sz), nil, nil, "LINEAR")
            ring:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
            ring:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
            if not o.border then ring:Hide() end
        end
        -- The swipe: dark over the time left, opening as it runs (the
        -- game's cooldown look), its numbers off (the kit's time shows).
        local cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
        cd:SetAllPoints(icon)
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.65) end
        if not o.square and cd.SetSwipeTexture then cd:SetSwipeTexture(kit.media .. "circle_mask") end
        if cd.EnableMouse then cd:EnableMouse(false) end
        local time = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        time:SetFont(FONT, math.max(9, math.floor(sz * 0.38)), "OUTLINE")
        time:SetTextColor(1, 0.95, 0.8)
        time:SetPoint("CENTER", icon, "CENTER", 0, 0)
        local glow = top:CreateTexture(nil, "OVERLAY", nil, 2)
        glow:SetTexture(kit.media .. (o.square and "glow_square" or "glow_ring"))
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(1, 0.82, 0.3)
        glow:SetSize(sz * GLOW_MUL, sz * GLOW_MUL)
        glow:SetPoint("CENTER", icon, "CENTER")
        glow:SetAlpha(0)
        local lv = f:GetFrameLevel()
        base:SetFrameLevel(lv + 1)
        cd:SetFrameLevel(lv + 2)
        top:SetFrameLevel(lv + 4)
        f.icon, f.cd, f.time, f.glow = icon, cd, time, glow
        f.alpha = 0
        f:SetAlpha(0)
    end

    -----------------------------------------------------------------------
    -- The bar: where each icon goes
    -----------------------------------------------------------------------

    -- How many spots the bar has room for: every cooldown you know and want
    -- (the test bar too), at least one.
    local function Room() return math.max(1, #OnBar(kit.db)) end

    -- The icons to show now, in order: { key, left, total }.
    local function Showing(o, now)
        local list = {}
        if testing.on then
            for i, key in ipairs(OnBar(kit.db)) do
                local def = BY[key]
                local period = 8 + (i % 5) * 3
                local off = i * 1.7
                local loop = math.floor((now + off) / period)
                local start = loop * period - off
                list[#list + 1] = { key = key, sample = true, start = start, total = period,
                    left = start + period - now, len = def.len }
            end
            return list
        end
        for _, key in ipairs(Order(kit.db)) do
            if best[key] and Wanted(kit.db, key) then
                local left, total = Left(key, now)
                local fl = flashAt[key] and (now - flashAt[key] < FLASH)
                if o.always or left > 0 or fl then
                    list[#list + 1] = { key = key, left = left, total = total }
                end
            end
        end
        if o.soonest then
            table.sort(list, function(a, b)
                if a.left ~= b.left then return a.left < b.left end
                return BY[a.key].index < BY[b.key].index
            end)
        end
        return list
    end

    local function MakeIcons(o)
        if icons then for _, f in pairs(icons) do f:Hide() f:SetScript("OnMouseDown", nil) f:SetScript("OnMouseUp", nil) end end
        icons = {}
        for _, def in ipairs(LIST) do
            local f = CreateFrame("Frame", nil, holder)
            f:SetFrameLevel(holder:GetFrameLevel() + 5)
            Dress(f, o)
            f.key = def.key
            f:Hide()
            -- On the test bar every icon is a handle like the gold box round
            -- them: press anywhere on the bar and drag to move it,
            -- right-click to finish (which cooldowns show, and their order,
            -- are set in the settings: Which cooldowns). The box's own
            -- handlers, so they act alike. Look turns their mouse on only
            -- while testing (a frame with mouse scripts takes the mouse in
            -- the game unless it's turned off).
            local box = holder.box
            f:SetScript("OnEnter", function(self) if testing.on then box:GetScript("OnEnter")(self) end end)
            f:SetScript("OnLeave", function() GameTooltip:Hide() end)
            f:SetScript("OnMouseDown", box:GetScript("OnMouseDown"))
            f:SetScript("OnMouseUp", box:GetScript("OnMouseUp"))
            f:EnableMouse(false)
            icons[def.key] = f
        end
        lookSig = table.concat({ o.size, tostring(o.square), tostring(o.border) }, ":")
    end

    -- Each frame: icons ease to their spots and fade in or out. Every
    -- 0.05 s: what shows, where, and each one's swipe, time and flash.
    local opts      -- the settings, as of the last Apply
    local since = 0

    local function Look(o, now)
        -- Coming ready: the flash.
        for _, def in ipairs(LIST) do
            local left = Left(def.key, now)
            if left > 0 then
                cooling[def.key] = true
            elseif cooling[def.key] then
                cooling[def.key] = nil
                if o.flash and best[def.key] and Wanted(kit.db, def.key) then flashAt[def.key] = now end
            end
        end
        local list = Showing(o, now)
        local N = Room()
        -- (the mouse only while testing: icons fading out after it mustn't block clicks)
        for _, f in pairs(icons) do
            f.want = nil
            f:EnableMouse(testing.on and true or false)
        end
        for i, it in ipairs(list) do
            local f = icons[it.key]
            local def = BY[it.key]
            f.want = true
            f.tx, f.ty = Spot(o, i, #list, N)
            if not f:IsShown() then
                f.cx, f.cy = f.tx, f.ty
                f.alpha = 0
                f:SetAlpha(0)
                f:ClearAllPoints()
                f:SetPoint("CENTER", holder, "CENTER", f.cx, f.cy)
                f:Show()
            end
            f.icon:SetTexture(IconOf(def))
            local start, total = it.start, it.total
            if not it.sample and it.left > 0 then
                local r = rec[it.key]
                start = r and r[1]
            end
            if it.left > 0 and start then
                if o.swipe then
                    if f.cdStart ~= start or f.cdTotal ~= total then
                        f.cd:SetCooldown(start, total)
                        f.cdStart, f.cdTotal = start, total
                    end
                    f.cd:Show()
                else
                    f.cd:Hide()
                end
                -- (the test bar's times read as the real lengths would)
                local shown = it.sample and (it.left / it.total * it.len) or it.left
                f.time:SetText(o.time and Fmt(shown) or "")
                f.icon:SetDesaturated(not o.swipe)
                f.icon:SetAlpha(o.swipe and 1 or 0.6)
            else
                if f.cdStart then f.cd:Clear() f.cdStart, f.cdTotal = nil, nil end
                f.time:SetText("")
                f.icon:SetDesaturated(false)
                f.icon:SetAlpha(1)
            end
        end
    end

    local function Tick(_, elapsed)
        if not (kit.db and holder and icons and opts) then return end
        local o = opts
        local now = GetTime()
        elapsed = elapsed or 0.016
        since = since + elapsed
        if since >= 0.05 then
            since = 0
            Look(o, now)
        end
        local ease = math.min(1, elapsed * 14)
        local fade = math.min(1, elapsed / FADE)
        for _, f in pairs(icons) do
            if f:IsShown() then
                if f.want then
                    f.cx = f.cx + (f.tx - f.cx) * ease
                    f.cy = f.cy + (f.ty - f.cy) * ease
                    f:ClearAllPoints()
                    f:SetPoint("CENTER", holder, "CENTER", f.cx, f.cy)
                    f.alpha = math.min(1, f.alpha + fade)
                    -- The ready flash: a gold glow that grows and fades.
                    local fa = flashAt[f.key] and (now - flashAt[f.key]) or nil
                    if fa and fa < FLASH and not testing.on then
                        local k = fa / FLASH
                        f.glow:SetAlpha(1 - k)
                        local s = o.size * GLOW_MUL * (1 + 0.25 * k)
                        f.glow:SetSize(s, s)
                    else
                        f.glow:SetAlpha(0)
                    end
                else
                    -- Gone from the bar: it fades out where it is.
                    f.alpha = math.max(0, f.alpha - fade)
                    f.glow:SetAlpha(0)
                    if f.alpha <= 0 then
                        f:Hide()
                        if f.cdStart then f.cd:Clear() f.cdStart, f.cdTotal = nil, nil end
                    end
                end
                f:SetAlpha(f.alpha)
            end
        end
    end

    -----------------------------------------------------------------------
    -- Where the bar sits (dragged on Kit Core's grid)
    -----------------------------------------------------------------------

    local function PlaceAt(x, y)
        local sc = holder:GetScale()
        kit.db.cdPoint = { math.floor(x / sc + 0.5), math.floor(y / sc + 0.5) }
        holder:ClearAllPoints()
        holder:SetPoint("CENTER", UIParent, "CENTER", x / sc, y / sc)
    end

    local function MakeHolder()
        if holder then return end
        holder = CreateFrame("Frame", (kit.prefix or "Kit") .. "Cooldowns", UIParent)
        holder:SetFrameStrata("MEDIUM")
        holder:SetClampedToScreen(true)
        holder:SetMovable(true)
        holder:EnableMouse(false)
        -- While testing: a gold box round the bar, like the target bar's,
        -- with its name over it and a hint under it.
        local h = CreateFrame("Frame", nil, holder)
        h:SetAllPoints(holder)
        h:Hide()
        local box = Panel("Frame", nil, h)
        box:SetPoint("TOPLEFT", holder, "TOPLEFT", -BOX_PAD, BOX_PAD)
        box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", BOX_PAD, -BOX_PAD)
        if box.SetBackdropColor then box:SetBackdropColor(0.78, 0.64, 0.3, 0.12) end
        box:SetFrameLevel(holder:GetFrameLevel() + 1)
        box:EnableMouse(true)
        box.title = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        box.title:SetPoint("BOTTOM", box, "TOP", 0, 3)
        box.title:SetText(L["Cooldown bar"])
        local hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetWidth(320)
        hint:SetPoint("TOP", box, "BOTTOM", 0, -3)
        holder.hint = hint
        box:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(L["Cooldown bar"])
            GameTooltip:AddLine(L["Drag to move. Hold Shift to place it freely."], 1, 1, 1)
            GameTooltip:AddLine(L["Right-click when you're done."], 1, 1, 1)
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        box:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" and not InCombatLockdown() then
                GameTooltip:Hide()
                _G.KitCore.Place.Begin(MOVER, holder, PlaceAt)
            end
        end)
        box:SetScript("OnMouseUp", function(_, button)
            local moved = _G.KitCore.Place.Stop()
            if button == "RightButton" and not moved then CD.SetTesting(kit, false) end
        end)
        holder.handle = h
        holder.box = box
        driver = CreateFrame("Frame", nil, UIParent)
        driver:SetScript("OnUpdate", Tick)
        driver:Hide()
    end

    -- A piece on Kit Core's grid, for Move everything and the placing bar.
    _G.KitCore.RegisterMover(MOVER, {
        label = L["the cooldown bar"],
        frame = function() return holder end,
        test = function(on) CD.SetTesting(kit, on) end,
        can = function() return kit.db and kit.db.cdShow == true or false end,
        done = function() CD.SetTesting(kit, false) end,
    })

    local function PlaceHolder(o)
        local p = type(kit.db.cdPoint) == "table" and kit.db.cdPoint or cfg.home or HOME
        holder:SetScale(o.scale)
        holder:ClearAllPoints()
        holder:SetPoint("CENTER", UIParent, "CENTER", p[1] or 0, p[2] or 0)
        local long, short = Span(o, Room()), o.size
        if o.column then holder:SetSize(short, long) else holder:SetSize(long, short) end
    end

    -----------------------------------------------------------------------
    -- Setting up
    -----------------------------------------------------------------------

    -- The record (kit.cdb.cdRec), kept over a /reload: anything that can't
    -- be right any more is dropped.
    local function LoadRecord()
        if rec then return end
        local saved = type(kit.cdb.cdRec) == "table" and kit.cdb.cdRec or {}
        local now = GetTime()
        for key, r in pairs(saved) do
            if not (BY[key] and type(r) == "table" and tonumber(r[1]) and tonumber(r[2])
                and r[1] <= now + 1 and r[1] + r[2] > now and r[2] < 4 * 3600) then
                saved[key] = nil
            end
        end
        kit.cdb.cdRec = saved
        rec = saved
        -- (the buttons' own record, kit.cdb.cdSpellRec, the same way)
        local own = type(kit.cdb.cdSpellRec) == "table" and kit.cdb.cdSpellRec or {}
        for id, r in pairs(own) do
            if not (type(id) == "number" and type(r) == "table" and tonumber(r[1]) and tonumber(r[2])
                and r[1] <= now + 1 and r[1] + r[2] > now and r[2] < 4 * 3600) then
                own[id] = nil
            end
        end
        kit.cdb.cdSpellRec = own
        spellRec = own
    end

    function CD.Apply()
        if kit.trial or not (kit.db and kit.cdb) then return end
        LoadRecord()
        MakeHolder()
        Scan()
        local o = Opts()
        opts = o
        local look = table.concat({ o.size, tostring(o.square), tostring(o.border) }, ":")
        if not icons or look ~= lookSig then MakeIcons(o) end
        if not o.show then
            testing.on = nil
            holder.handle:Hide()
            _G.KitCore.Place.Update(MOVER, false)
            holder:Hide()
            driver:Hide()
            return
        end
        PlaceHolder(o)
        holder:Show()
        holder.handle:SetShown(testing.on == true)
        if testing.on then
            holder.hint:SetText(#OnBar(kit.db) > 0
                and L["Drag it to move it. Which cooldowns show, and their order: Settings > Timers > Cooldowns."]
                or L["No cooldowns to show: none ticked in the settings (Cooldowns > Which cooldowns), or none known yet."])
        end
        _G.KitCore.Place.Update(MOVER, testing.on == true)
        for _, f in pairs(icons) do f.cdStart, f.cdTotal = nil, nil end -- (the swipe set again for the new look or test)
        since = 1 -- (look again at once)
        driver:Show()
    end

    function CD.SetTesting(_, on)
        if InCombatLockdown() then kit:Print(L["The cooldown bar can be moved out of combat."]) return end
        testing.on = on and true or nil
        CD.Apply()
        if kit.OnSettingsChanged then pcall(kit.OnSettingsChanged) end
        if kit.PaintOptions then kit:PaintOptions() end
        if on and not _G.KitCore.movingAll then
            kit:Print((L["Cooldown bar: drag it to move it on the grid (Shift for free). It shows just the cooldowns ticked in the settings, in their order there (Which cooldowns). Done (or Esc, or %s cooldowns lock) when you're finished."]):format(SLASH))
        end
    end

    -----------------------------------------------------------------------
    -- Events of its own (the kit's settings call Apply)
    -----------------------------------------------------------------------

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("SPELLS_CHANGED")
    ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    ev:RegisterEvent("BAG_UPDATE_COOLDOWN")
    ev:RegisterEvent("BAG_UPDATE_DELAYED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    ev:SetScript("OnEvent", function(_, event, _, _, spellID)
        if not (kit.db and kit.cdb) then return end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            CD.OnCast(kit, spellID)
        elseif event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" or event == "BAG_UPDATE_DELAYED" then
            -- (what you know or carry changed: the bar's room may have too)
            CD.Apply()
            Sync()
        elseif event == "PLAYER_REGEN_ENABLED" then
            Sync()
            AfterFight()
        else
            Sync()
        end
    end)

    -----------------------------------------------------------------------
    -- The kit's slash command: "cooldowns"
    -----------------------------------------------------------------------

    function CD.Slash(_, rest)
        local word = (rest or ""):lower():match("^(%S*)")
        if word == "move" or word == "unlock" then
            CD.SetTesting(kit, true)
        elseif word == "lock" then
            CD.SetTesting(kit, false)
        elseif word == "reset" then
            kit.db.cdPoint = nil
            CD.Apply()
        else
            if not kit.cdb then return end
            LoadRecord()
            Scan()
            local now = GetTime()
            kit:Print(L["Cooldown bar:"])
            for _, key in ipairs(Order(kit.db)) do
                local def = BY[key]
                local left = Left(key, now)
                local len = Lens()[key]
                kit:Print(("  %s: %s, %s; %s%s"):format(Label(def),
                    best[key] and L["known"] or L["not known"],
                    Wanted(kit.db, key) and L["on the bar"] or L["off the bar"],
                    left > 0 and (L["%s left"]):format(Fmt(left)) or L["ready"],
                    len and (L["; lasts %s"]):format(Fmt(len)) or ""))
            end
            kit:Print((L["%s cooldowns move: a test bar to drag into place (which cooldowns show, and their order, are in the settings). %s cooldowns lock, reset."]):format(SLASH, SLASH))
        end
    end

    -----------------------------------------------------------------------
    -- The settings' Which cooldowns (Kit Core's S.Custom, the kit's own
    -- window): a list of every cooldown in your order (two columns, down
    -- then across), ticked to show and numbered as the bar has them, with
    -- the bar under it as it will look, the page's full width (the ones
    -- ticked that you know, in your look). Drag its icons to change the
    -- order; the others (off, or not known yet) keep their places in the
    -- list. As the target bar's.
    -----------------------------------------------------------------------

    -- Your order with key put at place `at` among the ones on the bar; the
    -- rest keep their places. Also the bar's new order (what the preview
    -- shows).
    local function Moved(db, key, at)
        local full, shown = Order(db), OnBar(db)
        local isShown, vis = {}, {}
        for _, k in ipairs(shown) do
            isShown[k] = true
            if k ~= key then vis[#vis + 1] = k end
        end
        table.insert(vis, math.max(1, math.min(at, #vis + 1)), key)
        local out, j = {}, 0
        for _, k in ipairs(full) do
            if isShown[k] then j = j + 1 out[#out + 1] = vis[j] else out[#out + 1] = k end
        end
        return out, vis
    end

    -- A tooltip beside the settings window, level with what it's for (as
    -- the window's own).
    local function PvTip(owner)
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        local win = kit.optAnchor and kit.optAnchor()
        if win then
            GameTooltip:SetPoint("TOP", owner, "TOP", 0, 4)
            GameTooltip:SetPoint("LEFT", win, "RIGHT", 4, 0)
        else
            GameTooltip:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 0, 0)
        end
    end

    local function Tip(def)
        return def.items and L["Its cooldown after you use one (shared by every rank)."] or L["Shows once you know the spell."]
    end

    -- A line of the list: a tick box (as the window's), the icon and name,
    -- and its number on the bar (or "not known"). A click turns it on or
    -- off.
    local function ListLine(parent, w)
        local ln = CreateFrame("Button", nil, parent)
        ln:SetSize(w, PV_LINE)
        local box = CreateFrame("Frame", nil, ln)
        box:SetSize(16, 16)
        box:SetPoint("LEFT", 2, 0)
        local well = box:CreateTexture(nil, "BACKGROUND")
        well:SetAllPoints()
        well:SetColorTexture(0, 0, 0, 0.7)
        GoldLines(box, 0.55)
        ln.tick = box:CreateTexture(nil, "OVERLAY")
        ln.tick:SetPoint("CENTER", 1, 0)
        ln.tick:SetSize(22, 22)
        ln.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        ln.tick:SetVertexColor(1, 0.85, 0.4)
        ln.icon = ln:CreateTexture(nil, "ARTWORK")
        ln.icon:SetSize(16, 16)
        ln.icon:SetPoint("LEFT", 26, 0)
        ln.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        ln.num = ln:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ln.num:SetPoint("RIGHT", -4, 0)
        ln.num:SetJustifyH("RIGHT")
        ln.name = ln:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        ln.name:SetPoint("LEFT", 48, 0)
        ln.name:SetPoint("RIGHT", ln.num, "LEFT", -6, 0)
        ln.name:SetJustifyH("LEFT")
        ln.name:SetWordWrap(false)
        local hl = ln:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", -4, 1)
        hl:SetPoint("BOTTOMRIGHT", 4, -1)
        hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.07)
        ln:SetScript("OnClick", function(self)
            if not self.key then return end
            local db = kit.db
            db.cdOn = type(db.cdOn) == "table" and db.cdOn or {}
            db.cdOn[self.key] = not Wanted(db, self.key)
            CD.Apply()
            if kit.OnSettingsChanged then pcall(kit.OnSettingsChanged) end
            if kit.PaintOptions then kit:PaintOptions() end
            if self:IsMouseOver() and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
        end)
        ln:SetScript("OnEnter", function(self)
            local def = self.key and BY[self.key]
            if not def then return end
            PvTip(self)
            GameTooltip:SetText(Label(def), 1, 0.82, 0)
            GameTooltip:AddLine(Tip(def), 0.9, 0.9, 0.9, true)
            if not best[def.key] then
                GameTooltip:AddLine(L["You don't have this one yet: it shows once you do."], 0.8, 0.8, 0.8, true)
            end
            GameTooltip:AddLine(Wanted(kit.db, def.key) and L["Click to take it off the bar."] or L["Click to put it on the bar."], 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        ln:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return ln
    end

    -- The preview, width wide (Kit Core lays it out; its Paint runs as the
    -- page is painted, so it follows every setting on the page).
    function CD.Preview(_, parent, width)
        local pf = CreateFrame("Frame", nil, parent)
        pf:SetWidth(width)
        -- The list: two columns side by side, down the first then the second.
        local perCol = math.ceil(#LIST / 2)
        local colW = math.floor((width - PV_GAP) / 2)
        local listH = perCol * PV_LINE
        local head = pf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        head:SetPoint("TOPLEFT", 0, -2)
        head:SetText(L["Tick the cooldowns to show"])
        local lines = {}
        for i = 1, #LIST do
            local col, row = math.floor((i - 1) / perCol), (i - 1) % perCol
            lines[i] = ListLine(pf, colW)
            lines[i]:SetPoint("TOPLEFT", col * (colW + PV_GAP), -(PV_HEAD + row * PV_LINE))
        end
        -- Under it, the bar in a dark box with a thin gold edge, the full
        -- width (as tall as the bar needs: Paint).
        local top = PV_HEAD + listH + PV_SEC
        local boxW = width
        local box = CreateFrame("Frame", nil, pf)
        box:SetPoint("TOPLEFT", 0, -(top + PV_HEAD))
        box:SetSize(boxW, 60)
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.35)
        GoldLines(box, 0.3)
        local title = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOP", pf, "TOPLEFT", boxW / 2, -(top + 2))
        title:SetText(L["Cooldown bar (preview)"])
        local hint = pf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("TOP", box, "BOTTOM", 0, -4)
        hint:SetWidth(boxW)
        local empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        empty:SetPoint("CENTER")
        empty:SetWidth(boxW - 2 * PV_PAD)
        empty:SetText(L["Nothing to show: tick a cooldown you know."])
        local canvas = CreateFrame("Frame", nil, box)
        canvas:SetPoint("CENTER")
        canvas:SetSize(1, 1)
        canvas:SetFrameLevel(box:GetFrameLevel() + 2)
        local made = {}  -- the preview's icons, [key] = frame
        local built      -- what they were made for (a change makes them again)
        local drag       -- { key, at, vis } while one is dragged

        -- The others ease to their spots while one is dragged.
        local function Glide(self, elapsed)
            local k = math.min(1, (elapsed or 0.016) * 14)
            local busy = false
            for _, f in pairs(made) do
                if f:IsShown() and not f.dragging and (f.cx ~= f.tx or f.cy ~= f.ty) then
                    local dx, dy = f.tx - f.cx, f.ty - f.cy
                    if math.abs(dx) + math.abs(dy) < 0.5 then
                        f.cx, f.cy = f.tx, f.ty
                    else
                        f.cx, f.cy = f.cx + dx * k, f.cy + dy * k
                        busy = true
                    end
                    f:ClearAllPoints()
                    f:SetPoint("CENTER", canvas, "CENTER", f.cx, f.cy)
                end
            end
            if not busy and not drag then self:SetScript("OnUpdate", nil) end
        end

        pf:SetHeight(top + PV_HEAD + 60 + 20)

        function pf.Paint()
            local db = kit.db
            Scan()
            -- The list: every cooldown in your order, the ones shown numbered.
            local n = 0
            for i, key in ipairs(Order(db)) do
                local def, ln = BY[key], lines[i]
                ln.key = key
                local on, known = Wanted(db, key), best[key] and true or false
                ln.tick:SetShown(on)
                ln.icon:SetTexture(IconOf(def))
                ln.name:SetText(Label(def))
                if not known then
                    ln.num:SetText(L["not known"])
                    ln.num:SetTextColor(0.5, 0.5, 0.5)
                elseif not on then
                    ln.num:SetText("")
                else
                    n = n + 1
                    ln.num:SetText(tostring(n))
                    ln.num:SetTextColor(1, 0.82, 0)
                end
                local dim = not on or not known
                ln.icon:SetDesaturated(dim)
                ln.icon:SetAlpha(dim and 0.5 or 1)
                ln.name:SetAlpha(dim and 0.5 or 1)
            end

            local o = Opts()
            local shown = OnBar(db)
            hint:SetText(o.soonest
                and L["Soonest ready first is on: the bar sorts by time left. This order is used when it's off."]
                or L["Drag an icon to change the order."])
            -- The box: the bar's height with room round it (a column grows
            -- it, up to PV_MAX; past that the bar is scaled down to fit).
            local N = math.max(1, #shown)
            local long = Span(o, N)
            local wide, tall = long, o.size
            if o.column then wide, tall = o.size, long end
            local boxH = math.floor(math.max(o.size + 2 * PV_PAD, math.min(PV_MAX, tall + 2 * PV_PAD)) + 0.5)
            box:SetHeight(boxH)
            pf:SetHeight(top + PV_HEAD + boxH + 6 + math.ceil(hint:GetStringHeight()))
            empty:SetShown(#shown == 0)

            -- The icons: made again only when something about them changed
            -- (and not while one is dragged: its drop paints them again).
            if drag then return end
            local want = table.concat({ o.size, o.gap, tostring(o.square), tostring(o.border), tostring(o.column),
                tostring(o.swipe), tostring(o.time), boxW, boxH, table.concat(shown, ",") }, "|")
            for _, key in ipairs(shown) do want = want .. ":" .. tostring(IconOf(BY[key])) end
            if want == built then return end
            built = want
            for _, f in pairs(made) do f:Hide() end
            made = {}
            local k = math.min(1, (boxW - 2 * PV_PAD) / wide, (boxH - 2 * PV_PAD) / tall)
            canvas:SetScale(math.max(0.2, k))
            canvas:SetSize(wide, tall)
            for i, key in ipairs(shown) do
                local def = BY[key]
                local f = CreateFrame("Frame", nil, canvas)
                f:SetFrameLevel(canvas:GetFrameLevel() + 2)
                Dress(f, o)
                f.alpha = 1
                f:SetAlpha(1)
                f.cx, f.cy = Spot(o, i, #shown, #shown)
                f.tx, f.ty = f.cx, f.cy
                f:SetPoint("CENTER", canvas, "CENTER", f.cx, f.cy)
                f.icon:SetTexture(IconOf(def))
                -- A still moment of its cooldown: 40% of it left.
                local total = def.len or 60
                local left = total * 0.4
                f.time:SetText(o.time and Fmt(left) or "")
                if o.swipe then
                    if f.cd.Pause then
                        f.cd:SetCooldown(GetTime() - (total - left), total)
                        f.cd:Pause()
                    else
                        -- (one that long barely moves)
                        local D = math.min(86400, GetTime() / 0.6 * 0.99)
                        f.cd:SetCooldown(GetTime() - 0.6 * D, D)
                    end
                else
                    f.cd:Hide()
                    f.icon:SetDesaturated(true)
                    f.icon:SetAlpha(0.6)
                end
                f:EnableMouse(true)
                f:RegisterForDrag("LeftButton")
                f:SetScript("OnEnter", function(self)
                    if drag then return end
                    PvTip(self)
                    GameTooltip:SetText(Label(def), 1, 0.82, 0)
                    GameTooltip:AddLine(L["Drag to change the order. Untick it in the list to take it off the bar."], 0.9, 0.9, 0.9, true)
                    GameTooltip:Show()
                end)
                f:SetScript("OnLeave", function() GameTooltip:Hide() end)
                f:SetScript("OnDragStart", function(self)
                    if InCombatLockdown() then return end
                    GameTooltip:Hide()
                    drag = { key = key, at = i }
                    self.dragging = true
                    self:SetFrameLevel(canvas:GetFrameLevel() + 12)
                    self:SetScript("OnUpdate", function(me)
                        -- Held on the cursor by the canvas (a frame in the
                        -- settings' scrolling page can't hang on UIParent).
                        local x, y = CursorIn(canvas)
                        local kk = canvas:GetEffectiveScale() / me:GetEffectiveScale()
                        me:ClearAllPoints()
                        me:SetPoint("CENTER", canvas, "CENTER", x * kk, y * kk)
                        local at = SpotAt(o, x, y, #shown)
                        if at ~= drag.at then
                            drag.at = at
                            local _, vis = Moved(kit.db, key, at)
                            for j, k2 in ipairs(vis) do
                                local g = made[k2]
                                if g and k2 ~= key then g.tx, g.ty = Spot(o, j, #vis, #vis) end
                            end
                            canvas:SetScript("OnUpdate", Glide)
                        end
                    end)
                end)
                f:SetScript("OnDragStop", function(self)
                    if not self.dragging then return end
                    self.dragging = nil
                    self:SetScript("OnUpdate", nil)
                    local at = drag and drag.at or i
                    drag = nil
                    kit.db.cdOrder = Moved(kit.db, key, at)
                    built = nil -- (made again even if nothing moved: the dropped icon is loose)
                    CD.Apply()
                    if kit.PaintOptions then kit:PaintOptions() else pf.Paint() end
                end)
                made[key] = f
            end
        end
        return pf
    end

    -----------------------------------------------------------------------
    -- Settings (a Cooldowns card, under the kit's Timers)
    -----------------------------------------------------------------------

    function CD.Settings(_, S)
        local db = kit.db
        local apply = function() CD.Apply() end
        local px = function(v) return tostring(math.floor(v + 0.5)) end
        local on = function() return db.cdShow == true end
        db.cdOn = type(db.cdOn) == "table" and db.cdOn or {}
        Scan()

        S.Header(L["Cooldowns"])
        S.Checkbox(db, "cdShow", L["Show the cooldown bar"],
            cfg.tip or L["A row of icons for your longer cooldowns, each with a swipe and its time left. It works in combat: the kit times each one from your cast."],
            false, apply)
        S.Only(on)
        S.Dropdown(db, "cdMode", L["Show the icons"],
            L["While on cooldown: an icon comes in as you use the spell and goes once it's ready again. Always: every one you know stays on the bar, bright when it's ready."],
            "cooling", {
                { "cooling", L["While on cooldown"] },
                { "always", L["Always"] },
            }, apply)

        S.Subheader(L["Which cooldowns"], on)
        if S.window and S.Custom then
            -- (the list, with the bar's preview under it)
            S.Custom(L["Which cooldowns"],
                L["Tick the cooldowns to show on the bar. Beside them, the bar as it will look, with just the ones ticked that you know. Drag its icons to change the order."],
                function(parent, w) return CD.Preview(kit, parent, w) end)
        else
            -- (the game's options page: a tick each)
            S.Grid(2)
            for _, def in ipairs(LIST) do
                S.Checkbox(db.cdOn, def.key, Label(def), Tip(def) .. " " .. (L["Their order is set in the kit's settings window (%s), under Which cooldowns."]):format(SLASH), def.on, apply)
            end
        end

        S.Subheader(L["Order"], on)
        S.Dropdown(db, "cdSort", L["Order"],
            L["Your order: as you've set it under Which cooldowns (drag the icons in the preview). Soonest ready first: the one with the least time left first."],
            "mine", {
                { "mine", L["Your order"] },
                { "soonest", L["Soonest ready first"] },
            }, apply)
        S.Checkbox(db, "cdFlash", L["Flash when one's ready"],
            L["A short gold flash round an icon as its cooldown ends."], true, apply)

        S.Subheader(L["Position"], on)
        S.Button(L["Show a test bar to move it"], L["Move"],
            (L["The cooldowns ticked under Which cooldowns that you know, in their order there, where your bar goes, running sample timers over a grid like SSBT's. Drag it to move it: it snaps to the grid and the middle of the screen (Shift places it freely). Done, Esc or Move again when you're finished. Also %s cooldowns move."]):format(SLASH),
            function() CD.SetTesting(kit, not testing.on) end)
        S.Button(L["Back to the start"], L["Reset"], L["Put the cooldown bar back at its starting spot, under the middle of the screen."], function()
            db.cdPoint = nil
            CD.Apply()
        end)

        S.Subheader(L["Look"], on)
        S.Dropdown(db, "cdShape", L["Shape"], L["Round in the kit's gold ring, or square with a thin gold edge."], "round", {
            { "round", L["Round"] },
            { "square", L["Square"] },
        }, apply)
        S.Checkbox(db, "cdBorder", L["Border round the icons"],
            L["The gold ring (round) or thin gold edge (square) round each icon. Off: just the icons."], true, apply)
        S.Slider(db, "cdSize", L["Icon size"], L["How big each icon is."], 32, 20, 64, 1, px, apply)
        S.Slider(db, "cdGap", L["Space between icons"], L["0 puts the icons right against each other."], 4, 0, 24, 1, px, apply)
        S.Dropdown(db, "cdLayout", L["Layout"], L["A row across, or a column down."], "row", {
            { "row", L["Row"] },
            { "column", L["Column"] },
        }, apply)
        S.Dropdown(db, "cdGrow", L["Grows from"],
            L["Where the icons gather when only some are showing: the middle of the bar, its start (left, or top for a column) or its end (right, or bottom)."],
            "middle", {
                { "middle", L["Middle"] },
                { "start", L["Start"] },
                { "end", L["End"] },
            }, apply)
        S.Checkbox(db, "cdSwipe", L["Swipe on the icon"],
            L["The icon darkens over the time left, opening as it runs, like the game's cooldowns. Off: a cooling icon is greyed instead."], true, apply)
        S.Checkbox(db, "cdTime", L["Show the time left"], L["The time left, on the icon."], true, apply)
        S.Slider(db, "cdScale", L["Size"], L["Scale of the whole bar."],
            100, 50, 200, 5, function(v) return ("%d%%"):format(math.floor(v + 0.5)) end, apply)
    end

    return CD
end

---------------------------------------------------------------------------
-- Putting a kit on it
---------------------------------------------------------------------------

-- The kit's bar (once, after Kit Core's NewKit): its CD.
function CDS.Attach(kit, opts)
    if CDS.kits[kit] then return CDS.kits[kit] end
    local CD = New(kit, opts or {})
    CDS.kits[kit] = CD
    return CD
end

-- A kit's bar, if it has one.
function CDS.Of(kit) return CDS.kits[kit] end
