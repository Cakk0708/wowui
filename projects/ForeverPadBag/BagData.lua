local _, NS = ...

local NUM_BAGS = NUM_BAG_SLOTS or 4

NS.CATEGORIES = {
    { key = "all",        label = "全部" },
    { key = "equip",      label = "装备" },
    { key = "consumable", label = "消耗品" },
    { key = "quest",      label = "任务" },
    { key = "junk",       label = "垃圾" },
}

NS.newItems = {}
NS.latestNewKey = nil
local prevSnapshot = nil

function NS.MakeSlotKey(bag, slot)
    return tostring(bag) .. ":" .. tostring(slot)
end

function NS.GetBagNumSlots(bag)
    local fn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    if not fn then
        return 0
    end
    local ok, n = pcall(fn, bag)
    if ok and type(n) == "number" and not NS.IsSecret(n) then
        return n
    end
    return 0
end

function NS.GetSlotItemInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" then
            if info.itemID and not NS.IsSecret(info.itemID) then
                return {
                    icon = info.iconFileID,
                    stackCount = (not NS.IsSecret(info.stackCount) and info.stackCount) or 1,
                    isLocked = info.isLocked and true or false,
                    quality = (not NS.IsSecret(info.quality) and info.quality) or 1,
                    hyperlink = (not NS.IsSecret(info.hyperlink) and info.hyperlink) or nil,
                    itemID = info.itemID,
                    hasNoValue = info.hasNoValue and true or false,
                    isBound = info.isBound and true or false,
                }
            end
        end
        return nil
    end

    if GetContainerItemInfo then
        local ok, icon, stackCount, isLocked, quality, _, _, hyperlink, _, hasNoValue, itemID = pcall(GetContainerItemInfo, bag, slot)
        if ok and itemID and not NS.IsSecret(itemID) then
            return {
                icon = icon,
                stackCount = stackCount or 1,
                isLocked = isLocked and true or false,
                quality = quality or 1,
                hyperlink = hyperlink,
                itemID = itemID,
                hasNoValue = hasNoValue and true or false,
            }
        end
    end
    return nil
end

function NS.GetSlotCooldown(bag, slot)
    local fn = (C_Container and C_Container.GetContainerItemCooldown) or GetContainerItemCooldown
    if not fn then
        return 0, 0, 0
    end
    local ok, startTime, duration, enable = pcall(fn, bag, slot)
    if ok and not NS.IsSecret(startTime) and not NS.IsSecret(duration) then
        return startTime or 0, duration or 0, enable or 0
    end
    return 0, 0, 0
end

function NS.GetSlotQuestInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local ok, info = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
        if ok and type(info) == "table" then
            return info.isQuestItem and true or false, info.questID
        end
    elseif GetContainerItemQuestInfo then
        local ok, isQuestItem, questID = pcall(GetContainerItemQuestInfo, bag, slot)
        if ok then
            return isQuestItem and true or false, questID
        end
    end
    return false, nil
end

function NS.GetItemMeta(itemID, hyperlink)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then
        return nil
    end
    local ok, name, _, quality, itemLevel, _, _, _, _, equipLoc, _, sellPrice, classID, subClassID = pcall(fn, hyperlink or itemID)
    if ok and name and not NS.IsSecret(name) then
        return {
            name = name,
            quality = (not NS.IsSecret(quality) and quality) or 1,
            itemLevel = (not NS.IsSecret(itemLevel) and itemLevel) or 0,
            equipLoc = (not NS.IsSecret(equipLoc) and equipLoc) or "",
            sellPrice = (not NS.IsSecret(sellPrice) and sellPrice) or 0,
            classID = (not NS.IsSecret(classID) and classID) or -1,
            subClassID = (not NS.IsSecret(subClassID) and subClassID) or -1,
        }
    end
    return nil
end

function NS.PickupSlotItem(bag, slot)
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("战斗中无法拿起或移动物品。")
        return false
    end
    local fn = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if fn then
        local ok = pcall(fn, bag, slot)
        return ok
    end
    return false
end

function NS.UseSlotItem(bag, slot)
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("战斗中无法直接调用使用物品。")
        return false
    end
    local fn = (C_Container and C_Container.UseContainerItem) or UseContainerItem
    if fn then
        local ok = pcall(fn, bag, slot)
        return ok
    end
    return false
end

function NS.SnapshotBags(isInitial)
    local current = {}
    for bag = 0, NUM_BAGS do
        local numSlots = NS.GetBagNumSlots(bag)
        for slot = 1, numSlots do
            local info = NS.GetSlotItemInfo(bag, slot)
            local key = NS.MakeSlotKey(bag, slot)
            if info and info.itemID then
                current[key] = info.itemID .. ":" .. tostring(info.stackCount or 1)
                if not isInitial and prevSnapshot then
                    if prevSnapshot[key] ~= current[key] then
                        NS.newItems[key] = true
                        NS.latestNewKey = key
                    end
                end
            else
                NS.newItems[key] = nil
            end
        end
    end
    prevSnapshot = current
end

function NS.ClearNewFlag(key)
    if key then
        NS.newItems[key] = nil
        if NS.latestNewKey == key then
            NS.latestNewKey = nil
        end
    end
end

function NS.GetBagUsage()
    local used, total = 0, 0
    for bag = 0, NUM_BAGS do
        local numSlots = NS.GetBagNumSlots(bag)
        total = total + numSlots
        for slot = 1, numSlots do
            if NS.GetSlotItemInfo(bag, slot) then
                used = used + 1
            end
        end
    end
    return used, total
end

local function MatchesCategory(entry, categoryKey)
    if categoryKey == "all" then
        return true
    end
    if not entry.hasItem then
        return false
    end
    if categoryKey == "junk" then
        return entry.quality == 0
    elseif categoryKey == "quest" then
        return entry.isQuestItem or entry.classID == 12
    elseif categoryKey == "equip" then
        return entry.classID == 2 or entry.classID == 4 or (entry.equipLoc and entry.equipLoc ~= "" and entry.equipLoc ~= "INVTYPE_BAG")
    elseif categoryKey == "consumable" then
        return entry.classID == 0
    end
    return true
end

function NS.BuildSlotList(categoryKey)
    categoryKey = categoryKey or "all"
    local showEmpty = (categoryKey == "all") and (NS.db and NS.db.showEmptySlots ~= false)
    local entries = {}
    local counts = {
        all = 0,
        equip = 0,
        consumable = 0,
        quest = 0,
        junk = 0,
    }
    local used, total = 0, 0

    for bag = 0, NUM_BAGS do
        local numSlots = NS.GetBagNumSlots(bag)
        total = total + numSlots
        for slot = 1, numSlots do
            local key = NS.MakeSlotKey(bag, slot)
            local info = NS.GetSlotItemInfo(bag, slot)
            local entry = {
                bag = bag,
                slot = slot,
                key = key,
                hasItem = info ~= nil,
            }

            if info then
                used = used + 1
                local meta = NS.GetItemMeta(info.itemID, info.hyperlink)
                local isQuest = NS.GetSlotQuestInfo(bag, slot)
                entry.itemID = info.itemID
                entry.icon = info.icon
                entry.stackCount = info.stackCount or 1
                entry.isLocked = info.isLocked
                entry.quality = (meta and meta.quality) or info.quality or 1
                entry.hyperlink = info.hyperlink
                entry.hasNoValue = info.hasNoValue
                entry.name = meta and meta.name or ""
                entry.itemLevel = meta and meta.itemLevel or 0
                entry.equipLoc = meta and meta.equipLoc or ""
                entry.sellPrice = meta and meta.sellPrice or 0
                entry.classID = meta and meta.classID or -1
                entry.isQuestItem = isQuest or (entry.classID == 12)
                entry.isEquippable = (entry.classID == 2 or entry.classID == 4 or (entry.equipLoc ~= "" and entry.equipLoc ~= "INVTYPE_BAG"))
                entry.isNew = NS.newItems[key] and true or false

                counts.all = counts.all + 1
                if MatchesCategory(entry, "equip") then counts.equip = counts.equip + 1 end
                if MatchesCategory(entry, "consumable") then counts.consumable = counts.consumable + 1 end
                if MatchesCategory(entry, "quest") then counts.quest = counts.quest + 1 end
                if MatchesCategory(entry, "junk") then counts.junk = counts.junk + 1 end
            end

            if entry.hasItem then
                if MatchesCategory(entry, categoryKey) then
                    table.insert(entries, entry)
                end
            elseif showEmpty then
                table.insert(entries, entry)
            end
        end
    end

    return entries, counts, used, total
end

function NS.GetBagSlotsInfo()
    local list = {}
    local invFn = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
    for bag = 1, NUM_BAGS do
        local invID = invFn and invFn(bag) or (19 + bag)
        local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", invID) or nil
        local link = GetInventoryItemLink and GetInventoryItemLink("player", invID) or nil
        local slots = NS.GetBagNumSlots(bag)
        table.insert(list, {
            bag = bag,
            invID = invID,
            icon = tex,
            link = link,
            numSlots = slots,
        })
    end
    return list
end

function NS.SortBags()
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("战斗中无法整理背包。")
        return false
    end
    if C_Container and C_Container.SortBags then
        local ok, err = pcall(C_Container.SortBags)
        if ok then
            NS.Print("已开始整理背包。")
            return true
        else
            NS.Debug("SortBags error: " .. tostring(err))
        end
    elseif type(SortBags) == "function" then
        local ok = pcall(SortBags)
        if ok then
            NS.Print("已开始整理背包。")
            return true
        end
    end
    NS.Print("当前客户端未暴露 SortBags 接口。")
    return false
end

function NS.SellAllJunk()
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("战斗中无法出售物品。")
        return 0
    end
    if not NS.isMerchantOpen then
        NS.Print("请先与商人对话后再一键卖垃圾。")
        return 0
    end

    local soldCount = 0
    local totalCopper = 0
    for bag = 0, NUM_BAGS do
        local numSlots = NS.GetBagNumSlots(bag)
        for slot = 1, numSlots do
            local info = NS.GetSlotItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
                local meta = NS.GetItemMeta(info.itemID, info.hyperlink)
                local price = (meta and meta.sellPrice) or 0
                if price > 0 then
                    NS.UseSlotItem(bag, slot)
                    soldCount = soldCount + 1
                    totalCopper = totalCopper + (price * (info.stackCount or 1))
                end
            end
        end
    end

    if soldCount > 0 then
        local moneyText = GetCoinTextureString and GetCoinTextureString(totalCopper) or (tostring(totalCopper) .. " 铜")
        NS.Print("已出售 " .. soldCount .. " 格灰色垃圾，共获得 " .. moneyText .. "。")
    else
        NS.Print("背包中没有可出售的灰色垃圾。")
    end
    return soldCount
end
