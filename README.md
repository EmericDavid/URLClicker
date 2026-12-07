# URL Clicker is a handy addon for World of Warcraft that enhances your chat experience by making **URLs clickable**. 

Say goodbye to the hassle of manually typing URL from chat messages. With URL Clicker, **simply click on any URL** shared in your chat and you can **directly copy it**. 

This addon automatically detects and formats URLs, allowing you to quickly access external links without interrupting your gameplay.  
  
If you have any bug, you can post a comment (with [BugSack](https://www.curseforge.com/wow/addons/bugsack) and [BugGrabber](https://www.curseforge.com/wow/addons/bug-grabber)) or add me on discord (mereci)

## Running the tests

The tests run with [busted](https://lunarmodules.github.io/busted/) on Lua 5.1 inside a small Docker image, so only Docker is needed. From the repository root:

```
docker compose run --rm --build tests
```

This builds the test image if needed (reusing its cache otherwise), runs the whole suite in `spec/` against the working tree and exits non-zero if any test fails. The "Tests" GitHub workflow runs the same command.

## Packaging a release

`scripts/package.sh` builds the zip uploaded to CurseForge and works out the release tag from the toc's `## Interface:` line (`120107` → `12.1.7`). To run it locally in the same Docker image, from the repository root:

```
docker compose run --rm --build package
```

It prints the tag and writes `URLClicker.zip` at the repository root, holding a single `URLClicker/` folder with `README.md`, `URLClicker.lua` and `URLClicker.toc`. If the Interface line is missing or is not one six-digit number, it exits non-zero with the reason and builds no zip.

To publish, run the "Release" GitHub workflow from `main` (Actions > Release > Run workflow) with the release notes. It runs the tests and this script. With "Dry run" ticked (the default), it only uploads `URLClicker.zip` as a workflow artifact for checking. Unticked, it tags the commit with the tag above and creates the GitHub Release with the notes and the zip, unless that tag or Release already exists. The zip is then uploaded to CurseForge by hand.
