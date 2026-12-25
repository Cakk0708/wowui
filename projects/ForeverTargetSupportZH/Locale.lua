local _, NS = ...

NS.ADDON_VERSION = "1.1.0"
NS.LOCALE_MODES = { "auto", "zhCN", "enUS" }

function NS.IsChineseLocale(locale)
    return locale == "zhCN" or locale == "zhTW"
end

function NS.NormalizeMode(mode)
    if type(mode) ~= "string" then
        return nil
    end
    local lower = mode:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if lower == "auto" or lower == "default" or lower == "自动" then
        return "auto"
    elseif lower == "zh" or lower == "cn" or lower == "zhcn" or lower == "zh_cn"
        or lower == "zh-cn" or lower == "chinese" or lower == "中文" or lower == "简体中文" then
        return "zhCN"
    elseif lower == "en" or lower == "us" or lower == "enus" or lower == "en_us"
        or lower == "en-us" or lower == "english" or lower == "英文" then
        return "enUS"
    end
    return nil
end

function NS.ResolveLanguage(mode, clientLocale)
    local normalized = NS.NormalizeMode(mode) or "auto"
    if normalized == "zhCN" then
        return "zhCN"
    elseif normalized == "enUS" then
        return "enUS"
    end
    local loc = clientLocale or (GetLocale and GetLocale()) or "enUS"
    if NS.IsChineseLocale(loc) then
        return "zhCN"
    end
    return "enUS"
end

-- Exact English -> Simplified Chinese mappings for Forever Target Support v1.8.8
local EXACT = {
    -- Addon title / bindings / minimap
    ["Forever Target Support"] = "Forever Target Support（目标指引）",
    ["Click: options"] = "点击：打开设置窗口",
    ["Drag: move this button"] = "拖动：移动按钮位置",
    ["Friendly arrow on target (on / off)"] = "在目标头顶开关友方箭头",

    -- Profile bar & lock overlays
    ["Profile"] = "配置档",
    ["Generic"] = "通用",
    ["Rename"] = "重命名",
    ["Save"] = "保存",
    ["Reset"] = "重置",
    ["Reset this profile to the Generic settings"] = "将此配置档重置为通用默认设置",
    ["Generic = default settings (read-only, colour presets allowed). Pick a Personal or Shared profile to change more."] =
        "通用配置 = 默认设置（只读，允许应用配色预设）。请先选择个人或共享配置以修改更多项。",
    ["Settings can't be changed in combat"] = "战斗中无法修改设置",

    -- Top bar checkboxes & tabs & footer
    ["Enable target arrows"] = "启用目标箭头",
    ["Show minimap button"] = "显示小地图按钮",
    ["Arrows"] = "箭头设置",
    ["More features"] = "更多功能",
    ["More addons: curseforge.com/members/legendarny_piotr/projects"] =
        "更多插件：curseforge.com/members/legendarny_piotr/projects",

    -- Arrow sections (headers, buttons, slider labels)
    ["Preview"] = "预览",
    ["Size"] = "大小",
    ["Current target"] = "当前目标",
    ["Enemies attacking your allies"] = "正在攻击己方的敌人",
    ["Next targets (predicted)"] = "下一目标（预测顺位）",
    ["Tagged targets"] = "已被抢怪目标",
    ["Friendly target (button)"] = "友方目标箭头（按钮标记）",
    ["Friendly focus"] = "友方焦点",

    -- Arrow section tooltips (both full multi-paragraph & per-paragraph for clients that split \n)
    ["The enemy you have selected right now.\n\nIf another player already tagged it, the arrow also gets a black X."] =
        "你当前选中的敌对目标。\n\n如果该目标已被其他玩家抢先开怪（灰名），箭头上会叠加一个黑色叉号。",
    ["The enemy you have selected right now."] =
        "你当前选中的敌对目标。",
    ["If another player already tagged it, the arrow also gets a black X."] =
        "如果该目标已被其他玩家抢先开怪（灰名），箭头上会叠加一个黑色叉号。",

    ["Enemies attacking you, your pet/demon, or a member of your party or raid (and their pets).\n\nAlso appears next to your pet when it is being hit. The number shows its place in the TAB / LB order."] =
        "正在攻击你、你的宠物/恶魔，或小队/团队成员（及其宠物）的敌人。\n\n当你的宠物受击时也会在宠物旁显示。数字代表 TAB / 手柄 LB 切目标的预测顺位。",
    ["Enemies attacking you, your pet/demon, or a member of your party or raid (and their pets)."] =
        "正在攻击你、你的宠物/恶魔，或小队/团队成员（及其宠物）的敌人。",
    ["Also appears next to your pet when it is being hit. The number shows its place in the TAB / LB order."] =
        "当你的宠物受击时也会在宠物旁显示。数字代表 TAB / 手柄 LB 切目标的预测顺位。",

    ["Predicted order in which TAB (keyboard) or LB (gamepad) will select enemies: 1, 2, 3...\n\n\"1-2\" means the game may pick either of them first (they are at the same distance)."] =
        "预测按 TAB（键盘）或 LB（手柄）切换敌对目标的顺序：1、2、3……\n\n“1-2”表示这些敌人处于相同测量距离，游戏可能先选中其中任意一个。",
    ["Predicted order in which TAB (keyboard) or LB (gamepad) will select enemies: 1, 2, 3..."] =
        "预测按 TAB（键盘）或 LB（手柄）切换敌对目标的顺序：1、2、3……",
    ["\"1-2\" means the game may pick either of them first (they are at the same distance)."] =
        "“1-2”表示这些敌人处于相同测量距离，游戏可能先选中其中任意一个。",

    ["Enemies another player already tagged (attacked first). Their arrow is crossed out with a black X - you won't get loot or credit for them.\n\nIf you select it or it attacks you, it gets that arrow instead, still crossed out."] =
        "已被其他玩家抢先攻击的敌人，箭头上会标有黑色叉号——击杀后你不会获得拾取或任务进度。\n\n若你选中它或它攻击你，会改用对应类型的箭头，但仍保留黑色叉号。",
    ["Enemies another player already tagged (attacked first). Their arrow is crossed out with a black X - you won't get loot or credit for them."] =
        "已被其他玩家抢先攻击的敌人，箭头上会标有黑色叉号——击杀后你不会获得拾取或任务进度。",
    ["If you select it or it attacks you, it gets that arrow instead, still crossed out."] =
        "若你选中它或它攻击你，会改用对应类型的箭头，但仍保留黑色叉号。",

    ["Green arrow on an ally you picked with the small arrow button above the target frame.\n\nFriendly nameplates are turned on automatically while it is used. Not shown in dungeons."] =
        "通过目标框体上方的小箭头按钮标记友方后显示的箭头。\n\n使用期间会自动开启友方姓名板。副本内不显示。",
    ["Green arrow on an ally you picked with the small arrow button above the target frame."] =
        "通过目标框体上方的小箭头按钮标记友方后显示的箭头。",
    ["Friendly nameplates are turned on automatically while it is used. Not shown in dungeons."] =
        "使用期间会自动开启友方姓名板。副本内不显示。",

    ["Arrow on the ally you set as your focus.\n\nFriendly nameplates are turned on automatically while it is used. Not shown in dungeons."] =
        "显示在你设为焦点的友方目标头顶的箭头。\n\n使用期间会自动开启友方姓名板。副本内不显示。",
    ["Arrow on the ally you set as your focus."] =
        "显示在你设为焦点的友方目标头顶的箭头。",

    -- Color swatch tooltips
    ["Gold"] = "金色",
    ["Orange"] = "橙色",
    ["Yellow"] = "黄色",
    ["Green"] = "绿色",
    ["Cyan"] = "青色",
    ["Blue"] = "蓝色",
    ["Purple"] = "紫色",
    ["Pink"] = "粉色",
    ["White"] = "白色",
    ["Grey"] = "灰色",

    -- Page 1 right column: behaviour
    ["Numbered enemies"] = "编号敌人范围",
    ["Only enemies fighting me, my pet or group"] = "仅与我、宠物或队伍交战中的敌人",
    ["All enemies in nameplate range"] = "姓名板范围内的所有敌人",
    ["Nameplate range (yards, game setting)"] = "姓名板显示距离（码，游戏系统设置）",
    ["Cross out enemies already tagged by someone else"] = "为已被他人抢怪的敌人叠加黑色叉号",
    ["Thin line to nameplate (foes & friends)"] = "显示连接到姓名板的细线（敌我通用）",
    ["Arrow height above nameplate"] = "箭头相对姓名板的高度",
    ["Show enemies behind you at screen edge"] = "在屏幕边缘显示身后的敌人",

    -- Page 2: More features (left column)
    ["Visibility"] = "显示条件",
    ["Hide arrows in cities and inns"] = "在主城和旅店中隐藏箭头",
    ["Hide arrows out of combat"] = "非战斗状态隐藏箭头",
    ["Hide arrows in dungeons and raids"] = "在地下城和团队副本中隐藏箭头",
    ["Look"] = "外观效果",
    ["Pulse target arrow when more than 3 enemies attack you"] = "超过 3 个敌人攻击你时脉动提示目标箭头",
    ["Special arrow shape for elite and rare enemies"] = "为精英和稀有敌人使用特殊箭头造型",
    ["Colour presets"] = "配色预设",
    ["Default"] = "默认",
    ["High contrast"] = "高对比度",
    ["Colorblind"] = "色盲友好",
    ["Share settings"] = "配置分享",
    ["Export"] = "导出",
    ["Import"] = "导入",
    ["Copy your arrow settings as text, or paste settings from another player."] =
        "将当前箭头配置复制为文本，或粘贴导入他人分享的配置。",

    -- Page 2: More features (right column)
    ["Range"] = "距离提示",
    ["Fade the target arrow when out of spell range"] = "超出法术射程时淡化目标箭头",
    ["Distance at arrow (approx. yards)"] = "在箭头旁显示估算距离（码）",
    ["Red tint on spells out of range (action bars)"] = "技能超出射程时动作条按钮染红",
    ["Attackers"] = "受击计数",
    ["Show how many enemies are fighting me"] = "显示正在攻击我的敌人数量",
    ["Lock counter position"] = "锁定计数器位置",
    ["Sound when a new enemy attacks you"] = "有新敌人攻击你时播放提示音",
    ["(volume: Options > Audio > Effects)"] = "（音量位置：选项 > 音频 > 音效）",
    ["Counter text size"] = "计数文字大小",
    ["Unlocked: drag the counter while this window is open.\nThe number grows a little with each enemy (up to 5)."] =
        "未锁定时：打开本设置窗口即可拖动计数器。\n每多一个敌人攻击你，数字都会略微放大（最多 5 档）。",
    ["Quests"] = "任务",
    ["Quest marker and progress on top of the arrow"] = "在箭头上方显示任务感叹号与进度",
    ["Friendly arrow"] = "友方箭头",
    ["Arrow on your focus (friendly)"] = "在友方焦点头顶显示箭头",
    ["Small arrow button above the target frame"] = "在目标框体上方显示友方标记小按钮",
    ["Colours and sizes: \"Arrows\" tab. Friendly nameplates turn on\nautomatically while a friendly arrow is used."] =
        "颜色与大小请在“箭头设置”页调整。启用友方箭头期间\n会自动开启友方姓名板。",

    -- Live preview window (Preview.lua)
    ["Dummy Boar"] = "测试野猪",
    ["Your current target"] = "你当前的目标",
    ["Enemy attacking your allies"] = "正在攻击己方的敌人",
    ["Predicted next target"] = "预测的下一个目标",
    ["Tagged by another player"] = "已被其他玩家抢怪",
    ["(cross-out is turned off)"] = "（已关闭叉号标记）",
    ["Tagged by another player\n(cross-out is turned off)"] = "已被其他玩家抢怪\n（已关闭叉号标记）",
    ["Friendly arrow (button)"] = "友方箭头（按钮标记）",
    ["Friendly focus arrow"] = "友方焦点箭头",

    -- Nameplate disabled popup (Popup.lua)
    ["Enemy Nameplates are turned off. Target arrows can only be shown while Enemy Nameplates are on."] =
        "敌方姓名板已关闭。必须开启敌方姓名板才能显示目标箭头。",
    ["Enable Enemy Nameplates"] = "开启敌方姓名板",
    ["Continue without addon"] = "本次不使用插件",

    -- Friendly mark button tooltip & attacker counter (Extras.lua)
    ["Click: green arrow on this target (on / off)."] = "点击：在此友方目标头顶开启/关闭箭头标记。",
    ["attacking you"] = "个敌人正在攻击你",
    ["attacking you (drag me)"] = "个敌人正在攻击你（可拖动）",

    -- Export / Import dialog (Extras.lua & Core.lua)
    ["Export settings"] = "导出配置",
    ["Click the text, press Ctrl+C to copy it, and share it with other players."] =
        "点击文本框，按 Ctrl+C 复制配置字符串并分享给其他玩家。",
    ["Import settings"] = "导入配置",
    ["Paste a settings text (Ctrl+V) and press Import. It goes into your current profile."] =
        "按 Ctrl+V 粘贴配置字符串后点击“导入”，配置将写入当前配置档。",
    ["Pick a Personal or Shared profile first."] = "请先选择一个个人或共享配置档。",
    ["Not in combat."] = "战斗中无法导入。",
    ["This is not a Forever Target Support settings text."] = "这不是有效的 Forever Target Support 配置文本。",
    ["Nothing to import."] = "没有可导入的有效设置。",
}

local PROFILE_TAGS = {
    ["default for everyone"] = "全局默认",
    ["all characters"] = "所有角色",
    ["this character only"] = "仅当前角色",
    ["empty - all characters"] = "空 - 所有角色",
    ["empty - this character only"] = "空 - 仅当前角色",
}

NS.EXACT = EXACT
NS.PROFILE_TAGS = PROFILE_TAGS

local function TranslateProfileLabel(label)
    if label == "Generic" then
        return "通用"
    end
    local n = label:match("^Personal (%d+)$")
    if n then
        return "个人 " .. n
    end
    n = label:match("^Shared (%d+)$")
    if n then
        return "共享 " .. n
    end
    return label
end

local function TranslateProfileTag(tag)
    -- Format: "|cffxxxxxx(tag text)|r" or "(tag text)"
    local prefix, inner, suffix = tag:match("^(|c%x%x%x%x%x%x%x%x)%((.-)%)(|r)$")
    if prefix and inner then
        local zh = PROFILE_TAGS[inner]
        if zh then
            return prefix .. "(" .. zh .. ")" .. suffix
        end
        return tag
    end
    inner = tag:match("^%((.-)%)$")
    if inner and PROFILE_TAGS[inner] then
        return "(" .. PROFILE_TAGS[inner] .. ")"
    end
    return tag
end

function NS.Translate(text, lang)
    if type(text) ~= "string" or text == "" then
        return text
    end
    if lang ~= "zhCN" then
        return text
    end

    -- 1. Direct exact match
    local exact = EXACT[text]
    if exact then
        return exact
    end

    -- 2. Slider label: "<Title>: |cffffd100<val>|r"
    local sliderPrefix, sliderSuffix = text:match("^(.-):%s*(|c%x%x%x%x%x%x%x%x.-|r)$")
    if sliderPrefix and EXACT[sliderPrefix] then
        return EXACT[sliderPrefix] .. ": " .. sliderSuffix
    end

    -- 2b. Target arrow approximate distance: "<5 yd", ">30 yd", "9-20 yd"
    local rangeNum = text:match("^([<>]?%d+%-?%d*) yd$")
    if rangeNum then
        return rangeNum .. " 码"
    end

    -- 3. Profile dropdown selected value: "<label>  |cffxxxxxx(<tag>)|r"
    local ddLabel, ddTag = text:match("^(.+)  (|c%x%x%x%x%x%x%x%x%(.-%)|r)$")
    if ddLabel and ddTag then
        return TranslateProfileLabel(ddLabel) .. "  " .. TranslateProfileTag(ddTag)
    end

    -- 4. Profile row highlighted label: "|cffffd100<label>|r"
    local colPrefix, colInner, colSuffix = text:match("^(|c%x%x%x%x%x%x%x%x)(.-)(|r)$")
    if colPrefix and colInner then
        -- 4a. Profile tag inside color codes
        local translatedTag = TranslateProfileTag(text)
        if translatedTag ~= text then
            return translatedTag
        end
        -- 4b. Import success status
        local count = colInner:match("^Imported (%d+) settings into the current profile%.$")
        if count then
            return colPrefix .. "已成功导入 " .. count .. " 项设置到当前配置档。" .. colSuffix
        end
        -- 4c. Exact inner text (e.g. import error messages)
        if EXACT[colInner] then
            return colPrefix .. EXACT[colInner] .. colSuffix
        end
        -- 4d. Profile label inside gold highlight
        local translatedLabel = TranslateProfileLabel(colInner)
        if translatedLabel ~= colInner then
            return colPrefix .. translatedLabel .. colSuffix
        end
    end

    -- 5. Uncolored built-in profile label ("Personal 1", "Shared 2")
    local translatedPlainLabel = TranslateProfileLabel(text)
    if translatedPlainLabel ~= text then
        return translatedPlainLabel
    end

    -- 6. Uncolored profile tag "(all characters)"
    local translatedPlainTag = TranslateProfileTag(text)
    if translatedPlainTag ~= text then
        return translatedPlainTag
    end

    -- 7. Multi-line fallback: translate paragraph-by-paragraph if text contains newlines
    if text:find("\n", 1, true) then
        local changed = false
        local parts = {}
        local start = 1
        while true do
            local nl = text:find("\n", start, true)
            local part = nl and text:sub(start, nl - 1) or text:sub(start)
            local mapped = EXACT[part]
            if mapped then
                parts[#parts + 1] = mapped
                changed = true
            else
                parts[#parts + 1] = part
            end
            if not nl then
                break
            end
            start = nl + 1
        end
        if changed then
            return table.concat(parts, "\n")
        end
    end

    return text
end

NS.UI_STRINGS = {
    zhCN = {
        prefix = "|cff33ff99ForeverTargetSupport 中文扩展|r",
        langLabel = "语言",
        autoShort = "自动 (%s)",
        autoOption = "自动识别（当前：%s）",
        zhOption = "简体中文",
        enOption = "English",
        zhName = "中文",
        enName = "EN",
        zhFullName = "简体中文",
        enFullName = "English",
        tooltipTitle = "界面语言设置",
        tooltipAuto = "自动识别：根据魔兽世界客户端语言自动切换（中文客户端显示简体中文，其它客户端显示英文）。",
        tooltipCurrent = "客户端语言：%s  |  当前生效：%s",
        tooltipTip = "切换后立即生效，无需重载界面（/reload）。",
        minimapLangLine = "语言：%s（点击打开设置可切换）",
        loadedMsg = "已启用（当前语言：%s，模式：%s）。输入 |cffffd100/fts|r 打开设置，或 |cffffd100/ftsl|r 切换语言。",
        switchedMsg = "语言已切换为：%s（模式：%s），界面已实时更新。",
        invalidModeMsg = "无效的语言参数。可用：|cffffd100/ftsl auto|r、|cffffd100/ftsl zh|r、|cffffd100/ftsl en|r",
        statusFmt = "v%s | 客户端：%s | 模式：%s | 当前生效：%s | 已挂接框体：%d | 已修复箭头：%d",
        helpHeader = "命令列表：",
        helpToggle = "  |cffffd100/ftsl|r — 打开 Forever Target Support 设置窗口",
        helpAuto = "  |cffffd100/ftsl auto|r — 自动识别客户端语言（默认）",
        helpZh = "  |cffffd100/ftsl zh|r — 强制使用简体中文",
        helpEn = "  |cffffd100/ftsl en|r — 强制使用 English",
        helpStatus = "  |cffffd100/ftsl status|r — 查看当前语言与挂接状态",
        helpFtsLang = "  |cffffd100/fts lang <auto|zh|en>|r — 快捷切换语言",
        modeAuto = "自动识别",
        modeZh = "简体中文",
        modeEn = "English",
        settingsTitle = "Forever Target Support 中文语言扩展",
        settingsSubtitle = "无侵入式语言扩展：保留原插件全部功能与实时预览，支持自动识别客户端语言或手动切换。",
        settingsModeHeader = "界面语言",
        settingsAutoRadio = "自动识别客户端语言（默认，当前客户端为中文时自动启用简体中文）",
        settingsZhRadio = "始终使用简体中文",
        settingsEnRadio = "始终使用 English（原版英文）",
        settingsOpenBtn = "打开 Forever Target Support 设置窗口",
        settingsInfoFmt = "检测到客户端语言：|cffffd100%s|r    当前生效语言：|cff33ff99%s|r",
        settingsCmdHint = "斜杠命令：/fts 打开设置，/ftsl auto | zh | en 或 /fts lang auto | zh | en 随时切换语言。",
        settingsCategoryName = "ForeverTargetSupport 语言",
    },
    enUS = {
        prefix = "|cff33ff99ForeverTargetSupport Locale|r",
        langLabel = "Lang",
        autoShort = "Auto (%s)",
        autoOption = "Auto (Detected: %s)",
        zhOption = "Chinese (简体中文)",
        enOption = "English",
        zhName = "中文",
        enName = "EN",
        zhFullName = "Chinese (简体中文)",
        enFullName = "English",
        tooltipTitle = "Interface Language",
        tooltipAuto = "Auto: detects your WoW client locale (Chinese clients use Simplified Chinese; others use English).",
        tooltipCurrent = "Client locale: %s  |  Active: %s",
        tooltipTip = "Changes apply immediately without /reload.",
        minimapLangLine = "Language: %s (click options to change)",
        loadedMsg = "loaded (active: %s, mode: %s). Use |cffffd100/fts|r for options or |cffffd100/ftsl|r to change language.",
        switchedMsg = "language set to %s (mode: %s). UI updated immediately.",
        invalidModeMsg = "invalid language mode. Usage: |cffffd100/ftsl auto|r, |cffffd100/ftsl zh|r, |cffffd100/ftsl en|r",
        statusFmt = "v%s | Client: %s | Mode: %s | Active: %s | Hooked frames: %d | Patched arrows: %d",
        helpHeader = "Commands:",
        helpToggle = "  |cffffd100/ftsl|r - Open Forever Target Support options",
        helpAuto = "  |cffffd100/ftsl auto|r - Auto-detect client language (default)",
        helpZh = "  |cffffd100/ftsl zh|r - Force Simplified Chinese",
        helpEn = "  |cffffd100/ftsl en|r - Force English",
        helpStatus = "  |cffffd100/ftsl status|r - Show locale and hook status",
        helpFtsLang = "  |cffffd100/fts lang <auto|zh|en>|r - Quick language switch",
        modeAuto = "Auto",
        modeZh = "Chinese",
        modeEn = "English",
        settingsTitle = "Forever Target Support - Locale Extension",
        settingsSubtitle = "Non-invasive localization extension: preserves all original features and live preview with instant language switching.",
        settingsModeHeader = "Interface Language",
        settingsAutoRadio = "Auto-detect client language (default; switches to Simplified Chinese on Chinese clients)",
        settingsZhRadio = "Always use Simplified Chinese",
        settingsEnRadio = "Always use English (original)",
        settingsOpenBtn = "Open Forever Target Support Options",
        settingsInfoFmt = "Detected client locale: |cffffd100%s|r    Active language: |cff33ff99%s|r",
        settingsCmdHint = "Slash commands: /fts to open options, /ftsl auto | zh | en or /fts lang auto | zh | en to switch language.",
        settingsCategoryName = "ForeverTargetSupport Locale",
    },
}

function NS.L(lang)
    return NS.UI_STRINGS[lang] or NS.UI_STRINGS.enUS
end
