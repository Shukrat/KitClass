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

local VERSION = 3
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
        Loc["%s profiles"] = "%s配置"
        Loc["%s use it. They switch to:"] = "%s 正在使用它。它们改用："
        Loc["%s's setup"] = "%s的设置"
        Loc["%s, Spec %d"] = "%s，专精 %d"
        Loc["%s: now using %s."] = "%s：现在使用%s。"
        Loc["+ New"] = "+ 新建"
        Loc["A new profile with the kit's starting settings. Name it, set it up, Save. Your kit isn't touched."] = "用套件的初始设置新建一个配置。命名、设置，然后保存。不会改动你的套件。"
        Loc["A new profile with the same settings as the one shown."] = "新建一个与当前显示的配置设置相同的配置。"
        Loc["A profile needs a name."] = "配置需要一个名称。"
        Loc["BUILT-IN"] = "内置"
        Loc["Built-in"] = "内置"
        Loc["Built-in profiles keep their names."] = "内置配置不能改名。"
        Loc["Cancel"] = "取消"
        Loc["Copy"] = "复制"
        Loc["Delete"] = "删除"
        Loc["Delete %s for all your characters?"] = "为你的所有角色删除%s？"
        Loc["Don't save"] = "不保存"
        Loc["Each spec uses one profile, and it comes in when you swap specs. Profiles are shared by all your characters."] = "每个专精使用一个配置，切换专精时启用。配置由你的所有角色共用。"
        Loc["Each spec uses one profile. It comes in when you swap specs."] = "每个专精使用一个配置，切换专精时启用。"
        Loc["Keep it"] = "保留"
        Loc["Make, copy, rename and set up profiles there, in use or not. Also in the kit's right-click menu."] = "在那里新建、复制、重命名和设置配置，无论是否正在使用。也可以从套件的右键菜单打开。"
        Loc["New profile"] = "新配置"
        Loc["Not on your kit right now: saving changes the profile only."] = "当前不在你的套件上：保存只会更改这个配置。"
        Loc["Not used by a spec yet. Pick it for one at the top."] = "还没有专精使用它。可在顶部为某个专精选择它。"
        Loc["Numbers show which of your specs use a profile; gold is the spec you're in."] = "数字表示你的哪个专精使用该配置；金色为你当前的专精。"
        Loc["On your kit now. In combat: saving waits until the fight's over."] = "正在你的套件上。战斗中：保存会等到战斗结束。"
        Loc["On your kit now: saving puts your changes on it, and picks you make on the kit save here too."] = "正在你的套件上：保存会把更改应用到套件，你在套件上做的选择也会保存到这里。"
        Loc["Open the profile window"] = "打开配置窗口"
        Loc["Profile"] = "配置"
        Loc["Profile: %s"] = "配置：%s"
        Loc["Profiles"] = "配置"
        Loc["Profiles..."] = "配置..."
        Loc["Put %s back to how it came? Your changes to it are lost."] = "把%s恢复为初始状态？你对它的更改将会丢失。"
        Loc["Put this built-in profile back to how it came."] = "把这个内置配置恢复为初始状态。"
        Loc["Rename"] = "重命名"
        Loc["Reset"] = "重置"
        Loc["Save"] = "保存"
        Loc["Save your changes to %s?"] = "保存对%s的更改？"
        Loc["Spec %d"] = "专精 %d"
        Loc["Spec %d uses"] = "专精 %d 使用"
        Loc["The profile changes once you're out of combat."] = "脱离战斗后才会更换配置。"
        Loc["The profile in use can only change out of combat."] = "正在使用的配置只能在脱离战斗后更改。"
        Loc["The spec you're in now."] = "你当前的专精。"
        Loc["There's already a profile called %s."] = "已经有名为%s的配置。"
        Loc["Unsaved changes."] = "有未保存的更改。"
        Loc["Unsaved changes. Save once you're out of combat."] = "有未保存的更改。脱离战斗后再保存。"
        Loc["Used by %s"] = "使用者：%s"
        Loc["YOURS"] = "你的"
        Loc["Your specs"] = "你的专精"
        Loc["active"] = "当前"
        Loc["changed"] = "已更改"
    elseif locale == "zhTW" then
        -- Traditional Chinese: made from the zhCN lines above by Warlock Kit's
        -- tools/make_zhtw.py. Change those (or its word list), not these.
        Loc["Range"] = "距離"
        Loc["Range dot"] = "距離指示點"
        Loc["A dot on the top right of a button while you have a target: white in range, red out of range. On any button with a spell or item that has a range."] = "有目標時按鈕右上角顯示一個點：在距離內為白色，超出距離為紅色。適用於任何帶有距離的法術或物品按鈕。"
        -- Profiles (Profiles.lua)
        Loc[" and "] = "和"
        Loc["%s copy"] = "%s 副本"
        Loc["%s profiles"] = "%s配置"
        Loc["%s use it. They switch to:"] = "%s 正在使用它。它們改用："
        Loc["%s's setup"] = "%s的設定"
        Loc["%s, Spec %d"] = "%s，專精 %d"
        Loc["%s: now using %s."] = "%s：現在使用%s。"
        Loc["+ New"] = "+ 新建"
        Loc["A new profile with the kit's starting settings. Name it, set it up, Save. Your kit isn't touched."] = "用套件的初始設定新建一個配置。命名、設定，然後儲存。不會改動你的套件。"
        Loc["A new profile with the same settings as the one shown."] = "新建一個與當前顯示的配置設定相同的配置。"
        Loc["A profile needs a name."] = "配置需要一個名稱。"
        Loc["BUILT-IN"] = "內建"
        Loc["Built-in"] = "內建"
        Loc["Built-in profiles keep their names."] = "內建配置不能改名。"
        Loc["Cancel"] = "取消"
        Loc["Copy"] = "複製"
        Loc["Delete"] = "刪除"
        Loc["Delete %s for all your characters?"] = "為你的所有角色刪除%s？"
        Loc["Don't save"] = "不儲存"
        Loc["Each spec uses one profile, and it comes in when you swap specs. Profiles are shared by all your characters."] = "每個專精使用一個配置，切換專精時啟用。配置由你的所有角色共用。"
        Loc["Each spec uses one profile. It comes in when you swap specs."] = "每個專精使用一個配置，切換專精時啟用。"
        Loc["Keep it"] = "保留"
        Loc["Make, copy, rename and set up profiles there, in use or not. Also in the kit's right-click menu."] = "在那裡新建、複製、重新命名和設定配置，無論是否正在使用。也可以從套件的右鍵選單開啟。"
        Loc["New profile"] = "新配置"
        Loc["Not on your kit right now: saving changes the profile only."] = "當前不在你的套件上：儲存只會更改這個配置。"
        Loc["Not used by a spec yet. Pick it for one at the top."] = "還沒有專精使用它。可在頂部為某個專精選擇它。"
        Loc["Numbers show which of your specs use a profile; gold is the spec you're in."] = "數字表示你的哪個專精使用該配置；金色為你當前的專精。"
        Loc["On your kit now. In combat: saving waits until the fight's over."] = "正在你的套件上。戰鬥中：儲存會等到戰鬥結束。"
        Loc["On your kit now: saving puts your changes on it, and picks you make on the kit save here too."] = "正在你的套件上：儲存會把更改應用到套件，你在套件上做的選擇也會儲存到這裡。"
        Loc["Open the profile window"] = "開啟配置視窗"
        Loc["Profile"] = "配置"
        Loc["Profile: %s"] = "配置：%s"
        Loc["Profiles"] = "配置"
        Loc["Profiles..."] = "配置..."
        Loc["Put %s back to how it came? Your changes to it are lost."] = "把%s恢復為初始狀態？你對它的更改將會丟失。"
        Loc["Put this built-in profile back to how it came."] = "把這個內建配置恢復為初始狀態。"
        Loc["Rename"] = "重新命名"
        Loc["Reset"] = "重設"
        Loc["Save"] = "儲存"
        Loc["Save your changes to %s?"] = "儲存對%s的更改？"
        Loc["Spec %d"] = "專精 %d"
        Loc["Spec %d uses"] = "專精 %d 使用"
        Loc["The profile changes once you're out of combat."] = "脫離戰鬥後才會更換配置。"
        Loc["The profile in use can only change out of combat."] = "正在使用的配置只能在脫離戰鬥後更改。"
        Loc["The spec you're in now."] = "你當前的專精。"
        Loc["There's already a profile called %s."] = "已經有名為%s的配置。"
        Loc["Unsaved changes."] = "有未儲存的更改。"
        Loc["Unsaved changes. Save once you're out of combat."] = "有未儲存的更改。脫離戰鬥後再儲存。"
        Loc["Used by %s"] = "使用者：%s"
        Loc["YOURS"] = "你的"
        Loc["Your specs"] = "你的專精"
        Loc["active"] = "當前"
        Loc["changed"] = "已更改"
    end
end

-- Kit Core's helpers (U), looked up each time: a newer Kit Core loaded
-- after this file brings a new table.
function K.U() return _G.KitCore and _G.KitCore.U end
