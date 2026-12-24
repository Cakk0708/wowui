local _, NS = ...
local panel = CreateFrame("Frame", nil, UIParent)
panel:SetFrameStrata("HIGH")
panel:EnableMouse(false)
panel:Hide()

local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
local font = label:GetFont()
label:SetFont(font or STANDARD_TEXT_FONT, 15, "OUTLINE")
label:SetTextColor(1, 0.85, 0.16)
label:SetJustifyH("CENTER")
label:SetSpacing(3)
label:SetPoint("CENTER")

local anchor, offset, content
function NS.Hide()
    if not anchor then return end
    panel:Hide()
    panel:ClearAllPoints()
    anchor = nil
end

function NS.Show(plate, y, text)
    if text ~= content then
        label:SetText(text)
        panel:SetSize(label:GetStringWidth() + 2, label:GetStringHeight() + 2)
        content = text
    end
    if anchor ~= plate or offset ~= y then
        panel:ClearAllPoints()
        panel:SetPoint("BOTTOM", plate, "TOP", 0, y)
        anchor, offset = plate, y
    end
    panel:Show()
end
