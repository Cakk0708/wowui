local _, NS = ...
local previews = {}

local function CreateBar(kind, prefix, label, samples)
    local layout
    -- Root container parented to UIParent (non-secure, zero taint)
    local container = CreateFrame("Frame", prefix .. "Container", UIParent)
    container:SetSize(200, 56)
    container:SetFrameStrata("MEDIUM")
    container:SetClampedToScreen(true)
    container:SetMovable(true)
    container:EnableMouse(false)
    container:RegisterForDrag("LeftButton")
    container:Hide()

    -- Drag handle shown only while unlocked (/faw unlock)
    local dragBg = container:CreateTexture(nil, "BACKGROUND")
    dragBg:SetAllPoints(container)
    dragBg:SetColorTexture(0.05, 0.12, 0.18, 0.55)
    dragBg:Hide()

    local dragLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dragLabel:SetPoint("BOTTOM", container, "TOP", 0, 4)
    dragLabel:SetText(label .. "（拖动调整位置）")
    dragLabel:Hide()

    container:SetScript("OnDragStart", function(self)
        if layout and not layout.locked then
            self:StartMoving()
        end
    end)

    container:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if NS.db then
            local point, _, relPoint, x, y = self:GetPoint(1)
            layout.point = point or "CENTER"
            layout.relPoint = relPoint or "CENTER"
            layout.x = math.floor((x or 0) + 0.5)
            layout.y = math.floor((y or 0) + 0.5)
        end
    end)

    local slots = {}


    -- Create a single glowing icon slot
    local function CreateSlot(index)
        local slot = CreateFrame("Frame", prefix .. "Slot" .. index, container)
        slot:EnableMouse(false)
        slot:Hide()

        -- Crisp 1px dark border behind icon
        local border = slot:CreateTexture(nil, "BACKGROUND")
        border:SetPoint("TOPLEFT", slot, "TOPLEFT", -2, 2)
        border:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 2, -2)
        border:SetColorTexture(0.03, 0.03, 0.04, 0.92)
        slot.border = border

        -- Spell icon (cropped to remove default Blizzard icon edge bevel)
        local icon = slot:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(slot)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        slot.icon = icon

        -- Outer golden pulsing glow (standard WoW texture, guaranteed available in 16001)
        local outerGlow = slot:CreateTexture(nil, "OVERLAY", nil, 1)
        outerGlow:SetPoint("TOPLEFT", slot, "TOPLEFT", -11, 11)
        outerGlow:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 11, -11)
        outerGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        outerGlow:SetBlendMode("ADD")
        outerGlow:SetVertexColor(1.0, 0.80, 0.18, 0.95)
        slot.outerGlow = outerGlow

        -- Inner bright pulse highlight
        local innerGlow = slot:CreateTexture(nil, "OVERLAY", nil, 2)
        innerGlow:SetPoint("TOPLEFT", slot, "TOPLEFT", -2, 2)
        innerGlow:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 2, -2)
        innerGlow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        innerGlow:SetBlendMode("ADD")
        innerGlow:SetVertexColor(1.0, 0.92, 0.45, 0.7)
        slot.innerGlow = innerGlow

        -- Smooth breathing pulse animations (created directly on textures for 16001 compatibility)
        local outerAnim = outerGlow:CreateAnimationGroup()
        outerAnim:SetLooping("BOUNCE")
        local outerAlpha = outerAnim:CreateAnimation("Alpha")
        outerAlpha:SetFromAlpha(0.45)
        outerAlpha:SetToAlpha(1.0)
        outerAlpha:SetDuration(0.55)
        outerAlpha:SetSmoothing("IN_OUT")

        local innerAnim = innerGlow:CreateAnimationGroup()
        innerAnim:SetLooping("BOUNCE")
        local innerAlpha = innerAnim:CreateAnimation("Alpha")
        innerAlpha:SetFromAlpha(0.18)
        innerAlpha:SetToAlpha(0.65)
        innerAlpha:SetDuration(0.55)
        innerAlpha:SetSmoothing("IN_OUT")

        slot.outerAnim = outerAnim
        slot.innerAnim = innerAnim
        return slot
    end

    local function EnsureSlot(index)
        if not slots[index] then
            slots[index] = CreateSlot(index)
        end
        return slots[index]
    end

    -- Golden glow = missing target debuff, cyan glow = missing self buff, emerald glow = present self buff
    local function SetSlotKind(slot, style)
        if slot.kind == style then
            return
        end
        slot.kind = style
        if style == "buff_present" then
            slot.outerGlow:SetVertexColor(0.20, 0.95, 0.48, 0.95)
            slot.innerGlow:SetVertexColor(0.55, 1.0, 0.70, 0.7)
        elseif style == "buff_missing" or style == "buff" then
            slot.outerGlow:SetVertexColor(0.20, 0.80, 1.0, 0.95)
            slot.innerGlow:SetVertexColor(0.55, 0.92, 1.0, 0.7)
        else
            slot.outerGlow:SetVertexColor(1.0, 0.80, 0.18, 0.95)
            slot.innerGlow:SetVertexColor(1.0, 0.92, 0.45, 0.7)
        end
    end

    local function StartSlotGlow(slot)
        if slot.outerAnim and not slot.outerAnim:IsPlaying() then
            slot.outerAnim:Play()
        end
        if slot.innerAnim and not slot.innerAnim:IsPlaying() then
            slot.innerAnim:Play()
        end
    end

    local function StopSlotGlow(slot)
        if slot.outerAnim and slot.outerAnim:IsPlaying() then
            slot.outerAnim:Stop()
        end
        if slot.innerAnim and slot.innerAnim:IsPlaying() then
            slot.innerAnim:Stop()
        end
    end

    local function LayoutSlots(visibleIndices)
        local size = (NS.db and layout.iconSize) or 48
        local spacing = (NS.db and layout.iconSpacing) or 10
        local count = #visibleIndices

        if count == 0 then
            if layout and not layout.locked then
                container:SetSize(math.max(160, size * 3 + spacing * 2), size + 8)
                container:Show()
            else
                container:Hide()
            end
            return
        end

        local totalWidth = count * size + (count - 1) * spacing
        container:SetSize(math.max(totalWidth, size), size)

        for pos, slotIdx in ipairs(visibleIndices) do
            local slot = slots[slotIdx]
            if slot then
                slot:SetSize(size, size)
                slot:ClearAllPoints()
                local xOffset = (pos - 1) * (size + spacing)
                slot:SetPoint("LEFT", container, "LEFT", xOffset, 0)
            end
        end

        container:Show()
    end


    local bar = {}

    function bar.Init(settings)
        layout = settings
        container:ClearAllPoints()
        container:SetPoint(layout.point, UIParent, layout.relPoint, layout.x, layout.y)
    end

    function bar.SetUnlocked(unlocked)
        container:EnableMouse(unlocked)
        dragBg:SetShown(unlocked)
        dragLabel:SetShown(unlocked)
    end

    function bar.Render(entries, states, demo)
        if demo then
            entries = kind == "buff" and NS.trackedSelfBuffs or NS.trackedEntries
            states = {}
            if #entries < #samples then
                local preview = {}
                for i, icon in ipairs(samples) do
                    preview[i] = entries[i] or { icon = icon }
                end
                entries = preview
            end
        end

        if not entries or not states or #entries == 0 then
            for i = 1, #slots do
                StopSlotGlow(slots[i])
                slots[i]:Hide()
            end
            container:Hide()
            return
        end

        local anySecret = false
        for i = 1, #entries do
            if states[i] and states[i].isSecret then
                anySecret = true
                break
            end
        end

        local visibleIndices = {}

        for i, entry in ipairs(entries) do
            local slot = EnsureSlot(i)
            local st = states[i]
            local trigger = (kind == "buff" and entry.trigger == "present") and "present" or "missing"
            local slotStyle = (kind == "buff")
                and (trigger == "present" and "buff_present" or "buff_missing")
                or "debuff"
            SetSlotKind(slot, slotStyle)
            if kind == "buff" and entry.name and (not entry.icon or entry.icon == 134400) then
                if trigger == "present" then
                    slot.icon:SetColorTexture(0.03, 0.20, 0.10, 1)
                else
                    slot.icon:SetColorTexture(0.03, 0.16, 0.22, 1)
                end
                if not slot.caption then
                    slot.caption = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    slot.caption:SetPoint("CENTER")
                end
                slot.caption:SetSize(layout.iconSize, layout.iconSize)
                slot.caption:SetText(entry.name)
                slot.caption:Show()
            else
                if slot.caption then slot.caption:Hide() end
                slot.icon:SetTexture(entry.icon or 134400)
            end

            if demo then
                slot:SetAlpha(1)
                slot:Show()
                StartSlotGlow(slot)
                table.insert(visibleIndices, i)
            elseif anySecret then
                -- Secret-safe mode: keep every slot mounted in fixed order; the engine flips alpha
                slot:Show()
                StartSlotGlow(slot)
                if st and st.suppressed then
                    slot:SetAlpha(0)
                elseif st and st.isSecret then
                    if slot.SetAlphaFromBoolean then
                        if trigger == "present" then
                            slot:SetAlphaFromBoolean(st.active, 1, 0)
                        else
                            slot:SetAlphaFromBoolean(st.active, 0, 1)
                        end
                    else
                        slot:SetAlpha(0)
                    end
                else
                    local isActive = (st and st.active == true)
                    local shouldAlert = (trigger == "present") and isActive or (not isActive)
                    slot:SetAlpha(shouldAlert and 1 or 0)
                end
                table.insert(visibleIndices, i)
            else
                local shouldAlert = false
                if not (st and st.suppressed) then
                    local isActive = (st and st.active == true)
                    shouldAlert = (trigger == "present") and isActive or (not isActive)
                end
                if shouldAlert then
                    slot:SetAlpha(1)
                    slot:Show()
                    StartSlotGlow(slot)
                    table.insert(visibleIndices, i)
                else
                    StopSlotGlow(slot)
                    slot:Hide()
                end
            end
        end

        for i = #entries + 1, #slots do
            StopSlotGlow(slots[i])
            slots[i]:Hide()
        end

        LayoutSlots(visibleIndices)
    end

    return bar
end

local buffs = CreateBar("buff", "ForeverAuraWatchBuff", "自身增益", {136185})
local debuffs = CreateBar("debuff", "ForeverAuraWatchDebuff", "目标减益", {136118, 136139, 135817})

function NS.InitUI()
    buffs.Init(NS.db.buffBar)
    debuffs.Init(NS.db)
    NS.UpdateLockState()
end

function NS.UpdateLockState()
    buffs.SetUnlocked(not NS.db.buffBar.locked)
    debuffs.SetUnlocked(not NS.db.locked)
    NS.UpdateActiveStates()
end

function NS.UpdateUIStates(entries, states)
    if not NS.db then return end
    local buffEntries, buffStates, debuffEntries, debuffStates = {}, {}, {}, {}
    for i, entry in ipairs(entries or {}) do
        if entry.kind == "buff" then
            buffEntries[#buffEntries + 1] = entry
            buffStates[#buffEntries] = states[i]
        else
            debuffEntries[#debuffEntries + 1] = entry
            debuffStates[#debuffEntries] = states[i]
        end
    end
    buffs.Render(buffEntries, buffStates, previews.selfBuff or not NS.db.buffBar.locked)
    debuffs.Render(debuffEntries, debuffStates, previews.debuff or not NS.db.locked)
end

function NS.StartPreview(duration, page)
    local function Preview(key)
        if previews[key] then previews[key]:Cancel() end
        previews[key] = C_Timer.NewTimer(duration or 6, function()
            previews[key] = nil
            NS.UpdateActiveStates()
        end)
    end
    if not page or page == "selfBuff" then Preview("selfBuff") end
    if not page or page == "debuff" then Preview("debuff") end
    NS.UpdateActiveStates()
end
