local ADDON_NAME = ...

-- Account-wide settings, saved by WoW in the URLClickerDB table.
local DEFAULTS = {
    closeAfterCopy = true,
    linkColour = { r = 0x18 / 255, g = 0xf2 / 255, b = 0x4b / 255 },
}

local function copyDefault(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for k, v in pairs(value) do
        copy[k] = v
    end
    return copy
end

local function isColour(value)
    return type(value) == "table"
        and type(value.r) == "number" and type(value.g) == "number" and type(value.b) == "number"
end

-- The Link Colour as { r, g, b }. An unreadable saved value falls back to the
-- default rather than breaking every chat message.
local function currentLinkColour()
    local colour = URLClickerDB and URLClickerDB.linkColour
    if not isColour(colour) then
        colour = DEFAULTS.linkColour
    end
    return colour
end

-- Shows the saved settings on the options page; defined with the page below.
local refreshOptionsPage
-- Saves Close After Copy; defined below, once both of its checkboxes exist.
local setCloseAfterCopy

local settingsFrame = CreateFrame("Frame")
settingsFrame:RegisterEvent("ADDON_LOADED")
settingsFrame:SetScript("OnEvent", function(self, event, loadedAddon)
    if loadedAddon ~= ADDON_NAME then
        return
    end
    if type(URLClickerDB) ~= "table" then
        URLClickerDB = {}
    end
    for key, value in pairs(DEFAULTS) do
        if URLClickerDB[key] == nil then
            URLClickerDB[key] = copyDefault(value)
        end
    end
    refreshOptionsPage()
    self:UnregisterEvent("ADDON_LOADED")
end)

local PATTERNS = {
    -- X://Y most urls
    "^(%a[%w+.-]+://%S+)",
    "%f[%S](%a[%w+.-]+://%S+)",
    -- www.X.Y domain
    "^(www%.[-%w_%%]+%.(%a%a+))",
    "%f[%S](www%.[-%w_%%]+%.(%a%a+))",
    -- www.X.Y domain and path
    "^(www%.[-%w_%%]+%.(%a%a+)/%S+)",
    "%f[%S](www%.[-%w_%%]+%.(%a%a+)/%S+)",
    -- ip address
    "^([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d)%f[%D]",
    "%f[%S]([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d)%f[%D]",
    -- ip address with port
    "^([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d:[0-6]?%d?%d?%d?%d)%f[%D]",
    "%f[%S]([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d:[0-6]?%d?%d?%d?%d)%f[%D]",
    -- ip address with path
    "^([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%/%S+)",
    "%f[%S]([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%/%S+)",
    -- ip address with port and path
    "^([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d:[0-6]?%d?%d?%d?%d/%S+)",
    "%f[%S]([0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d%.[0-2]?%d?%d:[0-6]?%d?%d?%d?%d/%S+)",
}

-- The Link Colour as the "rrggbb" part of a chat colour code.
local function linkColourCode()
    local colour = currentLinkColour()
    return string.format("%02x%02x%02x",
        math.floor(colour.r * 255 + 0.5),
        math.floor(colour.g * 255 + 0.5),
        math.floor(colour.b * 255 + 0.5))
end

local function formatURL(url)
    url = "|cff"..linkColourCode().."|Hurl:"..url.."|h"..url.."|h|r "
    return url
end

local function makeClickable(self, event, msg, ...)    
    for k,p in pairs(PATTERNS) do
        if string.find(msg, p) then
            msg = string.gsub(msg, p, formatURL("%1"))
            return false, msg, ...
        end
    end
    return false, msg, ...
end

-- Create the URLClickerBox
local URLClickerBox = CreateFrame("Frame", "URLClickerBox", UIParent, "DialogBoxFrame")
URLClickerBox:SetSize(500, 150)
URLClickerBox:SetPoint("CENTER")
URLClickerBox:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\PVPFrame\\UI-Character-PVP-Highlight",
    edgeSize = 16,
    insets = { left = 8, right = 8, top = 8, bottom = 8 },
})
URLClickerBox:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.6);

URLClickerBox:SetMovable(true)
URLClickerBox:EnableMouse(true)
URLClickerBox:RegisterForDrag("LeftButton")
URLClickerBox:SetScript("OnDragStart", URLClickerBox.StartMoving)
URLClickerBox:SetScript("OnDragStop", URLClickerBox.StopMovingOrSizing)

URLClickerBox.text = URLClickerBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
URLClickerBox.text:SetPoint("TOP", 0, -20)
URLClickerBox.text:SetText("CTRL + C to copy the link !")

URLClickerBox.editBox = CreateFrame("EditBox", nil, URLClickerBox, "InputBoxTemplate")
URLClickerBox.editBox:SetSize(450, 50)
URLClickerBox.editBox:SetPoint("CENTER", 0, 0)
URLClickerBox.editBox:SetAutoFocus(true)
URLClickerBox.editBox:SetFontObject(GameFontHighlight)
URLClickerBox.editBox:SetScript("OnEscapePressed", function() URLClickerBox:Hide() end)

-- Bottom-left, clear of the edit box above and of the Copy Box's Okay button,
-- which sits at the bottom centre.
URLClickerBox.closeAfterCopyCheckbox = CreateFrame("CheckButton", nil, URLClickerBox, "UICheckButtonTemplate")
URLClickerBox.closeAfterCopyCheckbox:SetSize(24, 24)
URLClickerBox.closeAfterCopyCheckbox:SetPoint("BOTTOMLEFT", 12, 12)
URLClickerBox.closeAfterCopyCheckbox.text:SetText("Close after copy")
URLClickerBox.closeAfterCopyCheckbox:SetScript("OnClick", function(self)
    setCloseAfterCopy(self:GetChecked())
end)

-- The checkbox shows the saved value every time the box opens.
URLClickerBox:HookScript("OnShow", function(self)
    self.closeAfterCopyCheckbox:SetChecked(URLClickerDB.closeAfterCopy)
end)

-- Close After Copy: the box waits a moment before closing so that the copy
-- the client makes on the same key press completes first.
local CLOSE_DELAY = 0.1
-- Players often let go of Ctrl a moment before C: a C or X released this
-- long after Ctrl or Meta still counts as a copy, if it went down first.
local MODIFIER_GRACE = 0.3

local MODIFIER_KEYS = { LCTRL = true, RCTRL = true, LMETA = true, RMETA = true }
local COPY_KEYS = { C = true, X = true }
local modifierReleasedAt
local copyKeyPressedAt = {}
-- The close the last copy asked for; closing the box by any means drops it,
-- so that it never closes a box opened again on another Link.
local pendingClose

local function isCopy(key)
    if IsControlKeyDown() or IsMetaKeyDown() then
        return true
    end
    local pressedAt = copyKeyPressedAt[key]
    return pressedAt ~= nil and modifierReleasedAt ~= nil
        and modifierReleasedAt >= pressedAt
        and GetTime() - modifierReleasedAt <= MODIFIER_GRACE
end

URLClickerBox.editBox:SetScript("OnKeyDown", function(self, key)
    if COPY_KEYS[key] then
        copyKeyPressedAt[key] = GetTime()
    end
end)

URLClickerBox.editBox:SetScript("OnKeyUp", function(self, key)
    if MODIFIER_KEYS[key] then
        modifierReleasedAt = GetTime()
    elseif COPY_KEYS[key] and URLClickerDB.closeAfterCopy and isCopy(key) then
        local close = {}
        pendingClose = close
        C_Timer.After(CLOSE_DELAY, function()
            if pendingClose == close then
                URLClickerBox:Hide()
            end
        end)
    end
end)

URLClickerBox:HookScript("OnHide", function()
    pendingClose = nil
end)

-- The "URL Clicker" page under Esc > Options > AddOns.
local optionsPage = CreateFrame("Frame")

optionsPage.title = optionsPage:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
optionsPage.title:SetPoint("TOPLEFT", 16, -16)
optionsPage.title:SetText("URL Clicker")

optionsPage.linkColourLabel = optionsPage:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
optionsPage.linkColourLabel:SetPoint("TOPLEFT", optionsPage.title, "BOTTOMLEFT", 0, -24)
optionsPage.linkColourLabel:SetText("Link Colour")

-- A square filled with the Link Colour: a white texture tinted by its vertex colour.
local linkColourSwatch = CreateFrame("Button", nil, optionsPage)
linkColourSwatch:SetSize(20, 20)
linkColourSwatch:SetPoint("LEFT", optionsPage.linkColourLabel, "RIGHT", 12, 0)
linkColourSwatch.fill = linkColourSwatch:CreateTexture(nil, "ARTWORK")
linkColourSwatch.fill:SetAllPoints()
linkColourSwatch.fill:SetColorTexture(1, 1, 1)

refreshOptionsPage = function()
    local colour = currentLinkColour()
    linkColourSwatch.fill:SetVertexColor(colour.r, colour.g, colour.b)
    optionsPage.closeAfterCopyCheckbox:SetChecked(URLClickerDB.closeAfterCopy)
end

-- Saves the Link Colour; only Links in messages that arrive afterwards use it.
local function setLinkColour(r, g, b)
    URLClickerDB.linkColour = { r = r, g = g, b = b }
    refreshOptionsPage()
end

-- The picker saves each colour the player tries, so that the swatch follows it.
-- Cancelling puts back the saved value as it was when the picker opened.
linkColourSwatch:SetScript("OnClick", function()
    local colour = currentLinkColour()
    local previous = URLClickerDB.linkColour
    ColorPickerFrame:SetupColorPickerAndShow({
        r = colour.r,
        g = colour.g,
        b = colour.b,
        swatchFunc = function()
            setLinkColour(ColorPickerFrame:GetColorRGB())
        end,
        cancelFunc = function()
            URLClickerDB.linkColour = previous
            refreshOptionsPage()
        end,
    })
end)

local resetLinkColourButton = CreateFrame("Button", nil, optionsPage, "UIPanelButtonTemplate")
resetLinkColourButton:SetSize(140, 22)
resetLinkColourButton:SetPoint("LEFT", linkColourSwatch, "RIGHT", 12, 0)
resetLinkColourButton:SetText("Reset to default")
resetLinkColourButton:SetScript("OnClick", function()
    local default = DEFAULTS.linkColour
    setLinkColour(default.r, default.g, default.b)
end)

-- Below the Link Colour row, its box lined up with the labels above.
optionsPage.closeAfterCopyCheckbox = CreateFrame("CheckButton", nil, optionsPage, "UICheckButtonTemplate")
optionsPage.closeAfterCopyCheckbox:SetSize(24, 24)
optionsPage.closeAfterCopyCheckbox:SetPoint("TOPLEFT", optionsPage.linkColourLabel, "BOTTOMLEFT", -4, -16)
optionsPage.closeAfterCopyCheckbox.text:SetText("Close after copy")
optionsPage.closeAfterCopyCheckbox:SetScript("OnClick", function(self)
    setCloseAfterCopy(self:GetChecked())
end)

-- Both checkboxes show the one saved value: a change on either updates the
-- other at once, even while the Copy Box is open.
setCloseAfterCopy = function(checked)
    URLClickerDB.closeAfterCopy = checked
    URLClickerBox.closeAfterCopyCheckbox:SetChecked(checked)
    optionsPage.closeAfterCopyCheckbox:SetChecked(checked)
end

Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(optionsPage, "URL Clicker"))

local function URLClicker_OnHyperlinkClick(self, link, text, button)
    if string.sub(link, 1, 3) == "url" then
        local url = string.sub(link, 5)
        URLClickerBox:Show()
        URLClickerBox.editBox:SetText(url)
        URLClickerBox.editBox:HighlightText()
    end
end

-- Global handler for all chat hyperlinks
hooksecurefunc("SetItemRef", function(link, text, button, chatFrame)
    if type(link) == "string" and string.sub(link, 1, 3) == "url" then
        local url = string.sub(link, 5)
        URLClickerBox:Show()
        URLClickerBox.editBox:SetText(url)
        URLClickerBox.editBox:HighlightText()
    end
end)


for i = 1, NUM_CHAT_WINDOWS do
    local frame = _G["ChatFrame"..i]
    if frame then
        if frame.SetHyperlinksEnabled then
            frame:SetHyperlinksEnabled(true)
        end
        if frame.HookScript then
            frame:HookScript("OnHyperlinkClick", URLClicker_OnHyperlinkClick)
        end
    end
end

local CHAT_TYPES = {
    "SYSTEM",
    "SAY",
    "PARTY",
    "PARTY_LEADER",
    "RAID",
    "RAID_LEADER",
    "RAID_WARNING",
    "GUILD",
    "OFFICER",
    "YELL",
    "WHISPER",
    "WHISPER_INFORM",
    "BN_WHISPER",
    "BN_WHISPER_INFORM",
    "REPLY",
    "EMOTE",
    "TEXT_EMOTE",
    "CHANNEL",
    "CHANNEL_NOTICE",
    "CHANNEL_NOTICE_USER",
    "CHANNEL1",
    "CHANNEL2",
    "CHANNEL3",
    "CHANNEL4",
    "CHANNEL5",
    "CHANNEL6",
    "CHANNEL7",
    "CHANNEL8",
    "CHANNEL9",
    "CHANNEL10",
    "COMMUNITIES_CHANNEL",
    "AFK",
    "DND",
    "FILTERED",
    "BATTLEGROUND",
    "BATTLEGROUND_LEADER",
    "RESTRICTED"
}

for _, chatType in pairs(CHAT_TYPES) do
    ChatFrame_AddMessageEventFilter("CHAT_MSG_" .. chatType, makeClickable)
end
