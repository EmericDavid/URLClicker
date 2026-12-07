-- The addon does not use C_Timer yet, so the stub's clock is checked directly
-- until a feature drives it through the addon.
local wow = require("spec.support.wow")

describe("WoW stub C_Timer clock", function()
    it("runs a callback only once the clock reaches its delay", function()
        local game = wow.new()
        local calls = {}
        game.env.C_Timer.After(0.1, function() table.insert(calls, "a") end)
        game.env.C_Timer.After(0.3, function() table.insert(calls, "b") end)

        game:advance(0.05)
        assert.are.same({}, calls)

        game:advance(0.1)
        assert.are.same({ "a" }, calls)

        game:advance(1)
        assert.are.same({ "a", "b" }, calls)
    end)
end)
