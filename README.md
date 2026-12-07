# URL Clicker is a handy addon for World of Warcraft that enhances your chat experience by making **URLs clickable**. 

Say goodbye to the hassle of manually typing URL from chat messages. With URL Clicker, **simply click on any URL** shared in your chat and you can **directly copy it**. 

This addon automatically detects and formats URLs, allowing you to quickly access external links without interrupting your gameplay.  
  
If you have any bug, you can post a comment (with [BugSack](https://www.curseforge.com/wow/addons/bugsack) and [BugGrabber](https://www.curseforge.com/wow/addons/bug-grabber)) or add me on discord (mereci)

## Close after copy

When you click a link in chat, the Copy Box opens with the URL selected. Press **Ctrl+C** (or **Ctrl+X**; **Cmd+C** and **Cmd+X** on a Mac) and the box **closes by itself** once the URL is copied, so you can paste it straight into your browser. Escape still closes the box as before.

This is **on by default**. To keep the box open after copying, untick **Close after copy** at the bottom-left of the Copy Box, or in the options below. Both checkboxes always show the same setting.

## Options

Open **Esc > Options > AddOns > URL Clicker**:

- **Link Colour**: click the colour square to choose the colour of links with WoW's colour picker (Cancel keeps your previous colour). **Reset to default** puts back the original green. Only new chat messages use the new colour; links already in chat keep theirs.
- **Close after copy**: the same setting as the checkbox on the Copy Box.

Both settings are saved for your whole account, so every character uses them.

<!-- End of the player README -->

## Running the tests

The tests run with [busted](https://lunarmodules.github.io/busted/) on Lua 5.1 inside a small Docker image, so nothing else needs to be installed. [Docker Desktop](https://www.docker.com/products/docker-desktop/) (or Docker Engine on Linux) must be running. From the repository root, run this one command:

```
docker compose run --rm --build tests
```

This builds the test image if needed (reusing its cache otherwise), runs the whole suite in `spec/` against the working tree and exits non-zero if any test fails. The "Tests" GitHub workflow runs the same command.

## Packaging a release

`scripts/package.sh` builds the zip uploaded to CurseForge and works out the release tag from the toc's `## Interface:` line (`120107` → `12.1.7`). To run it locally in the same Docker image, from the repository root:

```
docker compose run --rm --build package
```

It prints the tag and writes `URLClicker.zip` at the repository root, holding a single `URLClicker/` folder with `README.md`, `URLClicker.lua` and `URLClicker.toc`. The zip's `README.md` is the player part of this file only: everything up to the `<!-- End of the player README -->` line, which sits just before "Running the tests". Keep player-facing sections above that line. If the Interface line is missing or is not one six-digit number, or this file does not hold that end line exactly once, it exits non-zero with the reason and builds no zip.

To publish, run the "Release" GitHub workflow from `main` (Actions > Release > Run workflow) with the release notes. It runs the tests and this script. With "Dry run" ticked (the default), it only uploads `URLClicker.zip` as a workflow artifact for checking. Unticked, it tags the commit with the tag above and creates the GitHub Release with the notes and the zip, unless that tag or Release already exists. The zip is then uploaded to CurseForge by hand.
