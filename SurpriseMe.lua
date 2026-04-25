local ADDON_NAME = ...

local eventFrame = CreateFrame("Frame")
local scheduler = CreateFrame("Frame")

local defaults = {
    enabled = true,
    strings = {},
    autoResponseEnabled = false,
    autoResponseText = "Invite sent!",
    caseInsensitive = false,
    guildOnly = false,
    minimapAngle = 220,
}

local pendingInvites = {}
local guildMemberLookup = {}
local lastGuildRosterRequest = 0

local configFrame
local stringInputBox
local responseInputBox
local enabledCheck
local responseCheck
local caseCheck
local guildCheck
local selectedTriggerIndex
local listScrollFrame
local listButtons = {}
local minimapButton

local LIST_ROW_HEIGHT = 18
local LIST_VISIBLE_ROWS = 9

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Surprise Me|r: " .. tostring(msg))
end

local function Trim(s)
    if not s then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function NormalizeName(name)
    if not name then
        return ""
    end
    local clean = tostring(name):match("^[^-]+") or tostring(name)
    return Trim(clean)
end

local function NormalizeForMatch(value)
    value = value or ""
    if SurpriseMeDB.caseInsensitive then
        return string.lower(value)
    end
    return value
end

local function EnsureDB()
    SurpriseMeDB = SurpriseMeDB or {}

    if type(SurpriseMeDB.enabled) ~= "boolean" then
        SurpriseMeDB.enabled = defaults.enabled
    end
    if type(SurpriseMeDB.autoResponseEnabled) ~= "boolean" then
        SurpriseMeDB.autoResponseEnabled = defaults.autoResponseEnabled
    end
    if type(SurpriseMeDB.autoResponseText) ~= "string" then
        SurpriseMeDB.autoResponseText = defaults.autoResponseText
    end
    if type(SurpriseMeDB.caseInsensitive) ~= "boolean" then
        SurpriseMeDB.caseInsensitive = defaults.caseInsensitive
    end
    if type(SurpriseMeDB.guildOnly) ~= "boolean" then
        SurpriseMeDB.guildOnly = defaults.guildOnly
    end
    if type(SurpriseMeDB.minimapAngle) ~= "number" then
        SurpriseMeDB.minimapAngle = defaults.minimapAngle
    end

    if type(SurpriseMeDB.strings) ~= "table" then
        SurpriseMeDB.strings = {}
    end

    local cleaned = {}
    for _, value in ipairs(SurpriseMeDB.strings) do
        if type(value) == "string" and Trim(value) ~= "" then
            table.insert(cleaned, value)
        end
    end
    SurpriseMeDB.strings = cleaned
end

local function RequestGuildRosterIfNeeded(force)
    if not IsInGuild() then
        return
    end

    local now = GetTime()
    if force or (now - lastGuildRosterRequest > 15) then
        lastGuildRosterRequest = now
        GuildRoster()
    end
end

local function RebuildGuildLookup()
    guildMemberLookup = {}

    if not IsInGuild() then
        return
    end

    local count = GetNumGuildMembers(true) or 0
    for i = 1, count do
        local fullName = GetGuildRosterInfo(i)
        if fullName then
            local shortName = NormalizeName(fullName)
            if shortName ~= "" then
                guildMemberLookup[string.lower(shortName)] = true
            end
        end
    end
end

local function IsSenderAllowedByGuild(sender)
    if not SurpriseMeDB.guildOnly then
        return true
    end
    if not IsInGuild() then
        return false
    end

    local key = string.lower(NormalizeName(sender))
    if key == "" then
        return false
    end

    if guildMemberLookup[key] then
        return true
    end

    RequestGuildRosterIfNeeded(false)
    return guildMemberLookup[key] or false
end

local function IsTriggerMatch(message)
    if type(message) ~= "string" then
        return false
    end

    local incoming = NormalizeForMatch(message)
    for _, trigger in ipairs(SurpriseMeDB.strings) do
        if incoming == NormalizeForMatch(trigger) then
            return true
        end
    end

    return false
end

local function IsPartyFullNonRaid()
    return GetNumRaidMembers() == 0 and GetNumPartyMembers() >= 4
end

local function QueueInvite(name)
    if name and name ~= "" then
        table.insert(pendingInvites, { name = name, delay = 0.25 })
    end
end

scheduler:SetScript("OnUpdate", function(_, elapsed)
    if #pendingInvites == 0 then
        return
    end

    for i = #pendingInvites, 1, -1 do
        local job = pendingInvites[i]
        job.delay = job.delay - elapsed
        if job.delay <= 0 then
            InviteUnit(job.name)
            table.remove(pendingInvites, i)
        end
    end
end)

local function TryAutoResponse(target)
    if not SurpriseMeDB.autoResponseEnabled then
        return
    end

    local text = Trim(SurpriseMeDB.autoResponseText)
    if text == "" then
        return
    end

    SendChatMessage(text, "WHISPER", nil, target)
end

local function ProcessWhisper(message, sender)
    if not SurpriseMeDB.enabled then
        return
    end
    if not IsTriggerMatch(message) then
        return
    end
    if not IsSenderAllowedByGuild(sender) then
        return
    end

    local name = NormalizeName(sender)
    if name == "" then
        return
    end

    if IsPartyFullNonRaid() then
        ConvertToRaid()
        QueueInvite(name)
    else
        InviteUnit(name)
    end

    TryAutoResponse(name)
end

local function RefreshTriggerList()
    if not listScrollFrame then
        return
    end

    local total = #SurpriseMeDB.strings
    FauxScrollFrame_Update(listScrollFrame, total, LIST_VISIBLE_ROWS, LIST_ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(listScrollFrame)

    for row = 1, LIST_VISIBLE_ROWS do
        local index = offset + row
        local button = listButtons[row]
        if index <= total then
            button.index = index
            button.text:SetText(index .. ". \"" .. SurpriseMeDB.strings[index] .. "\"")
            if selectedTriggerIndex == index then
                button.bg:SetVertexColor(1, 0.85, 0.25, 0.25)
            else
                button.bg:SetVertexColor(1, 1, 1, 0.04)
            end
            button:Show()
        else
            button.index = nil
            button:Hide()
        end
    end
end

local function RefreshConfigUI()
    if not configFrame then
        return
    end

    enabledCheck:SetChecked(SurpriseMeDB.enabled)
    responseCheck:SetChecked(SurpriseMeDB.autoResponseEnabled)
    caseCheck:SetChecked(SurpriseMeDB.caseInsensitive)
    guildCheck:SetChecked(SurpriseMeDB.guildOnly)
    responseInputBox:SetText(SurpriseMeDB.autoResponseText or "")

    if selectedTriggerIndex and not SurpriseMeDB.strings[selectedTriggerIndex] then
        selectedTriggerIndex = nil
    end

    RefreshTriggerList()
end

local function AddTriggerString(raw)
    local value = Trim(raw)
    if value == "" then
        Print("Cannot add an empty trigger string.")
        return false
    end

    local compare = NormalizeForMatch(value)
    for _, existing in ipairs(SurpriseMeDB.strings) do
        if NormalizeForMatch(existing) == compare then
            Print("That trigger string already exists for current match mode.")
            return false
        end
    end

    table.insert(SurpriseMeDB.strings, value)
    selectedTriggerIndex = #SurpriseMeDB.strings
    Print("Added trigger string: \"" .. value .. "\"")
    return true
end

local function RemoveTriggerByIndex(index)
    if not index or not SurpriseMeDB.strings[index] then
        Print("No trigger string selected.")
        return false
    end

    local removed = SurpriseMeDB.strings[index]
    table.remove(SurpriseMeDB.strings, index)
    if selectedTriggerIndex and selectedTriggerIndex > #SurpriseMeDB.strings then
        selectedTriggerIndex = #SurpriseMeDB.strings
    end

    Print("Removed trigger string: \"" .. removed .. "\"")
    return true
end

local function RemoveTriggerString(raw)
    local value = Trim(raw)
    if value == "" then
        return false
    end

    local compare = NormalizeForMatch(value)
    for i, existing in ipairs(SurpriseMeDB.strings) do
        if NormalizeForMatch(existing) == compare then
            table.remove(SurpriseMeDB.strings, i)
            selectedTriggerIndex = nil
            Print("Removed trigger string: \"" .. existing .. "\"")
            return true
        end
    end

    return false
end

local function CreateLabeledEditBox(parent, label, width)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetText(label)

    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetAutoFocus(false)
    box:SetWidth(width)
    box:SetHeight(20)
    box:SetFontObject(ChatFontNormal)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetJustifyH("LEFT")
    box:SetMultiLine(false)

    return title, box
end

local function UpdateMinimapButtonPosition()
    if not minimapButton then
        return
    end

    local angle = SurpriseMeDB.minimapAngle or 220
    local radius = 80
    local x = math.cos(math.rad(angle)) * radius
    local y = math.sin(math.rad(angle)) * radius
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function CreateMinimapButton()
    if minimapButton then
        return
    end

    minimapButton = CreateFrame("Button", "SurpriseMeMinimapButton", Minimap)
    minimapButton:SetWidth(31)
    minimapButton:SetHeight(31)
    minimapButton:SetFrameStrata("HIGH")
    minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    minimapButton:SetToplevel(true)
    minimapButton:SetClampedToScreen(true)
    minimapButton:SetMovable(true)
    minimapButton:EnableMouse(true)
    minimapButton:RegisterForClicks("AnyUp")
    minimapButton:RegisterForDrag("LeftButton")

    minimapButton.bg = minimapButton:CreateTexture(nil, "BACKGROUND")
    minimapButton.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    minimapButton.bg:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    minimapButton.bg:SetWidth(20)
    minimapButton.bg:SetHeight(20)
    minimapButton.bg:SetPoint("TOPLEFT", 7, -5)

    minimapButton.ring = minimapButton:CreateTexture(nil, "OVERLAY")
    minimapButton.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    minimapButton.ring:SetWidth(53)
    minimapButton.ring:SetHeight(53)
    minimapButton.ring:SetPoint("TOPLEFT", 0, 0)

    minimapButton.highlight = minimapButton:CreateTexture(nil, "HIGHLIGHT")
    minimapButton.highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    minimapButton.highlight:SetBlendMode("ADD")
    minimapButton.highlight:SetAllPoints(minimapButton)

    minimapButton.icon = minimapButton:CreateTexture(nil, "ARTWORK")
    minimapButton.icon:SetTexture("Interface\\Icons\\INV_Misc_Dice_01")
    minimapButton.icon:SetWidth(20)
    minimapButton.icon:SetHeight(20)
    minimapButton.icon:SetPoint("TOPLEFT", 7, -5)
    minimapButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    minimapButton:SetScript("OnClick", function(_, button)
        if button == "LeftButton" then
            if configFrame and configFrame:IsShown() then
                configFrame:Hide()
            else
                if not configFrame then
                    return
                end
                RefreshConfigUI()
                configFrame:Show()
            end
        else
            SurpriseMeDB.enabled = not SurpriseMeDB.enabled
            Print("Auto invites " .. (SurpriseMeDB.enabled and "enabled" or "disabled") .. ".")
            RefreshConfigUI()
        end
    end)

    minimapButton:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function(buttonFrame)
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            cx = cx / UIParent:GetEffectiveScale()
            cy = cy / UIParent:GetEffectiveScale()
            SurpriseMeDB.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
            UpdateMinimapButtonPosition()
        end)
    end)

    minimapButton:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Surprise Me")
        GameTooltip:AddLine("Left-click: Open config", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click: Toggle auto invites", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Drag: Move button", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)

    minimapButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    UpdateMinimapButtonPosition()
end

local function CreateConfigFrame()
    if configFrame then
        return
    end

    configFrame = CreateFrame("Frame", "SurpriseMeConfigFrame", UIParent)
    configFrame:SetWidth(560)
    configFrame:SetHeight(520)
    configFrame:SetPoint("CENTER")
    configFrame:SetFrameStrata("DIALOG")
    configFrame:EnableMouse(true)
    configFrame:SetMovable(true)
    configFrame:RegisterForDrag("LeftButton")
    configFrame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    configFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    configFrame:Hide()

    configFrame.bg = configFrame:CreateTexture(nil, "BACKGROUND")
    configFrame.bg:SetAllPoints(configFrame)
    configFrame.bg:SetTexture(0, 0, 0, 0.82)

    configFrame.border = CreateFrame("Frame", nil, configFrame)
    configFrame.border:SetAllPoints(configFrame)
    configFrame.border:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })

    local title = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText("Surprise Me - Config")

    local credit = configFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    credit:SetPoint("TOPRIGHT", -18, -22)
    credit:SetText("By Cinos")

    enabledCheck = CreateFrame("CheckButton", "SurpriseMeEnabledCheck", configFrame, "UICheckButtonTemplate")
    enabledCheck:SetPoint("TOPLEFT", 20, -52)
    getglobal(enabledCheck:GetName() .. "Text"):SetText("Enable auto invites")
    enabledCheck:SetScript("OnClick", function(self)
        SurpriseMeDB.enabled = self:GetChecked() and true or false
    end)

    responseCheck = CreateFrame("CheckButton", "SurpriseMeResponseCheck", configFrame, "UICheckButtonTemplate")
    responseCheck:SetPoint("TOPLEFT", 20, -82)
    getglobal(responseCheck:GetName() .. "Text"):SetText("Enable auto response whisper")
    responseCheck:SetScript("OnClick", function(self)
        SurpriseMeDB.autoResponseEnabled = self:GetChecked() and true or false
    end)

    caseCheck = CreateFrame("CheckButton", "SurpriseMeCaseCheck", configFrame, "UICheckButtonTemplate")
    caseCheck:SetPoint("TOPLEFT", 280, -52)
    getglobal(caseCheck:GetName() .. "Text"):SetText("Case-insensitive matching")
    caseCheck:SetScript("OnClick", function(self)
        SurpriseMeDB.caseInsensitive = self:GetChecked() and true or false
    end)

    guildCheck = CreateFrame("CheckButton", "SurpriseMeGuildCheck", configFrame, "UICheckButtonTemplate")
    guildCheck:SetPoint("TOPLEFT", 280, -82)
    getglobal(guildCheck:GetName() .. "Text"):SetText("Guild members only")
    guildCheck:SetScript("OnClick", function(self)
        SurpriseMeDB.guildOnly = self:GetChecked() and true or false
        if SurpriseMeDB.guildOnly then
            RequestGuildRosterIfNeeded(true)
        end
    end)

    local responseLabel
    responseLabel, responseInputBox = CreateLabeledEditBox(configFrame, "Auto response text:", 370)
    responseLabel:SetPoint("TOPLEFT", 20, -118)
    responseInputBox:SetPoint("TOPLEFT", 20, -138)
    responseInputBox:SetMaxLetters(255)
    responseInputBox:SetScript("OnEnterPressed", function(self)
        SurpriseMeDB.autoResponseText = self:GetText() or ""
        self:ClearFocus()
        Print("Auto response message updated.")
        RefreshConfigUI()
    end)
    responseInputBox:SetScript("OnEditFocusLost", function(self)
        SurpriseMeDB.autoResponseText = self:GetText() or ""
    end)

    local stringsHeader = configFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    stringsHeader:SetPoint("TOPLEFT", 20, -178)
    stringsHeader:SetText("Invite Trigger Strings")

    local inputLabel
    inputLabel, stringInputBox = CreateLabeledEditBox(configFrame, "Type exact whisper trigger:", 240)
    inputLabel:SetPoint("TOPLEFT", 20, -206)
    stringInputBox:SetPoint("TOPLEFT", 20, -228)
    stringInputBox:SetMaxLetters(120)
    stringInputBox:SetScript("OnEnterPressed", function(self)
        if AddTriggerString(self:GetText() or "") then
            self:SetText("")
            RefreshConfigUI()
        end
        self:ClearFocus()
    end)

    local addButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    addButton:SetWidth(120)
    addButton:SetHeight(24)
    addButton:SetPoint("TOPLEFT", 274, -228)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", function()
        local ok = AddTriggerString(stringInputBox:GetText() or "")
        if ok then
            stringInputBox:SetText("")
            RefreshConfigUI()
        end
    end)

    local removeButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    removeButton:SetWidth(120)
    removeButton:SetHeight(24)
    removeButton:SetPoint("TOPLEFT", 402, -228)
    removeButton:SetText("Remove")
    removeButton:SetScript("OnClick", function()
        local removed = false

        if selectedTriggerIndex then
            removed = RemoveTriggerByIndex(selectedTriggerIndex)
        end
        if not removed then
            removed = RemoveTriggerString(stringInputBox:GetText() or "")
        end

        if removed then
            stringInputBox:SetText("")
            RefreshConfigUI()
        else
            Print("Select a string in the list, or type one to remove.")
        end
    end)

    local listFrame = CreateFrame("Frame", nil, configFrame)
    listFrame:SetWidth(520)
    listFrame:SetHeight(190)
    listFrame:SetPoint("TOPLEFT", 20, -264)

    listFrame.bg = listFrame:CreateTexture(nil, "BACKGROUND")
    listFrame.bg:SetAllPoints(listFrame)
    listFrame.bg:SetTexture(0.05, 0.05, 0.05, 0.72)

    listFrame.border = CreateFrame("Frame", nil, listFrame)
    listFrame.border:SetAllPoints(listFrame)
    listFrame.border:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })

    listScrollFrame = CreateFrame("ScrollFrame", "SurpriseMeTriggerScrollFrame", listFrame, "FauxScrollFrameTemplate")
    listScrollFrame:SetPoint("TOPLEFT", 6, -8)
    listScrollFrame:SetPoint("BOTTOMRIGHT", -26, 8)
    listScrollFrame:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, LIST_ROW_HEIGHT, RefreshTriggerList)
    end)

    for row = 1, LIST_VISIBLE_ROWS do
        local button = CreateFrame("Button", nil, listFrame)
        button:SetHeight(LIST_ROW_HEIGHT)
        button:SetPoint("TOPLEFT", 10, -10 - ((row - 1) * LIST_ROW_HEIGHT))
        button:SetPoint("RIGHT", listFrame, "RIGHT", -30, 0)

        button.bg = button:CreateTexture(nil, "BACKGROUND")
        button.bg:SetAllPoints(button)
        button.bg:SetTexture(1, 1, 1, 0.05)

        button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        button.text:SetPoint("LEFT", 6, 0)
        button.text:SetJustifyH("LEFT")

        button:SetScript("OnClick", function(self)
            if not self.index then
                return
            end
            selectedTriggerIndex = self.index
            stringInputBox:SetText(SurpriseMeDB.strings[self.index] or "")
            RefreshTriggerList()
        end)

        button:SetScript("OnDoubleClick", function(self)
            if self.index and RemoveTriggerByIndex(self.index) then
                RefreshConfigUI()
            end
        end)

        listButtons[row] = button
    end

    local closeBtn = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    closeBtn:SetWidth(120)
    closeBtn:SetHeight(26)
    closeBtn:SetPoint("BOTTOMRIGHT", -20, 16)
    closeBtn:SetText("Close")
    closeBtn:SetScript("OnClick", function()
        configFrame:Hide()
    end)

    local tip = configFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOMLEFT", 20, 24)
    tip:SetPoint("BOTTOMRIGHT", closeBtn, "BOTTOMLEFT", -12, 0)
    tip:SetJustifyH("LEFT")
    tip:SetText("Tip: click to select, double-click to remove.\nRight-click minimap button toggles invites.")
end

local function ShowConfig()
    CreateConfigFrame()
    RefreshConfigUI()
    configFrame:Show()
end

local function HandleSlashCommand(msg)
    local text = Trim(msg or "")
    local cmd, rest = text:match("^(%S+)%s*(.-)$")
    cmd = string.lower(cmd or "")

    if text == "" or cmd == "config" then
        ShowConfig()
        return
    end

    if cmd == "on" then
        SurpriseMeDB.enabled = true
        Print("Auto invites enabled.")
        RefreshConfigUI()
    elseif cmd == "off" then
        SurpriseMeDB.enabled = false
        Print("Auto invites disabled.")
        RefreshConfigUI()
    elseif cmd == "add" then
        if AddTriggerString(rest) then
            RefreshConfigUI()
        end
    elseif cmd == "remove" or cmd == "del" then
        if not RemoveTriggerString(rest) then
            Print("No matching trigger string found.")
        end
        RefreshConfigUI()
    elseif cmd == "case" then
        local arg = string.lower(Trim(rest))
        if arg == "on" then
            SurpriseMeDB.caseInsensitive = true
            Print("Case-insensitive matching enabled.")
        elseif arg == "off" then
            SurpriseMeDB.caseInsensitive = false
            Print("Case-insensitive matching disabled.")
        else
            Print("Usage: /sm case on|off")
        end
        RefreshConfigUI()
    elseif cmd == "guild" then
        local arg = string.lower(Trim(rest))
        if arg == "on" then
            SurpriseMeDB.guildOnly = true
            RequestGuildRosterIfNeeded(true)
            Print("Guild-only trigger mode enabled.")
        elseif arg == "off" then
            SurpriseMeDB.guildOnly = false
            Print("Guild-only trigger mode disabled.")
        else
            Print("Usage: /sm guild on|off")
        end
        RefreshConfigUI()
    elseif cmd == "status" then
        local inviteState = SurpriseMeDB.enabled and "ON" or "OFF"
        local replyState = SurpriseMeDB.autoResponseEnabled and "ON" or "OFF"
        local caseState = SurpriseMeDB.caseInsensitive and "ON" or "OFF"
        local guildState = SurpriseMeDB.guildOnly and "ON" or "OFF"
        Print("Auto invites: " .. inviteState .. " | Auto response: " .. replyState)
        Print("Case-insensitive: " .. caseState .. " | Guild-only: " .. guildState)
        Print("Trigger count: " .. #SurpriseMeDB.strings)
    elseif cmd == "help" then
        Print("Commands:")
        Print("/sm or /sm config - open config")
        Print("/sm on | /sm off")
        Print("/sm add <trigger> | /sm remove <trigger>")
        Print("/sm case on|off | /sm guild on|off")
        Print("/sm status")
    else
        Print("Unknown command. Use /sm help")
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        EnsureDB()
        RebuildGuildLookup()
        CreateConfigFrame()
        CreateMinimapButton()

        SLASH_SURPRISEME1 = "/sm"
        SlashCmdList.SURPRISEME = HandleSlashCommand

        RequestGuildRosterIfNeeded(false)
        Print("Loaded. Use /sm config to configure invite strings.")
    elseif event == "CHAT_MSG_WHISPER" then
        local msg, sender = ...
        ProcessWhisper(msg, sender)
    elseif event == "GUILD_ROSTER_UPDATE" then
        RebuildGuildLookup()
    end
end)

eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("CHAT_MSG_WHISPER")
eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
