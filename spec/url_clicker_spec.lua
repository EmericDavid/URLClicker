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
