local addonName, ns = ...

---------------------------------------------------------------------------
-- Kit Class: the parts the class kits share, for WoW Forever.
--
-- Kit Core is in every kit (First Aid, Camping, Fishing and the class kits
-- alike). What only a class kit needs lives here instead, so the other kits
-- don't carry it and don't move to a new version when it changes: the range
-- dot on a kit's buttons (Range.lua), profiles (Profiles.lua) and the
-- cooldown bar (Cooldowns.lua); next the target bar, the DoT bars and the
-- proc timers, which Warlock Kit and Druid Kit each have a copy of now.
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

-- v4: the cooldown bar (Cooldowns.lua), from Warlock Kit.
-- v5: which profile each spec uses is kept by character, not first name.
local VERSION = 5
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
        -- Cooldown bar (Cooldowns.lua)
        Loc["Cooldown bar"] = "冷却条"
        Loc["Drag to move. Hold Shift to place it freely."] = "拖动以移动。按住 Shift 可自由放置。"
        Loc["Right-click when you're done."] = "完成后右键点击。"
        Loc["the cooldown bar"] = "冷却条"
        Loc["Drag it to move it. Which cooldowns show, and their order: Settings > Timers > Cooldowns."] = "拖动以移动它。显示哪些冷却及其顺序：设置 > 计时器 > 冷却。"
        Loc["No cooldowns to show: none ticked in the settings (Cooldowns > Which cooldowns), or none known yet."] = "没有可显示的冷却：设置中一个都没勾选（冷却 > 显示哪些冷却），或者还一个都不会。"
        Loc["The cooldown bar can be moved out of combat."] = "冷却条只能在脱离战斗后移动。"
        Loc["Cooldown bar: drag it to move it on the grid (Shift for free). It shows just the cooldowns ticked in the settings, in their order there (Which cooldowns). Done (or Esc, or %s cooldowns lock) when you're finished."] = "冷却条：拖动它在网格上移动（按住 Shift 自由放置）。它只显示设置中勾选的冷却，并按设置中的顺序排列（显示哪些冷却）。完成后点击“完成”（或按 Esc，或 %s cooldowns lock）。"
        Loc["Cooldown bar:"] = "冷却条："
        Loc["known"] = "已学会"
        Loc["not known"] = "未学会"
        Loc["on the bar"] = "在冷却条上"
        Loc["off the bar"] = "不在冷却条上"
        Loc["%s left"] = "剩余 %s"
        Loc["ready"] = "已就绪"
        Loc["; lasts %s"] = "；冷却 %s"
        Loc["%s cooldowns move: a test bar to drag into place (which cooldowns show, and their order, are in the settings). %s cooldowns lock, reset."] = "%s cooldowns move：显示一个测试条，拖到想要的位置（显示哪些冷却及其顺序在设置中选择）。%s cooldowns lock、reset。"
        Loc["Its cooldown after you use one (shared by every rank)."] = "使用后的冷却（所有等级共享）。"
        Loc["Shows once you know the spell."] = "学会该法术后显示。"
        Loc["You don't have this one yet: it shows once you do."] = "你还没有这个：学会后就会显示。"
        Loc["Click to take it off the bar."] = "点击把它从条上去掉。"
        Loc["Click to put it on the bar."] = "点击把它放到条上。"
        Loc["Tick the cooldowns to show"] = "勾选要显示的冷却"
        Loc["Cooldown bar (preview)"] = "冷却条（预览）"
        Loc["Nothing to show: tick a cooldown you know."] = "没有可显示的：勾选一个你会的冷却。"
        Loc["Soonest ready first is on: the bar sorts by time left. This order is used when it's off."] = "“最先就绪的在前”已开启：冷却条按剩余时间排序。关闭后才使用这里的顺序。"
        Loc["Drag an icon to change the order."] = "拖动图标可更改顺序。"
        Loc["Drag to change the order. Untick it in the list to take it off the bar."] = "拖动可更改顺序。在列表中取消勾选可把它从冷却条上去掉。"
        Loc["Cooldowns"] = "冷却"
        Loc["Show the cooldown bar"] = "显示冷却条"
        Loc["A row of icons for your longer cooldowns, each with a swipe and its time left. It works in combat: the kit times each one from your cast."] = "一排图标显示你较长的冷却，每个都有转圈遮罩和剩余时间。战斗中也有效：套件根据你的施法为每个计时。"
        Loc["Show the icons"] = "图标显示方式"
        Loc["While on cooldown: an icon comes in as you use the spell and goes once it's ready again. Always: every one you know stays on the bar, bright when it's ready."] = "冷却中时：使用法术时图标出现，冷却结束后消失。始终：你会的每个都留在冷却条上，就绪时为明亮状态。"
        Loc["While on cooldown"] = "冷却中时"
        Loc["Always"] = "始终"
        Loc["Which cooldowns"] = "显示哪些冷却"
        Loc["Tick the cooldowns to show on the bar. Beside them, the bar as it will look, with just the ones ticked that you know. Drag its icons to change the order."] = "勾选要在冷却条上显示的冷却。旁边是冷却条显示出来的样子，只有勾选了且你会的才会出现。拖动其中的图标可更改顺序。"
        Loc["Their order is set in the kit's settings window (%s), under Which cooldowns."] = "它们的顺序在套件的设置窗口（%s）中的“显示哪些冷却”里设置。"
        Loc["Order"] = "顺序"
        Loc["Your order: as you've set it under Which cooldowns (drag the icons in the preview). Soonest ready first: the one with the least time left first."] = "你的顺序：按你在“显示哪些冷却”中设置的顺序（在预览中拖动图标）。最先就绪的在前：剩余时间最少的排在最前。"
        Loc["Your order"] = "你的顺序"
        Loc["Soonest ready first"] = "最先就绪的在前"
        Loc["Flash when one's ready"] = "就绪时闪光"
        Loc["A short gold flash round an icon as its cooldown ends."] = "冷却结束时，图标周围短暂闪一下金光。"
        Loc["Position"] = "位置"
        Loc["Show a test bar to move it"] = "显示测试条以便移动"
        Loc["Move"] = "移动"
        Loc["The cooldowns ticked under Which cooldowns that you know, in their order there, where your bar goes, running sample timers over a grid like SSBT's. Drag it to move it: it snaps to the grid and the middle of the screen (Shift places it freely). Done, Esc or Move again when you're finished. Also %s cooldowns move."] = "在你的冷却条所在位置显示“显示哪些冷却”中勾选且你会的冷却，按那里的顺序排列，运行示例计时，下面是类似 SSBT 的网格。拖动它即可移动：它会吸附到网格和屏幕中线（按住 Shift 自由放置）。完成后点击“完成”、按 Esc 或再点一次“移动”。也可用 %s cooldowns move。"
        Loc["Back to the start"] = "回到初始位置"
        Loc["Put the cooldown bar back at its starting spot, under the middle of the screen."] = "把冷却条放回初始位置，即屏幕中间下方。"
        Loc["Look"] = "外观"
        Loc["Shape"] = "形状"
        Loc["Round in the kit's gold ring, or square with a thin gold edge."] = "圆形并带套件的金色环，或方形并带金色细边。"
        Loc["Round"] = "圆形"
        Loc["Square"] = "方形"
        Loc["Border round the icons"] = "图标边框"
        Loc["The gold ring (round) or thin gold edge (square) round each icon. Off: just the icons."] = "每个图标周围的金色环（圆形）或金色细边（方形）。关闭：只有图标。"
        Loc["Icon size"] = "图标大小"
        Loc["How big each icon is."] = "每个图标的大小。"
        Loc["Space between icons"] = "图标间距"
        Loc["0 puts the icons right against each other."] = "0 表示图标紧挨在一起。"
        Loc["Layout"] = "布局"
        Loc["A row across, or a column down."] = "横向一行，或纵向一列。"
        Loc["Row"] = "行"
        Loc["Column"] = "列"
        Loc["Grows from"] = "排列起点"
        Loc["Where the icons gather when only some are showing: the middle of the bar, its start (left, or top for a column) or its end (right, or bottom)."] = "只显示部分图标时它们聚集的位置：冷却条中间、起点（左侧，列布局为顶部）或终点（右侧，或底部）。"
        Loc["Middle"] = "中间"
        Loc["Start"] = "起点"
        Loc["End"] = "终点"
        Loc["Swipe on the icon"] = "图标上的转圈遮罩"
        Loc["The icon darkens over the time left, opening as it runs, like the game's cooldowns. Off: a cooling icon is greyed instead."] = "图标在剩余时间部分变暗，随时间推移逐渐打开，和游戏自身的冷却一样。关闭时：冷却中的图标改为变灰。"
        Loc["Show the time left"] = "显示剩余时间"
        Loc["The time left, on the icon."] = "图标上显示剩余时间。"
        Loc["Size"] = "大小"
        Loc["Scale of the whole bar."] = "整个冷却条的缩放。"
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
        -- Cooldown bar (Cooldowns.lua)
        Loc["Cooldown bar"] = "冷卻條"
        Loc["Drag to move. Hold Shift to place it freely."] = "拖曳以移動。按住 Shift 可自由放置。"
        Loc["Right-click when you're done."] = "完成後右鍵點擊。"
        Loc["the cooldown bar"] = "冷卻條"
        Loc["Drag it to move it. Which cooldowns show, and their order: Settings > Timers > Cooldowns."] = "拖曳以移動它。顯示哪些冷卻及其順序：設定 > 計時器 > 冷卻。"
        Loc["No cooldowns to show: none ticked in the settings (Cooldowns > Which cooldowns), or none known yet."] = "沒有可顯示的冷卻：設定中一個都沒勾選（冷卻 > 顯示哪些冷卻），或者還一個都不會。"
        Loc["The cooldown bar can be moved out of combat."] = "冷卻條只能在脫離戰鬥後移動。"
        Loc["Cooldown bar: drag it to move it on the grid (Shift for free). It shows just the cooldowns ticked in the settings, in their order there (Which cooldowns). Done (or Esc, or %s cooldowns lock) when you're finished."] = "冷卻條：拖曳它在網格上移動（按住 Shift 自由放置）。它只顯示設定中勾選的冷卻，並按設定中的順序排列（顯示哪些冷卻）。完成後點擊「完成」（或按 Esc，或 %s cooldowns lock）。"
        Loc["Cooldown bar:"] = "冷卻條："
        Loc["known"] = "已學會"
        Loc["not known"] = "未學會"
        Loc["on the bar"] = "在冷卻條上"
        Loc["off the bar"] = "不在冷卻條上"
        Loc["%s left"] = "剩餘 %s"
        Loc["ready"] = "已就緒"
        Loc["; lasts %s"] = "；冷卻 %s"
        Loc["%s cooldowns move: a test bar to drag into place (which cooldowns show, and their order, are in the settings). %s cooldowns lock, reset."] = "%s cooldowns move：顯示一個測試條，拖到想要的位置（顯示哪些冷卻及其順序在設定中選擇）。%s cooldowns lock、reset。"
        Loc["Its cooldown after you use one (shared by every rank)."] = "使用後的冷卻（所有等級共享）。"
        Loc["Shows once you know the spell."] = "學會該法術後顯示。"
        Loc["You don't have this one yet: it shows once you do."] = "你還沒有這個：學會後就會顯示。"
        Loc["Click to take it off the bar."] = "點擊把它從條上去掉。"
        Loc["Click to put it on the bar."] = "點擊把它放到條上。"
        Loc["Tick the cooldowns to show"] = "勾選要顯示的冷卻"
        Loc["Cooldown bar (preview)"] = "冷卻條（預覽）"
        Loc["Nothing to show: tick a cooldown you know."] = "沒有可顯示的：勾選一個你會的冷卻。"
        Loc["Soonest ready first is on: the bar sorts by time left. This order is used when it's off."] = "「最先就緒的在前」已開啟：冷卻條按剩餘時間排序。關閉後才使用這裡的順序。"
        Loc["Drag an icon to change the order."] = "拖曳圖示可更改順序。"
        Loc["Drag to change the order. Untick it in the list to take it off the bar."] = "拖曳可更改順序。在列表中取消勾選可把它從冷卻條上去掉。"
        Loc["Cooldowns"] = "冷卻"
        Loc["Show the cooldown bar"] = "顯示冷卻條"
        Loc["A row of icons for your longer cooldowns, each with a swipe and its time left. It works in combat: the kit times each one from your cast."] = "一排圖示顯示你較長的冷卻，每個都有轉圈遮罩和剩餘時間。戰鬥中也有效：套件根據你的施法為每個計時。"
        Loc["Show the icons"] = "圖示顯示方式"
        Loc["While on cooldown: an icon comes in as you use the spell and goes once it's ready again. Always: every one you know stays on the bar, bright when it's ready."] = "冷卻中時：使用法術時圖示出現，冷卻結束後消失。始終：你會的每個都留在冷卻條上，就緒時為明亮狀態。"
        Loc["While on cooldown"] = "冷卻中時"
        Loc["Always"] = "始終"
        Loc["Which cooldowns"] = "顯示哪些冷卻"
        Loc["Tick the cooldowns to show on the bar. Beside them, the bar as it will look, with just the ones ticked that you know. Drag its icons to change the order."] = "勾選要在冷卻條上顯示的冷卻。旁邊是冷卻條顯示出來的樣子，只有勾選了且你會的才會出現。拖曳其中的圖示可更改順序。"
        Loc["Their order is set in the kit's settings window (%s), under Which cooldowns."] = "它們的順序在套件的設定視窗（%s）中的「顯示哪些冷卻」裡設定。"
        Loc["Order"] = "順序"
        Loc["Your order: as you've set it under Which cooldowns (drag the icons in the preview). Soonest ready first: the one with the least time left first."] = "你的順序：按你在「顯示哪些冷卻」中設定的順序（在預覽中拖曳圖示）。最先就緒的在前：剩餘時間最少的排在最前。"
        Loc["Your order"] = "你的順序"
        Loc["Soonest ready first"] = "最先就緒的在前"
        Loc["Flash when one's ready"] = "就緒時閃光"
        Loc["A short gold flash round an icon as its cooldown ends."] = "冷卻結束時，圖示周圍短暫閃一下金光。"
        Loc["Position"] = "位置"
        Loc["Show a test bar to move it"] = "顯示測試條以便移動"
        Loc["Move"] = "移動"
        Loc["The cooldowns ticked under Which cooldowns that you know, in their order there, where your bar goes, running sample timers over a grid like SSBT's. Drag it to move it: it snaps to the grid and the middle of the screen (Shift places it freely). Done, Esc or Move again when you're finished. Also %s cooldowns move."] = "在你的冷卻條所在位置顯示「顯示哪些冷卻」中勾選且你會的冷卻，按那裡的順序排列，執行示例計時，下面是類似 SSBT 的網格。拖曳它即可移動：它會吸附到網格和螢幕中線（按住 Shift 自由放置）。完成後點擊「完成」、按 Esc 或再點一次「移動」。也可用 %s cooldowns move。"
        Loc["Back to the start"] = "回到初始位置"
        Loc["Put the cooldown bar back at its starting spot, under the middle of the screen."] = "把冷卻條放回初始位置，即螢幕中間下方。"
        Loc["Look"] = "外觀"
        Loc["Shape"] = "形狀"
        Loc["Round in the kit's gold ring, or square with a thin gold edge."] = "圓形並帶套件的金色環，或方形並帶金色細邊。"
        Loc["Round"] = "圓形"
        Loc["Square"] = "方形"
        Loc["Border round the icons"] = "圖示邊框"
        Loc["The gold ring (round) or thin gold edge (square) round each icon. Off: just the icons."] = "每個圖示周圍的金色環（圓形）或金色細邊（方形）。關閉：只有圖示。"
        Loc["Icon size"] = "圖示大小"
        Loc["How big each icon is."] = "每個圖示的大小。"
        Loc["Space between icons"] = "圖示間距"
        Loc["0 puts the icons right against each other."] = "0 表示圖示緊挨在一起。"
        Loc["Layout"] = "佈局"
        Loc["A row across, or a column down."] = "橫向一行，或縱向一列。"
        Loc["Row"] = "行"
        Loc["Column"] = "列"
        Loc["Grows from"] = "排列起點"
        Loc["Where the icons gather when only some are showing: the middle of the bar, its start (left, or top for a column) or its end (right, or bottom)."] = "只顯示部分圖示時它們聚集的位置：冷卻條中間、起點（左側，列佈局為頂部）或終點（右側，或底部）。"
        Loc["Middle"] = "中間"
        Loc["Start"] = "起點"
        Loc["End"] = "終點"
        Loc["Swipe on the icon"] = "圖示上的轉圈遮罩"
        Loc["The icon darkens over the time left, opening as it runs, like the game's cooldowns. Off: a cooling icon is greyed instead."] = "圖示在剩餘時間部分變暗，隨時間推移逐漸開啟，和遊戲自身的冷卻一樣。關閉時：冷卻中的圖示改為變灰。"
        Loc["Show the time left"] = "顯示剩餘時間"
        Loc["The time left, on the icon."] = "圖示上顯示剩餘時間。"
        Loc["Size"] = "大小"
        Loc["Scale of the whole bar."] = "整個冷卻條的縮放。"
    end
end

-- Kit Core's helpers (U), looked up each time: a newer Kit Core loaded
-- after this file brings a new table.
function K.U() return _G.KitCore and _G.KitCore.U end
