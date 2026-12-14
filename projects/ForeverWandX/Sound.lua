local _, NS = ...

-- wowdev/wow-listfile: sound/spells/shootwandlaunch{school}.ogg
local launchFiles = {
    568090, 568228, 568765, 568935, -- ice, lightning, fire, shadow
    568950, 569151, 569185, 569719, -- poison, nature, arcane, holy
}
local muted = {}
local failed = false

function NS.CanMute()
    return type(MuteSoundFile) == "function" and type(UnmuteSoundFile) == "function"
end

function NS.ApplySoundSettings(logout)
    local silence = not logout and NS.db.enabled and not NS.db.shootSound
    if not NS.CanMute() then return end
    failed = false
    for _, id in ipairs(launchFiles) do
        if silence ~= (muted[id] == true) then
            local ok, result = pcall(silence and MuteSoundFile or UnmuteSoundFile, id)
            if ok and result ~= false then
                muted[id] = silence or nil
            else
                failed = true
            end
        end
    end
    if failed and not logout then NS.Print(NS.SoundStatus()) end
end

function NS.SoundStatus()
    if not NS.CanMute() then return "当前客户端不支持单独关闭射击音效" end
    if failed then return "部分射击音效未能切换，请重新尝试" end
    if not NS.db.enabled then return "助手已关闭，暂停管理射击音效" end
    return NS.db.shootSound and "魔杖射击音效已开启" or "魔杖发射声已静音"
end

function NS.PlayCue(starting)
    if not NS.isActive or not NS.db.enabled or not SOUNDKIT then return end
    local key = starting and "startCue" or "stopCue"
    local sound = starting and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
    if NS.db[key] and sound then PlaySound(sound) end
end
