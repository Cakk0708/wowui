local _, NS = ...

local configFrame = nil
local controls = {}
local rowFrames = {}
local activeList = "general"
local pendingBuffTrigger = "missing"
local pendingBuffCombatMode = "always"
local tabs = {}
local function FormatCombatModeButtonText(combatMode)
    local mode = NS.NormalizeCombatMode and NS.NormalizeCombatMode(combatMode) or "always"
    if mode == "combat" then
        return "|cffff6666仅战斗中|r"
    elseif mode == "nocombat" then
        return "|cffff9944仅非战斗|r"
    end
    return "|cff44ee66都显示|r"
end
local function FormatCombatModeDesc(combatMode)
    local mode = NS.NormalizeCombatMode and NS.NormalizeCombatMode(combatMode) or "always"
    if mode == "combat" then
        return "仅战斗中显示（脱战隐藏）"
    elseif mode == "nocombat" then
        return "仅非战斗显示（进战隐藏）"
    end
    return "战斗中与非战斗都显示"
end
local function CurrentLayout()
    return activeList == "selfBuff" and NS.db.buffBar or NS.db
end

-- Helper: create a clean checkbox with label
local function CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.label = text
    cb:SetScript("OnClick", function(self)
        if onClick then
            onClick(self:GetChecked() and true or false, self)
        end
    end)
    return cb
end

-- Helper: create a template-independent slider (safe in 12.x / Forever 16001)
local function CreateSlider(parent, label, minVal, maxVal, step, width, onValueChanged)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valueText:SetText(tostring(minVal))

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -16)
    slider:SetHeight(16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")

    slider:SetScript("OnValueChanged", function(self, val)
        local rounded = math.floor(val + 0.5)
        valueText:SetText(tostring(rounded))
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    holder.slider = slider
    holder.valueText = valueText
    function holder:SetValueSilent(val)
        slider._updating = true
        slider:SetValue(val)
        valueText:SetText(tostring(math.floor(val + 0.5)))
        slider._updating = false
    end

    return holder
end

-- Helper: create a section header with subtle divider line
local function CreateSectionHeader(parent, titleText, yOffset)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)
    title:SetText("|cff44ddff" .. titleText .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset - 16)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, yOffset - 16)
    line:SetHeight(1)
    line:SetColorTexture(0.28, 0.45, 0.58, 0.5)
    return title
end

-- Create or reuse a row in the scrollable spell list
local function GetOrCreateRow(scrollChild, index)
    if rowFrames[index] then
        return rowFrames[index]
    end

    local row = CreateFrame("Frame", nil, scrollChild)
    row:SetHeight(28)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    if index % 2 == 0 then
        bg:SetColorTexture(1, 1, 1, 0.04)
    else
        bg:SetColorTexture(1, 1, 1, 0.015)
    end
    row.bg = bg

    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.checkbox = cb

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    nameText:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    nameText:SetWidth(310)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    local delBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    delBtn:SetSize(44, 20)
    delBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    delBtn:SetText("删除")
    delBtn:Hide()
    row.delBtn = delBtn

    local triggerBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    triggerBtn:SetSize(56, 20)
    triggerBtn:SetPoint("RIGHT", delBtn, "LEFT", -4, 0)
    triggerBtn:SetText("缺少时")
    triggerBtn:Hide()
    row.triggerBtn = triggerBtn

    local combatBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    combatBtn:SetSize(68, 20)
    combatBtn:SetPoint("RIGHT", triggerBtn, "LEFT", -4, 0)
    combatBtn:SetText("都显示")
    combatBtn:Hide()
    combatBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("展示时机设置", 0.27, 0.87, 1)
        if self._combatMode == "combat" then
            GameTooltip:AddLine("当前：仅战斗中显示（脱战后隐藏）", 1, 0.4, 0.4)
        elseif self._combatMode == "nocombat" then
            GameTooltip:AddLine("当前：仅非战斗显示（进入战斗后隐藏）", 1, 0.6, 0.27)
        else
            GameTooltip:AddLine("当前：战斗中与非战斗都显示", 0.27, 0.93, 0.4)
        end
        GameTooltip:AddLine("点击循环切换：都显示 → 仅战斗中 → 仅非战斗", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    combatBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.combatBtn = combatBtn

    local talentBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    talentBtn:SetSize(74, 20)
    talentBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    talentBtn:SetPoint("RIGHT", combatBtn, "LEFT", -4, 0)
    talentBtn:SetText("全天赋")
    talentBtn:Hide()
    talentBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("生效天赋设置", 0.27, 0.87, 1)
        GameTooltip:AddLine("当前生效：" .. (self._talentLabel or "全天赋"), 1, 1, 1)
        GameTooltip:AddLine("左键：切换为「仅当前天赋」或其他天赋", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("右键：快速重置为「全天赋」", 0.7, 0.85, 1)
        GameTooltip:Show()
    end)
    talentBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.talentBtn = talentBtn

    local statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("RIGHT", delBtn, "LEFT", -6, 0)
    statusText:SetJustifyH("RIGHT")
    row.statusText = statusText

    rowFrames[index] = row
    return row
end

-- Build the combined list of catalog auras + unmatched custom watchList items
local function BuildDisplayItems()
    local catalog = NS.GetAllCatalogAuras and NS.GetAllCatalogAuras() or {}
    local watchList = (NS.db and NS.db.watchList) or {}
    local filterTargetOnly = NS.db and NS.db.filterTargetOnly
    local isAutoMode = NS.db and NS.db.mode == "auto"

    local items = {}
    local matchedWatchKeys = {}

    -- Check which watchList entries are covered by catalog
    for _, entry in ipairs(catalog) do
        local isWatched = NS.IsEntryWatched(entry)
        if isWatched then
            matchedWatchKeys[entry.name] = true
            if entry.spellID then
                matchedWatchKeys[tostring(entry.spellID)] = true
            end
            if entry.overrideSpellID then
                matchedWatchKeys[tostring(entry.overrideSpellID)] = true
            end
        end

        -- Include if watched, OR if passes target-only filter
        local passFilter = (not filterTargetOnly) or (entry.selfAura ~= true)
        if isWatched or passFilter then
            table.insert(items, {
                kind = "catalog",
                entry = entry,
                watched = isAutoMode and (entry.isTracked and (entry.selfAura == false or not filterTargetOnly)) or isWatched,
                isCustomUnmatched = false,
            })
        end
    end

    -- Sort catalog items: watched first -> already tracked in CDM -> target debuffs -> alphabetical
    table.sort(items, function(a, b)
        if a.watched ~= b.watched then
            return a.watched
        end
        if a.entry.isTracked ~= b.entry.isTracked then
            return a.entry.isTracked
        end
        local aDebuff = (a.entry.selfAura == false)
        local bDebuff = (b.entry.selfAura == false)
        if aDebuff ~= bDebuff then
            return aDebuff
        end
        return tostring(a.entry.name) < tostring(b.entry.name)
    end)

    -- Append custom watchList entries that were not found in CDM catalog
    for _, raw in ipairs(watchList) do
        local key, talent = NS.ExtractWatchSpec(raw)
        if key ~= "" and not matchedWatchKeys[key] then
            local foundInCatalog = false
            for _, entry in ipairs(catalog) do
                if entry.name == key or tostring(entry.spellID) == key or tostring(entry.overrideSpellID) == key then
                    foundInCatalog = true
                    break
                end
            end
            if not foundInCatalog then
                local asNum = tonumber(key)
                local iconTex = asNum and NS.GetSpellTextureSafe(asNum) or 134400
                local displayName = (asNum and NS.GetSpellNameSafe(asNum)) or key
                table.insert(items, {
                    kind = "custom",
                    rawKey = key,
                    talent = talent,
                    name = displayName,
                    icon = iconTex,
                    watched = true,
                    isCustomUnmatched = true,
                })
            end
        end
    end

    return items
end

local function BuildSelfBuffDisplayItems()
    local items = {}
    local trackedByKey = {}
    for _, entry in ipairs(NS.trackedSelfBuffs or {}) do
        if entry.rawKey then
            trackedByKey[tostring(entry.rawKey)] = entry
        end
    end

    for _, raw in ipairs((NS.db and NS.db.selfBuffList) or {}) do
        local key, trigger, talent, combatMode = NS.ExtractBuffSpec(raw)
        if key ~= "" then
            local entry = trackedByKey[key]
            local spellID = tonumber(key)
            local name = (entry and entry.name)
                or (spellID and NS.GetSpellNameSafe(spellID))
                or key
            local icon = (entry and entry.icon)
                or NS.GetSpellTextureSafe(spellID or name)
            table.insert(items, {
                kind = "selfBuff",
                rawKey = key,
                trigger = trigger,
                talent = talent,
                combatMode = combatMode,
                name = name,
                icon = icon,
                entry = entry,
            })
        end
    end

    return items
end

local function FormatTalentButtonText(talentKey)
    if not talentKey or talentKey == "" or talentKey == "all" then
        return "|cffbbbbbb全天赋|r", "全天赋"
    end
    local label = NS.GetTalentLabel(talentKey)
    local matched = NS.IsTalentMatched(talentKey)
    local color = matched and "|cffffcc44" or "|cff888888"
    return color .. "仅:" .. label .. "|r", "仅「" .. label .. "」" .. (matched and "（当前生效）" or "（非当前天赋）")
end

-- Refresh all controls and rows inside the configuration window
function NS.RefreshConfigWindow(statusOverride)
    if not configFrame or not configFrame:IsShown() or not NS.db then
        return
    end

    controls.enabledCB:SetChecked(NS.db.enabled)
    controls.combatCB:SetChecked(NS.db.onlyInCombat)
    controls.hideCdmCB:SetChecked(NS.db.hideNativeCDM)
    controls.autoSyncCB:SetChecked(NS.db.autoSyncCDM)
    controls.autoModeCB:SetChecked(NS.db.mode == "auto")
    controls.unsyncRemoveCB:SetChecked(NS.db.unsyncOnRemove)
    controls.minimapCB:SetChecked(NS.db.showMinimapButton ~= false)
    controls.selfBuffCB:SetChecked(NS.db.enableSelfBuffs ~= false)
    controls.filterTargetCB:SetChecked(NS.db.filterTargetOnly)
    local buff = activeList == "selfBuff"
    local barPage = buff or activeList == "debuff"
    for key, button in pairs(tabs) do
        button:SetEnabled(key ~= activeList)
    end
    controls.general:SetShown(activeList == "general")
    controls.advanced:SetShown(activeList == "advanced")
    controls.bar:SetShown(barPage)
    local activeTalent = NS.GetActiveTalentInfo and NS.GetActiveTalentInfo() or { label = "默认天赋" }
    local summary = string.format("当前天赋：%s · 目标减益 %d 项（%s） · 自身增益 %d 项（%s）",
        tostring(activeTalent.label),
        #NS.trackedEntries, NS.db.enableDebuffs and "开启" or "关闭",
        #NS.trackedSelfBuffs, NS.db.enableSelfBuffs and "开启" or "关闭")
    controls.statusFooter:SetText(statusOverride or summary)
    if not barPage then return end

    controls.debuffCB:SetChecked(NS.db.enableDebuffs)
    controls.debuffCB:SetShown(not buff)
    controls.selfBuffCB:SetShown(buff)
    controls.combatCB:SetShown(not buff)
    controls.filterTargetCB:SetShown(not buff)
    local layout = CurrentLayout()
    controls.sizeSlider:SetValueSilent(layout.iconSize)
    controls.spacingSlider:SetValueSilent(layout.iconSpacing)
    controls.lockBtn:SetText(layout.locked and "解锁本栏" or "锁定本栏")
    controls.listTitle:SetText(buff and "|cff44ddff自身增益 · 支持缺少时（青色）与存在时（翠绿色）提醒|r"
        or (NS.db.mode == "auto" and "目标减益 · 自动追踪模式" or "目标减益 · 手动列表"))
    controls.addBtn:SetText(buff and "添加增益提醒" or "添加并同步")
    controls.addPlaceholder:SetText(buff
        and "输入增益名或 SpellID（如：魔甲术）"
        or "输入技能名称或 SpellID（例如：腐蚀术）")
    if buff then
        controls.addBox:SetWidth(266)
        controls.addTriggerBtn:Show()
        controls.addTriggerBtn:SetText(pendingBuffTrigger == "present" and "|cff44ee66存在时|r" or "|cff44ddff缺少时|r")
        controls.addCombatBtn:Show()
        controls.addCombatBtn:SetText(FormatCombatModeButtonText(pendingBuffCombatMode))
        controls.addBtn:ClearAllPoints()
        controls.addBtn:SetPoint("LEFT", controls.addCombatBtn, "RIGHT", 10, 0)
    else
        controls.addBox:SetWidth(416)
        controls.addTriggerBtn:Hide()
        controls.addCombatBtn:Hide()
        controls.addBtn:ClearAllPoints()
        controls.addBtn:SetPoint("LEFT", controls.addBox, "RIGHT", 10, 0)
    end

    -- Populate scrollable spell rows
    local scrollChild = controls.scrollChild
    local listWidth = controls.scrollFrame:GetWidth() - 6
    if listWidth < 200 then
        listWidth = 628
    end
    scrollChild:SetWidth(listWidth)

    local displayItems = activeList == "selfBuff" and BuildSelfBuffDisplayItems() or BuildDisplayItems()
    local isAutoMode = (NS.db.mode == "auto")

    for i, item in ipairs(displayItems) do
        local row = GetOrCreateRow(scrollChild, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -((i - 1) * 28))
        row:SetWidth(listWidth)
        row:Show()
        row.delBtn:SetText("删除")

        if item.kind == "catalog" then
            local e = item.entry
            row.checkbox:Show()
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", row.checkbox, "RIGHT", 4, 0)
            row.triggerBtn:Hide()
            row.combatBtn:Hide()
            row.talentBtn:Hide()
            row.nameText:SetWidth(250)
            row.icon:SetTexture(e.icon or 134400)
            local nameSuffix = (e.selfAura == true) and " |cff88aacc(自身增益)|r" or ""
            row.nameText:SetText(e.name .. nameSuffix)
            local selfAura = e.selfAura == true
            local isChecked = selfAura and NS.IsSelfBuffWatched(e) or item.watched
            row.checkbox:SetChecked(isChecked)
            row.checkbox:SetEnabled(selfAura or not isAutoMode)
            row.delBtn:Hide()

            local showRetry = (not selfAura and not e.isTracked and not e.unknown and NS.IsEntryWatched(e))
            local showTalent = isChecked and (selfAura or not isAutoMode)

            if showRetry then
                row.delBtn:SetText("重试")
                row.delBtn:SetScript("OnClick", function()
                    local result = NS.SyncWatchListToCDM(false, e.cooldownID)
                    NS.RefreshConfigWindow(result.message)
                end)
                row.delBtn:Show()
            end

            local rightAnchor = row
            local rightPoint = "RIGHT"
            local rightOffset = -8
            if showRetry then
                rightAnchor = row.delBtn
                rightPoint = "LEFT"
                rightOffset = -6
            end

            if showTalent then
                local ruleTalent = selfAura and NS.GetSelfBuffTalent(e) or NS.GetWatchSpellTalent(e)
                local btnText, tipLabel = FormatTalentButtonText(ruleTalent)
                row.talentBtn:ClearAllPoints()
                row.talentBtn:SetPoint("RIGHT", rightAnchor, rightPoint, rightOffset, 0)
                row.talentBtn:SetText(btnText)
                row.talentBtn._talentLabel = tipLabel
                row.talentBtn:SetScript("OnClick", function(_, mouseBtn)
                    local ok, nextKey
                    if mouseBtn == "RightButton" then
                        if selfAura then
                            ok, nextKey = NS.SetSelfBuffTalent(e, "all")
                        else
                            ok, nextKey = NS.SetWatchSpellTalent(e, "all")
                        end
                    else
                        if selfAura then
                            ok, nextKey = NS.CycleSelfBuffTalent(e)
                        else
                            ok, nextKey = NS.CycleWatchSpellTalent(e)
                        end
                    end
                    if ok then
                        NS.RefreshConfigWindow("已将「" .. e.name .. "」生效天赋设为：" .. NS.GetTalentLabel(nextKey))
                    end
                end)
                row.talentBtn:Show()
                rightAnchor = row.talentBtn
                rightPoint = "LEFT"
                rightOffset = -6
            end

            row.statusText:ClearAllPoints()
            row.statusText:SetPoint("RIGHT", rightAnchor, rightPoint, rightOffset, 0)

            if showTalent and not NS.IsTalentMatched(selfAura and NS.GetSelfBuffTalent(e) or NS.GetWatchSpellTalent(e)) then
                row.statusText:SetText("|cff888888非当前天赋 · 已暂停|r")
            elseif showRetry then
                row.statusText:SetText("|cffffaa33原生追踪未确认|r")
            elseif not e.verified then
                row.statusText:SetText("|cffffaa33当前布局未确认|r")
            elseif e.unknown then
                row.statusText:SetText("|cffffaa33当前角色不可用|r")
            elseif e.category == "TrackedBuff" then
                row.statusText:SetText("|cff44ee66已同步 · 增益图标|r")
            elseif e.category == "TrackedBar" then
                row.statusText:SetText("|cff44ee66已同步 · 状态条|r")
            else
                row.statusText:SetText("|cffffaa33未追踪 · 可在常规设置同步|r")
            end

            row.checkbox:SetScript("OnClick", function(self)
                if selfAura then
                    if self:GetChecked() then
                        NS.AddSelfBuff(e.name)
                    else
                        NS.RemoveSelfBuffEntry(e)
                    end
                    NS.RefreshConfigWindow()
                    return
                end
                if isAutoMode then
                    return
                end
                local checked = self:GetChecked() and true or false
                if checked then
                    local _, sync = NS.AddWatchSpell(e.name, false)
                    if sync then NS.RefreshConfigWindow(sync.message) return end
                else
                    NS.RemoveWatchEntry(e, false)
                end
                NS.RefreshConfigWindow()
            end)
        elseif item.kind == "selfBuff" then
            row.checkbox:Hide()
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
            row.nameText:SetWidth(175)
            row.icon:SetTexture(item.icon or 134400)
            local isPresent = (item.trigger == "present")
            local badge = isPresent and " |cff44ee66(存在时)|r" or " |cff44ddff(缺少时)|r"
            row.nameText:SetText(item.name .. badge)
            row.delBtn:Show()
            row.triggerBtn:ClearAllPoints()
            row.triggerBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -4, 0)
            row.triggerBtn:Show()
            row.triggerBtn:SetText(isPresent and "|cff44ee66存在时|r" or "|cff44ddff缺少时|r")
            row.triggerBtn:SetScript("OnClick", function()
                local ok, nextTrigger = NS.ToggleSelfBuffTrigger(item.rawKey)
                if ok then
                    local modeText = (nextTrigger == "present") and "存在时提醒" or "缺少时提醒"
                    NS.RefreshConfigWindow("已将「" .. item.name .. "」切换为" .. modeText)
                end
            end)

            row.combatBtn:ClearAllPoints()
            row.combatBtn:SetPoint("RIGHT", row.triggerBtn, "LEFT", -4, 0)
            row.combatBtn._combatMode = item.combatMode
            row.combatBtn:SetText(FormatCombatModeButtonText(item.combatMode))
            row.combatBtn:SetScript("OnClick", function()
                local ok, nextMode = NS.CycleSelfBuffCombatMode(item.rawKey)
                if ok then
                    NS.RefreshConfigWindow("已将「" .. item.name .. "」设为" .. FormatCombatModeDesc(nextMode))
                end
            end)
            row.combatBtn:Show()

            local btnText, tipLabel = FormatTalentButtonText(item.talent)
            row.talentBtn:ClearAllPoints()
            row.talentBtn:SetPoint("RIGHT", row.combatBtn, "LEFT", -4, 0)
            row.talentBtn:SetText(btnText)
            row.talentBtn._talentLabel = tipLabel
            row.talentBtn:SetScript("OnClick", function(_, mouseBtn)
                local ok, nextKey
                if mouseBtn == "RightButton" then
                    ok, nextKey = NS.SetSelfBuffTalent(item.rawKey, "all")
                else
                    ok, nextKey = NS.CycleSelfBuffTalent(item.rawKey)
                end
                if ok then
                    NS.RefreshConfigWindow("已将「" .. item.name .. "」生效天赋设为：" .. NS.GetTalentLabel(nextKey))
                end
            end)
            row.talentBtn:Show()

            row.statusText:ClearAllPoints()
            row.statusText:SetPoint("RIGHT", row.talentBtn, "LEFT", -6, 0)
            if not NS.IsTalentMatched(item.talent) then
                row.statusText:SetText("|cff888888非当前天赋 · 已暂停|r")
            elseif item.icon == 134400 then
                if isPresent then
                    row.icon:SetColorTexture(0.03, 0.20, 0.10, 1)
                else
                    row.icon:SetColorTexture(0.03, 0.16, 0.22, 1)
                end
                row.statusText:SetText("|cffffcc66需先获得或用法术ID|r")
            elseif item.entry and item.entry.sourceType == "cdm" then
                row.statusText:SetText("|cff44ee66已同步 · 冷却管理器|r")
            else
                row.statusText:SetText("|cff88ddff直接检测玩家增益|r")
            end
            row.delBtn:SetScript("OnClick", function()
                NS.RemoveSelfBuff(item.rawKey, false)
                NS.RefreshConfigWindow("已移除自身增益提醒: " .. item.rawKey)
            end)
        else
            -- Unmatched custom watchList entry
            row.checkbox:Show()
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", row.checkbox, "RIGHT", 4, 0)
            row.triggerBtn:Hide()
            row.combatBtn:Hide()
            row.nameText:SetWidth(235)
            row.icon:SetTexture(item.icon or 134400)
            row.nameText:SetText(item.name .. " |cff999999(自定义)|r")
            row.checkbox:SetChecked(true)
            row.checkbox:SetEnabled(false)
            row.delBtn:Show()

            local btnText, tipLabel = FormatTalentButtonText(item.talent)
            row.talentBtn:ClearAllPoints()
            row.talentBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -6, 0)
            row.talentBtn:SetText(btnText)
            row.talentBtn._talentLabel = tipLabel
            row.talentBtn:SetScript("OnClick", function(_, mouseBtn)
                local ok, nextKey
                if mouseBtn == "RightButton" then
                    ok, nextKey = NS.SetWatchSpellTalent(item.rawKey, "all")
                else
                    ok, nextKey = NS.CycleWatchSpellTalent(item.rawKey)
                end
                if ok then
                    NS.RefreshConfigWindow("已将「" .. item.name .. "」生效天赋设为：" .. NS.GetTalentLabel(nextKey))
                end
            end)
            row.talentBtn:Show()

            row.statusText:ClearAllPoints()
            row.statusText:SetPoint("RIGHT", row.talentBtn, "LEFT", -6, 0)
            if not NS.IsTalentMatched(item.talent) then
                row.statusText:SetText("|cff888888非当前天赋 · 已暂停|r")
            else
                row.statusText:SetText("|cff999999冷却管理器无此技能|r")
            end
            row.delBtn:SetScript("OnClick", function()
                NS.RemoveWatchSpell(item.rawKey, true)
                NS.RefreshConfigWindow("已从自定义列表删除: " .. item.rawKey)
            end)
        end
    end

    for i = #displayItems + 1, #rowFrames do
        rowFrames[i]:Hide()
    end

    scrollChild:SetHeight(math.max(28, #displayItems * 28))

    if #displayItems == 0 then
        controls.emptyHint:Show()
        if activeList == "selfBuff" then
            controls.emptyHint:SetText("自身增益提醒列表为空。\n在上方输入增益名称或 SpellID，选择「缺少时」或「存在时」后添加。")
        else
            controls.emptyHint:SetText("未读取到暴雪冷却管理器的光环列表。\n请确认已启用冷却管理器，或先打开原生设置后刷新列表。")
        end
    else
        controls.emptyHint:Hide()
    end

end

-- Create the main interactive configuration dialog lazily
local function CreateConfigWindow()
    if configFrame then
        return configFrame
    end

    local f = CreateFrame("Frame", "ForeverAuraWatchConfigFrame", UIParent, "BackdropTemplate")
    f:SetSize(700, 610)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.06, 0.08, 0.11, 0.96)
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    -- Allow closing with ESC
    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverAuraWatchConfigFrame")
    end

    -- Title bar
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverAuraWatch|r  |cffffffff光环状态提醒设置|r")

    local closeTop = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeTop:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    local function Page()
        local page = CreateFrame("Frame", nil, f)
        page:SetAllPoints(f)
        page:Hide()
        return page
    end
    local general, advanced, bar = Page(), Page(), Page()
    controls.general, controls.advanced, controls.bar = general, advanced, bar

    local function Button(parent, text, x, y, callback)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(158, 26)
        button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        button:SetText(text)
        button:SetScript("OnClick", callback)
        return button
    end

    local function Tab(key, title, x)
        tabs[key] = Button(f, title, x, -46, function()
            activeList = key
            NS.db.configTab = key
            controls.addBox:ClearFocus()
            controls.addBox:SetText("")
            controls.scrollFrame:SetVerticalScroll(0)
            NS.RefreshConfigWindow()
        end)
    end
    Tab("general", "常规设置", 20)
    Tab("selfBuff", "自身增益", 188)
    Tab("debuff", "目标减益", 356)
    Tab("advanced", "高级设置", 524)

    local function Note(parent, y, text)
        local line = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", 24, y)
        line:SetWidth(646)
        line:SetJustifyH("LEFT")
        line:SetText(text)
    end
    CreateSectionHeader(general, "插件与快捷入口", -98)
    CreateSectionHeader(general, "暴雪冷却管理器", -184)
    Note(general, -250, "自动同步会将支持的技能加入原生冷却管理器。自身增益也可以直接读取玩家光环。")
    CreateSectionHeader(general, "提醒栏使用说明", -322)
    Note(general, -358, "|cff44ddff自身增益|r  无需选择目标。支持按条设置「缺少时（青色发光）」或「存在时（翠绿色发光）」提醒，并可独立设置战斗中显示或隐藏。")
    Note(general, -400, "|cffffcc44目标减益|r  选中可攻击的存活目标后，缺少的减益会以金色图标提醒。")
    Note(general, -454, "每条提醒默认「全天赋」通用；点击列表右侧天赋按钮可设为仅特定天赋生效（右键还原全天赋）。")
    Note(general, -490, "在对应页签中解锁提醒栏，拖动示例图标调整位置，完成后锁定。设置会自动保存。")

    CreateSectionHeader(advanced, "目标减益追踪模式", -98)
    Note(advanced, -164, "启用后，目标减益会跟随原生冷却管理器。关闭后可在目标减益页手动勾选技能。")
    CreateSectionHeader(advanced, "双向同步", -232)
    Note(advanced, -298, "手动列表模式下，同步会从原生增益图标中移出两份列表都未选择的技能。")
    CreateSectionHeader(advanced, "冷却设置与诊断", -368)
    Button(advanced, "打开原生冷却设置", 20, -402, function()
        if InCombatLockdown() then
            NS.RefreshConfigWindow("请脱战后打开原生冷却设置")
            return
        end
        NS.OpenBlizzardCooldownSettings()
    end)
    Button(advanced, "输出诊断日志", 188, -402, function()
        NS.HookCooldownViewers()
        NS.RebuildTrackedEntries()
        NS.PrintDiagnostics()
        NS.RefreshConfigWindow("诊断信息已输出到聊天窗口")
    end)

    controls.debuffCB = CreateCheckbox(bar, "启用目标减益提醒", function(checked)
        NS.db.enableDebuffs = checked
        NS.UpdateActiveStates()
        NS.RefreshConfigWindow()
    end)
    controls.debuffCB:SetPoint("TOPLEFT", bar, "TOPLEFT", 20, -88)
    local enabledCB = CreateCheckbox(general, "启用插件", function(checked)
        NS.db.enabled = checked
        NS.ApplyNativeCDMVisibility()
        NS.UpdateActiveStates()
        NS.RefreshConfigWindow()
    end)
    enabledCB:SetPoint("TOPLEFT", general, "TOPLEFT", 20, -126)
    controls.enabledCB = enabledCB

    local combatCB = CreateCheckbox(bar, "目标减益仅战斗中提醒", function(checked)
        NS.db.onlyInCombat = checked
        NS.UpdateActiveStates()
        NS.RefreshConfigWindow()
    end)
    combatCB:SetPoint("TOPLEFT", bar, "TOPLEFT", 365, -88)
    controls.combatCB = combatCB

    local hideCdmCB = CreateCheckbox(general, "隐藏暴雪原生冷却增益框体（仅透明）", function(checked)
        NS.db.hideNativeCDM = checked
        NS.ApplyNativeCDMVisibility()
        NS.RefreshConfigWindow()
    end)
    hideCdmCB:SetPoint("TOPLEFT", general, "TOPLEFT", 20, -212)
    controls.hideCdmCB = hideCdmCB

    local autoSyncCB = CreateCheckbox(general, "勾选技能后自动同步暴雪冷却设置", function(checked)
        NS.db.autoSyncCDM = checked
        NS.RefreshConfigWindow()
    end)
    autoSyncCB:SetPoint("TOPLEFT", general, "TOPLEFT", 365, -212)
    controls.autoSyncCB = autoSyncCB

    local autoModeCB = CreateCheckbox(advanced, "自动追踪冷却设置中全部目标减益", function(checked)
        NS.db.mode = checked and "auto" or "list"
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
        NS.RefreshConfigWindow()
    end)
    autoModeCB:SetPoint("TOPLEFT", advanced, "TOPLEFT", 20, -126)
    controls.autoModeCB = autoModeCB

    local unsyncRemoveCB = CreateCheckbox(advanced, "取消勾选时同步从冷却设置移出", function(checked)
        NS.db.unsyncOnRemove = checked
        NS.RefreshConfigWindow()
    end)
    unsyncRemoveCB:SetPoint("TOPLEFT", advanced, "TOPLEFT", 20, -260)
    controls.unsyncRemoveCB = unsyncRemoveCB

    local minimapCB = CreateCheckbox(general, "显示小地图快捷按钮", function(checked)
        NS.db.showMinimapButton = checked
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
        NS.RefreshConfigWindow()
    end)
    minimapCB:SetPoint("TOPLEFT", general, "TOPLEFT", 365, -126)
    controls.minimapCB = minimapCB

    local selfBuffCB = CreateCheckbox(bar, "启用自身增益提醒", function(checked)
        NS.db.enableSelfBuffs = checked
        NS.UpdateActiveStates()
        NS.RefreshConfigWindow(checked and "自身增益提醒已开启" or "自身增益提醒已关闭")
    end)
    selfBuffCB:SetPoint("TOPLEFT", bar, "TOPLEFT", 20, -88)
    controls.selfBuffCB = selfBuffCB

    CreateSectionHeader(bar, "外观与位置", -126)
    controls.sizeSlider = CreateSlider(bar, "图标尺寸（像素）", 24, 128, 1, 315, function(value)
        CurrentLayout().iconSize = value
        NS.UpdateActiveStates()
    end)
    controls.sizeSlider:SetPoint("TOPLEFT", bar, "TOPLEFT", 20, -154)
    controls.spacingSlider = CreateSlider(bar, "图标间距（像素）", 0, 32, 1, 315, function(value)
        CurrentLayout().iconSpacing = value
        NS.UpdateActiveStates()
    end)
    controls.spacingSlider:SetPoint("TOPLEFT", bar, "TOPLEFT", 365, -154)
    Button(bar, "预览本栏 6 秒", 20, -200, function()
        NS.StartPreview(6, activeList)
    end)
    controls.lockBtn = Button(bar, "解锁本栏", 188, -200, function()
        local layout = CurrentLayout()
        layout.locked = not layout.locked
        NS.UpdateLockState()
        NS.RefreshConfigWindow(layout.locked and "本栏位置已锁定" or "请拖动本栏示例图标，完成后点击锁定本栏")
    end)
    controls.listTitle = CreateSectionHeader(bar, "监控列表", -250)
    local filterTargetCB = CreateCheckbox(bar, "仅显示目标减益", function(checked)
        NS.db.filterTargetOnly = checked
        NS.RefreshConfigWindow()
    end)
    filterTargetCB:SetPoint("TOPLEFT", bar, "TOPLEFT", 514, -245)
    controls.filterTargetCB = filterTargetCB

    -- Manual add bar
    local addBox = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    controls.addBox = addBox
    addBox:SetSize(416, 24)
    addBox:SetPoint("TOPLEFT", bar, "TOPLEFT", 26, -278)
    addBox:SetAutoFocus(false)
    addBox:SetMaxLetters(64)

    local addPlaceholder = addBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    addPlaceholder:SetPoint("LEFT", addBox, "LEFT", 6, 0)
    addPlaceholder:SetText("输入技能名称或 SpellID（例如：腐蚀术）")
    controls.addPlaceholder = addPlaceholder
    addBox:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        addPlaceholder:SetShown(txt == "")
    end)

    local addTriggerBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    addTriggerBtn:SetSize(64, 24)
    addTriggerBtn:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
    addTriggerBtn:SetText("|cff44ddff缺少时|r")
    addTriggerBtn:Hide()
    addTriggerBtn:SetScript("OnClick", function()
        pendingBuffTrigger = (pendingBuffTrigger == "present") and "missing" or "present"
        NS.RefreshConfigWindow(pendingBuffTrigger == "present"
            and "新增自身增益默认设为「存在时提醒」（翠绿色发光）"
            or "新增自身增益默认设为「缺少时提醒」（青色发光）")
    end)
    controls.addTriggerBtn = addTriggerBtn

    local addCombatBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    addCombatBtn:SetSize(74, 24)
    addCombatBtn:SetPoint("LEFT", addTriggerBtn, "RIGHT", 6, 0)
    addCombatBtn:SetText("|cff44ee66都显示|r")
    addCombatBtn:Hide()
    addCombatBtn:SetScript("OnClick", function()
        pendingBuffCombatMode = NS.GetNextCombatMode and NS.GetNextCombatMode(pendingBuffCombatMode) or "always"
        NS.RefreshConfigWindow("新增自身增益默认设为「" .. FormatCombatModeDesc(pendingBuffCombatMode) .. "」")
    end)
    controls.addCombatBtn = addCombatBtn

    local function SubmitAddBox()
        local txt = (addBox:GetText() or ""):match("^%s*(.-)%s*$")
        if txt == "" then
            return
        end
        local added, sync
        if activeList == "selfBuff" then
            added = NS.AddSelfBuff(txt, false, pendingBuffTrigger, nil, pendingBuffCombatMode)
        else
            added, sync = NS.AddWatchSpell(txt, false)
        end
        if added then
            addBox:SetText("")
            addBox:ClearFocus()
            local trigLabel = (pendingBuffTrigger == "present") and "存在时" or "缺少时"
            local combatLabel = NS.GetCombatModeLabel and NS.GetCombatModeLabel(pendingBuffCombatMode) or "都显示"
            local message = activeList == "selfBuff"
                and ("已添加自身增益提醒（" .. trigLabel .. " · " .. combatLabel .. "）: " .. txt)
                or (sync and sync.message or ("已加入监控列表 " .. txt))
            NS.RefreshConfigWindow(message)
        else
            local message = activeList == "selfBuff"
                and ("自身增益列表中已存在: " .. txt)
                or ("列表中已存在: " .. txt)
            NS.RefreshConfigWindow(message)
        end
    end

    addBox:SetScript("OnEnterPressed", SubmitAddBox)
    addBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    local addBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    addBtn:SetSize(116, 24)
    addBtn:SetPoint("LEFT", addBox, "RIGHT", 10, 0)
    addBtn:SetText("添加并同步")
    addBtn:SetScript("OnClick", SubmitAddBox)
    controls.addBtn = addBtn

    local refreshListBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    refreshListBtn:SetSize(110, 24)
    refreshListBtn:SetPoint("LEFT", addBtn, "RIGHT", 8, 0)
    refreshListBtn:SetText("刷新列表")
    refreshListBtn:SetScript("OnClick", function()
        NS.RebuildTrackedEntries()
        NS.RefreshConfigWindow("已刷新监控列表")
    end)

    -- Scrollable list box
    local listBox = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", bar, "TOPLEFT", 20, -310)
    listBox:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -20, 66)
    listBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    listBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local scrollFrame = CreateFrame("ScrollFrame", "ForeverAuraWatchScrollFrame", listBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)
    controls.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(628, 100)
    scrollFrame:SetScrollChild(scrollChild)
    controls.scrollChild = scrollChild

    local emptyHint = listBox:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyHint:SetPoint("CENTER", listBox, "CENTER", -10, 0)
    emptyHint:SetWidth(540)
    emptyHint:SetText("未读取到暴雪冷却管理器的光环列表。\n请确认已勾选 ESC → 选项 → 冷却管理器，或先点击“打开原生冷却设置”后再点“刷新列表”。")
    emptyHint:Hide()
    controls.emptyHint = emptyHint

    -- Bottom status text + primary sync button
    local statusFooter = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusFooter:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 44)
    statusFooter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 44)
    statusFooter:SetJustifyH("LEFT")
    statusFooter:SetWordWrap(false)
    controls.statusFooter = statusFooter

    local syncNowBtn = CreateFrame("Button", nil, general, "UIPanelButtonTemplate")
    syncNowBtn:SetSize(185, 26)
    syncNowBtn:SetPoint("TOPLEFT", general, "TOPLEFT", 20, -280)
    syncNowBtn:SetText("立即同步到冷却设置")
    syncNowBtn:SetScript("OnClick", function()
        local res = NS.SyncWatchListToCDM(false)
        NS.RefreshConfigWindow(res and res.message or "同步完成")
    end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(76, 26)
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 12)
    closeBtn:SetText("关闭")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    f:SetScript("OnShow", function()
        activeList = tabs[NS.db.configTab] and NS.db.configTab or "general"
        NS.RebuildTrackedEntries()
        NS.RefreshConfigWindow()
    end)

    configFrame = f
    return f
end

function NS.ToggleConfigWindow()
    local f = CreateConfigWindow()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

-- Register a lightweight shortcut inside Blizzard's ESC -> Options -> AddOns panel
local function RegisterBlizzardOptionsShortcut()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = "ForeverAuraWatch"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ForeverAuraWatch")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText("监控玩家自身增益（支持缺少时青色发光与存在时翠绿色发光）及目标减益（缺少时金色发光），支持直接检测玩家光环与暴雪冷却管理器同步。")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(180, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    openBtn:SetText("打开配置窗口 (/faw)")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        NS.ToggleConfigWindow()
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "ForeverAuraWatch")
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end

-- Minimap quick-access button (draggable along the Minimap rim, zero external dependencies)
local minimapBtn = nil

local function UpdateMinimapButtonPosition()
    if not minimapBtn or not Minimap then
        return
    end
    local angleDeg = (NS.db and NS.db.minimapAngle) or 220
    local angleRad = math.rad(angleDeg)
    local minimapWidth = Minimap:GetWidth() or 140
    local radius = (minimapWidth / 2) + 8
    local x = math.cos(angleRad) * radius
    local y = math.sin(angleRad) * radius
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function NS.UpdateMinimapButtonVisibility()
    if not minimapBtn then
        return
    end
    local show = (not NS.db) or (NS.db.showMinimapButton ~= false)
    minimapBtn:SetShown(show)
    if show then
        UpdateMinimapButtonPosition()
    end
end

local function CreateMinimapButton()
    if minimapBtn or not Minimap then
        return minimapBtn
    end

    local btn = CreateFrame("Button", "ForeverAuraWatchMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local mask = btn:CreateMaskTexture()
    mask:SetSize(22, 22)
    mask:SetPoint("CENTER", btn, "CENTER", 0, 0)
    mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)
    bg:SetColorTexture(0.05, 0.05, 0.08, 1)
    bg:AddMaskTexture(mask)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexture(136118) -- Corruption spell icon
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:AddMaskTexture(mask)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local isDragging = false

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            local cx, cy = Minimap:GetCenter()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            mx = mx / scale
            my = my / scale
            local angle = math.deg(math.atan2(my - cy, mx - cx))
            if NS.db then
                NS.db.minimapAngle = angle
            end
            UpdateMinimapButtonPosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        C_Timer.After(0.05, function()
            isDragging = false
        end)
    end)

    btn:SetScript("OnClick", function(self, button)
        if isDragging then
            return
        end
        if button == "LeftButton" then
            NS.ToggleConfigWindow()
        elseif button == "RightButton" then
            if IsShiftKeyDown() and NS.db then
                local lockBoth = not (NS.db.locked and NS.db.buffBar.locked)
                NS.db.locked, NS.db.buffBar.locked = lockBoth, lockBoth
                if NS.UpdateLockState then
                    NS.UpdateLockState()
                end
                if NS.RefreshConfigWindow then
                    NS.RefreshConfigWindow()
                end
                NS.Print(NS.db.locked and "已锁定图标位置。" or "已解锁，拖动发光图标可调整位置。")
            elseif NS.StartPreview then
                NS.StartPreview(6)
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff44ddffForeverAuraWatch|r")
        GameTooltip:AddLine("左键：打开 / 关闭设置弹窗", 1, 1, 1)
        GameTooltip:AddLine("右键：预览发光图标 6 秒", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Shift + 右键：解锁 / 锁定图标位置", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("左键拖动：沿小地图边缘移动按钮", 0.7, 0.85, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    minimapBtn = btn
    NS.UpdateMinimapButtonVisibility()
    return btn
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    RegisterBlizzardOptionsShortcut()
    CreateMinimapButton()
end)
