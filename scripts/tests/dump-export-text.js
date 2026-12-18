/* Byte-identity dump driver (Dossier 4.1 test plan).
 *
 * Builds a fixed, fixture-only export from an addon tree and writes the
 * text to a file, so test-byte-identity.ps1 can diff the v4.0.0 tree
 * against the working tree. Only collectors that run cleanly on the
 * shared harness stubs are used, and the advice switch stays off:
 * the untouched sections must render byte-for-byte identically, with
 * the only differences being the version line and the new identity
 * header line.
 *
 *   node scripts/tests/dump-export-text.js --addon=<dir> --out=<file>
 */

"use strict";

const fs = require("fs");
const path = require("path");

const REPO = path.resolve(__dirname, "..", "..");
const HARNESS_DIR = path.join(REPO, "scripts", "tests", "harness");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(path.join(HARNESS_DIR, "node_modules", "fengari"));

function argValue(name) {
    const prefix = "--" + name + "=";
    for (const arg of process.argv.slice(2)) {
        if (arg.startsWith(prefix)) {
            return arg.slice(prefix.length);
        }
    }
    return null;
}

const ADDON_DIR = argValue("addon") || path.join(REPO, "addon", "Dossier");
const OUT_FILE = argValue("out");

if (!OUT_FILE) {
    console.error("usage: node dump-export-text.js --addon=<dir> --out=<file>");
    process.exit(2);
}

const ADDON_FILES = [
    "Constants.lua",
    "Features.lua",
    "Utils.lua",
    "Core.lua",
    "Data/Location.lua",
    "Data/CharacterStats.lua",
    "Data/Skills.lua",
    "Data/Currencies.lua",
    "Data/AuctionAdvice.lua",
    "Companions/Registry.lua",
    "Companions/PriceTracker.lua",
    "Formatters/TextFormatter.lua",
];

function readText(filePath) {
    return fs.readFileSync(filePath, "utf8");
}

function main() {
    const L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(L);

    function run(src, what) {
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

    run("NS = { state = {}, modules = {} }", "init NS");
    run("__run = function(src, name) local fn = assert(load(src, name)); return fn('Dossier', NS) end", "init loader");
    run(readText(path.join(HARNESS_DIR, "wowemu.lua")), "wowemu");
    run(readText(path.join(HARNESS_DIR, "fixtures-orinis.lua")), "fixtures");

    for (const name of ADDON_FILES) {
        const full = path.join(ADDON_DIR, name);
        if (!fs.existsSync(full)) {
            console.error("SKIP missing file (old tree): " + name);
            continue;
        }
        lua.lua_getglobal(L, "__run");
        lua.lua_pushstring(L, to_luastring(readText(full)));
        lua.lua_pushstring(L, to_luastring(name));
        const status = lua.lua_pcall(L, 2, 0, 0);
        if (status !== lua.LUA_OK) {
            console.error("LOAD FAILED: " + name + ": " + to_jsstring(lua.lua_tostring(L, -1)));
            process.exit(2);
        }
    }

    // Saved tables: advice stays off (opt-in default), like a 4.0.0 user.
    run("DossierDB = { features = {} }", "init account db");
    run("DossierDBChar = { selectedSections = {} }", "init char db");
    run("NS.state.db = DossierDBChar", "link char db");

    // One export with every dumped section on, one with a subset on.
    // Identity is attached the way Commands.BuildExportData does, so the
    // dump exercises the same header path as the game.
    const dump = `
        local function tryCollect(module, key)
            if not module or type(module.Collect) ~= "function" then
                return nil
            end
            local ok, result = pcall(module.Collect, module)
            if ok and type(result) == "table" then
                return result
            end
            return nil
        end
        local data = {}
        data.location = tryCollect(NS.Data.Location, "location")
        data.character_stats = tryCollect(NS.Data.CharacterStats, "character_stats")
        data.currencies = tryCollect(NS.Data.Currencies, "currencies")
        data.skills = tryCollect(NS.Data.Skills, "skills")
        data.auction_advice = tryCollect(NS.Data.AuctionAdvice, "auction_advice")
        if NS.Data.CharacterStats and type(NS.Data.CharacterStats.Identity) == "function" then
            local ok, ident = pcall(NS.Data.CharacterStats.Identity, NS.Data.CharacterStats)
            if ok and type(ident) == "table" then
                data.identity = ident
            end
        end
        local T = NS.Formatters.TextFormatter
        local keys = { "location", "character_stats", "currencies", "skills", "auction_advice" }
        local function selectAll()
            local s = {}
            for _, k in ipairs(keys) do s[k] = true end
            return s
        end
        OUT_FULL = T:Build(selectAll(), data)
        OUT_SUBSET = T:Build({ currencies = true, skills = true }, data)
    `;
    run(dump, "build dumps");

    lua.lua_getglobal(L, "OUT_FULL");
    const full = to_jsstring(lua.lua_tostring(L, -1));
    lua.lua_pop(L, 1);
    lua.lua_getglobal(L, "OUT_SUBSET");
    const subset = to_jsstring(lua.lua_tostring(L, -1));
    lua.lua_pop(L, 1);

    fs.writeFileSync(OUT_FILE, "=== FULL ===\n" + full + "\n=== SUBSET ===\n" + subset + "\n");
    console.log("wrote " + OUT_FILE);
}

main();
