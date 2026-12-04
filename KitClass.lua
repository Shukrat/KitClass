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

-- v4: profiles live in the kit's settings window (Profiles.lua), with no
-- window of their own; needs Kit Core v43.
local VERSION = 4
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
        -- Profiles (Profiles.lua)
        Loc[" and "] = "和"
        Loc["%s copy"] = "%s 副本"
        Loc["%s's setup"] = "%s的设置"
        Loc["%s, Spec %d"] = "%s，专精 %d"
        Loc["%s: now using %s."] = "%s：现在使用%s。"
        Loc["A profile needs a name."] = "配置需要一个名称。"
        Loc["Built-in"] = "内置"
        Loc["Built-in profiles keep their names."] = "内置配置不能改名。"
        Loc["Copy"] = "复制"
        Loc["Delete"] = "删除"
        Loc["Delete %s for all your characters?"] = "为你的所有角色删除%s？"
        Loc["Keep it"] = "保留"
        Loc["New profile"] = "新配置"
        Loc["Profile"] = "配置"
        Loc["Profile: %s"] = "配置：%s"
        Loc["Profiles"] = "配置"
        Loc["Profiles..."] = "配置..."
        Loc["Put %s back to how it came? Your changes to it are lost."] = "把%s恢复为初始状态？你对它的更改将会丢失。"
        Loc["Rename"] = "重命名"
        Loc["Reset"] = "重置"
        Loc["Spec %d"] = "专精 %d"
        Loc["Spec %d uses"] = "专精 %d 使用"
        Loc["The profile changes once you're out of combat."] = "脱离战斗后才会更换配置。"
        Loc["The profile in use can only change out of combat."] = "正在使用的配置只能在脱离战斗后更改。"
        Loc["There's already a profile called %s."] = "已经有名为%s的配置。"
        Loc["Your specs"] = "你的专精"
        Loc["changed"] = "已更改"
        -- Profiles in the settings window (v4)
        Loc["in use"] = "使用中"
        Loc["built-in"] = "内置"
        Loc["not in use"] = "未使用"
        Loc["Editing"] = "正在编辑"
        Loc["Edit a profile"] = "编辑配置"
        Loc["Manage profiles and specs"] = "管理配置和专精"
        Loc["Which profile these settings are for. It starts on the one you're using. Pick another to set it up without touching your kit."] = "这些设置属于哪个配置。默认是你正在使用的配置。选择其他配置即可设置它，而不影响你的套件。"
        Loc["Editing %s. Your kit is using %s, so nothing on screen changes. Settings with the profile mark save to %s; the rest are shared."] = "正在编辑%s。你的套件正在使用%s，所以屏幕上不会改变。带配置标记的设置保存到%s；其余为共用设置。"
        Loc["Back to %s"] = "返回%s"
        Loc["Edit"] = "编辑"
        Loc["Yours"] = "你的"
        Loc["editing now"] = "正在编辑"
        Loc["Nobody"] = "无人使用"
        Loc["In use now"] = "正在使用"
        Loc["Delete %s for all your characters? %s use it. They switch to:"] = "为你的所有角色删除%s？%s正在使用它。他们将切换到："
        Loc["A profile holds some of the kit's settings. Everything else is shared by every profile."] = "配置保存套件的部分设置。其余设置所有配置共用。"
        Loc["A new profile with the kit's starting settings, to name and set up. Your kit isn't touched."] = "用套件初始设置创建新配置，供你命名和设置。不会影响你的套件。"
        Loc["This character's specs"] = "此角色的专精"
        Loc["Each spec uses one profile, and it comes in when you swap specs. In combat the swap waits until the fight's over."] = "每个专精使用一个配置，切换专精时生效。战斗中会等到战斗结束再切换。"
        Loc["All profiles"] = "所有配置"
        Loc["Every profile, shared by all your characters. Edit sets the settings window to that profile; Copy makes a new one from it."] = "所有配置，你的所有角色共用。“编辑”让设置窗口切换到该配置；“复制”以它为基础新建一个。"
    elseif locale == "zhTW" then
        -- Traditional Chinese: made from the zhCN lines above by Warlock Kit's
        -- tools/make_zhtw.py. Change those (or its word list), not these.
        Loc["Range"] = "距離"
        Loc["Range dot"] = "距離指示點"
        Loc["A dot on the top right of a button while you have a target: white in range, red out of range. On any button with a spell or item that has a range."] = "有目標時按鈕右上角顯示一個點：在距離內為白色，超出距離為紅色。適用於任何帶有距離的法術或物品按鈕。"
        -- Profiles (Profiles.lua)
        Loc[" and "] = "和"
        Loc["%s copy"] = "%s 副本"
        Loc["%s's setup"] = "%s的設定"
        Loc["%s, Spec %d"] = "%s，專精 %d"
        Loc["%s: now using %s."] = "%s：現在使用%s。"
        Loc["A profile needs a name."] = "配置需要一個名稱。"
        Loc["Built-in"] = "內建"
        Loc["Built-in profiles keep their names."] = "內建配置不能改名。"
        Loc["Copy"] = "複製"
        Loc["Delete"] = "刪除"
        Loc["Delete %s for all your characters?"] = "為你的所有角色刪除%s？"
        Loc["Keep it"] = "保留"
        Loc["New profile"] = "新配置"
        Loc["Profile"] = "配置"
        Loc["Profile: %s"] = "配置：%s"
        Loc["Profiles"] = "配置"
        Loc["Profiles..."] = "配置..."
        Loc["Put %s back to how it came? Your changes to it are lost."] = "把%s恢復為初始狀態？你對它的更改將會丟失。"
        Loc["Rename"] = "重新命名"
        Loc["Reset"] = "重設"
        Loc["Spec %d"] = "專精 %d"
        Loc["Spec %d uses"] = "專精 %d 使用"
        Loc["The profile changes once you're out of combat."] = "脫離戰鬥後才會更換配置。"
        Loc["The profile in use can only change out of combat."] = "正在使用的配置只能在脫離戰鬥後更改。"
        Loc["There's already a profile called %s."] = "已經有名為%s的配置。"
        Loc["Your specs"] = "你的專精"
        Loc["changed"] = "已更改"
        -- Profiles in the settings window (v4)
        Loc["in use"] = "使用中"
        Loc["built-in"] = "內建"
        Loc["not in use"] = "未使用"
        Loc["Editing"] = "正在編輯"
        Loc["Edit a profile"] = "編輯配置"
        Loc["Manage profiles and specs"] = "管理配置和專精"
        Loc["Which profile these settings are for. It starts on the one you're using. Pick another to set it up without touching your kit."] = "這些設定屬於哪個配置。預設是你正在使用的配置。選擇其他配置即可設定它，而不影響你的套件。"
        Loc["Editing %s. Your kit is using %s, so nothing on screen changes. Settings with the profile mark save to %s; the rest are shared."] = "正在編輯%s。你的套件正在使用%s，所以螢幕上不會改變。帶配置標記的設定儲存到%s；其餘為共用設定。"
        Loc["Back to %s"] = "返回%s"
        Loc["Edit"] = "編輯"
        Loc["Yours"] = "你的"
        Loc["editing now"] = "正在編輯"
        Loc["Nobody"] = "無人使用"
        Loc["In use now"] = "正在使用"
        Loc["Delete %s for all your characters? %s use it. They switch to:"] = "為你的所有角色刪除%s？%s正在使用它。他們將切換到："
        Loc["A profile holds some of the kit's settings. Everything else is shared by every profile."] = "配置儲存套件的部分設定。其餘設定所有配置共用。"
        Loc["A new profile with the kit's starting settings, to name and set up. Your kit isn't touched."] = "用套件初始設定建立新配置，供你命名和設定。不會影響你的套件。"
        Loc["This character's specs"] = "此角色的專精"
        Loc["Each spec uses one profile, and it comes in when you swap specs. In combat the swap waits until the fight's over."] = "每個專精使用一個配置，切換專精時生效。戰鬥中會等到戰鬥結束再切換。"
        Loc["All profiles"] = "所有配置"
        Loc["Every profile, shared by all your characters. Edit sets the settings window to that profile; Copy makes a new one from it."] = "所有配置，你的所有角色共用。「編輯」讓設定視窗切換到該配置；「複製」以它為基礎新建一個。"
    end
end

-- Kit Core's helpers (U), looked up each time: a newer Kit Core loaded
-- after this file brings a new table.
function K.U() return _G.KitCore and _G.KitCore.U end
