local addonName, ns = ...
if ns.kclOlder then return end -- (a newer Kit Class is loaded: it runs this)

---------------------------------------------------------------------------
-- What a button can't do right now, shown so it reads without colour
-- (from Warlock Kit, where it started):
--
-- - Range: a dot top right, like the pin's bead top left, while you have a
--   target: white in range, red out of it (a bright dot against a dark one,
--   so it reads without telling red from white). Checked for any slot, small
--   button or drawer choice that casts a spell or uses an item with a range,
--   plus any buttons of the kit's own it hands over (Warlock Kit's
--   assignment box). A button that casts on your friendly target or else on
--   you only gets a dot with a friendly target (with anything else targeted
--   it lands on you). Spells with no range (forms, armor, summons) get no
--   answer from the game, so no dot.
-- - Can't afford it: the icon darkens, keeping its colours (Kit Core tints
--   it red; a kit with the range dot darkens it instead, so red only ever
--   means range). Greyed buttons (unlearned and so on) stay grey.
--
-- The two can show together. Range changes as you walk and raises no
-- event, so it's looked at five times a second while you have a target; a
-- button only changes when its state does.
--
-- A kit uses it with KitClass.Range.Attach(kit, opts) after Kit Core's
-- NewKit, R.Update(kit) when its target or slots change, and
-- R.Settings(kit, S) where the setting goes. opts:
--   tip       the setting's tooltip, in the kit's own words (which buttons
--             get a dot); a general one otherwise
--   buttons   fn(kit) -> { button, ... }: buttons of the kit's own to look
--             at too, while they show
-- Saved as kit.db.rangeTint (on unless false). The dot's art is the kit's
-- media\range_dot, as the kits ship it.
---------------------------------------------------------------------------

local K = ns.Class
local Loc = K.L
local R = K.Range or {}
K.Range = R
R.kits = R.kits or {} -- [kit] = opts

local issecret = issecretvalue or function() return false end

local DARK = 0.4         -- can't afford it: the icon at this brightness
local DOT_SIZE = 10 / 37 -- of the button's width (the pin's size on a full button)
local DOT_OFF = 13 / 37  -- from the middle, up and right (the pin's, mirrored)
-- The colours of an action bar keybind, taken from the game's bars: the
-- grey-white in range, the red out of it.
local NEAR = { 0.8, 0.8, 0.8 }   -- in range
local FAR = { 1, 0.125, 0.125 }  -- out of range (the game's RED_FONT_COLOR)
local EVERY = 0.2

local function On(kit) return kit and kit.db and kit.db.rangeTint ~= false end

-- true: out of range; false: in range; nil: no target, or a spell with no
-- range. An answer the game keeps secret comes back as the second value,
-- to show from without reading it.
local inRange = C_Spell and C_Spell.IsSpellInRange
local itemInRange = C_Item and C_Item.IsItemInRange

-- The item a button uses, as "item:ID": its "item" attribute, or for a
-- macro the item after its first /use.
local function ButtonItem(b)
    local t = b:GetAttribute("type")
    if t == "item" then return b:GetAttribute("item") end
    if t ~= "macro" then return nil end
    return (b:GetAttribute("macrotext") or ""):match("/use[^\n]-(item:%d+)")
end

-- Who the button casts on. A macro that goes to your friendly target or
-- else yourself only casts at range on a friendly target; any other target,
-- and it lands on you: no range to show. The second answer: whether the
-- button names who it's for (a unit, or a friendly-target macro), the only
-- way an item is range checked (a potion has no one to be out of range of).
local function ButtonUnit(b)
    local unit = b:GetAttribute("unit")
    if unit then return unit, true end
    if b:GetAttribute("type") == "macro" then
        local text = b:GetAttribute("macrotext") or ""
        if text:find("@target,help") then
            return (UnitCanAssist("player", "target") and not UnitIsUnit("target", "player")) and "target" or nil, true
        end
    end
    return "target", false
end

local function Ask(f, what, unit)
    if not (f and what) then return false end
    local ok, v = pcall(f, what, unit)
    if not ok or v == nil then return false end
    return true, v
end

local function OutOfRange(b)
    local unit, aimed = ButtonUnit(b)
    if not unit or not UnitExists(unit) then return nil end
    local spell = K.U().ButtonSpell(b)
    local asked, v
    if spell then
        asked, v = Ask(inRange or IsSpellInRange, spell, unit)
    else
        -- (item range checks are protected in combat, and pcall doesn't
        -- stop the blocked-action error: no dot on items in a fight)
        local item = aimed and not InCombatLockdown() and ButtonItem(b)
        if item then
            local id = tonumber(item:match("%d+"))
            asked, v = Ask(itemInRange or IsItemInRange, id, unit)
        end
    end
    if not asked then return nil end
    if issecret(v) then return nil, v end
    return not (v == true or v == 1)
end

local function Short(b)
    local U = K.U()
    return not b.greyed and U.OutOfMana(U.ButtonSpell(b)) or false
end

-- The icon's brightness: grey (as painted), dark (can't afford) or full.
local function Shade(b, short)
    local v = b.greyed and 0.6 or (short and DARK or 1)
    b.icon:SetVertexColor(v, v, v)
    b.noMana = short or nil
end

-- The range dot: the pin's bead, top right (the pin's is top left).
local function DotOf(kit, b)
    local d = b.kclDot
    if not d then
        d = b:CreateTexture(nil, "OVERLAY", nil, 7)
        d:SetTexture(kit.media .. "range_dot", nil, nil, "LINEAR")
        b.kclDot = d
    end
    local w = b:GetWidth() or 37
    local s = math.max(7, w * DOT_SIZE)
    local off = w * DOT_OFF
    d:SetSize(s, s)
    d:ClearAllPoints()
    d:SetPoint("CENTER", b, "CENTER", off, off)
    return d
end

-- Kit Core's pin dot, moved to match: the same size, top left, out on the
-- ring's edge as the range dot is top right (Kit Core puts it a little in).
local function PlacePin(b)
    local p = b.pin
    if not p then return end
    local w = b:GetWidth() or 37
    local s = math.max(7, w * DOT_SIZE)
    local off = w * DOT_OFF
    p:SetSize(s, s)
    p:ClearAllPoints()
    p:SetPoint("CENTER", b, "CENTER", -off, off)
end

local function HideDot(b)
    if b.kclDot then b.kclDot:Hide() end
    b.kclFar = nil
end

-- The dot on one button: white in range, red out of it, none with no
-- target or a spell that has no range. Changes nothing unless its state did.
local function ShowRange(kit, b)
    if b.greyed or not On(kit) then
        if b.kclFar ~= nil then HideDot(b) end
        return
    end
    local far, secret = OutOfRange(b)
    if secret ~= nil then
        -- (the game can colour from an answer the kit can't read)
        local d = DotOf(kit, b)
        local ok = d.SetVertexColorFromBoolean and CreateColor and pcall(d.SetVertexColorFromBoolean, d, secret,
            CreateColor(NEAR[1], NEAR[2], NEAR[3], 1), CreateColor(FAR[1], FAR[2], FAR[3], 1))
        d:SetShown(ok and true or false)
        b.kclFar = "secret"
        return
    end
    if far == nil then
        if b.kclFar ~= nil then HideDot(b) end
        return
    end
    if far == b.kclFar then return end
    b.kclFar = far
    local d = DotOf(kit, b)
    local c = far and FAR or NEAR
    d:SetVertexColor(c[1], c[2], c[3])
    d:Show()
end

-- Kit Core calls TintMana at the end of every paint (and when your mana
-- changes): this one takes its place, darkening instead of red, and puts
-- the range dot right too.
local function Hook(kit)
    if kit.kclRangeHooked then return end
    kit.kclRangeHooked = true
    kit.TintMana = function(self, b)
        if not (b and b.icon) then return end
        Shade(b, Short(b))
        ShowRange(self, b)
        PlacePin(b)
    end
    -- (and after Kit Core puts the pin back in its own spot on a shape change)
    local shape = kit.ApplyShape
    kit.ApplyShape = function(self, b, ...)
        shape(self, b, ...)
        if b then PlacePin(b) end
    end
end

local function Each(kit, fn)
    for _, btn in pairs(kit.slots or {}) do
        if btn:IsVisible() then
            fn(btn)
            if btn.sub and btn.sub:IsVisible() then fn(btn.sub) end
        end
    end
    for _, fly in pairs(kit.flyouts or {}) do
        if fly:IsShown() then
            for i, b in ipairs(fly.buttons) do
                if i <= (fly.count or 0) then fn(b) end
            end
        end
    end
    local opts = R.kits[kit]
    if opts and opts.buttons then
        for _, b in ipairs(opts.buttons(kit) or {}) do fn(b) end
    end
end

-- Put a kit on the range dot (once, after Kit Core's NewKit).
function R.Attach(kit, opts)
    R.kits[kit] = opts or {}
end

-- Every button that shows, now (a new target, or the setting changed).
-- No kit: every kit attached.
function R.Update(kit)
    if not kit then
        for k in pairs(R.kits) do R.Update(k) end
        return
    end
    if not (kit.built and R.kits[kit]) then return end
    Hook(kit)
    Each(kit, function(b) ShowRange(kit, b) end)
end

-- One clock for every kit, kept on the shared table so a newer copy takes
-- it over rather than adding a second.
R.clock = R.clock or CreateFrame("Frame")
local acc = 0
R.clock:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < EVERY then return end
    acc = 0
    local has = UnitExists("target")
    for kit in pairs(R.kits) do
        if kit.built then
            Hook(kit)
            -- (no target: once more to clear the dots, then nothing to do)
            if On(kit) and (has or kit.kclRangeHad) then
                kit.kclRangeHad = has
                R.Update(kit)
            end
        end
    end
end)

-- The setting: one box, under its own card.
function R.Settings(kit, S)
    local opts = R.kits[kit] or {}
    S.Subheader(Loc["Range"])
    S.Checkbox(kit.db, "rangeTint", Loc["Range dot"],
        opts.tip or Loc["A dot on the top right of a button while you have a target: white in range, red out of range. On any button with a spell or item that has a range."],
        true, function() R.Update(kit) end)
end
