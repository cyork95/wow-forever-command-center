// Site UX pass: global character picker, no House tab, no per-tab pickers.
// Run: node scripts/tests/test-site-ux.mjs
// Static asserts on command-center/index.html (showcase) and the root
// Dossier page, plus vm asserts against assets/app.js with a
// fake DOM and synthetic fixtures only.

import { readFileSync, existsSync } from "node:fs";
import vm from "node:vm";
import path from "node:path";
import { fileURLToPath } from "node:url";

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");

let failures = 0;
function assert(condition, message) {
  if (!condition) {
    failures += 1;
    console.error(`ASSERT FAILED: ${message}`);
  } else {
    console.log(`ok - ${message}`);
  }
}

function textOf(node) {
  if (node == null) return "";
  if (typeof node === "string") return node;
  let out = node._text || "";
  for (const kid of node.children || []) out += textOf(kid);
  return out;
}

function makeNode(tag) {
  return {
    tag, children: [], attrs: {}, _text: "", handlers: {},
    className: "", value: "", hidden: false, tabIndex: 0,
    style: { setProperty() {} }, dataset: {},
    get options() { return this.children; },
    get textContent() { return textOf(this); },
    set textContent(v) { this._text = String(v); this.children = []; },
    setAttribute(k, v) { this.attrs[k] = String(v); },
    getAttribute(k) { return this.attrs[k]; },
    addEventListener(type, fn) { this.handlers[type] = fn; },
    append(...kids) { for (const k of kids.flat(9)) if (k) this.children.push(k); },
    replaceChildren(...kids) { this.children = kids.flat(9).filter(Boolean); },
  };
}

// Static markup: one header picker above the tab bar; house and per-tab
// pickers gone.
const html = readFileSync(path.join(repo, "command-center", "index.html"), "utf8");
assert(html.includes('id="character-picker"'), "header carries the global character picker");
assert(html.indexOf("<header") < html.indexOf('id="character-picker"')
  && html.indexOf('id="character-picker"') < html.indexOf('<nav class="tabs"'),
  "picker sits in the header above the tab bar");
assert(html.includes('id="tab-journal"') && html.includes('id="panel-journal"') && html.includes('id="journal-list"'),
  "journal tab button, panel, and list in markup");
assert(/data-tab="roster"[^>]*>Bio</.test(html), "first tab label reads Bio");
assert(!html.includes("tab-house") && !html.includes("panel-house") && !html.includes('data-tab="house"'),
  "no house tab button or panel in markup");
assert(/data-tab="map"[^>]*>Map</.test(html), "map tab button is last with label Map");
assert(html.indexOf('data-tab="guild"') < html.indexOf('data-tab="map"'), "map tab button sits after guild");
assert(html.includes('id="panel-map"'), "map panel in markup");
assert(html.includes("Azeroth, whole"), "map intro line present");
assert(html.includes('href="https://mapgenie.io/world-of-warcraft-forever/maps/azeroth"'), "map link points at MapGenie Azeroth");
assert(html.includes('<iframe class="map-frame" src="https://mapgenie.io/world-of-warcraft-forever/maps/azeroth?embed=light"'), "map iframe carries the exact embed src");
for (const id of ["prof-character", "quest-character", "macro-character", "alto-character"]) {
  assert(!html.includes(`id="${id}"`), `per-tab select ${id} removed from markup`);
}
assert(html.includes('data-base="../"'), "showcase script tag declares the subfolder base");
assert(html.includes('href="../"'), "showcase links back to the root Dossier page");

// Root page: Dossier landing only — no picker, no showcase script, with
// cross-links to the showcase and the download.
const rootHtml = readFileSync(path.join(repo, "index.html"), "utf8");
assert(!rootHtml.includes('id="character-picker"'), "root Dossier page carries no character picker");
assert(!rootHtml.includes("assets/app.js"), "root Dossier page loads no showcase script");
assert(!rootHtml.includes('data-tab="roster"'), "root Dossier page carries no showcase tabs");
assert(rootHtml.includes('href="command-center/"'), "root page links to the showcase");
assert(rootHtml.includes("Download Dossier on CurseForge"), "root page keeps the download CTA");
assert(rootHtml.includes("<nav"), "root page carries the shared site nav");
assert(rootHtml.split("<h1").length - 1 === 1, "root page carries one h1");
assert(!rootHtml.includes("<h2>Dossier</h2>"), "no second Dossier heading on the root page");
assert(rootHtml.includes("assets/dossier-emblem.png"), "hero carries the emblem brand mark");
assert(rootHtml.indexOf("assets/dossier-export-window.png") > -1
  && rootHtml.indexOf("assets/dossier-export-window.png") < rootHtml.indexOf('id="how"'),
  "product shot leads, ahead of the closing section");
assert(rootHtml.includes("Numbers and hunts come from addon exports"), "footer closing line stays");

// vm harness with fake DOM.
const source = readFileSync(path.join(repo, "assets", "app.js"), "utf8");
const stripped = source.replace(/\nmain\(\);\s*$/, "");
assert(stripped !== source, "main() auto-run stripped for vm load");

function makeStore(seed) {
  const data = { ...(seed || {}) };
  return {
    getItem: (key) => (key in data ? data[key] : null),
    setItem: (key, value) => { data[key] = String(value); },
    removeItem: (key) => { delete data[key]; },
    data,
  };
}
const requestedIds = [];
const byId = new Map();
const document = {
  createElement: (tag) => makeNode(tag),
  createTextNode: (t) => String(t),
  getElementById: (id) => {
    requestedIds.push(id);
    if (!byId.has(id)) byId.set(id, makeNode("div"));
    return byId.get(id);
  },
  querySelectorAll: () => [],
  querySelector: () => makeNode("div"),
};
const localStorage = makeStore();
const location = { href: "http://example.invalid/", hash: "" };
const history = { replaceState() {} };
const context = vm.createContext({ localStorage, document, location, history, URL, fetch: async () => { throw new Error("no fetch in test"); }, console });
vm.runInContext(stripped, context, { filename: "app.js" });

const ux = vm.runInContext(`({
  TABS, state, selectCharacter, selectedCharacter, showTab, render, renderAltoholic, loadStore, renderBio, launchStripText, renderLaunchStrip, renderLaunch, renderGuild, setTasksOpen, loadUi, renderTasksPanel, renderPortrait, renderOverview, renderGallery, galleryShots, renderGuides, guideWho, dayOfYear, characterOfDay, scanFor, professionCoverage, renderCharacterOfDay, renderProfCoverage, rosterFilterValues, rosterVisible, applyRosterFilter, renderRosterFilter, renderJourneySpotlight, renderGuildGlance, journeyQuestTotal,
})`, context);

function seedRoster() {
  ux.state.characters = [
    { id: "fixturin", name: "Fixturin Testmend", race: "Night Elf", className: "Druid", spec: "Test", professions: [], roles: [] },
    { id: "sorinis", name: "Sorinis Testmend", race: "Night Elf", className: "Druid", spec: "Test", professions: [], roles: [] },
  ];
  ux.state.selected = "fixturin";
  ux.state.checklist = [];
  ux.state.macros = [
    { id: "m-shared", name: "Shared Fixture", scope: "shared", lines: [] },
    { id: "m-sorinis", name: "Sorinis Fixture", scope: "character", character: "sorinis", lines: [] },
  ];
  ux.state.publicChars = { characters: [{ name: "Fixturin Testmend", professions: [{ name: "Mining", current: 10, max: 75 }] }] };
  vm.runInContext("attCache = null;", context);
}

// Tab list: house gone, order kept; overview, gallery, guides sit before map.
assert(!ux.TABS.includes("house"), "TABS drops house");
assert(ux.TABS.join(",") === "roster,hunts,journey,journal,mail,altoholic,professions,lockouts,dungeons,quests,macros,guild,overview,gallery,guides,map",
  "overview, gallery, and guides appended before map, prior tabs keep their relative order");

// Tab bar invariant (tab-grid-fix): the desktop .tabs grid must fit every
// tab button in one row without hard-coding the tab count, so adding a tab
// can never silently re-wrap the bar the way repeat(10, ...) did at 11 tabs.
const css = readFileSync(path.join(repo, "assets", "site.css"), "utf8");
const firstMedia = css.indexOf("@media");
const desktopCss = firstMedia === -1 ? css : css.slice(0, firstMedia);
const desktopTabs = desktopCss.match(/\.tabs\s*\{([^}]*)\}/);
assert(desktopTabs, "desktop .tabs rule found outside media queries");
assert(!/repeat\s*\(\s*\d+/.test(desktopTabs[1]),
  "desktop .tabs grid does not hard-code a column count");
assert(/auto-fit|auto-fill/.test(desktopTabs[1]),
  "desktop .tabs grid fits every tab in one row regardless of count");
assert(css.includes("body.dossier-page section.wrap"),
  "Dossier landing separates its sections from the footer in CSS");
const tabButtons = html.match(/<button[^>]*class="tab"[^>]*>/g) || [];
assert(tabButtons.length > 0 && tabButtons.length === ux.TABS.length,
  `tab button count in markup (${tabButtons.length}) matches TABS (${ux.TABS.length})`);
assert(html.includes('id="tab-overview"') && html.includes('id="panel-overview"') && html.includes('id="overview-cards"'),
  "overview tab button, panel, and cards in markup");
assert(html.includes('id="tab-gallery"') && html.includes('id="panel-gallery"') && html.includes('id="gallery-groups"'),
  "gallery tab button, panel, and groups in markup");
assert(html.indexOf('data-tab="gallery"') < html.indexOf('data-tab="guides"'), "gallery sits before guides");
assert(html.indexOf('data-tab="guides"') < html.indexOf('data-tab="map"'), "guides sits before map");
assert(html.indexOf('data-tab="overview"') < html.indexOf('data-tab="gallery"'), "overview sits before gallery");
assert(html.includes('id="tab-guides"') && html.includes('id="panel-guides"') && html.includes('id="guides-groups"'),
  "guides tab button, panel, and groups in markup");

// Gallery (#85) renders only processed shots, held ones excluded, grouped by who.
seedRoster();
ux.state.screenshots = [
  { source: "a.jpg", takenAt: "2026-09-19T13:16:06", who: "Wun Testmend", caption: "Dock.", file: "assets/shots/wun/a.jpg" },
  { source: "WoWScrnShot_110426_222414.jpg", takenAt: "2026-11-04T22:24:14", who: "Held Back", caption: "Held.", file: "assets/shots/held/x.jpg" },
  { source: "b.jpg", takenAt: "2026-09-20T10:00:00", who: "Tu Testmend", caption: "", file: "assets/shots/tu/b.jpg" },
];
assert(ux.galleryShots().length === 2, "galleryShots drops the held source");
vm.runInContext('state.galleryWho = "all"; renderGallery();', context);
assert(textOf(byId.get("gallery-note")) === "2 processed captures.", "gallery note counts processed shots");
assert(byId.get("gallery-groups").children.length === 4, "gallery groups one grid per photographer");
vm.runInContext('state.galleryWho = "Wun Testmend"; renderGallery();', context);
assert(byId.get("gallery-groups").children.length === 2, "photographer filter narrows to one group");

// Overview (#86) counts the house from data at render time.
seedRoster();
ux.state.backstories = { fixturin: {}, sorinis: {} };
ux.state.journals = [{ id: "e1" }, { id: "e2" }, { id: "e3" }];
ux.state.checklist = [
  { id: "c1", type: "collection" },
  { id: "g1", type: "gear" },
  { id: "m1", type: "mission" },
];
vm.runInContext("renderOverview();", context);
const overviewText = textOf(byId.get("overview-cards"));
assert(byId.get("overview-cards").children[0].children.length === 4, "overview renders four cards");
assert(overviewText.includes("Characters") && overviewText.includes("Hunts tracked"), "overview cards label roster and hunts");
assert(overviewText.includes("No route data yet"), "overview stays honest with no journey file");

// Guides (#64/#65/#67/#82, #88, #91 + Field Kit #69) render dated notes and links.
seedRoster();
ux.state.guideNotes = [
  { id: "n1", date: "2026-10-26", title: "Racial pass", topics: ["racials"], appliesTo: ["skyrinis"], status: "confirmed", source: "Kaivax", body: ["Wind-Blessed down to 2%."] },
  { id: "n2", date: "2026-10-30", title: "Hotfix datamine", topics: ["patch-notes"], appliesTo: [], status: "unconfirmed", source: "Wowhead", body: ["Not in dev notes."] },
  { id: "n3", date: "2026-11-09", title: "Faire week", topics: ["events"], appliesTo: [], status: "confirmed", source: "Audit", body: ["Elwynn Nov 9-16."] },
  { id: "n4", date: "2026-11-14", title: "Duo costs", topics: ["duo-play"], appliesTo: [], status: "confirmed", source: "Research", body: ["Riding 100g."] },
];
ux.state.guides = [
  { id: "g1", title: "Video guide", url: "https://example.invalid/1", creator: "V", type: "video", topics: [], appliesTo: ["skyrinis"] },
  { id: "g2", title: "Field tool", url: "https://example.invalid/2", creator: "T", type: "tool", topics: ["field-kit"], appliesTo: ["field-kit"] },
];
vm.runInContext("renderGuides();", context);
const guidesText = textOf(byId.get("guides-groups"));
assert(textOf(byId.get("guides-note")) === "4 dated notes, 2 curated links.", "guides note counts notes and links");
assert(byId.get("guides-groups").children.length === 10, "guides render five labeled groups");
assert(guidesText.includes("Racial pass") && guidesText.includes("Unconfirmed"), "guide notes show titles and uncertainty");
assert(guidesText.includes("Hotfix datamine") && guidesText.includes("Wowhead"), "unconfirmed entries carry their source");
assert(guidesText.includes("Field tool") && guidesText.includes("External link"), "field kit links labeled external");
assert(ux.guideWho(["sorinis", "fixturin"]) === "Sorinis Testmend, Fixturin Testmend", "guide owners resolve to roster names");

// Surprise S1: Character of the Day rotates by date; missing facts are omitted.
ux.state.characters = [
  { id: "a", name: "A Testmend", race: "Night Elf", className: "Druid", spec: "Feral", professions: ["Mining"] },
  { id: "b", name: "B Testmend", race: "Human", className: "Warrior", professions: [] },
];
ux.state.publicChars = { characters: [
  { name: "A Testmend", level: 14, professions: [{ name: "Mining", current: 60, max: 150 }] },
] };
assert(ux.dayOfYear(new Date(2026, 0, 1)) === 1, "day-of-year counts Jan 1 as day 1");
assert(ux.characterOfDay(new Date(2026, 0, 1)).id === "b", "day 1 picks index 1 of 2");
assert(ux.characterOfDay(new Date(2026, 0, 2)).id === "a", "day 2 wraps to index 0");
assert(ux.characterOfDay(new Date(2026, 0, 1)).id === ux.characterOfDay(new Date(2026, 0, 1)).id, "same date always picks the same character");
vm.runInContext("renderCharacterOfDay(new Date(2026, 11, 19));", context);
const dayOne = textOf(byId.get("character-of-day"));
assert(dayOne.includes("B Testmend") && dayOne.includes("Warrior"), "spotlight shows the picked character");
assert(!dayOne.includes("Level") && !dayOne.includes("Spec"), "spotlight omits level and spec when the data lacks them");
vm.runInContext("renderCharacterOfDay(new Date(2026, 11, 20));", context);
const dayTwo = textOf(byId.get("character-of-day"));
assert(dayTwo.includes("A Testmend") && dayTwo.includes("Level") && dayTwo.includes("14"), "spotlight shows level when the scan carries it");
assert(dayTwo.includes("Feral") && dayTwo.includes("Mining 60/150"), "spotlight shows spec and ranked profession");

// Surprise S1: coverage grid unions roster names with scan ranks.
vm.runInContext("renderProfCoverage();", context);
const coverage = byId.get("prof-coverage");
assert(textOf(coverage).includes("1 profession across 2 characters. No scan saved yet for B Testmend."), "coverage note counts and names the unscanned");
assert(coverage.children[1].children.length === 1, "one tile per profession present in the data");
assert(textOf(coverage).includes("Mining (1)") && textOf(coverage).includes("A 60/150"), "tile names the holder with rank");

// Surprise S2: roster filter narrows the picker from data-derived options.
assert(html.includes('id="roster-class"') && html.includes('id="roster-role"') && html.includes('id="roster-search"') && html.includes('id="roster-clear"'),
  "roster filter controls in the Bio panel");
ux.state.characters = [
  { id: "a", name: "A Testmend", className: "Druid", roles: ["melee"], professions: [] },
  { id: "b", name: "B Testmend", className: "Warrior", roles: [], professions: [] },
];
ux.state.selected = "a";
ux.state.rosterClass = ""; ux.state.rosterRole = ""; ux.state.rosterQuery = "";
const filterVals = ux.rosterFilterValues();
assert(filterVals.classes.join(",") === "Druid,Warrior" && filterVals.roles.join(",") === "melee",
  "filter options derive from the roster data, never a hard-coded list");
assert(ux.rosterVisible(ux.state.characters[0]) && ux.rosterVisible(ux.state.characters[1]),
  "empty filters show everyone");
vm.runInContext("applyRosterFilter({ rosterClass: 'Warrior' });", context);
assert(byId.get("character-picker").children.length === 1, "class filter narrows the picker to one entry");
assert(ux.state.selected === "b", "selection follows into the visible set");
assert(textOf(byId.get("roster-count")).includes("1 of 2"), "count announces the narrowed roster");
vm.runInContext("applyRosterFilter({ rosterClass: '', rosterRole: 'melee' });", context);
assert(ux.state.selected === "a", "role filter picks the matching entry");
vm.runInContext("applyRosterFilter({ rosterClass: '', rosterRole: '', rosterQuery: 'zzz' });", context);
assert(byId.get("character-picker").children.length === 1, "empty result still renders the no-matches row");
assert(textOf(byId.get("roster-count")).includes("No matches"), "no-matches state says how to recover");
vm.runInContext("applyRosterFilter({ rosterClass: '', rosterRole: '', rosterQuery: '' });", context);
assert(byId.get("character-picker").children.length === 2, "clear restores the full roster");
assert(textOf(byId.get("roster-count")).includes("all 2"), "count announces the full roster");

// Surprise S3: Journey spotlight reads the Skyrinis route data, never an assumed owner.
ux.state.characters = [
  { id: "sky", name: "Sky Testmend", className: "Druid", professions: [] },
  { id: "b", name: "B Testmend", className: "Warrior", professions: [] },
];
ux.state.journey = { character: "sky", zones: [
  { id: "z-one", name: "Zone One", order: 1, quests: [{ name: "Q1" }, { name: "Q2" }], exploration: [], collectibles: [] },
  { id: "z-two", name: "Zone Two", order: 2, quests: [{ name: "Q3" }], exploration: [], collectibles: [] },
]};
assert(ux.journeyQuestTotal() === 3, "quest total counts the route's quest arrays");
vm.runInContext("renderJourneySpotlight();", context);
const spot = textOf(byId.get("journey-spotlight"));
assert(spot.includes("Sky Testmend"), "spotlight names the walker the journey file names");
assert(!spot.includes("Orinis"), "spotlight never claims a journey the data does not hold");
assert(spot.includes("Zone One") && spot.includes("0 of 3") && spot.includes("Quests on the route"),
  "spotlight shows current zone, route progress, and quest count");
ux.state.journey = null;
vm.runInContext("renderJourneySpotlight();", context);
assert(textOf(byId.get("journey-spotlight")).includes("No route data yet"), "spotlight stays honest with no journey file");

// Surprise S3: guild glance carries only name, master, and computed aggregates.
ux.state.guild = { facts: { Guild: "Lament of the Fallen", Founded: "November 4, 2026", "Guild Master": "Malavus Blackwell", "Bank tabs": "x" } };
ux.state.publicChars = { characters: [
  { name: "Sky Testmend", level: 14 },
  { name: "B Testmend", level: 28 },
]};
vm.runInContext("renderGuildGlance();", context);
const glance = textOf(byId.get("guild-glance"));
assert(glance.includes("Lament of the Fallen") && glance.includes("Malavus Blackwell"),
  "guild panel traces name and master to the charter facts");
assert(glance.includes("Members") && glance.includes("Druid 1, Warrior 1") && glance.includes("14–28"),
  "members, class spread, and level range computed at render");
assert(!glance.includes("Founded") && !glance.includes("November 4") && !glance.includes("Bank tabs"),
  "founding date and bank details excluded even though the file carries them");

// Surprise S2: release timeline traces to the canonical changelog source.
assert(rootHtml.includes('aria-label="Dossier release timeline"'), "timeline strip in the root product section");
const changelog = readFileSync(path.join(repo, "addon/Dossier/CHANGELOG.md"), "utf8");
for (const heading of ["## 4.1.0", "## 4.0.0", "## 2.2.18"]) {
  assert(changelog.includes(heading), `canonical changelog carries ${heading}`);
}
for (const word of ["demon", "stable", "PriceTracker", "presets", "export header"]) {
  assert(changelog.includes(word), `timeline wording traces to the changelog (${word})`);
}

// A stale #house hash falls back to roster.
seedRoster();
ux.showTab("house");
assert(ux.state.tab === "roster", "unknown house hash falls back to roster");

// Header picker change re-renders a character-scoped view for the new character.
seedRoster();
vm.runInContext("render();", context);
assert(source.includes('getElementById("character-picker").addEventListener("change"'),
  "main wires the header picker to selectCharacter");
byId.get("character-picker").addEventListener("change", (event) => ux.selectCharacter(event.target.value));
const picker = byId.get("character-picker");
assert(picker && picker.children.length === 2, "header picker lists the roster characters");
assert(picker.value === "fixturin", "header picker reflects the selected character");
picker.handlers.change({ target: { value: "sorinis" } });
assert(ux.state.selected === "sorinis", "picker change updates the selection");
assert(JSON.parse(localStorage.getItem("wow-forever-command-center-v1")).selected === "sorinis",
  "picker change persists through the saved-state mechanism");
const macroText = textOf(byId.get("macro-list"));
assert(macroText.includes("Sorinis Fixture") && macroText.includes("Shared Fixture"),
  "macros re-render for the newly selected character");
assert(textOf(byId.get("character-picker")) === "" || byId.get("character-picker").value === "sorinis",
  "header picker stays on the new character after re-render");

// Altoholic follows the global selection; never a blank picker.
seedRoster();
ux.state.selected = "sorinis";
vm.runInContext("renderAltoholic();", context);
assert(textOf(byId.get("alto-note")).includes("No scan saved for Sorinis Testmend yet."),
  "altoholic reports the selected character with no scan");
assert(!requestedIds.includes("alto-character"), "altoholic never touches a character picker");
ux.state.selected = "fixturin";
vm.runInContext("renderAltoholic();", context);
assert(textOf(byId.get("alto-note")).includes("Canonical scan for Fixturin Testmend."),
  "altoholic lights up for the scanned selection");

// Selection syncs the header picker (Bio has no per-card controls).
seedRoster();
vm.runInContext("selectCharacter('sorinis');", context);
assert(byId.get("character-picker").value === "sorinis", "selection updates the header picker");

// No-scan altoholic with an empty roster explains itself without a picker.
ux.state.characters = [];
vm.runInContext("renderAltoholic();", context);
assert(textOf(byId.get("alto-note")).length > 0, "altoholic no-roster state shows its explanatory note");

// Bio view: single selected character, populated and empty backstory states.
seedRoster();
const fixtureStories = JSON.parse(readFileSync(path.join(repo, "data", "private", "fixtures", "backstories.fixture.json"), "utf8")).backstories; ux.state.backstories = fixtureStories;
ux.state.guides = [{ id: "g-fixture", title: "Fixture Guide", url: "https://example.invalid/fixture", appliesTo: ["fixturin"] }];
ux.state.selected = "fixturin";
vm.runInContext("renderBio();", context);
const bioText = textOf(byId.get("roster"));
assert(bioText.includes("The Unwritten"), "bio shows the backstory title as section heading");
assert(bioText.includes("practice sword"), "bio renders backstory prose, not an expander");
assert(bioText.includes("Fixture Guide"), "bio carries the guides line");
assert(!bioText.includes("No backstory yet."), "populated bio shows no empty line");
assert(byId.get("roster").children.every((c) => c.tag !== "details" && c.className !== "char-card"),
  "bio carries no expander or card markup");
assert(byId.get("roster").children.every((c) => c.className !== "bio-head" && c.className !== "portrait"),
  "bio carries no portrait or identity header (sheet owns those)");
assert(bioText.includes("Home") && bioText.includes("Fixture"), "bio keeps non-duplicated facts");
assert(!bioText.includes("Night Elf"), "bio drops the roster race line (sheet chip owns it)");
ux.state.selected = "sorinis";
vm.runInContext("renderBio();", context);
const emptyBio = textOf(byId.get("roster"));
assert(emptyBio.includes("No backstory yet."), "unwritten character shows the honest line");
assert(!emptyBio.includes("Sorinis Testmend"), "empty bio renders no identity header");
assert(!emptyBio.includes("Fixture Guide"), "guides line follows appliesTo mapping");

// Portrait slot on the sheet identity: path present renders an <img>;
// absent renders the monogram.
const portraitImg = vm.runInContext(`(() => { const f = renderPortrait({ name: "Fixturin Testmend", className: "Druid" }, { portrait: "assets/portraits/fixturin.jpg" }); return f.className === "portrait" && f.children[0].tag === "img" && f.children[0].getAttribute("src") === "assets/portraits/fixturin.jpg"; })()`, context);
assert(portraitImg, "portrait path renders an <img> with that src");
const portraitMono = vm.runInContext(`(() => { const f = renderPortrait({ name: "Fixturin Testmend", className: "Druid" }, null); const m = f.children[0]; return m.className === "portrait-mono" && m.children.join("") === "FT"; })()`, context);
assert(portraitMono, "absent portrait renders the monogram placeholder with initials");

// Quirk counters vessel: block for a character with an entry, nothing without one.
ux.state.tallies = { fixturin: { heading: "Fixture Tally", counters: [{ label: "Deeds done", value: 0 }, { label: "Oaths kept", value: 7 }] } };
ux.state.selected = "fixturin";
vm.runInContext("renderBio();", context);
const tallyKids = byId.get("roster").children;
const tallyTags = tallyKids.map((c) => `${c.tag || ""}:${c.className || ""}:${textOf(c).slice(0, 24)}`);
const tallyAt = tallyTags.findIndex((t) => t.startsWith("h4:") && t.includes("Fixture Tally"));
assert(tallyAt > 0, "bio renders the counters heading for a character with a tallies entry");
const factsAt = tallyTags.findIndex((t) => t.includes(":facts:"));
assert(factsAt >= 0 && tallyAt > factsAt, "counters block renders after the facts grid");
const tallyCells = (tallyKids[tallyAt + 1] && tallyKids[tallyAt + 1].children) || [];
assert(tallyCells.length === 2 && textOf(tallyCells[0]).includes("Deeds done") && textOf(tallyCells[1]).includes("7"),
  "counters block renders each label and value in facts-grid cells");
ux.state.selected = "sorinis";
vm.runInContext("renderBio();", context);
assert(!textOf(byId.get("roster")).includes("Fixture Tally"), "bio renders no counters block for a character without an entry");
ux.state.tallies = {};
vm.runInContext("renderBio();", context);
assert(!textOf(byId.get("roster")).includes("Fixture Tally"), "bio renders no counters block when tallies fail to load");

// A saved pre-Bio tab value still loads (tab ids unchanged, label only).
localStorage.setItem("wow-forever-command-center-v1", JSON.stringify({ selected: "sorinis", scope: "character", tab: "roster" }));
vm.runInContext("loadStore();", context);
assert(ux.state.tab === "roster", "saved pre-Bio tab value still loads");
assert(ux.state.selected === "sorinis", "saved selection survives loadStore");

// Launch countdown: injected dates, no hard-coded day counts.
assert(ux.launchStripText("2026-10-28") === "Launch in 7 days  Wednesday, November 4", "Oct 28 shows the 7-day countdown");
assert(ux.launchStripText("2026-11-03") === "Launch in 1 day  Wednesday, November 4", "singular day before launch");
assert(ux.launchStripText("2026-11-04") === "Launch day  welcome to Forever.", "launch-day line on Nov 4");
assert(ux.launchStripText("2026-11-20") === "First raids in 19 days  December 9.", "raids countdown after launch");
assert(ux.launchStripText("2026-12-08") === "First raids in 1 day  December 9.", "singular day before raids");
assert(ux.launchStripText("2026-12-10") === null, "strip absent from Dec 9 on");
vm.runInContext('renderLaunchStrip("2026-10-28");', context);
assert(textOf(byId.get("launch-strip")) === "Launch in 7 days  Wednesday, November 4", "strip renders the countdown text");
vm.runInContext('renderLaunchStrip("2026-12-10");', context);
assert(byId.get("launch-strip").hidden === true, "strip hides on/after raids day");

// Launch checklist: 8 items, persistence, hide rules.
const launchDoc = JSON.parse(readFileSync(path.join(repo, "data", "launch.json"), "utf8"));
assert(launchDoc.schemaVersion === 1, "launch.json schemaVersion is 1");
assert(launchDoc.items.length === 8, "launch checklist has 8 items");
ux.state.launch = launchDoc;
localStorage.removeItem("wow-forever-launch-v1");
vm.runInContext('renderLaunch("2026-10-28");', context);
assert(byId.get("launch-panel").hidden === false, "launch panel renders before launch");
assert(textOf(byId.get("launch-progress")) === "0 of 8 done", "progress starts at 0 of 8");
assert(byId.get("launch-list").children.length === 8, "all 8 items render");
const firstBox = byId.get("launch-list").children[0].children[0];
assert(firstBox.tag === "input", "checklist row carries a checkbox");
firstBox.checked = true;
firstBox.handlers.change();
assert(JSON.parse(localStorage.getItem("wow-forever-launch-v1"))["found-guild"] === true, "tick persists to wow-forever-launch-v1");
assert(textOf(byId.get("launch-progress")) === "1 of 8 done", "progress counts the tick");
vm.runInContext('renderLaunch("2026-10-28");', context);
assert(byId.get("launch-list").children[0].children[0].checked === true, "tick restores from the store");
const allChecked = {};
launchDoc.items.forEach((item) => { allChecked[item.id] = true; });
localStorage.setItem("wow-forever-launch-v1", JSON.stringify(allChecked));
vm.runInContext('renderLaunch("2026-10-28");', context);
assert(byId.get("launch-panel").hidden === true, "panel hides when all items are checked");
localStorage.removeItem("wow-forever-launch-v1");
vm.runInContext('renderLaunch("2026-11-12");', context);
assert(byId.get("launch-panel").hidden === true, "panel hides after 2026-11-11");

// Tasks panel (tickets #77/#78): collapsed by default, toggle persists to a UI-only key.
localStorage.removeItem("wow-forever-ui-v1");
vm.runInContext("loadUi(); renderTasksPanel();", context);
assert(byId.get("tasks-panel").hidden === true, "tasks panel starts collapsed");
assert(byId.get("tasks-toggle").getAttribute("aria-expanded") === "false", "tasks toggle starts collapsed");
vm.runInContext("setTasksOpen(true);", context);
assert(byId.get("tasks-panel").hidden === false, "tasks panel opens on toggle");
assert(byId.get("tasks-toggle").getAttribute("aria-expanded") === "true", "tasks toggle reflects open");
assert(JSON.parse(localStorage.getItem("wow-forever-ui-v1")).tasksOpen === true, "tasks open state persists to the UI-only key");
vm.runInContext("state.ui = { tasksOpen: false }; loadUi(); renderTasksPanel();", context);
assert(byId.get("tasks-panel").hidden === false, "tasks open state restores from the UI-only key");
vm.runInContext("setTasksOpen(false);", context);
assert(byId.get("tasks-panel").hidden === true, "tasks panel closes again");
const savedV1 = JSON.parse(localStorage.getItem("wow-forever-command-center-v1") || "{}");
assert(!("tasksOpen" in savedV1) && !("ui" in savedV1), "UI toggle state never bleeds into the saved-state key");

// Guild tab: charter, customs, houses from the real guild.json.
const guildDoc = JSON.parse(readFileSync(path.join(repo, "data", "guild.json"), "utf8"));
ux.state.guild = guildDoc;
vm.runInContext("renderGuild();", context);
assert(textOf(byId.get("guild-note")) === guildDoc.charter.byline, "guild byline renders as the sub-line");
const guildText = textOf(byId.get("guild-list"));
for (const heading of ["Article I  The Company", "Article II  The Common Purse", "Article III  House Customs", "Article IV  Amendments"]) {
  assert(guildText.includes(heading), `guild article renders: ${heading}`);
}
for (const custom of ["The Brew.", "The Pause.", "The Staff Meeting.", "The Offering."]) {
  assert(guildText.includes(custom), `guild custom renders: ${custom}`);
}
for (const house of ["The -inis Line", "The Caskmends", "The Blackwells"]) {
  assert(guildText.includes(house), `guild house renders: ${house}`);
}
assert(guildText.includes("The Houses"), "houses section is headed");

// Roster data: canonical talent links and professions (#43/#44/#47 + Skyrinis inversion).
const rosterDoc = JSON.parse(readFileSync(path.join(repo, "data", "characters.json"), "utf8"));
const rosterById = Object.fromEntries(rosterDoc.map((c) => [c.id, c]));
const thorinLinks = Object.fromEntries(rosterById.thorin.talentLinks.map((l) => [l.label, l.url]));
assert(thorinLinks["Restoration 0/10/41"] === "https://talentsforever.com/shaman/60/-005032-5530003315513151-SikjopqrstuvwxUV-7?b=70425&d=261020", "thorin canonical restoration link");
assert(thorinLinks["Enhancement 3/37/11 (dual)"] === "https://talentsforever.com/shaman/60/03-055032031105112251-053020001-RS2UVXYbcdefghSBjkZmq-10?b=70685h&d=261101", "thorin enhancement spellhancer dual");
const sorinisLinks = Object.fromEntries(rosterById.sorinis.talentLinks.map((l) => [l.label, l.url]));
assert(sorinisLinks["Restoration 19/0/32"] === "https://talentsforever.com/druid/60/053222311--5050035103113041-BCDFGIkmpqrtuvwyzEH-7?b=70425&d=261021", "sorinis canonical restoration link");
assert(sorinisLinks["Balance 38/0/13 (dual)"] === "https://talentsforever.com/druid/60/5532223115021051--505003-ABCDEFGHIJLMOPkmp-7", "sorinis balance dual unchanged");
assert(rosterById.thorin.professions.join(",") === "Herbalism,Alchemy", "thorin is Herbalism/Alchemy");
assert(rosterById.sorinis.professions.join(",") === "Skinning,Leatherworking", "sorinis is Skinning/Leatherworking");
assert(rosterById.skyrinis.spec === "Adventurer 9/25/17 [main — solo Journey] · Healkin 31/0/20 [dual]", "skyrinis adventurer main, healkin dual");
const skyrinisLinks = Object.fromEntries(rosterById.skyrinis.talentLinks.map((l) => [l.label, l.url]));
assert(skyrinisLinks["Adventurer 9/25/17 (main)"] === "https://talentsforever.com/druid/60/050022-0520030212311212-05533000001-BEFlRSmnVXZYabcfedou-10?b=70685h&d=261101", "skyrinis adventurer main link");
assert(skyrinisLinks["Healkin 31/0/20 (dual)"] === "https://talentsforever.com/druid/60/5532200115001051--50503301021-AkmpCEHDB2IruJ4MBJOPot-7?b=70425&d=261024", "skyrinis healkin dual link");
assert(!("Feral 0/43/8 (dual)" in skyrinisLinks), "skyrinis feral dual link removed to alternates");

// Manifest: parses, palette colors, icon files exist.
const manifest = JSON.parse(readFileSync(path.join(repo, "manifest.webmanifest"), "utf8"));
assert(manifest.name === "WoW Forever Command Center", "manifest name");
assert(manifest.short_name === "WoW Forever", "manifest short name");
assert(manifest.display === "standalone", "manifest display standalone");
assert(manifest.theme_color === "#0D1117", "manifest theme color matches the site");
assert(manifest.background_color === "#11161D", "manifest background matches the site panel");
for (const icon of manifest.icons) {
  assert(existsSync(path.join(repo, icon.src)), `manifest icon exists: ${icon.src}`);
}


if (failures) {
  console.error(`FAIL test-site-ux (${failures} assertions)`);
  process.exit(1);
}
console.log("PASS test-site-ux");
