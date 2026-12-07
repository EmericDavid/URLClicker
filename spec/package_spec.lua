-- The packaging script, driven as a black box the way the release workflow and the
-- maintainer run it: `sh scripts/package.sh <addon-dir>` prints the Release tag and
-- writes <addon-dir>/URLClicker.zip.

local SCRIPT = "scripts/package.sh"

-- What players get: one URLClicker/ folder with only the addon's three files, README.md
-- cut down to its player part.
local SHIPPED_ENTRIES = {
    "URLClicker/",
    "URLClicker/README.md",
    "URLClicker/URLClicker.lua",
    "URLClicker/URLClicker.toc",
}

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

local addonFolders = {}

after_each(function()
    for _, dir in ipairs(addonFolders) do
        shell("rm -rf " .. quote(dir))
    end
    addonFolders = {}
end)

-- The line in README.md after which everything is for developers and stays out of the zip.
local PLAYER_README_END = "<!-- End of the player README -->"

-- A README.md with a player part and, past the marker, a developer part.
local function readme(playerPart, developerPart)
    return playerPart .. "\n" .. PLAYER_README_END .. "\n\n" .. developerPart
end

local DEVELOPER_PART = "## Running the tests\n\n```\ndocker compose run --rm --build tests\n```\n"

-- A throwaway addon folder: the three shipped files plus whatever `extras` holds
-- (path -> contents, which may replace README.md), with `toc` as URLClicker.toc.
local function addonFolder(toc, extras)
    local dir = shell("mktemp -d"):gsub("%s+$", "")
    table.insert(addonFolders, dir)
    writeFile(dir .. "/URLClicker.toc", toc)
    writeFile(dir .. "/URLClicker.lua", "-- addon code\n")
    writeFile(dir .. "/README.md", readme("# URL Clicker\n", DEVELOPER_PART))
    for path, contents in pairs(extras or {}) do
        shell("mkdir -p " .. quote(dir .. "/" .. (path:match("^(.*)/") or ".")))
        writeFile(dir .. "/" .. path, contents)
    end
    return dir
end

-- Runs the script on `dir`; returns its exit code, stdout and stderr.
local function runPackagingScript(dir)
    local out, err = dir .. "/.stdout", dir .. "/.stderr"
    local code = shell("sh " .. SCRIPT .. " " .. quote(dir) .. " >" .. quote(out)
        .. " 2>" .. quote(err) .. "; echo $?")
    local stdout, stderr = readFile(out), readFile(err)
    os.remove(out)
    os.remove(err)
    return tonumber(code), stdout, stderr
end

local function zipIn(dir)
    return dir .. "/URLClicker.zip"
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

-- Leaves a URLClicker.zip in `dir` as an earlier run would have, holding stale.txt.
local function leaveOldZip(dir)
    writeFile(dir .. "/stale.txt", "old\n")
    shell("cd " .. quote(dir) .. " && zip -q URLClicker.zip stale.txt")
end

local function tocWith(interfaceLine)
    return interfaceLine .. "\n## Title: URL Clicker\n## Version: 1.2.0\n\nURLClicker.lua\n"
end

describe("The packaging script", function()
    it("prints the Release tag 12.1.7 for a toc declaring Interface 120107", function()
        local code, stdout = runPackagingScript(addonFolder(tocWith("## Interface: 120107")))

        assert.are.equal(0, code)
        assert.are.equal("12.1.7\n", stdout)
    end)

    it("prints the Release tag 12.1.7 for the repository's own toc", function()
        local code, stdout = runPackagingScript(addonFolder(readFile("URLClicker.toc")))

        assert.are.equal(0, code)
        assert.are.equal("12.1.7\n", stdout)
    end)

    it("drops leading zeros from each part of the tag", function()
        local _, zeroMinor = runPackagingScript(addonFolder(tocWith("## Interface: 120005")))
        local _, zeroPatch = runPackagingScript(addonFolder(tocWith("## Interface: 110200")))

        assert.are.equal("12.0.5\n", zeroMinor)
        assert.are.equal("11.2.0\n", zeroPatch)
    end)

    it("reads a toc saved with Windows line endings", function()
        local windowsToc = tocWith("## Interface: 120107"):gsub("\n", "\r\n")
        local code, stdout = runPackagingScript(addonFolder(windowsToc))

        assert.are.equal(0, code)
        assert.are.equal("12.1.7\n", stdout)
    end)

    it("reads a toc saved as UTF-8 with a byte order mark", function()
        local code, stdout = runPackagingScript(addonFolder("\239\187\191" .. tocWith("## Interface: 120107")))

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

        local code = runPackagingScript(dir)

        assert.are.equal(0, code)
        assert.are.same(SHIPPED_ENTRIES, zipEntries(zipIn(dir)))
        assert.are.equal(toc, zipFile(zipIn(dir), "URLClicker/URLClicker.toc"))
        assert.are.equal("-- addon code\n", zipFile(zipIn(dir), "URLClicker/URLClicker.lua"))
        assert.are.equal("# URL Clicker\n", zipFile(zipIn(dir), "URLClicker/README.md"))
    end)

    it("ships only the player part of README.md, cut before the marker and its blank lines", function()
        local playerPart = "# URL Clicker\n\nClick a URL in chat.\n\n## Options\n\n- **Link Colour**\n"
        local dir = addonFolder(tocWith("## Interface: 120107"), { ["README.md"] = readme(playerPart, DEVELOPER_PART) })

        local code = runPackagingScript(dir)

        assert.are.equal(0, code)
        assert.are.equal(playerPart, zipFile(zipIn(dir), "URLClicker/README.md"))
    end)

    it("drops whitespace-only lines just before the marker but keeps those inside the player part", function()
        local dir = addonFolder(tocWith("## Interface: 120107"), {
            ["README.md"] = readme("# URL Clicker\n  \nClick a URL.\n \t\n", DEVELOPER_PART),
        })

        runPackagingScript(dir)

        assert.are.equal("# URL Clicker\n  \nClick a URL.\n", zipFile(zipIn(dir), "URLClicker/README.md"))
    end)

    it("keeps Windows line endings in the player part of README.md", function()
        local readmeText = readme("# URL Clicker\n\nClick a URL.\n", DEVELOPER_PART):gsub("\n", "\r\n")
        local dir = addonFolder(tocWith("## Interface: 120107"), { ["README.md"] = readmeText })

        local code = runPackagingScript(dir)

        assert.are.equal(0, code)
        assert.are.equal("# URL Clicker\r\n\r\nClick a URL.\r\n", zipFile(zipIn(dir), "URLClicker/README.md"))
    end)

    it("ships the repository's own README without its Docker instructions", function()
        local dir = addonFolder(tocWith("## Interface: 120107"), { ["README.md"] = readFile("README.md") })

        local code = runPackagingScript(dir)

        assert.are.equal(0, code)
        local shipped = zipFile(zipIn(dir), "URLClicker/README.md")
        assert.truthy(shipped:find("## Options", 1, true))
        assert.falsy(shipped:lower():find("docker", 1, true))
        assert.falsy(shipped:find(PLAYER_README_END, 1, true))
    end)

    local badReadmes = {
        ["no end marker"] = { readme = "# URL Clicker\n\n" .. DEVELOPER_PART, says = "no line reading exactly '" .. PLAYER_README_END },
        ["two end markers"] = {
            readme = readme(readme("# URL Clicker\n", "## Options\n"), DEVELOPER_PART),
            says = "more than one '" .. PLAYER_README_END,
        },
    }
    for name, case in pairs(badReadmes) do
        it("fails with a clear message and builds no zip for a README.md with " .. name, function()
            local dir = addonFolder(tocWith("## Interface: 120107"), { ["README.md"] = case.readme })
            leaveOldZip(dir)

            local code, stdout, stderr = runPackagingScript(dir)

            assert.are_not.equal(0, code)
            assert.are.equal("", stdout)
            assert.truthy(stderr:find(case.says, 1, true), "stderr was: " .. stderr)
            assert.is_false(fileExists(zipIn(dir)))
        end)
    end

    it("replaces a URLClicker.zip left by an earlier run instead of adding to it", function()
        local dir = addonFolder(tocWith("## Interface: 120107"))
        leaveOldZip(dir)

        runPackagingScript(dir)

        assert.are.same(SHIPPED_ENTRIES, zipEntries(zipIn(dir)))
    end)

    it("removes a URLClicker.zip left by an earlier run when the toc cannot be read", function()
        local dir = addonFolder(tocWith("## Interface: 12.1.7"))
        leaveOldZip(dir)

        local code = runPackagingScript(dir)

        assert.are_not.equal(0, code)
        assert.is_false(fileExists(zipIn(dir)))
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
        ["a zero major version"] = { toc = tocWith("## Interface: 001200"), says = "001200" },
        ["an empty Interface line"] = { toc = tocWith("## Interface:"), says = "## Interface:" },
    }
    for name, case in pairs(unreadable) do
        it("fails with a clear message and builds no zip for a toc with " .. name, function()
            local dir = addonFolder(case.toc)

            local code, stdout, stderr = runPackagingScript(dir)

            assert.are_not.equal(0, code)
            assert.are.equal("", stdout)
            assert.truthy(stderr:find(case.says, 1, true), "stderr was: " .. stderr)
            assert.is_false(fileExists(zipIn(dir)))
        end)
    end
end)
