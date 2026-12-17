local _, NS = ...

NS.VERSION = "1.0.0"

-- 内置波形定义（仅使用实测有效的 Low / High 双马达）
-- 每一步可为：
--   { motor = "Low" | "High", strength = 0.0~1.0, duration = 秒 }
--   { motor = "Both", lowStrength = 0.0~1.0, highStrength = 0.0~1.0, duration = 秒 }
--   { wait = 秒 }
NS.PATTERNS = {
    combat_enter = {
        { motor = "Low", strength = 0.45, duration = 0.14 },
    },
    spell_interrupted = {
        { motor = "High", strength = 0.75, duration = 0.08 },
        { wait = 0.06 },
        { motor = "High", strength = 0.85, duration = 0.11 },
    },
    spell_failed = {
        { motor = "High", strength = 0.30, duration = 0.05 },
    },
    low_health = {
        { motor = "Low", strength = 0.65, duration = 0.10 },
        { wait = 0.12 },
        { motor = "Low", strength = 0.85, duration = 0.14 },
    },
    player_dead = {
        { motor = "Low", strength = 0.85, duration = 0.24 },
        { motor = "Low", strength = 0.50, duration = 0.22 },
        { motor = "Low", strength = 0.22, duration = 0.20 },
    },
    player_combat_hit = {
        { motor = "Low", strength = 0.36, duration = 0.07 },
    },
    spell_cast_succeeded = {
        { motor = "High", strength = 0.20, duration = 0.04 },
    },
    loot_opened = {
        { motor = "High", strength = 0.32, duration = 0.06 },
    },
    rare_loot = {
        { motor = "High", strength = 0.50, duration = 0.08 },
        { wait = 0.05 },
        { motor = "Both", lowStrength = 0.60, highStrength = 0.75, duration = 0.16 },
    },
    quest_complete = {
        { motor = "High", strength = 0.45, duration = 0.08 },
        { wait = 0.06 },
        { motor = "Low", strength = 0.55, duration = 0.14 },
    },
    level_up = {
        { motor = "Low", strength = 0.55, duration = 0.12 },
        { wait = 0.06 },
        { motor = "High", strength = 0.65, duration = 0.10 },
        { wait = 0.06 },
        { motor = "Both", lowStrength = 0.85, highStrength = 0.85, duration = 0.24 },
    },
    ready_check = {
        { motor = "Both", lowStrength = 0.70, highStrength = 0.80, duration = 0.14 },
        { wait = 0.12 },
        { motor = "Both", lowStrength = 0.70, highStrength = 0.80, duration = 0.14 },
    },
    resurrect_request = {
        { motor = "High", strength = 0.55, duration = 0.10 },
        { wait = 0.10 },
        { motor = "Low", strength = 0.60, duration = 0.16 },
    },

    -- 预留给其他插件（如 ForeverAuraWatch / ForeverSupply / ForeverWandX）调用的通用波形
    alert_proc = {
        { motor = "High", strength = 0.55, duration = 0.07 },
        { wait = 0.05 },
        { motor = "High", strength = 0.40, duration = 0.06 },
    },
    alert_warn = {
        { motor = "Low", strength = 0.60, duration = 0.10 },
        { wait = 0.08 },
        { motor = "High", strength = 0.65, duration = 0.10 },
    },
    tick_light = {
        { motor = "High", strength = 0.25, duration = 0.04 },
    },
    thump_heavy = {
        { motor = "Low", strength = 0.75, duration = 0.16 },
    },
}

-- 场景列表（按配置界面展示顺序排列）
NS.SCENES = {
    {
        id = "combat_enter",
        name = "进入战斗",
        desc = "进入战斗状态时触发低频短沉一震。",
        patternId = "combat_enter",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 1.5,
        priority = 4,
    },
    {
        id = "player_combat_hit",
        name = "战斗受击反馈",
        desc = "自身受到战斗伤害时触发轻度低频冲击（带冷却防粘连）。",
        patternId = "player_combat_hit",
        defaultEnabled = true,
        defaultIntensity = 80,
        cooldown = 0.35,
        priority = 3,
    },
    {
        id = "spell_interrupted",
        name = "施法被打断",
        desc = "读条被敌人打断时触发急促高频双震。",
        patternId = "spell_interrupted",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 0.5,
        priority = 7,
    },
    {
        id = "low_health",
        name = "低血量预警",
        desc = "血量跌破设定阈值时触发低频心跳双脉冲。",
        patternId = "low_health",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 3.0,
        priority = 8,
    },
    {
        id = "player_dead",
        name = "角色死亡",
        desc = "角色阵亡时触发三段渐弱低频长震。",
        patternId = "player_dead",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 2.0,
        priority = 10,
    },
    {
        id = "ready_check",
        name = "就位确认 / 排本弹窗",
        desc = "收到就位确认、地下城或战场进本弹窗时触发强双震提醒。",
        patternId = "ready_check",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 1.5,
        priority = 9,
    },
    {
        id = "resurrect_request",
        name = "复活邀请",
        desc = "收到队友复活请求时触发高低频提示震动。",
        patternId = "resurrect_request",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 1.5,
        priority = 9,
    },
    {
        id = "rare_loot",
        name = "蓝紫装掉落",
        desc = "拾取到精良（蓝）、史诗（紫）或传说（橙）品质物品时触发庆祝波形。",
        patternId = "rare_loot",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 1.0,
        priority = 8,
    },
    {
        id = "loot_opened",
        name = "拾取物品",
        desc = "打开拾取窗口时触发轻快高频提示。",
        patternId = "loot_opened",
        defaultEnabled = true,
        defaultIntensity = 75,
        cooldown = 0.4,
        priority = 3,
    },
    {
        id = "quest_complete",
        name = "任务完成",
        desc = "交付任务时触发清脆高低频组合震动。",
        patternId = "quest_complete",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 1.0,
        priority = 6,
    },
    {
        id = "level_up",
        name = "角色升级",
        desc = "升级时触发三段式重磅庆祝震动。",
        patternId = "level_up",
        defaultEnabled = true,
        defaultIntensity = 100,
        cooldown = 2.0,
        priority = 10,
    },
    {
        id = "spell_cast_succeeded",
        name = "施法完成轻触",
        desc = "每次成功施放技能时触发极轻高频微震（默认关闭，可按需开启）。",
        patternId = "spell_cast_succeeded",
        defaultEnabled = false,
        defaultIntensity = 60,
        cooldown = 0.30,
        priority = 1,
    },
    {
        id = "spell_failed",
        name = "施法失败提示",
        desc = "施法失败或条件不满足时触发轻微高频短震（默认关闭）。",
        patternId = "spell_failed",
        defaultEnabled = false,
        defaultIntensity = 60,
        cooldown = 0.45,
        priority = 2,
    },
}

NS.SCENE_BY_ID = {}
for _, scene in ipairs(NS.SCENES) do
    NS.SCENE_BY_ID[scene.id] = scene
end
