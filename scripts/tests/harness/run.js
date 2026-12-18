/* Dossier overflow harness driver (Node + fengari Lua 5.3).
 *
 * Loads the real addon Lua files with the WoW-emulation prelude, then runs
 * harness.lua:
 *
 *   node scripts/tests/harness/run.js [--expect=bug|fixed]
 *
 * --expect=bug    2.3.0 behaviour: the fishing section must overflow naming
 *                 716641504673 and the full export must fail the same way.
 * --expect=fixed  fixed behaviour: every section formats, the TRP3 profile
 *                 links through TRP3_Profiles, and the boundary values
 *                 render as exact decimal strings. (default)
 *
 * Needs: npm install --prefix scripts/tests/harness (once; fengari only).
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const REPO = path.resolve(__dirname, "..", "..", "..");
const HARNESS_DIR = __dirname;
const ADDON_DIR = path.join(REPO, "addon", "Dossier");

const ADDON_FILES = [
    "Constants.lua",
    "Features.lua",
    "Utils.lua",
    "Core.lua",
    "Data/CharacterStats.lua",
    "Data/Skills.lua",
    "Data/AuctionPrices.lua",
    "Data/AuctionAdvice.lua",
    "Data/Biography.lua",
    "Data/GoldTracker.lua",
    "Data/RoleplayProfile.lua",
    "Data/CollectionSummary.lua",
    "Data/FishingLog.lua",
    "Data/DungeonJournal.lua",
    "Data/QuestJourney.lua",
    "Data/Session.lua",
    "Data/Ledger.lua",
    "Data/Readiness.lua",
    "Companions/Registry.lua",
    "Companions/KillDex.lua",
    "Companions/Altoholic.lua",
    "Companions/Auctionator.lua",
    "Companions/NovaInstanceTracker.lua",
    "Companions/TalentsForever.lua",
    "Companions/PriceTracker.lua",
    "Companions/KerzoGold.lua",
    "Companions/TotalRP3.lua",
    "Companions/AllTheThings.lua",
    "Companions/FishingLog.lua",
    "Companions/DungeonJournal.lua",
    "Companions/Questie.lua",
    "UI/Theme.lua",
    "UI/AuctionView.lua",
    "Formatters/TextFormatter.lua",
];

function readText(filePath) {
    return fs.readFileSync(filePath, "utf8");
}

function dostringOrDie(L, src, what) {
    const status = lauxlib.luaL_loadstring(L, to_luastring(src));
    if (status !== lua.LUA_OK) {
        console.error("FAILED " + what + " (compile): " + to_jsstring(lua.lua_tostring(L, -1)));
        process.exit(2);
    }
    const callStatus = lua.lua_pcall(L, 0, 0, 0);
    if (callStatus !== lua.LUA_OK) {
        console.error("FAILED " + what + " (run): " + to_jsstring(lua.lua_tostring(L, -1)));
        process.exit(2);
    }
}

function main() {
    let expect = "fixed";
    for (const arg of process.argv.slice(2)) {
        if (arg === "--expect=bug" || arg === "bug") {
            expect = "bug";
        } else if (arg === "--expect=fixed" || arg === "fixed") {
            expect = "fixed";
        }
    }

    const L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(L);

    dostringOrDie(L, "NS = { state = {}, modules = {} }", "init NS");
    dostringOrDie(L, 'EXPECT = "' + expect + '"', "init EXPECT");
    dostringOrDie(
        L,
        "__run = function(src, name) local fn = assert(load(src, name)); return fn('Dossier', NS) end",
        "init loader"
    );

    dostringOrDie(L, readText(path.join(HARNESS_DIR, "wowemu.lua")), "wowemu");
    dostringOrDie(L, readText(path.join(HARNESS_DIR, "fixtures-orinis.lua")), "fixtures");

    for (const name of ADDON_FILES) {
        lua.lua_getglobal(L, "__run");
        lua.lua_pushstring(L, to_luastring(readText(path.join(ADDON_DIR, name))));
        lua.lua_pushstring(L, to_luastring(name));
        const status = lua.lua_pcall(L, 2, 0, 0);
        if (status !== lua.LUA_OK) {
            console.error("LOAD FAILED: " + name + ": " + to_jsstring(lua.lua_tostring(L, -1)));
            process.exit(2);
        }
        console.log("loaded " + name);
    }

    dostringOrDie(L, readText(path.join(HARNESS_DIR, "harness.lua")), "harness");

    lua.lua_getglobal(L, "HARNESS_FAILED");
    const failed = lua.lua_tointeger(L, -1);
    console.log("harness failed checks: " + failed);
    process.exit(failed > 0 ? 1 : 0);
}

main();
