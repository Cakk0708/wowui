-- Run from the addon directory. Optionally pass a local Questie directory.
local ns, events, panel, label = {}, nil, nil, {}
local now, combat, pad, plate, guid = 0, false, true, nil, nil
local function noop() end
local function forbidden() error("shared UI touched") end
GameTooltip = setmetatable({}, {__index = forbidden})
XPerl_Target = GameTooltip
RegisterStateDriver = forbidden
UIParent, SlashCmdList, ForeverTargetPlateDB = {}, {}, {offset = 100}
function GetTime() return now end
function InCombatLockdown() return combat end
function UnitGUID(unit) assert(unit == "target") return guid end
function issecretvalue(value) return value == "secret" end
function strsplit(_, s)
    local parts = {}
    for part in s:gmatch("[^-]+") do parts[#parts + 1] = part end
    return unpack(parts)
end
C_GamePad = {IsEnabled = function() return pad end}
C_NamePlate = {GetNamePlateForUnit = function(unit) assert(unit == "target") return plate end}
local methods = {}
for k in ("SetFrameStrata SetSize RegisterEvent UnregisterEvent SetFont SetTextColor SetJustifyH SetSpacing"):gmatch("%S+") do
    methods[k] = noop
end
function methods:EnableMouse(enable) assert(not enable) end
function methods:CreateFontString() return label end
function methods:GetFont() return "font" end
function methods:SetText(s) self.text = s end
function methods:GetStringWidth() return 120 end
function methods:GetStringHeight() return 30 end
function methods:SetScript(k, v) self[k] = v end
function methods:ClearAllPoints() self.anchor = nil end
function methods:SetPoint(_, anchor, _, _, y) self.anchor, self.y = anchor, y end
function methods:Show() self.visible = true end
function methods:Hide() self.visible = false end
function methods:IsVisible() return self.visible end
local function frame() return setmetatable({}, {__index = methods}) end
label = frame()
function CreateFrame(kind, _, parent, template)
    assert(kind == "Frame" and not template)
    if parent == UIParent then panel = frame() return panel end
    events = frame()
    return events
end
local kill = {numFulfilled = 6, numRequired = 10, text = "血顶掷斧者 6/10"}
local loot = {numFulfilled = 3, numRequired = 8, text = "巨魔的獠牙"}
local rows = {[42] = {{text = "无关目标"}, kill}, [81] = {loot}}
local complete = {}
C_QuestLog = {
    IsOnQuest = function(id) return rows[id] ~= nil end,
    IsComplete = function(id) return complete[id] end,
    GetQuestObjectives = function(id) return rows[id] end,
}
for _, file in ipairs({"Overlay.lua", "Core.lua"}) do
    assert(loadfile(file))("ForeverTargetPlate", ns)
end
local function event(name, arg) events:OnEvent(name, arg) end
local function tick(t) now = now + (t or 0.11) events:OnUpdate(t or 0.11) end
event("ADDON_LOADED", "ForeverTargetPlate")
event("PLAYER_ENTERING_WORLD")
event("GAME_PAD_ACTIVE_CHANGED", true)
guid = "Creature-0-1-2-3-555-abc"
plate = frame()
plate:Show()
event("PLAYER_TARGET_CHANGED")
assert(not panel.visible)
local questiePath = ...
local tips
if questiePath then
    dofile(questiePath .. "/Modules/Libs/QuestieLoader.lua")
    local src = assert(io.open(questiePath .. "/Modules/Tooltips/Tooltip.lua"))
    local init = assert(src:read("*a"):match("^(.-)function QuestieTooltips:RegisterQuest"))
    src:close()
    assert(loadstring(init))()
    tips = QuestieLoader:ImportModule("QuestieTooltips")
else
    tips = {lookupByKey = {m_555 = {}}}
    QuestieLoader = {ImportModule = function() return tips end}
    function tips:RegisterObjectiveTooltip(id, key, obj)
        self.lookupByKey[key][id .. " " .. obj.Index] = {questId = id, objective = obj}
    end
end
tips:RegisterObjectiveTooltip(42, "m_555", {Index = 2})
tips:RegisterObjectiveTooltip(81, "m_555", {Index = 1})
tips:RegisterObjectiveTooltip(42, "m_555", {Index = 1, IsSourceItem = true})
tips.lookupByKey.m_555.giver = {questId = 123, name = "发任务"}
tick(1.1)
assert(panel.visible and panel.anchor == plate and panel.y == 12)
assert(label.text:find("6/10") and label.text:find("3/8") and not label.text:find("无关"))
combat = true
event("PLAYER_REGEN_DISABLED")
kill.finished = true
event("QUEST_LOG_UPDATE")
tick()
assert(label.text == "巨魔的獠牙  3/8")
loot.numFulfilled = 8
event("BAG_UPDATE_DELAYED")
tick()
assert(not panel.visible and not panel.anchor)
loot.numFulfilled = 4
event("QUEST_LOG_UPDATE")
tick()
assert(panel.visible and label.text:find("4/8"))
complete[81] = true
tick(1.1)
assert(not panel.visible)
complete[81] = false
C_QuestLog.IsComplete = nil
event("PLAYER_TARGET_CHANGED")
assert(panel.visible)
plate:Hide()
tick()
assert(not panel.visible)
plate = frame()
plate:Show()
tick()
assert(panel.anchor == plate)
event("GAME_PAD_ACTIVE_CHANGED", false)
assert(not panel.visible)
event("GAME_PAD_ACTIVE_CHANGED", true)
assert(panel.visible)
for _, value in ipairs({"secret", "Player-0-1-2-3-555-abc", "Creature-0-1-2-3-777-abc"}) do
    guid = value
    event("PLAYER_TARGET_CHANGED")
    assert(not panel.visible)
end
local slash = SlashCmdList.FOREVERTARGETPLATE
slash("preview")
assert(not panel.visible)
combat, plate, guid = false, nil, nil
slash("preview")
assert(panel.visible and panel.anchor == UIParent)
slash("offset 30")
assert(panel.y == 30)
tick(6)
assert(not panel.visible)
guid, plate = "Creature-0-1-2-3-555-abc", frame()
plate:Show()
event("PLAYER_TARGET_CHANGED")
assert(panel.visible)
slash("toggle")
assert(not panel.visible)
slash("toggle")
assert(panel.visible)
pad = false
tick()
assert(not panel.visible)
print("Quest progress tests passed")
