/* Dossier Hardcore check harness (Node + fengari Lua 5.3).
 *
 * Loads the real DossierHardcore Lua files with the WoW-emulation prelude,
 * then runs hardcore-harness.lua fixtures against the pure check logic:
 *
 *   node scripts/tests/harness/run-hardcore.js
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const REPO = path.resolve(__dirname, "..", "..", "..");
const HARNESS_DIR = __dirname;
const ADDON_DIR = path.join(REPO, "addon", "DossierHardcore");

const ADDON_FILES = [
    "Zones.lua",
    "Consumables.lua",
    "Guide.lua",
    "Mode.lua",
    "Fallen.lua",
    "CloseCalls.lua",
    "LongLife.lua",
    "Deathlog.lua",
    "DeathlogHistory.lua",
    "Checks.lua",
    "Collect.lua",
    "Danger.lua",
    "Guardian.lua",
    "PromptBuilder.lua",
    "Export.lua",
    "Register.lua",
    "HardcoreTab.lua",
    "Events.lua",
    "Core.lua",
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
    const L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(L);

    dostringOrDie(L, "NS = { state = {}, modules = {} }", "init NS");
    dostringOrDie(
        L,
        "__run = function(src, name) local fn = assert(load(src, name)); return fn('DossierHardcore', NS) end",
        "init loader"
    );

    dostringOrDie(L, readText(path.join(HARNESS_DIR, "wowemu.lua")), "wowemu");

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

    dostringOrDie(L, readText(path.join(HARNESS_DIR, "hardcore-harness.lua")), "harness");

    lua.lua_getglobal(L, "HARNESS_FAILED");
    const failed = lua.lua_tointeger(L, -1);
    console.log("harness failed checks: " + failed);
    process.exit(failed > 0 ? 1 : 0);
}

main();
