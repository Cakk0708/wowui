local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):NewAddon(addon, "AceConsole-3.0", "AceHook-3.0", "AceTimer-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent


local issecretvalue = _G.issecretvalue

function Chatter.IsForever()
  local toc = _G.GetBuildInfo and select(4, _G.GetBuildInfo())
  return type(toc) == "number" and toc >= 16000 and toc < 20000
end

function Chatter.IsClassic()
  return WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
end

function Chatter.IsBCC()
  return WOW_PROJECT_ID == WOW_PROJECT_BURNING_CRUSADE_CLASSIC
end

function Chatter.IsRetail()
  return WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or Chatter.IsForever()
end

-- The combat log may load after chat modules. Forever reserves window 2
-- even before COMBATLOG becomes available. Never wrap its message handler.
function Chatter.IsCombatLog(frame)
	return frame and (frame == _G.COMBATLOG or (frame == _G.ChatFrame2 and Chatter.IsForever()))
end

function Chatter.HookChatMessage(module, frame)
	if not Chatter.allowMessageHooks then return end
	if frame and not Chatter.IsCombatLog(frame) and not module:IsHooked(frame, "AddMessage") then
		module:RawHook(frame, "AddMessage", true)
	end
end

function Chatter.HookChatWindows(module)
	for i = 1, NUM_CHAT_WINDOWS do
		Chatter.HookChatMessage(module, _G["ChatFrame" .. i])
	end
	for _, name in ipairs(module.TempChatFrames) do
		Chatter.HookChatMessage(module, _G[name])
	end
end

function Chatter.IsSecretValue(val)
  if type(issecretvalue) == "function" then
    local ok, res = pcall(issecretvalue, val)
    if ok and res then
      return true
    end
  end
  return false
end

function Chatter.SendChatMessage(msg, chatType, language, target)
  if C_ChatInfo and C_ChatInfo.SendChatMessage then
    return C_ChatInfo.SendChatMessage(msg, chatType, language, target)
  elseif _G.SendChatMessage then
    return _G.SendChatMessage(msg, chatType, language, target)
  end
end

function Chatter.AddMessageEventFilter(event, fn)
  if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
    return ChatFrameUtil.AddMessageEventFilter(event, fn)
  elseif _G.ChatFrame_AddMessageEventFilter then
    return _G.ChatFrame_AddMessageEventFilter(event, fn)
  end
end

function Chatter.RemoveMessageEventFilter(event, fn)
  if ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter then
    return ChatFrameUtil.RemoveMessageEventFilter(event, fn)
  elseif _G.ChatFrame_RemoveMessageEventFilter then
    return _G.ChatFrame_RemoveMessageEventFilter(event, fn)
  end
end

local options = {
	type = "group",
	args = {
		defaultArgs = {
			type = "group",
			name = L["Chatter"],
			args = {
				aceConfig = {
					type = "execute",
					name = L["Standalone Config"],
					desc = L["Open a standalone config window. You might consider installing |cffffff00BetterBlizzOptions|r to make the Blizzard UI options panel resizable."],
					func = function()
						AceConfigDialog:SetDefaultSize("Chatter", 500, 550)
						AceConfigDialog:Open("Chatter")
					end
				}
			}
		},
		config = {
			type = "execute",
			guiHidden = true,
			name = L["Configure"],
			desc = L["Configure"],
			func = Chatter.OpenConfig
		},
		modules = {
			type = "group",
			name = L["Modules"],
			desc = L["Modules"],
			args = {}
		}
	}
}

local defaults = {
	profile = {
		showMinimapButton = true,
		minimapAngle = 200,
		modules = {
			["Disable Fading"] = false,
			["Chat Autolog"] = false,
			["Automatic Whisper Windows"] = false,
			["Server Positioning"] = false,
		}
	}
}
--[[
	Creating a prototype for a Decorate/UnDecorate function
	Adding these in so after everything is loaded we can post decorate/undecorate the popup frames
--]]
local proto = {
	Decorate = function(self,chatframe) end,
	Popout = function(self,chatframe,srcChatFrame) end,
	TempChatFrames = {},
	AddTempChat = function(self, name)
		if not rawget(self, "TempChatFrames") then self.TempChatFrames = {} end
		table.insert(self.TempChatFrames, name)
	end,
	AlwaysDecorate = function(self,chatframe) end,
}

Chatter:SetDefaultModulePrototype(proto)
Chatter:SetDefaultModuleState(false)

-- Choose once, before module initialization. Enabling native controls midway
-- through a session cannot undo scripts or fields already installed.
local nativeControls = {
	["ChatTabs"] = true,
	["Disable Buttons"] = true,
	["All Edge resizing"] = true,
	["Edit Box Polish"] = true,
	["Message Splitting"] = true,
	["Sticky Channels"] = true,
	["Server Positioning"] = true,
}

-- Modules that rely on RawHook(ChatFrame, "AddMessage", true). Wrapping
-- ChatFrame.AddMessage taints display/alert state and can break Forever's
-- native GamePad chat focus and LB/RB tab switching.
local messageHookModules = {
	["Channel Names"] = true,
	["Timestamps"] = true,
	["Alt Linking"] = true,
}

local function getInputStyle()
	if GetCVar then
		local ok, val = pcall(GetCVar, "InputDeviceInterfaceStyle")
		if ok then return tonumber(val) or 0 end
	end
	return 0
end

local function gamepadEnabled()
	if C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled() then
		return true
	end
	if GetCVarBool and GetCVarBool("GamePadEnable") then
		return true
	end
	if getInputStyle() ~= 0 then
		return true
	end
	return false
end

function Chatter:UsesNativeControl(name)
	return self.nativeChat and nativeControls[name]
end

function Chatter:IsMessageHookModuleSkipped(name)
	return (not self.allowMessageHooks) and messageHookModules[name]
end
local ACD3 = LibStub("AceConfigDialog-3.0")

function Chatter:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("ChatterDB", defaults, "Default")
	local mode = self.db.profile.nativeGamepadChat
	self.nativeChat = self.IsForever() and (mode == "on" or (mode ~= "off" and gamepadEnabled()))
	local fmtMode = self.db.profile.nativeMessageHooks
	self.allowMessageHooks = (fmtMode == "on") or (fmtMode ~= "off" and not self.nativeChat)

	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("Chatter", options)
	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("ChatterModules", options.args.modules)

	for k, v in self:IterateModules() do
		options.args.modules.args[k:gsub(" ", "_")] = {
			type = "group",
			name = (v.modName or k),
			hidden = self:UsesNativeControl(k) or self:IsMessageHookModuleSkipped(k) or false,
			args = nil
		}
		local t
		if v.GetOptions then
			t = v:GetOptions()
			t.settingsHeader = {
				type = "header",
				name = L["Settings"],
				order = 12
			}
		end
		t = t or {}
		t.toggle = {
			type = "toggle",
			name = v.toggleLabel or (L["Enable "] .. (v.modName or k)),
			width = "double",
			desc = v.Info and v:Info() or (L["Enable "] .. (v.modName or k)),
			order = 11,
			get = function()
				return Chatter.db.profile.modules[k] ~= false or false
			end,
			set = function(info, v)
				Chatter.db.profile.modules[k] = v
				if v then
					Chatter:EnableModule(k)
					-- L["Module"]
					Chatter:Print(L["Enabled"], k, L["Module"])
				else
					Chatter:DisableModule(k)
					Chatter:Print(L["Disabled"], k, L["Module"])
				end
			end
		}
		t.header = {
			type = "header",
			name = v.modName or k,
			order = 9
		}
		if v.Info then
			t.description = {
				type = "description",
				name = v:Info() .. "\n\n",
				order = 10
			}
		end
		options.args.modules.args[k:gsub(" ", "_")].args = t
	end

	self:RegisterChatCommand("chatter", "OpenConfig")

	self.db.RegisterCallback(self, "OnProfileChanged", "SetUpdateConfig")
	self.db.RegisterCallback(self, "OnProfileCopied", "SetUpdateConfig")
	self.db.RegisterCallback(self, "OnProfileReset", "SetUpdateConfig")

	self:AddMenuHook(self, {
		text = L["Chatter Settings"],
		func = function() Chatter:OpenConfig() end,
		notCheckable = 1
	})
	if _G.Menu and _G.Menu.ModifyMenu then
		self:InitModernTabMenu()
	elseif not Chatter.IsForever() and _G.FCF_Tab_OnClick then
		self:RawHook("FCF_Tab_OnClick", true)
	end
	if _G.FCF_OpenTemporaryWindow then
		self:SecureHook("FCF_OpenTemporaryWindow")
	end
end

do
	local info = {}
	local menuHooks = {}
	local modernMenuHooked = false

	function Chatter:AddMenuHook(module, hook)
		menuHooks[module] = hook
	end

	function Chatter:RemoveMenuHook(module)
		menuHooks[module] = nil
	end

	function Chatter:InitModernTabMenu()
		if modernMenuHooked then return end
		modernMenuHooked = true
		pcall(_G.Menu.ModifyMenu, "MENU_CHAT_TAB", function(owner, rootDescription, contextData)
			for module, v in pairs(menuHooks) do
				local menu
				if type(v) == "table" then
					menu = v
				elseif type(module[v]) == "function" then
					menu = module[v](module, owner)
				end
				if menu and menu.text then
					rootDescription:CreateButton(menu.text, function()
						if menu.func then
							menu.func(owner)
						end
					end)
				end
			end
		end)
	end

	function Chatter:FCF_Tab_OnClick(...)
		self.hooks.FCF_Tab_OnClick(...)
		if not _G.UIDropDownMenu_AddButton then return end
		for module, v in pairs(menuHooks) do
			local menu
			if type(v) == "table" then
				menu = v
			else
				menu = module[v](module, ...)
			end
			if menu then
				_G.UIDropDownMenu_AddButton(menu)
			end
		end
	end
end

-- A post-hook cannot see the return value. Find newly created windows in
-- Blizzard's frame list without replacing the function that selects the dock.
local decorated = {}
function Chatter:FCF_OpenTemporaryWindow(_, _, sourceChatFrame)
	for _, name in ipairs(CHAT_FRAMES or {}) do
		local frame = _G[name]
		if frame and frame.isTemporary and not decorated[frame] then
			decorated[frame] = true
			for _, module in self:IterateModules() do
				module:AddTempChat(name)
				if module:IsEnabled() then
					module:Decorate(frame)
					module:Popout(frame, sourceChatFrame or DEFAULT_CHAT_FRAME)
				end
				module:AlwaysDecorate(frame)
			end
		end
	end
end

function Chatter:PrintDockStatus()
	local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addon, "Version")
	local padApi = (C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()) and "1" or "0"
	local padCvar = (GetCVarBool and GetCVarBool("GamePadEnable")) and "1" or "0"
	local style = tostring(getInputStyle())
	self:Print("Chatter", version or "?", "原生聊天控件", self.nativeChat and "开启" or "关闭",
		"| 消息改写钩子", self.allowMessageHooks and "开启" or "关闭",
		"| GamePad=" .. padApi .. "/" .. padCvar .. " Style=" .. style)
	if not issecurevariable then return end
	local function check(object, label, keys)
		if not object then return end
		local found = {}
		for _, key in ipairs(keys) do
			local ok, secure, owner = pcall(issecurevariable, object, key)
			if ok and not secure then
				found[#found + 1] = key .. "=" .. tostring(owner or "?")
			end
		end
		if #found > 0 then self:Print(label, table.concat(found, ", ")) end
	end
	check(_G, "_G", {"FCFDock_SelectWindow", "FCFDock_UpdateTabs", "FCF_OpenTemporaryWindow",
		"FCF_Tab_OnClick", "SELECTED_CHAT_FRAME", "GENERAL_CHAT_DOCK", "CHAT_FRAME_FADE_OUT_TIME",
		"ChatFrame_MessageEventHandler", "ChatFrame_OnHyperlinkShow", "ChatEdit_CustomTabPressed"})
	if _G.ChatTypeInfo and _G.ChatTypeInfo.SAY then
		check(_G.ChatTypeInfo.SAY, "ChatTypeInfo.SAY", {"sticky"})
	end
	if _G.ItemRefTooltip then
		check(_G.ItemRefTooltip, "ItemRefTooltip", {"SetHyperlink"})
	end
	local dock = GENERAL_CHAT_DOCK
	check(dock, "Dock", {"SELECTED_CHAT_FRAME", "DOCKED_CHAT_FRAMES", "SetGamepadFocus"})
	for _, frame in ipairs(dock and dock.DOCKED_CHAT_FRAMES or {}) do
		local name = frame:GetName()
		if name then
			check(frame, name, {"SetGamepadFocus", "isDocked", "dock", "background", "downButton",
				"editBox", "ScrollToBottom", "AddMessage", "displayDirty", "isAlerting"})
			check(_G[name.."Tab"], name.."Tab", {"mouseOverAlpha", "noMouseAlpha", "selected", "alerting"})
			local eb = _G[name.."EditBox"]
			if eb then
				check(eb, name.."EditBox", {"hookedByAceTab3", "at3curMatch", "lDrag", "rDrag", "frame"})
			end
		end
	end
end

function Chatter:OpenConfig(input)
    local cmd = type(input) == "string" and input:match("^%s*(.-)%s*$") or ""
    if cmd == "status" then
        self:PrintDockStatus()
        local gv = self:GetModule("Gamepad Voice Input", true)
        if gv and gv.PrintVoiceStatus then gv:PrintVoiceStatus() end
        return
    end
    if cmd == "minimap" then
        self.db.profile.showMinimapButton = (self.db.profile.showMinimapButton == false)
        if self.UpdateMinimapButtonVisibility then
            self:UpdateMinimapButtonVisibility()
        end
        if self.RefreshConfigWindow then
            self:RefreshConfigWindow()
        end
        self:Print("小地图按钮已", self.db.profile.showMinimapButton and "显示" or "隐藏")
        return
    end
    if cmd == "help" then
        self:Print("命令: /chatter (打开独立配置窗口) | /chatter minimap (显示/隐藏小地图按钮) | /chatter status (污染自检) | /chatter native <auto|on|off> | /chatter format <auto|on|off> | /cv (手柄语音输入)")
        return
    end
    local voiceArg = cmd:match("^voice%s*(.-)$")
    if voiceArg ~= nil then
        local gv = self:GetModule("Gamepad Voice Input", true)
        if gv and gv.HandleSlashCommand then
            return gv:HandleSlashCommand(voiceArg)
        end
    end
    local mode = cmd:match("^native%s+(%a+)$")
    if mode == "on" or mode == "off" or mode == "auto" then
        self.db.profile.nativeGamepadChat = mode
        if self.RefreshConfigWindow then self:RefreshConfigWindow() end
        self:Print("原生聊天控件", mode, "，请 /reload 生效。")
        return
    end
    local fmtMode = cmd:match("^format%s+(%a+)$")
    if fmtMode == "on" or fmtMode == "off" or fmtMode == "auto" then
        self.db.profile.nativeMessageHooks = fmtMode
        if self.RefreshConfigWindow then self:RefreshConfigWindow() end
        self:Print("消息改写钩子", fmtMode, "，请 /reload 生效。")
        return
    end
    if self.ToggleConfigWindow then
        self:ToggleConfigWindow()
    else
        options.args.defaultArgs.guiHidden = true
        AceConfigDialog:SetDefaultSize("Chatter", 500, 550)
        AceConfigDialog:Open("Chatter")
    end
end

do
	local timer, t = nil, 0
	local function update(frame, arg1)
		t = t + arg1
		if t > 0.5 then
			timer:SetScript("OnUpdate", nil)
			Chatter:UpdateConfig()
		end
	end
	function Chatter:SetUpdateConfig()
		t = 0
		timer = timer or CreateFrame("Frame", nil, UIParent)
		timer:SetScript("OnUpdate", update)
	end
end

function Chatter:UpdateConfig()
	for k, v in self:IterateModules() do
		if v:IsEnabled() then
			v:Disable()
			v:Enable()
		end
	end
end

function Chatter:OnEnable()
	if not self.db.profile.welcomeMessaged then
		self:Print(L["Welcome to Chatter! Type /chatter to configure."])
		self.db.profile.welcomeMessaged = true
	end

	for k, v in self:IterateModules() do
		if not self:UsesNativeControl(k)
			and not self:IsMessageHookModuleSkipped(k)
			and self.db.profile.modules[k] ~= false then
			v:Enable()
		end
	end

	if not options.args.Profiles then
        options.args.Profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
	end

	if self.RegisterBlizzardOptionsShortcut then
		self:RegisterBlizzardOptionsShortcut()
	end
	if self.InitMinimapButton then
		self:InitMinimapButton()
	end
end

function Chatter:OnDisable()
end
