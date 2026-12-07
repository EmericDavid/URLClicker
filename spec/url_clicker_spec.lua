local wow = require("spec.support.wow")

local function logIn(saved)
    return wow.new({ saved = saved }):loadAddon()
end

local function copyBoxEditBox(game)
    for _, child in ipairs({ game.env.URLClickerBox:GetChildren() }) do
        if child:GetObjectType() == "EditBox" then
            return child
        end
    end
end

describe("Links", function()
    it("turn a URL in a chat message into a clickable Link in the default green", function()
        local game = logIn()

        local message = game:chat("CHAT_MSG_SAY", "guide at https://example.com/guide?id=1 tonight")

        -- The filter has always added a space after each Link, hence the double space.
        assert.are.equal("guide at |cff18f24b|Hurl:https://example.com/guide?id=1"
            .. "|hhttps://example.com/guide?id=1|h|r  tonight", message)
        assert.are.same({
            { colour = "18f24b", link = "url:https://example.com/guide?id=1", text = "https://example.com/guide?id=1" },
        }, wow.links(message))
    end)

    it("open the Copy Box with the full URL when clicked", function()
        local game = logIn()
        local link = wow.links(game:chat("CHAT_MSG_GUILD", "https://example.com/a/b?c=d&e=f"))[1]

        game:clickLink(link.link, link.text)

        local copyBox = game.env.URLClickerBox
        assert.is_true(copyBox:IsShown())
        assert.are.equal("https://example.com/a/b?c=d&e=f", copyBoxEditBox(game):GetText())
    end)
end)

local function optionsPage(game)
    return game:addOnSettingsPage("URL Clicker")
end

local function children(frame, objectType)
    local found = {}
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:GetObjectType() == objectType then
            table.insert(found, child)
        end
    end
    return found
end

-- The first options page button whose label is `text`, nil meaning no label.
local function findOptionsButton(game, text)
    for _, button in ipairs(children(optionsPage(game), "Button")) do
        if button:GetText() == text then
            return button
        end
    end
end

local function optionsButton(game, text)
    return assert(findOptionsButton(game, text), "no button labelled " .. text .. " on the options page")
end

-- The Link Colour swatch: the page's only button without a label.
local function linkColourSwatch(game)
    return assert(findOptionsButton(game, nil), "no Link Colour swatch on the options page")
end

-- The colour a player sees on the swatch, as "rrggbb": the tint of its only texture.
local function swatchColour(game)
    local fill = linkColourSwatch(game):GetRegions()
    local r, g, b = fill:GetVertexColor()
    return string.format("%02x%02x%02x",
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- The colour of the Link in the next chat message holding a URL.
local function nextLinkColour(game)
    return wow.links(game:chat("CHAT_MSG_SAY", "https://example.com"))[1].colour
end

-- Opens the colour picker from the swatch, picks a colour and clicks Okay.
local function chooseLinkColour(game, r, g, b)
    linkColourSwatch(game):RunScript("OnClick", "LeftButton")
    game:pickColour(r, g, b)
    game:confirmColourPicker()
end

describe("Options page", function()
    it("is registered as an add-on settings category titled URL Clicker", function()
        local game = logIn()

        assert.is_not_nil(optionsPage(game))
    end)

    it("shows the current Link Colour on its swatch", function()
        local game = logIn({ URLClickerDB = { closeAfterCopy = true, linkColour = { r = 1, g = 0.5, b = 0 } } })

        assert.are.equal("ff8000", swatchColour(game))
    end)

    it("saves the Link Colour confirmed in the colour picker and uses it for the next Link", function()
        local game = logIn()

        linkColourSwatch(game):RunScript("OnClick", "LeftButton")
        assert.is_true(game.env.ColorPickerFrame:IsShown())
        game:pickColour(1, 0.5, 0)
        game:confirmColourPicker()

        assert.is_false(game.env.ColorPickerFrame:IsShown())
        assert.are.same({ r = 1, g = 0.5, b = 0 }, game:savedVariables().URLClickerDB.linkColour)
        assert.are.equal("ff8000", swatchColour(game))
        assert.are.equal("ff8000", nextLinkColour(game))
    end)

    it("keeps the previous Link Colour when the colour picker is cancelled", function()
        local saved = { URLClickerDB = { closeAfterCopy = true, linkColour = { r = 0, g = 0, b = 1 } } }
        local game = logIn(saved)

        linkColourSwatch(game):RunScript("OnClick", "LeftButton")
        game:pickColour(1, 0.5, 0)
        game:cancelColourPicker()

        assert.are.same(saved, game:savedVariables())
        assert.are.equal("0000ff", swatchColour(game))
        assert.are.equal("0000ff", nextLinkColour(game))
    end)

    it("puts the Link Colour back to the default green with Reset to default", function()
        local game = logIn({ URLClickerDB = { closeAfterCopy = true, linkColour = { r = 0, g = 0, b = 1 } } })

        optionsButton(game, "Reset to default"):RunScript("OnClick", "LeftButton")

        assert.are.same({ r = 0x18 / 255, g = 0xf2 / 255, b = 0x4b / 255 },
            game:savedVariables().URLClickerDB.linkColour)
        assert.are.equal("18f24b", swatchColour(game))
        assert.are.equal("18f24b", nextLinkColour(game))
    end)

    it("keeps the chosen Link Colour after a reload", function()
        local beforeReload = logIn()
        chooseLinkColour(beforeReload, 1, 0.5, 0)

        local afterReload = logIn(beforeReload:savedVariables())

        assert.are.equal("ff8000", swatchColour(afterReload))
        assert.are.equal("ff8000", nextLinkColour(afterReload))
    end)
end)

describe("Saved settings", function()
    local DEFAULTS = {
        closeAfterCopy = true,
        linkColour = { r = 0x18 / 255, g = 0xf2 / 255, b = 0x4b / 255 },
    }

    it("are created with the defaults on a fresh install or an upgrade from 1.1.0", function()
        local game = logIn()

        assert.are.same({ URLClickerDB = DEFAULTS }, game:savedVariables())
    end)

    it("fill an empty saved table with the defaults", function()
        local game = logIn({ URLClickerDB = {} })

        assert.are.same({ URLClickerDB = DEFAULTS }, game:savedVariables())
    end)

    it("keep existing values and colour new Links with the saved Link Colour", function()
        local saved = {
            URLClickerDB = { closeAfterCopy = false, linkColour = { r = 1, g = 0.5, b = 0 } },
        }
        local game = logIn(saved)

        local message = game:chat("CHAT_MSG_PARTY", "www.example.com")

        assert.are.same(saved, game:savedVariables())
        assert.are.equal("ff8000", wow.links(message)[1].colour)
    end)

    it("fill only the missing fields of a partly saved table", function()
        local game = logIn({ URLClickerDB = { closeAfterCopy = false } })

        assert.are.same({
            URLClickerDB = { closeAfterCopy = false, linkColour = DEFAULTS.linkColour },
        }, game:savedVariables())
    end)

    it("fall back to the default green for Links when the saved Link Colour is unreadable", function()
        local saved = { URLClickerDB = { closeAfterCopy = true, linkColour = "red" } }
        local game = logIn(saved)

        local message = game:chat("CHAT_MSG_SAY", "https://example.com")

        assert.are.equal("18f24b", wow.links(message)[1].colour)
        assert.are.same(saved, game:savedVariables())
    end)

    it("survive a reload", function()
        local saved = { URLClickerDB = { closeAfterCopy = false, linkColour = { r = 0, g = 0, b = 1 } } }
        local beforeReload = logIn(saved)

        local afterReload = logIn(beforeReload:savedVariables())

        assert.are.same(saved, afterReload:savedVariables())
        assert.are.equal("0000ff", wow.links(afterReload:chat("CHAT_MSG_SAY", "http://a.b"))[1].colour)
    end)
end)
