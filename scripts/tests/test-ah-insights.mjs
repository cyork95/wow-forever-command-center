// Auction House Insights checks: history data shape and page wiring.
// Run: node scripts/tests/test-ah-insights.mjs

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

const TRACKED = [
  "Black Lotus",
  "Flask of the Titans",
  "Flask of Supreme Power",
  "Flask of Distilled Wisdom",
  "Flask of Chromatic Resistance",
  "Arcanite Bar",
  "Dreamfoil",
  "Icecap",
  "Gromsblood",
  "Mountain Silverbell",
  "Mooncloth"
];

// Data file: one point per item per completed day, integer copper, gaps left.
const doc = JSON.parse(readFileSync(path.join(repo, "data", "ah-history.json"), "utf8"));
assert(doc.range && doc.range.start === "2026-11-15" && doc.range.end === "2026-12-20",
  "history range covers 2026-11-15 through 2026-12-20");
assert(doc.metric && /Average price/.test(doc.metric), "history names the Average price metric");
for (const item of TRACKED) {
  const points = (doc.items || {})[item];
  assert(Array.isArray(points), `history carries a point list for ${item}`);
  if (!Array.isArray(points)) continue;
  for (const p of points) {
    assert(/^\d{4}-\d{2}-\d{2}$/.test(p.date), `${item} point date is YYYY-MM-DD (${p.date})`);
    assert(Number.isInteger(p.avg_price_copper) && p.avg_price_copper > 0,
      `${item} ${p.date} avg is positive integer copper`);
    assert(Number.isInteger(p.units_sold) && p.units_sold >= 20,
      `${item} ${p.date} units sold is an integer at or above the table floor`);
    assert(Number.isInteger(p.gold_traded) && p.gold_traded > 0,
      `${item} ${p.date} gold traded is positive integer copper`);
  }
  const dates = points.map((p) => p.date);
  assert(dates.every((d) => d <= "2026-12-20"), `${item} never ingests the partial current day`);
  assert(new Set(dates).size === dates.length, `${item} carries no duplicate days`);
  assert([...dates].sort().join() === dates.join(), `${item} points run in date order`);
}

// Page markup: reachable, credited, wired to its own script.
const page = readFileSync(path.join(repo, "ah-insights", "index.html"), "utf8");
assert(page.includes('href="https://wowfah.com"'), "insights page credits wowfah with a link");
assert(page.includes('id="ah-list"'), "insights page carries the card list");
assert(page.includes('id="ah-note"'), "insights page carries the metric note");
assert(page.includes('src="../assets/ah-insights.js'), "insights page loads its own script");
assert(page.includes('href="../command-center/"'), "insights page links back to the showcase");
assert(page.includes('aria-current="page">AH Insights'), "insights page marks its nav entry current");
for (const f of ["index.html", "command-center/index.html"]) {
  const other = readFileSync(path.join(repo, f), "utf8");
  assert(other.includes("AH Insights"), `${f} nav names the insights page`);
}

// Formatter + bucketing: copper display, gaps break the line, no interpolation.
const source = readFileSync(path.join(repo, "assets", "ah-insights.js"), "utf8");
assert(source.includes("AH_ITEMS"), "insights script owns the tracked watchlist");
assert(!/googleapis|cdn\.|unpkg|chart\.js/i.test(source), "insights script uses no external libraries");
const context = vm.createContext({ document: { createElement: () => ({}) }, console });
const stripped = source.replace(/\nmain\(\);\s*$/, "");
assert(stripped !== source, "main() auto-run stripped for vm load");
vm.runInContext(`${stripped}\nthis.__ah = { formatCopper, segments, bucketize, dailyWindow, sevenDayChange, yTicks, niceStep };`, context, { filename: "ah-insights.js" });
const ah = vm.runInContext("__ah", context);
assert(ah.formatCopper(247400) === "24g 74s", "copper formats gold and silver");
assert(ah.formatCopper(3751) === "37s 51c", "copper formats silver and copper");
assert(ah.formatCopper(75275) === "7g 52s 75c", "copper formats all three units");
const gappy = [
  { date: "2026-12-18", value: 100 },
  { date: "2026-12-20", value: 110 },
];
assert(ah.segments(gappy, "daily").length === 2, "a missing day breaks the daily line");
const solid = [
  { date: "2026-12-18", value: 100 },
  { date: "2026-12-19", value: 105 },
  { date: "2026-12-20", value: 110 },
];
assert(ah.segments(solid, "daily").length === 1, "consecutive days draw one line");
assert(ah.dailyWindow(solid).length === 3, "daily view keeps every point in range");
const buckets = ah.bucketize([
  { date: "2026-12-14", avg_price_copper: 100 },
  { date: "2026-12-15", avg_price_copper: 200 },
  { date: "2026-12-21", avg_price_copper: 400 },
], "weekly");
assert(buckets.length === 2 && buckets[0].value === 150 && buckets[1].value === 400,
  "weekly view averages each calendar week");
assert(ah.sevenDayChange(solid) === null, "7-day change stays blank without a week of history");
const axis = ah.yTicks(70000, 160000);
assert(axis.length >= 3 && axis.length <= 6, `axis carries a readable handful of ticks (got ${axis.length})`);
const axisGold = axis.map((t) => parseFloat(t.label));
assert(axisGold.every((v, i) => i === 0 || v > axisGold[i - 1]), "axis labels read in order");
const gaps = axisGold.slice(1).map((v, i) => v - axisGold[i]);
assert(gaps.every((g) => Math.abs(g - gaps[0]) < 1e-9), "axis ticks stay evenly spaced");
assert(axis.every((t) => /^\d+\.\d+g$/.test(t.label)), "axis labels use compact decimal gold");
assert(ah.niceStep(9) === 2 && ah.niceStep(0.9) === 0.2, "axis steps snap to round values");

if (failures) {
  console.error(`FAIL test-ah-insights (${failures} assertions)`);
  process.exit(1);
}
console.log("PASS test-ah-insights");
