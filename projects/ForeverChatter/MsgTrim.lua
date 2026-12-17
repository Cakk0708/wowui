local _, NS = ...

-- Clean-room spam text compactor for ForeverChatter:
-- 1) Protects WoW hyperlinks via opaque placeholders.
-- 2) Collapses repeated punctuation/whitespace runs and excessive consecutive characters.
-- 3) Folds immediately repeated contiguous phrase blocks (length >= 4 UTF-8 codepoints).

local UTF8_CHAR_PATTERN = "[%z\1-\127\194-\244][\128-\191]*"
local TOKEN_OPEN = "\1"
local TOKEN_CLOSE = "\2"

local function ExtractHyperlinks(text)
    local links = {}
    local function stash(full)
        local idx = #links + 1
        links[idx] = full
        return TOKEN_OPEN .. "L" .. idx .. TOKEN_CLOSE
    end

    local masked = text:gsub("|c%x%x%x%x%x%x%x%x|H[^|]+|h.-|h|r", stash)
    masked = masked:gsub("|H[^|]+|h.-|h", stash)
    return masked, links
end

local function RestoreHyperlinks(text, links)
    if #links == 0 then
        return text
    end
    return (text:gsub(TOKEN_OPEN .. "L(%d+)" .. TOKEN_CLOSE, function(idxStr)
        return links[tonumber(idxStr)] or ""
    end))
end

local function TokenizeUtf8WithPlaceholders(text)
    local units = {}
    local i = 1
    local len = #text
    while i <= len do
        if text:sub(i, i) == TOKEN_OPEN then
            local closeIdx = text:find(TOKEN_CLOSE, i + 1, true)
            if closeIdx then
                table.insert(units, text:sub(i, closeIdx))
                i = closeIdx + 1
            else
                table.insert(units, text:sub(i, i))
                i = i + 1
            end
        else
            local s, e = text:find(UTF8_CHAR_PATTERN, i)
            if s == i and e then
                table.insert(units, text:sub(s, e))
                i = e + 1
            else
                table.insert(units, text:sub(i, i))
                i = i + 1
            end
        end
    end
    return units
end

local function IsPunctOrSpace(unit)
    if #unit == 1 then
        return unit:match("^[%p%s]$") ~= nil
    end
    -- Common full-width CJK punctuation
    return unit == "！" or unit == "？" or unit == "。" or unit == "，" or unit == "、" or unit == "～" or unit == "…"
end

local function CollapseConsecutiveUnits(units)
    local out = {}
    local prev = nil
    local run = 0

    for _, u in ipairs(units) do
        if u:sub(1, 1) == TOKEN_OPEN then
            prev = u
            run = 1
            table.insert(out, u)
        elseif u == prev then
            run = run + 1
            local maxAllowed = IsPunctOrSpace(u) and 1 or 2
            if run <= maxAllowed then
                table.insert(out, u)
            end
        else
            prev = u
            run = 1
            table.insert(out, u)
        end
    end

    return out
end

local function FoldContiguousRepeats(units)
    local n = #units
    if n < 8 then
        return units
    end

    local out = {}
    local i = 1
    while i <= n do
        local bestPeriod = nil
        local maxPeriod = math.floor((n - i + 1) / 2)
        if maxPeriod > 24 then
            maxPeriod = 24
        end

        for period = 4, maxPeriod do
            local matches = true
            for k = 0, period - 1 do
                if units[i + k] ~= units[i + period + k] then
                    matches = false
                    break
                end
            end
            if matches then
                bestPeriod = period
                break
            end
        end

        if bestPeriod then
            -- Emit the phrase once and skip all immediate contiguous repetitions
            for k = 0, bestPeriod - 1 do
                table.insert(out, units[i + k])
            end
            i = i + bestPeriod
            while (i + bestPeriod - 1) <= n do
                local stillSame = true
                for k = 0, bestPeriod - 1 do
                    if units[i + k] ~= out[#out - bestPeriod + 1 + k] then
                        stillSame = false
                        break
                    end
                end
                if not stillSame then
                    break
                end
                i = i + bestPeriod
            end
        else
            table.insert(out, units[i])
            i = i + 1
        end
    end

    return out
end

function NS.TrimMessage(msg)
    local safe = NS.SafeText(msg)
    if not safe or safe == "" then
        return 0, msg
    end

    local masked, links = ExtractHyperlinks(safe)
    local units = TokenizeUtf8WithPlaceholders(masked)
    local originalCount = #units

    local compacted = CollapseConsecutiveUnits(units)
    compacted = FoldContiguousRepeats(compacted)
    compacted = CollapseConsecutiveUnits(compacted)

    local removed = originalCount - #compacted
    if removed <= 0 then
        return 0, safe
    end

    local restored = RestoreHyperlinks(table.concat(compacted), links)
    if restored == safe then
        return 0, safe
    end
    return removed, restored
end
