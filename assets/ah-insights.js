/* Auction House Insights: price-history charts from data/ah-history.json.
   Own script (not app.js): fetches the history, renders one card per tracked
   item with an inline-SVG line chart and a Daily / Weekly / Monthly toggle.
   Missing days render as gaps in the line, never interpolated. */

const AH_ITEMS = [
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

const AH_MODES = ["daily", "weekly", "monthly"];

function ahEl(tag, attrs, children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs || {})) {
    if (key === "text") node.textContent = value;
    else if (key === "html") node.innerHTML = value;
    else node.setAttribute(key, value);
  }
  for (const child of children || []) {
    if (child == null) continue;
    node.append(child);
  }
  return node;
}

function svgEl(tag, attrs) {
  const node = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [key, value] of Object.entries(attrs || {})) node.setAttribute(key, value);
  return node;
}

/* Integer copper -> "24g 74s", "37s 51c", "7g 52s 75c". */
function formatCopper(copper) {
  if (copper == null || !Number.isFinite(copper)) return "—";
  const g = Math.floor(copper / 10000);
  const s = Math.floor((copper % 10000) / 100);
  const c = copper % 100;
  const parts = [];
  if (g) parts.push(g + "g");
  if (s) parts.push(s + "s");
  if (c || !parts.length) parts.push(c + "c");
  return parts.join(" ");
}

function parseDay(date) {
  const [y, m, d] = date.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d));
}

function formatDay(date) {
  return parseDay(date).toLocaleDateString(undefined, { month: "short", day: "numeric", timeZone: "UTC" });
}

function isoWeekStart(date) {
  const d = parseDay(date);
  const dow = (d.getUTCDay() + 6) % 7;
  d.setUTCDate(d.getUTCDate() - dow);
  return d.toISOString().slice(0, 10);
}

function mean(values) {
  return values.reduce((a, b) => a + b, 0) / values.length;
}

/* Bucket daily points: daily = as-is; weekly/monthly = mean of avgs. */
function bucketize(points, mode) {
  if (mode === "daily") return points.map((p) => ({ date: p.date, value: p.avg_price_copper }));
  const groups = new Map();
  for (const p of points) {
    const key = mode === "weekly" ? isoWeekStart(p.date) : p.date.slice(0, 7) + "-01";
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(p.avg_price_copper);
  }
  return [...groups.entries()]
    .sort((a, b) => (a[0] < b[0] ? -1 : 1))
    .map(([date, values]) => ({ date, value: Math.round(mean(values)) }));
}

/* Daily view: last 30 calendar days ending at the newest point. Gaps stay. */
function dailyWindow(points) {
  if (!points.length) return [];
  const end = parseDay(points[points.length - 1].date);
  const start = new Date(end.getTime() - 29 * 86400000);
  const byDate = new Map(points.map((p) => [p.date, p.avg_price_copper]));
  const out = [];
  for (let t = start.getTime(); t <= end.getTime(); t += 86400000) {
    const date = new Date(t).toISOString().slice(0, 10);
    if (byDate.has(date)) out.push({ date, value: byDate.get(date) });
  }
  return out;
}

function weekLabel(date) {
  return "w/c " + formatDay(date);
}

function monthLabel(date) {
  return parseDay(date).toLocaleDateString(undefined, { month: "short", year: "2-digit", timeZone: "UTC" });
}

function tickLabel(date, mode) {
  if (mode === "weekly") return weekLabel(date);
  if (mode === "monthly") return monthLabel(date);
  return formatDay(date);
}

/* Compact axis step: 1/2/5 × 10^n gold for ~4 evenly spaced ticks. */
function niceStep(rangeGold) {
  const raw = Math.max(rangeGold / 3, 1e-9);
  const mag = Math.pow(10, Math.floor(Math.log10(raw)));
  const norm = raw / mag;
  return (norm >= 5 ? 5 : norm >= 2 ? 2 : 1) * mag;
}

/* Decimal-gold axis ticks for a copper range: ordered, evenly spaced. */
function yTicks(lo, hi) {
  const step = niceStep((hi - lo) / 10000);
  let ticks = [];
  for (let v = Math.ceil(lo / 10000 / step) * step; v <= hi / 10000 + 1e-9; v += step) {
    ticks.push(Math.round(v * 10000));
  }
  if (!ticks.length || ticks.length > 8) ticks = [Math.round((lo + hi) / 2)];
  return ticks.map((value) => ({ value, label: (value / 10000).toFixed(1) + "g" }));
}

/* Split consecutive calendar steps into segments so gaps break the line. */
function bucketsConsecutive(prevMs, nextMs, mode) {
  if (mode === "daily") return nextMs - prevMs === 86400000;
  if (mode === "weekly") return nextMs - prevMs === 7 * 86400000;
  const prev = new Date(prevMs), next = new Date(nextMs);
  const nextYear = prev.getUTCMonth() === 11 ? prev.getUTCFullYear() + 1 : prev.getUTCFullYear();
  return next.getUTCMonth() === (prev.getUTCMonth() + 1) % 12
    && next.getUTCFullYear() === nextYear;
}

function segments(values, mode) {
  const segs = [];
  let current = [];
  let prev = null;
  for (const v of values) {
    const t = parseDay(v.date).getTime();
    if (current.length && !bucketsConsecutive(prev, t, mode)) {
      segs.push(current);
      current = [];
    }
    current.push(v);
    prev = t;
  }
  if (current.length) segs.push(current);
  return segs;
}

function renderChart(box, values, mode) {
  box.replaceChildren();
  const W = 600, H = 220, padR = 10, padT = 10, padB = 26;
  const svg = svgEl("svg", {
    viewBox: `0 0 ${W} ${H}`, role: "img",
    "aria-label": `${mode} price history chart`
  });
  const title = svgEl("title", {});
  title.textContent = `${values.length} plotted points`;
  svg.append(title);
  if (!values.length) {
    box.append(svg);
    return;
  }
  const all = values.map((v) => v.value);
  let lo = Math.min(...all), hi = Math.max(...all);
  if (lo === hi) { lo -= 1; hi += 1; }
  const span = hi - lo;
  lo -= span * 0.1; hi += span * 0.1;
  // Decimal-gold axis: evenly spaced round steps sized to the widest label.
  const ticks = yTicks(lo, hi);
  const padL = 12 + Math.max(...ticks.map((t) => t.label.length)) * 7;
  const t0 = parseDay(values[0].date).getTime();
  const t1 = parseDay(values[values.length - 1].date).getTime();
  const x = (date) => padL + (W - padL - padR) * (t1 === t0 ? 0.5
    : (parseDay(date).getTime() - t0) / (t1 - t0));
  const y = (value) => padT + (H - padT - padB) * (1 - (value - lo) / (hi - lo));
  for (const tick of ticks) {
    const yy = y(tick.value);
    svg.append(svgEl("line", {
      x1: padL, x2: W - padR, y1: yy, y2: yy, class: "ah-grid"
    }));
    const label = svgEl("text", { x: padL - 6, y: yy + 4, class: "ah-tick", "text-anchor": "end" });
    label.textContent = tick.label;
    svg.append(label);
  }
  const n = values.length;
  const tickIdx = [...new Set([0, Math.floor((n - 1) / 2), n - 1])];
  for (const i of tickIdx) {
    const anchor = i === 0 ? "start" : i === n - 1 ? "end" : "middle";
    const label = svgEl("text", {
      x: Math.max(padL, Math.min(W - padR, x(values[i].date))),
      y: H - 8, class: "ah-tick", "text-anchor": anchor
    });
    label.textContent = tickLabel(values[i].date, mode);
    svg.append(label);
  }
  for (const seg of segments(values, mode)) {
    if (seg.length === 1) {
      svg.append(svgEl("circle", { cx: x(seg[0].date), cy: y(seg[0].value), r: 3, class: "ah-dot" }));
    } else {
      svg.append(svgEl("polyline", {
        points: seg.map((v) => `${x(v.date).toFixed(1)},${y(v.value).toFixed(1)}`).join(" "),
        class: "ah-line"
      }));
    }
  }
  box.append(svg);
}

function sevenDayChange(points) {
  if (points.length < 2) return null;
  const latest = points[points.length - 1];
  const cutoff = parseDay(latest.date).getTime() - 7 * 86400000;
  let base = null;
  for (let i = points.length - 2; i >= 0; i--) {
    if (parseDay(points[i].date).getTime() <= cutoff) { base = points[i]; break; }
  }
  if (!base || !base.avg_price_copper) return null;
  return ((latest.avg_price_copper - base.avg_price_copper) / base.avg_price_copper) * 100;
}

function renderCard(item, points, rangeLabel) {
  const card = ahEl("article", { class: "card ah-card" });
  card.append(ahEl("h3", { text: item }));
  if (!points.length) {
    card.append(ahEl("p", { class: "empty-note", text: `No data yet in the tracked range (${rangeLabel}).` }));
    return card;
  }
  const values = points.map((p) => p.avg_price_copper);
  const latest = points[points.length - 1];
  const change = sevenDayChange(points);
  const stats = ahEl("div", { class: "facts" });
  const stat = (label, value) => {
    const fact = ahEl("div", { class: "fact" });
    fact.append(ahEl("span", { text: label }));
    fact.append(ahEl("b", { text: value }));
    stats.append(fact);
  };
  stat("Latest", `${formatCopper(latest.avg_price_copper)} · ${formatDay(latest.date)}`);
  stat("7-day change", change == null ? "—" : `${change >= 0 ? "+" : "−"}${Math.abs(change).toFixed(1)}%`);
  stat("All-time high", formatCopper(Math.max(...values)));
  stat("All-time low", formatCopper(Math.min(...values)));
  card.append(stats);
  const toggle = ahEl("div", { class: "ah-toggle", role: "group", "aria-label": `${item} chart range` });
  const chartBox = ahEl("div", { class: "ah-chart" });
  const buttons = {};
  for (const mode of AH_MODES) {
    const btn = ahEl("button", {
      type: "button", class: "ah-mode",
      "aria-pressed": mode === "daily" ? "true" : "false",
    }, [document.createTextNode(mode[0].toUpperCase() + mode.slice(1))]);
    btn.addEventListener("click", () => {
      for (const m of AH_MODES) buttons[m].setAttribute("aria-pressed", m === mode ? "true" : "false");
      const data = mode === "daily" ? dailyWindow(points) : bucketize(points, mode);
      renderChart(chartBox, data, mode);
    });
    buttons[mode] = btn;
    toggle.append(btn);
  }
  card.append(toggle);
  card.append(chartBox);
  renderChart(chartBox, dailyWindow(points), "daily");
  return card;
}

async function main() {
  const list = document.getElementById("ah-list");
  const note = document.getElementById("ah-note");
  try {
    const response = await fetch("../data/ah-history.json", { cache: "no-cache" });
    if (!response.ok) throw new Error(`ah-history.json ${response.status}`);
    const doc = await response.json();
    const byItem = doc.items || {};
    const rangeLabel = doc.range ? `${doc.range.start} – ${doc.range.end}` : "tracked range";
    note.textContent = `Average sale price across the 12 US auction houses, items selling 20+ units a day · ${rangeLabel}`;
    for (const item of AH_ITEMS) {
      const points = [...(byItem[item] || [])].sort((a, b) => (a.date < b.date ? -1 : 1));
      list.append(renderCard(item, points, rangeLabel));
    }
  } catch (err) {
    note.textContent = "Price history is unavailable right now.";
    list.append(ahEl("p", { class: "empty-note", text: "Could not load the price history file." }));
  }
}

main();
