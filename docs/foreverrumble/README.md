# ForeverRumble 手柄振动开发路线图

以 [ForeverRumble v1.0.0](../../projects/ForeverRumble/README.md) 的 13 个场景为起点，整理了 **70 份独立功能草案**。版本表示推荐的开发顺序，具体排期、振幅和时长待定。每篇末尾都有可逐项勾选的验收场景。

| 建议版本 | 目标 | 篇数 |
| --- | --- | ---: |
| v1.1.0 | 分清战斗轻重，避免密集反馈覆盖预警 | 12 |
| v1.2.0 | 调整不同手柄的力度，快速切换偏好的玩法 | 14 |
| v1.3.0 | 联动 5 个 Forever 插件 | 19 |
| v1.4.0 | 按职业、技能和施法过程设计反馈 | 11 |
| v1.5.0 | 扩展探索、采集和生活提示 | 14 |

**建议先做一轮实机对比。** 先验证[动态受击](combat/damage.md)和[持续心跳](combat/heartbeat.md)，再测试[暴击](combat/critical.md)接[击杀](combat/kill.md)时能否分清冲击与收尾。下一轮用[暗影冥思触发](integrations/aura-buff-gained.md)接[自定义暗影箭反馈](skills/custom-rules.md)，检查玩家能否凭手感区分“机会出现”和“技能放出”。

## v1.1.0 · 战斗与预警

| 主题 | 独立功能文档 |
| --- | --- |
| 生命与伤害 | [动态受击力度](combat/damage.md) · [持续低血量心跳](combat/heartbeat.md) |
| 防守结果 | [闪避](combat/dodge.md) · [招架](combat/parry.md) · [格挡](combat/block.md) |
| 进攻结果 | [玩家打出暴击](combat/critical.md) · [击杀敌人](combat/kill.md) |
| 防疲劳 | [密集受击合并](engine/hit-burst.md) · [持续伤害限频](engine/periodic.md) · [高频战斗自动减弱](engine/fatigue.md) |
| 播放顺序 | [预警保护与同级抢占](engine/priority.md) · [播放成功后再计冷却](engine/cooldown.md) |

建议先处理冷却与抢占，再加入持续反馈。若战斗中无法可靠取得数据，可独立交付调度改进。

## v1.2.0 · 波形、校准与预设

| 主题 | 独立功能文档 |
| --- | --- |
| 波形设计 | [渐变波形与六种试震样式](engine/envelopes.md) |
| 硬件调节 | [双马达独立强度](engine/motor-gain.md) · [最小可感知强度](engine/minimum.md) · [最大强度限制](engine/maximum.md) |
| 调校体验 | [软硬手感曲线](engine/curve.md) · [手柄校准向导](engine/wizard.md) |
| 预设管理 | [切换、预览与恢复](presets/switching.md) · [自定义与原配置保留](presets/custom.md) |
| 玩法预设 | [主机沉浸](presets/immersive.md) · [战斗增强](presets/combat.md) · [生存预警](presets/survival.md) |
| 其他预设 | [休闲练级](presets/leveling.md) · [副本专注](presets/dungeon.md) · [夜间轻柔](presets/night.md) |

预设先使用当期已具备的能力。后续版本加入联动、技能或生活场景时，再让玩家预览并选择是否启用。

## v1.3.0 · 插件联动

左列链接到各插件现有说明，右列是新增振动提案。由来源插件确认事件，ForeverRumble 统一负责播放、冷却和优先级。

| 来源插件 | 独立功能文档 |
| --- | --- |
| [ForeverAuraWatch](../../projects/ForeverAuraWatch/README.md) | [获得关键增益](integrations/aura-buff-gained.md) · [关键增益消失](integrations/aura-buff-lost.md) · [目标减益消失](integrations/aura-debuff-lost.md) |
| [ForeverWandX](../../projects/ForeverWandX/README.md) | [开始连射](integrations/wand-start.md) · [停止连射](integrations/wand-stop.md) · [超出射程](integrations/wand-out-of-range.md) · [恢复射程](integrations/wand-in-range.md) |
| [ForeverPadBag](../../projects/ForeverPadBag/README.md) | [分类切换](integrations/bag-category.md) · [光标跨边缘循环](integrations/bag-wrap.md) · [装备成功](integrations/bag-equip.md) · [整理完成](integrations/bag-sort.md) · [一键卖灰](integrations/bag-sell-junk.md) |
| [ForeverSupply](../../projects/ForeverSupply/README.md) | [治疗石制造](integrations/supply-healthstone-created.md) · [最后一颗治疗石用尽](integrations/supply-healthstone-empty.md) · [灵魂碎片不足](integrations/supply-shard-low.md) · [食物或饮水耗尽](integrations/supply-food-empty.md) |
| [ForeverGrind](../../projects/ForeverGrind/README.md) | [击杀里程碑](integrations/grind-milestone.md) · [预计还差五只怪升级](integrations/grind-near-level.md) · [高价值物品拾取](integrations/grind-valuable-loot.md) |

## v1.4.0 · 技能与职业手感

| 主题 | 独立功能文档 |
| --- | --- |
| 规则与方案 | [自定义技能规则](skills/custom-rules.md) · [职业特色方案](skills/class-profiles.md) |
| 施法节奏 | [瞬发法术](skills/instant.md) · [读条蓄力与释放](skills/cast-release.md) · [引导脉冲](skills/channel.md) |
| 技能效果 | [范围扩散](skills/area.md) · [治疗](skills/healing.md) · [防御](skills/defensive.md) · [位移](skills/movement.md) |
| 武器反馈 | [近战命中](skills/melee.md) · [魔杖逐发后坐力](skills/wand-recoil.md) |

## v1.5.0 · 探索与生活

| 主题 | 独立功能文档 |
| --- | --- |
| 移动与落地 | [坠落受伤](world/fall-damage.md) · [上坐骑](world/mount.md) · [下坐骑](world/dismount.md) |
| 探索与传送 | [进入新区域](world/zone-change.md) · [首次发现地图](world/map-discovery.md) · [进入副本](world/instance-entry.md) · [炉石抵达](world/hearthstone.md) |
| 采集与制造 | [采矿](world/mining.md) · [采药](world/herbalism.md) · [制造成功](world/crafting.md) · [钓鱼上钩](world/fishing-bite.md) |
| 状态提醒 | [背包已满](world/bag-full.md) · [耐久过低](world/low-durability.md) · [水下呼吸预警](world/breath-warning.md) |

## 共同开发与验收约定

- **验证信号。** 在无限服 Interface 16001 确认事件参数、归属和触发次序。受保护数据先检查再运算。不能确认时按单篇说明降级或静默，尤其要先验证伤害归属和本人鱼漂咬钩。
- **统一播放。** 在 [Patterns.lua](../../projects/ForeverRumble/Patterns.lua) 定义场景与波形，在 [Engine.lua](../../projects/ForeverRumble/Engine.lua) 处理调度，在 [Core.lua](../../projects/ForeverRumble/Core.lua) 接收本插件事件。联动以可选方式调用 `ForeverRumble:Trigger`，不强制试震，不改变来源插件的安全按键和战斗操作。
- **允许关闭。** 在 [Options.lua](../../projects/ForeverRumble/Options.lua) 复用场景开关、强度和试震。新能力先保留现有用户的选择。场景数值均为调试起点，最终输出还受全局倍率和硬件校准影响。
- **检查冲突与停震。** 用[离线测试](../../projects/ForeverRumble/tests/rumble.lua)模拟重复通知、抢占和计时器取消。在实机上复核手感、切换键鼠、手柄断开、过图和登出，确认没有延迟补震。每个场景至少验证一次应触发和一次应静默的情况。
