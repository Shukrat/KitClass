local addonName, ns = ...

---------------------------------------------------------------------------
-- Kit Class: the parts the class kits share, for WoW Forever.
--
-- Kit Core is in every kit (First Aid, Camping, Fishing and the class kits
-- alike). What only a class kit needs lives here instead, so the other kits
-- don't carry it and don't move to a new version when it changes: the range
-- dot on a kit's buttons (Range.lua), and next the target bar, the DoT
-- bars, the cooldown bar and the proc timers, which Warlock Kit and Druid
-- Kit each have a copy of now.
--
-- Built on Kit Core, and loaded after it. A class kit's .toc loads
-- Libs\KitClass\KitClass.xml after Libs\KitCore\KitCore.lua; the .xml loads
-- this file and then each part.
--
-- Every class kit ships its own copy in Libs/KitClass. The newest copy
-- loaded runs for every kit (see VERSION), the same way Kit Core and Kit
-- Dock work: an older copy's files stand down (ns.kclOlder) and the kit uses
-- the newest through ns.Class (_G.KitClass).
--
-- A part works on the kit objects Kit Core makes, never on the kit's own
-- ns, so one copy serves any kit: the kit attaches itself
-- (KitClass.Range.Attach(kit, opts)) and hands over what's its own (the
-- words in a setting's tooltip, buttons of its own to look at, and so on).
---------------------------------------------------------------------------

local VERSION = 1
-- Builds of the same VERSION (test builds while a version is in a pull
-- request): the higher one wins too. Raise it with each change while VERSION
-- stays put; back to 0 with a new VERSION.
local BUILD = 0
local K = _G.KitClass
if K and ((K.version or 0) > VERSION or ((K.version or 0) == VERSION and (K.build or 0) >= BUILD)) then
    ns.Class = K
    ns.kclOlder = true -- (this copy's other files stand down)
    return
end
K = K or {}
_G.KitClass = K
ns.Class = K
ns.kclOlder = nil
K.version = VERSION
K.build = BUILD

-- The words on screen (KitClass.L), keyed by their English, in the player's
-- language: Simplified and Traditional Chinese for now, anything missing in
-- English. A kit's own words (a tooltip it hands over) come translated from
-- the kit.
local Loc = setmetatable({}, { __index = function(_, key) return key end })
K.L = Loc
do
    local locale = GetLocale and GetLocale() or "enUS"
    if locale == "zhCN" then
        Loc["Range"] = "距离"
        Loc["Range dot"] = "距离指示点"
        Loc["A dot on the top right of a button while you have a target: white in range, red out of range. On any button with a spell or item that has a range."] = "有目标时按钮右上角显示一个点：在距离内为白色，超出距离为红色。适用于任何带有距离的法术或物品按钮。"
    elseif locale == "zhTW" then
        Loc["Range"] = "距離"
        Loc["Range dot"] = "距離指示點"
        Loc["A dot on the top right of a button while you have a target: white in range, red out of range. On any button with a spell or item that has a range."] = "有目標時按鈕右上角顯示一個點：在距離內為白色，超出距離為紅色。適用於任何帶有距離的法術或物品按鈕。"
    end
end

-- Kit Core's helpers (U), looked up each time: a newer Kit Core loaded
-- after this file brings a new table.
function K.U() return _G.KitCore and _G.KitCore.U end
