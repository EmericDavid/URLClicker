-- The packaging script, driven as a black box the way the release workflow and the
-- maintainer run it: `sh scripts/package.sh <addon-dir>` prints the Release tag and
-- writes <addon-dir>/URLClicker.zip.

local SCRIPT = "scripts/package.sh"

local function shell(command)
    local pipe = io.popen(command)
    local output = pipe:read("*a")
    pipe:close()
    return output
end

local function quote(text)
    return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function writeFile(path, contents)
    local file = assert(io.open(path, "wb"))
    file:write(contents)
    file:close()
end

local function readFile(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end
    local contents = file:read("*a")
    file:close()
    return contents
end

local function fileExists(path)
    return readFile(path) ~= nil
end

-- A throwaway addon folder: the three shipped files plus whatever `extras` holds
-- (path -> contents), with `toc` as URLClicker.toc.
local function addonFolder(toc, extras)
    local dir = shell("mktemp -d"):gsub("%s+$", "")
    writeFile(dir .. "/URLClicker.toc", toc)
    writeFile(dir .. "/URLClicker.lua", "-- addon code\n")
    writeFile(dir .. "/README.md", "# URL Clicker\n")
    for path, contents in pairs(extras or {}) do
        shell("mkdir -p " .. quote(dir .. "/" .. (path:match("^(.*)/") or ".")))
        writeFile(dir .. "/" .. path, contents)
    end
    return dir
end

-- Runs the script on `dir`; returns its exit code, stdout and stderr.
local function package(dir)
    local out, err = dir .. "/.stdout", dir .. "/.stderr"
    local code = shell("sh " .. SCRIPT .. " " .. quote(dir) .. " >" .. quote(out)
        .. " 2>" .. quote(err) .. "; echo $?")
    local stdout, stderr = readFile(out), readFile(err)
    os.remove(out)
    os.remove(err)
    return tonumber(code), stdout, stderr
end

-- The zip's entry names, sorted.
local function zipEntries(zip)
    local entries = {}
    for entry in shell("unzip -Z1 " .. quote(zip)):gmatch("[^\n]+") do
        table.insert(entries, entry)
    end
    table.sort(entries)
    return entries
end

local function zipFile(zip, entry)
    return shell("unzip -p " .. quote(zip) .. " " .. quote(entry))
end

local function tocWith(interfaceLine)
    return interfaceLine .. "\n## Title: URL Clicker\n## Version: 1.2.0\n\nURLClicker.lua\n"
end

describe("The packaging script", function()
    it("prints the Release tag 12.1.7 for a toc declaring Interface 120107", function()
        local code, stdout = package(addonFolder(tocWith("## Interface: 120107")))

        assert.are.equal(0, code)
        assert.are.equal("12.1.7\n", stdout)
    end)

    it("drops leading zeros from each part of the tag", function()
        local _, zeroMinor = package(addonFolder(tocWith("## Interface: 120005")))
        local _, zeroPatch = package(addonFolder(tocWith("## Interface: 110200")))

        assert.are.equal("12.0.5\n", zeroMinor)
        assert.are.equal("11.2.0\n", zeroPatch)
    end)

    it("reads a toc saved with Windows line endings", function()
        local windowsToc = tocWith("## Interface: 120107"):gsub("\n", "\r\n")
        local code, stdout = package(addonFolder(windowsToc))

        assert.are.equal(0, code)
        assert.are.equal("12.1.7\n", stdout)
    end)

    it("builds URLClicker.zip with only the addon's three files in a URLClicker folder", function()
        local toc = tocWith("## Interface: 120107")
        local dir = addonFolder(toc, {
            [".gitignore"] = "URLClicker.zip\n",
            [".github/workflows/tests.yml"] = "name: Tests\n",
            ["Dockerfile"] = "FROM alpine\n",
            ["LICENSE"] = "MIT\n",
            ["docs/adr/0001-release-tag-from-toc-interface.md"] = "# ADR\n",
            ["scripts/package.sh"] = "#!/bin/sh\n",
            ["spec/url_clicker_spec.lua"] = "describe()\n",
        })

        local code = package(dir)

        assert.are.equal(0, code)
        assert.are.same({
            "URLClicker/",
            "URLClicker/README.md",
            "URLClicker/URLClicker.lua",
            "URLClicker/URLClicker.toc",
        }, zipEntries(dir .. "/URLClicker.zip"))
        assert.are.equal(toc, zipFile(dir .. "/URLClicker.zip", "URLClicker/URLClicker.toc"))
        assert.are.equal("-- addon code\n", zipFile(dir .. "/URLClicker.zip", "URLClicker/URLClicker.lua"))
        assert.are.equal("# URL Clicker\n", zipFile(dir .. "/URLClicker.zip", "URLClicker/README.md"))
    end)

    it("replaces a URLClicker.zip left by an earlier run instead of adding to it", function()
        local dir = addonFolder(tocWith("## Interface: 120107"))
        writeFile(dir .. "/stale.txt", "old\n")
        shell("cd " .. quote(dir) .. " && zip -q URLClicker.zip stale.txt")

        package(dir)

        assert.are.same({
            "URLClicker/",
            "URLClicker/README.md",
            "URLClicker/URLClicker.lua",
            "URLClicker/URLClicker.toc",
        }, zipEntries(dir .. "/URLClicker.zip"))
    end)

    local unreadable = {
        ["no Interface line"] = { toc = tocWith("## Notes: no interface here"), says = "no ## Interface: line" },
        ["several Interface values"] = { toc = tocWith("## Interface: 120105, 120107"), says = "120105, 120107" },
        ["two Interface lines"] = {
            toc = tocWith("## Interface: 120105\n## Interface: 120107"),
            says = "more than one ## Interface: line",
        },
        ["a dotted version"] = { toc = tocWith("## Interface: 12.1.7"), says = "12.1.7" },
        ["a five-digit number"] = { toc = tocWith("## Interface: 30400"), says = "30400" },
        ["an empty Interface line"] = { toc = tocWith("## Interface:"), says = "## Interface:" },
    }
    for name, case in pairs(unreadable) do
        it("fails with a clear message and builds no zip for a toc with " .. name, function()
            local dir = addonFolder(case.toc)

            local code, stdout, stderr = package(dir)

            assert.are_not.equal(0, code)
            assert.are.equal("", stdout)
            assert.truthy(stderr:find(case.says, 1, true), "stderr was: " .. stderr)
            assert.is_false(fileExists(dir .. "/URLClicker.zip"))
        end)
    end
end)
