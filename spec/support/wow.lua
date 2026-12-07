-- A minimal stubbed WoW client for driving URLClicker from the outside.
--
-- It loads the files the toc lists into a fresh global environment that holds
-- only the Lua standard library and the WoW globals the addon uses. Tests then
-- play the part of the game client: fire events, send chat messages through the
-- registered filters, click hyperlinks and advance the C_Timer clock.
--
-- Keep it minimal: add a global or a frame method only when the addon starts
-- calling it, and a real WoW getter (GetText, GetVertexColor...) only when a
-- test needs it to see what a player sees. Calling a missing frame method raises
-- an error naming it.

local wow = {}

local ADDON_NAME = "URLClicker"
local TOC_PATH = "URLClicker.toc"

local LUA_GLOBALS = {
    "assert", "error", "getmetatable", "ipairs", "math", "next", "pairs", "pcall",
    "print", "rawequal", "rawget", "rawset", "select", "setmetatable", "string",
    "table", "tonumber", "tostring", "type", "unpack",
}

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for k, v in pairs(value) do
        copy[k] = deepCopy(v)
    end
    return copy
end

local function readToc()
    local file = assert(io.open(TOC_PATH, "r"))
    local toc = { files = {}, savedVariables = {} }
    for line in file:lines() do
        line = line:gsub("\r$", "")
        local saved = line:match("^## SavedVariables:%s*(.-)%s*$")
        if saved then
            for name in saved:gmatch("[^,%s]+") do
                table.insert(toc.savedVariables, name)
            end
        elseif line:match("%S") and not line:match("^#") then
            table.insert(toc.files, (line:gsub("%s+$", "")))
        end
    end
    file:close()
    return toc
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------

local noop = function() end

-- Method lookup for a widget: a missing method raises an error naming it.
local function strictIndex(methods, objectType)
    return function(_, key)
        local method = methods[key]
        if method == nil and type(key) == "string" and key:match("^%u") then
            error(("WoW stub: %s has no method %s; add it to spec/support/wow.lua")
                :format(objectType, key), 2)
        end
        return method
    end
end

local Region = {
    SetSize = noop,
    SetAllPoints = noop,
    -- Records anchors as the client normalises them: SetPoint(point, x, y)
    -- anchors to the same point of the parent.
    SetPoint = function(self, point, relativeTo, relativePoint, x, y)
        if type(relativeTo) ~= "table" then
            relativeTo, relativePoint, x, y = self.parent, point, relativeTo, relativePoint
        elseif type(relativePoint) ~= "string" then
            relativePoint, x, y = point, relativePoint, x
        end
        self.points = self.points or {}
        table.insert(self.points, { point, relativeTo, relativePoint, x or 0, y or 0 })
    end,
    GetPoint = function(self, index)
        return unpack((self.points or {})[index or 1] or {})
    end,
}

local FontString = setmetatable({
    SetText = function(self, text) self.text = text end,
    GetText = function(self) return self.text end,
}, { __index = Region })

local Texture = setmetatable({
    SetColorTexture = noop,
    SetVertexColor = function(self, r, g, b) self.vertexColour = { r, g, b } end,
    GetVertexColor = function(self) return unpack(self.vertexColour or { 1, 1, 1 }) end,
}, { __index = Region })

local function createRegion(frame, objectType, methods)
    local region = setmetatable({ parent = frame },
        { __index = strictIndex(methods, objectType) })
    table.insert(frame.regions, region)
    return region
end

local Frame = setmetatable({
    GetObjectType = function(self) return self.objectType end,
    GetChildren = function(self) return unpack(self.children) end,
    GetRegions = function(self) return unpack(self.regions) end,

    SetBackdrop = noop,
    SetBackdropBorderColor = noop,
    SetMovable = noop,
    EnableMouse = noop,
    RegisterForDrag = noop,
    StartMoving = noop,
    StopMovingOrSizing = noop,

    Show = function(self)
        if not self.shown then
            self.shown = true
            self:RunScript("OnShow")
        end
    end,
    Hide = function(self)
        if self.shown then
            self.shown = false
            self:RunScript("OnHide")
        end
    end,
    IsShown = function(self) return self.shown end,

    SetScript = function(self, name, handler)
        self.scripts[name] = handler
        self.hooks[name] = nil
    end,
    HookScript = function(self, name, handler)
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], handler)
    end,
    -- Stub-only: what the client does when a script fires.
    RunScript = function(self, name, ...)
        if self.scripts[name] then
            self.scripts[name](self, ...)
        end
        for _, hook in ipairs(self.hooks[name] or {}) do
            hook(self, ...)
        end
    end,

    RegisterEvent = function(self, event) self.client.eventFrames[self][event] = true end,
    UnregisterEvent = function(self, event) self.client.eventFrames[self][event] = nil end,

    CreateFontString = function(self)
        return createRegion(self, "FontString", FontString)
    end,
    CreateTexture = function(self)
        return createRegion(self, "Texture", Texture)
    end,
}, { __index = Region })

local EditBox = setmetatable({
    SetAutoFocus = noop,
    SetFontObject = noop,
    SetText = function(self, text)
        self.text = text
        self.highlighted = false
    end,
    GetText = function(self) return self.text or "" end,
    HighlightText = function(self) self.highlighted = true end,
}, { __index = Frame })

local ScrollingMessageFrame = setmetatable({
    SetHyperlinksEnabled = function(self, enabled) self.hyperlinksEnabled = enabled end,
}, { __index = Frame })

local Button = setmetatable({
    SetText = function(self, text) self.text = text end,
    GetText = function(self) return self.text end,
}, { __index = Frame })

local CheckButton = setmetatable({
    SetChecked = function(self, checked) self.checked = not not checked end,
    GetChecked = function(self) return self.checked or false end,
}, { __index = Button })

-- Blizzard's colour picker, as SetupColorPickerAndShow drives it since 10.2.5.
local ColorPicker = setmetatable({
    SetupColorPickerAndShow = function(self, info)
        self.info = info
        self.previousValues = { r = info.r, g = info.g, b = info.b }
        self.colour = { info.r, info.g, info.b }
        self:Show()
    end,
    GetColorRGB = function(self) return unpack(self.colour) end,
}, { __index = Frame })

local WIDGETS = {
    Frame = Frame,
    Button = Button,
    CheckButton = CheckButton,
    EditBox = EditBox,
    ScrollingMessageFrame = ScrollingMessageFrame,
}

-- Templates whose XML declares hidden="true".
local HIDDEN_TEMPLATES = {
    DialogBoxFrame = true,
}


---------------------------------------------------------------------------
-- Client
---------------------------------------------------------------------------

local Client = {}
Client.__index = Client

--- Starts a fresh game session. `options.saved` holds the saved-variables
--- values the client restores, keyed by global name, as written by a previous
--- session (see Client:savedVariables).
function wow.new(options)
    options = options or {}
    local client = setmetatable({
        toc = readToc(),
        saved = deepCopy(options.saved or {}),
        eventFrames = setmetatable({}, { __mode = "k" }),
        chatFilters = {},
        addOnCategories = {},
        timers = {},
        now = 0,
        keysDown = {},
    }, Client)
    client:createEnvironment()
    return client
end

function Client:createFrame(objectType, name, parent, template)
    local methods = WIDGETS[objectType]
    if not methods then
        error("WoW stub: CreateFrame does not support " .. tostring(objectType), 3)
    end
    local frame = setmetatable({
        client = self,
        objectType = objectType,
        name = name,
        parent = parent,
        children = {},
        regions = {},
        scripts = {},
        hooks = {},
        shown = not HIDDEN_TEMPLATES[template],
    }, { __index = strictIndex(methods, objectType) })
    self.eventFrames[frame] = {}
    if parent then
        table.insert(parent.children, frame)
    end
    if name then
        self.env[name] = frame
    end
    if template == "UICheckButtonTemplate" then
        -- The template's label, to the right of the box (parentKey="text").
        frame.text = frame:CreateFontString()
        frame.text:SetPoint("LEFT", frame, "RIGHT", -2, 0)
    end
    return frame
end

function Client:createEnvironment()
    local client = self
    local base = {}
    for _, name in ipairs(LUA_GLOBALS) do
        base[name] = _G[name]
    end
    local env = setmetatable({}, { __index = base })
    env._G = env
    client.env = env

    env.CreateFrame = function(objectType, name, parent, template)
        return client:createFrame(objectType, name, parent, template)
    end
    env.UIParent = client:createFrame("Frame", "UIParent")
    env.GameFontHighlight = {}

    env.hooksecurefunc = function(name, hook)
        assert(type(name) == "string", "WoW stub: only hooksecurefunc(globalName, hook) is supported")
        local original = assert(env[name], "WoW stub: no global function " .. name)
        env[name] = function(...)
            local results = { original(...) }
            hook(...)
            return unpack(results)
        end
    end
    -- Blizzard's handler for every hyperlink click; other link types are not modelled.
    env.SetItemRef = function() end

    env.ChatFrame_AddMessageEventFilter = function(event, filter)
        client.chatFilters[event] = client.chatFilters[event] or {}
        table.insert(client.chatFilters[event], filter)
    end
    env.NUM_CHAT_WINDOWS = 10
    for i = 1, env.NUM_CHAT_WINDOWS do
        local chatFrame = client:createFrame("ScrollingMessageFrame", "ChatFrame" .. i, env.UIParent)
        chatFrame:SetScript("OnHyperlinkClick", function(frame, link, text, button)
            env.SetItemRef(link, text, button, frame)
        end)
    end

    env.ColorPickerFrame = client:createFrame("Frame", nil, env.UIParent)
    setmetatable(env.ColorPickerFrame, { __index = strictIndex(ColorPicker, "ColorPickerFrame") })
    env.ColorPickerFrame:Hide()

    -- Blizzard's Settings API, limited to add-on pages drawn on the addon's own frame.
    env.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name)
            return { frame = frame, name = name }
        end,
        RegisterAddOnCategory = function(category)
            table.insert(client.addOnCategories, category)
        end,
    }

    env.C_Timer = {
        After = function(seconds, callback)
            table.insert(client.timers, { due = client.now + seconds, callback = callback })
        end,
    }
    env.GetTime = function() return client.now end

    env.IsControlKeyDown = function()
        return client.keysDown.LCTRL or client.keysDown.RCTRL or false
    end
    env.IsMetaKeyDown = function()
        return client.keysDown.LMETA or client.keysDown.RMETA or false
    end
end

--- Runs the files the toc lists, restores the saved variables it declares and
--- fires ADDON_LOADED, in the same order as the game client.
function Client:loadAddon()
    local addonTable = {}
    for _, path in ipairs(self.toc.files) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, self.env)
        chunk(ADDON_NAME, addonTable)
    end
    for _, name in ipairs(self.toc.savedVariables) do
        self.env[name] = deepCopy(self.saved[name])
    end
    self:fireEvent("ADDON_LOADED", ADDON_NAME)
    return self
end

--- The saved-variables values the client would write on logout or /reload.
function Client:savedVariables()
    local saved = {}
    for _, name in ipairs(self.toc.savedVariables) do
        saved[name] = deepCopy(self.env[name])
    end
    return saved
end

function Client:fireEvent(event, ...)
    for frame, events in pairs(self.eventFrames) do
        if events[event] then
            frame:RunScript("OnEvent", event, ...)
        end
    end
end

--- Sends a chat message through the filters registered for `event` and
--- returns the text the chat frame would show, or nil if a filter hid it.
function Client:chat(event, message, ...)
    local chatFrame = self.env.ChatFrame1
    local args = { message, ... }
    for _, filter in ipairs(self.chatFilters[event] or {}) do
        local results = { filter(chatFrame, event, unpack(args)) }
        if results[1] then
            return nil
        end
        if results[2] ~= nil then
            args = { select(2, unpack(results)) }
        end
    end
    return args[1]
end

--- Clicks a hyperlink shown in a chat frame (ChatFrame1 by default).
function Client:clickLink(link, text, button, chatFrameIndex)
    local chatFrame = self.env["ChatFrame" .. (chatFrameIndex or 1)]
    chatFrame:RunScript("OnHyperlinkClick", link, text, button or "LeftButton")
end

--- The frame of the add-on settings page registered under `name` in
--- Esc > Options > AddOns, or nil if there is none.
function Client:addOnSettingsPage(name)
    for _, category in ipairs(self.addOnCategories) do
        if category.name == name then
            return category.frame
        end
    end
end

local function openColourPicker(client)
    local picker = client.env.ColorPickerFrame
    assert(picker:IsShown(), "WoW stub: the colour picker is not open")
    return picker
end

--- Selects a colour in the open colour picker. Like the real one, the picker
--- calls swatchFunc on every change, before the player confirms or cancels.
function Client:pickColour(r, g, b)
    local picker = openColourPicker(self)
    picker.colour = { r, g, b }
    picker.info.swatchFunc()
end

--- Clicks Okay in the colour picker: swatchFunc runs once more, then it closes.
function Client:confirmColourPicker()
    local picker = openColourPicker(self)
    picker.info.swatchFunc()
    picker:Hide()
end

--- Clicks Cancel in the colour picker (also what Escape or a click outside
--- does): cancelFunc gets the colour the picker opened with, then it closes.
function Client:cancelColourPicker()
    local picker = openColourPicker(self)
    picker.info.cancelFunc(picker.previousValues)
    picker:Hide()
end

--- Left-clicks `button` like a player. A CheckButton toggles its check
--- before its OnClick script runs, as in the game.
function Client:click(button)
    if button:GetObjectType() == "CheckButton" then
        button:SetChecked(not button:GetChecked())
    end
    button:RunScript("OnClick", "LeftButton", true)
end

--- Presses `key` (a WoW key name such as "LCTRL", "RMETA" or "C") while
--- `frame` has the keyboard focus: the key is held until keyUp releases it.
function Client:keyDown(frame, key)
    self.keysDown[key] = true
    frame:RunScript("OnKeyDown", key)
end

--- Releases `key` while `frame` has the keyboard focus.
function Client:keyUp(frame, key)
    self.keysDown[key] = nil
    frame:RunScript("OnKeyUp", key)
end

--- Presses and releases `key` while holding `modifier`, if any, the way a
--- player types Ctrl+C: modifier down, key down, key up, modifier up.
function Client:pressKey(frame, key, modifier)
    if modifier then
        self:keyDown(frame, modifier)
    end
    self:keyDown(frame, key)
    self:keyUp(frame, key)
    if modifier then
        self:keyUp(frame, modifier)
    end
end

--- Moves the C_Timer clock forward, running every callback that falls due.
function Client:advance(seconds)
    local target = self.now + seconds
    while true do
        table.sort(self.timers, function(a, b) return a.due < b.due end)
        local timer = self.timers[1]
        if not timer or timer.due > target then
            break
        end
        table.remove(self.timers, 1)
        self.now = timer.due
        timer.callback()
    end
    self.now = target
end

--- The Links in a chat message, in order: { colour, link, text }.
function wow.links(message)
    local links = {}
    for colour, link, text in message:gmatch("|cff(%x%x%x%x%x%x)|H(.-)|h(.-)|h|r") do
        table.insert(links, { colour = colour, link = link, text = text })
    end
    return links
end

return wow
