local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)

local CreateFrame = _G.CreateFrame
local Minimap = _G.Minimap
local GetCursorPosition = _G.GetCursorPosition
local IsShiftKeyDown = _G.IsShiftKeyDown
local GameTooltip = _G.GameTooltip
local C_Timer = _G.C_Timer

local minimapBtn = nil

local function updateMinimapButtonPosition()
	if not minimapBtn or not Minimap then
		return
	end
	local angleDeg = (Chatter.db and Chatter.db.profile and Chatter.db.profile.minimapAngle) or 200
	local angleRad = math.rad(angleDeg)
	local minimapWidth = (Minimap.GetWidth and Minimap:GetWidth()) or 140
	local radius = (minimapWidth / 2) + 8
	local x = math.cos(angleRad) * radius
	local y = math.sin(angleRad) * radius
	minimapBtn:ClearAllPoints()
	minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function Chatter:UpdateMinimapButtonVisibility()
	if not minimapBtn then
		return
	end
	local show = (not self.db) or (not self.db.profile) or (self.db.profile.showMinimapButton ~= false)
	minimapBtn:SetShown(show)
	if show then
		updateMinimapButtonPosition()
	end
end

function Chatter:InitMinimapButton()
	if minimapBtn or not Minimap or not CreateFrame then
		self:UpdateMinimapButtonVisibility()
		return minimapBtn
	end

	local btn = CreateFrame("Button", "ChatterMinimapButton", Minimap)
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
	icon:SetTexture("Interface\\Icons\\INV_Letter_15")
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
			if not cx or not cy then return end
			local mx, my = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale() or 1
			mx = mx / scale
			my = my / scale
			local angle = math.deg(math.atan2(my - cy, mx - cx))
			if Chatter.db and Chatter.db.profile then
				Chatter.db.profile.minimapAngle = angle
			end
			updateMinimapButtonPosition()
		end)
	end)

	btn:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		if C_Timer and C_Timer.After then
			C_Timer.After(0.05, function()
				isDragging = false
			end)
		else
			isDragging = false
		end
	end)

	btn:SetScript("OnClick", function(_, button)
		if isDragging then
			return
		end
		if button == "LeftButton" then
			if Chatter.ToggleConfigWindow then
				Chatter:ToggleConfigWindow()
			else
				Chatter:OpenConfig()
			end
		elseif button == "RightButton" then
			if IsShiftKeyDown and IsShiftKeyDown() then
				Chatter:PrintDockStatus()
				local gv = Chatter:GetModule("Gamepad Voice Input", true)
				if gv and gv.PrintVoiceStatus then gv:PrintVoiceStatus() end
			else
				local gv = Chatter:GetModule("Gamepad Voice Input", true)
				if gv and gv:IsEnabled() and gv.ToggleVoiceBar then
					gv:ToggleVoiceBar()
				else
					local copyMod = Chatter:GetModule("Chat Copy", true)
					if copyMod and copyMod:IsEnabled() and copyMod.Copy then
						copyMod:Copy(_G.SELECTED_CHAT_FRAME or _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1)
					elseif Chatter.ToggleConfigWindow then
						Chatter:ToggleConfigWindow()
					end
				end
			end
		end
	end)

	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		local ver = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addon, "Version")) or ""
		GameTooltip:AddLine("|cff44ddffChatter|r " .. (ver ~= "" and ("|cff8899aa" .. ver .. "|r") or ""))
		GameTooltip:AddLine("左键：打开 / 关闭 Chatter 独立配置窗口", 1, 1, 1)
		GameTooltip:AddLine("右键：打开 / 关闭手柄语音输入栏", 0.85, 0.85, 0.85)
		GameTooltip:AddLine("Shift + 右键：输出污染与模式自检", 0.85, 0.85, 0.85)
		GameTooltip:AddLine("左键拖动：沿小地图边缘移动按钮", 0.7, 0.85, 1)
		GameTooltip:Show()
	end)

	btn:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	minimapBtn = btn
	self:UpdateMinimapButtonVisibility()
	return btn
end
