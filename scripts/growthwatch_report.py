#!/usr/bin/env python3
"""Growthwatch weekly report generator (stdlib only).

Growth: `npx codegrowth@0.4.0` pinned CLI (the repo's own .codegrowth.json
is picked up automatically). MIT attribution: growth tracking adapted from
nolawi/codegrowth; Progress-section visibility inspired by
goran-devetak/TaskTrail.

Progress: GitHub milestones / PRs / issues via the `gh` CLI, which uses the
ambient token (the Action's workflow token in CI, the user's login locally).

Usage:
  python3 growthwatch_report.py report [--date YYYY-MM-DD] [--repo-root DIR] [--out FILE]
  python3 growthwatch_report.py index  [--repo-root DIR] [--out FILE]
(--out writes UTF-8; shell redirection works too.)
"""
import json
import os
import re
import subprocess
import sys
from datetime import date, timedelta

CLI = ["npx", "codegrowth@0.4.0"]
PRUNE_LIMIT = 5


def sh(args, cwd, check=True):
    kw = {}
    if os.name == "nt" and args and args[0] == "npx":
        kw["shell"] = True  # npx is a .cmd shim on Windows
    p = subprocess.run(args, capture_output=True, text=True, cwd=cwd, **kw)
    if check and p.returncode != 0:
        raise RuntimeError("command failed: %s\n%s" % (" ".join(args), p.stderr[-2000:]))
    return p


def snapshot(root):
    d = json.loads(sh(CLI + ["snapshot", "--by", "week", "--points", "6", "--json"], root).stdout)
    pts = d.get("points", [])
    if len(pts) < 2:
        raise RuntimeError("not enough snapshot history for deltas")
    return pts


def alerts(root):
    d = json.loads(sh(CLI + ["check", "--json"], root).stdout)
    return [a.get("message", "") for a in d.get("alerts", []) if a.get("message")]


def prune_sections(root):
    out = sh(CLI + ["prune", "--limit", str(PRUNE_LIMIT)], root, check=False).stdout
    headers = ("biggest additions", "duplicate files", "duplicated blocks",
               "files nothing seems to import")
    sections, cur = {}, None
    for line in out.splitlines():
        s = line.strip()
        if not s:
            continue
        low = s.lower()
        if not line.startswith((" ", "\t")) and low.startswith(headers):
            cur = s
            sections[cur] = []
        elif cur is not None and line.startswith((" ", "\t")):
            sections[cur].append(s)
    if not sections:
        return {"raw": [l.strip() for l in out.splitlines() if l.strip()][:20]}
    return sections


def gh_api(path, root):
    return json.loads(sh(["gh", "api", path], root).stdout)


def progress(repo, since):
    """Returns dict with milestones, completed_prs, completed_issues,
    open_prs, open_issues, stalled. All items: (label, url, updated)."""
    out = {"milestones": [], "completed_prs": [], "completed_issues": [],
           "open_prs": [], "open_issues": [], "stalled": []}

    try:
        ms = gh_api("repos/%s/milestones?state=all&per_page=50" % repo, os.getcwd())
    except RuntimeError:
        ms = []
    for m in ms if isinstance(ms, list) else []:
        out["milestones"].append({
            "t": m.get("title", "?"), "n": m.get("number"),
            "o": m.get("open_issues", 0), "c": m.get("closed_issues", 0),
            "s": m.get("state", ""), "u": m.get("html_url", ""),
            "closed_week": m.get("state") == "closed",
        })

    def search(q):
        try:
            d = gh_api("search/issues?q=" + q + "&per_page=50", os.getcwd())
        except RuntimeError:
            return []
        return d.get("items", []) if isinstance(d, dict) else []

    for it in search("repo:%s+type:pr+merged:>=%s+sort:updated-desc" % (repo, since)):
        out["completed_prs"].append((it.get("title", "?"), it.get("number"),
                                     it.get("html_url", ""), it.get("updated_at", "")))
    for it in search("repo:%s+type:issue+closed:>=%s+sort:updated-desc" % (repo, since)):
        out["completed_issues"].append((it.get("title", "?"), it.get("number"),
                                        it.get("html_url", ""), it.get("updated_at", "")))
    try:
        prs = gh_api("repos/%s/pulls?state=open&per_page=50" % repo, os.getcwd())
    except RuntimeError:
        prs = []
    for p in prs if isinstance(prs, list) else []:
        out["open_prs"].append((p.get("title", "?"), p.get("number"),
                                p.get("html_url", ""), p.get("updated_at", ""),
                                p.get("draft", False)))
    try:
        iss = gh_api("repos/%s/issues?state=open&per_page=50" % repo, os.getcwd())
    except RuntimeError:
        iss = []
    for i in iss if isinstance(iss, list) else []:
        if "pull_request" in i:
            continue
        labels = [l.get("name", "") for l in i.get("labels", [])]
        active = bool(i.get("assignees")) or any("progress" in l.lower() for l in labels)
        out["open_issues"].append((i.get("title", "?"), i.get("number"),
                                   i.get("html_url", ""), i.get("updated_at", ""),
                                   active))
    for kind in ("open_prs", "open_issues"):
        for item in out[kind]:
            if item[3] and item[3][:10] < since:
                out["stalled"].append((kind, item))
    return out


def fmt_table_row(label, t, deps):
    return "| %s | %s | %s | %s | %s | %s | %s |" % (
        label, t.get("source", 0), t.get("tests", 0), t.get("docs", 0),
        t.get("config", 0), t.get("total", 0), deps)


def cmd_report(root, repo, day):
    pts = snapshot(root)
    first, prev, last = pts[0], pts[-2], pts[-1]
    wow = {k: last["totals"].get(k, 0) - prev["totals"].get(k, 0) for k in ("source", "tests", "docs", "config", "total")}
    mom = {k: last["totals"].get(k, 0) - first["totals"].get(k, 0) for k in ("source", "tests", "docs", "config", "total")}
    wow_pct = 100.0 * wow["total"] / prev["totals"]["total"] if prev["totals"]["total"] else 0.0
    mom_pct = 100.0 * mom["total"] / first["totals"]["total"] if first["totals"]["total"] else 0.0
    dep_line = "deps %s → %s" % (prev.get("deps", 0), last.get("deps", 0))
    al = alerts(root)
    pr = prune_sections(root)
    since = (day - timedelta(days=7)).isoformat()
    pg = progress(repo, since)

    L = []
    L.append("# Weekly growth report — %s" % day.isoformat())
    L.append("<!-- growthwatch-date: %s -->" % day.isoformat())
    L.append("")
    L.append("## Growth")
    L.append("")
    L.append("| Week of | Source | Tests | Docs | Config | Total | Deps |")
    L.append("|---|---|---|---|---|---|---|")
    for p in pts:
        L.append(fmt_table_row(p.get("label", "?"), p.get("totals", {}), p.get("deps", 0)))
    L.append("")
    L.append("Week-over-week: %+d lines (%+.1f%%); source %+.0f, tests %+.0f, docs %+.0f, config %+.0f; %s." % (
        wow["total"], wow_pct, wow["source"], wow["tests"], wow["docs"], wow["config"], dep_line))
    L.append("Month-over-month (first to latest point shown): %+d lines (%+.1f%%)." % (mom["total"], mom_pct))
    L.append("")
    if al:
        L.append("Alerts:")
        L.extend("- %s" % m for m in al)
    else:
        L.append("Alerts: none this week.")
    L.append("")
    adds = []
    for key in list(pr.keys()):
        if key.lower().startswith("biggest"):
            adds = pr[key][:PRUNE_LIMIT]
    if adds:
        L.append("Biggest additions:")
        L.extend("- `%s`" % a for a in adds)
        L.append("")
    cand = []
    for key, vals in pr.items():
        if key.lower().startswith("biggest") or key == "raw":
            continue
        cand.extend(v for v in vals[:3] if v.lower() != "none found")
    if cand:
        L.append("Top prune candidates (suggest-only — Butler reviews, nothing is deleted):")
        L.extend("- `%s`" % c for c in cand[:6])
        L.append("")
    elif "raw" in pr:
        L.append("Top prune candidates (suggest-only):")
        L.extend("- `%s`" % c for c in pr["raw"][:6])
        L.append("")
    L.append("## Progress")
    L.append("")
    L.append("### Milestones")
    if not pg["milestones"]:
        L.append("No milestones in play.")
    else:
        for m in pg["milestones"]:
            L.append("- [%s](%s) — %d open / %d closed%s" % (
                m["t"], m["u"], m["o"], m["c"],
                " — CLOSED THIS WEEK" if m["closed_week"] else ""))
    L.append("")
    L.append("### Completed this week")
    done = [("[PR #%d %s](%s)" % (n, t[:80], u)) for (t, n, u, _) in pg["completed_prs"]]
    done += [("[Issue #%d %s](%s)" % (n, t[:80], u)) for (t, n, u, _) in pg["completed_issues"]]
    L.append("\n".join("- " + d for d in done) if done else "Nothing merged or closed this week.")
    L.append("")
    L.append("### In progress")
    prog = [("[PR #%d %s](%s)%s" % (n, t[:80], u, " (draft)" if dr else "")) for (t, n, u, _, dr) in pg["open_prs"]]
    prog += [("[Issue #%d %s](%s)" % (n, t[:80], u)) for (t, n, u, _, act) in pg["open_issues"] if act]
    idle = [n for (t, n, u, _, act) in pg["open_issues"] if not act]
    L.append("\n".join("- " + d for d in prog) if prog else "Nothing currently in progress.")
    if idle:
        L.append("")
        L.append("%d other open issue(s) not currently assigned or labeled in progress — see the tracker." % len(idle))
    L.append("")
    L.append("### No movement")
    if not pg["stalled"]:
        L.append("Nothing stalled — everything in progress moved this week.")
    else:
        for kind, item in pg["stalled"]:
            what = "PR" if kind == "open_prs" else "issue"
            L.append("- STALLED: [%s #%d %s](%s) (no updates since %s)" % (
                what, item[1], item[0][:80], item[2], (item[3] or "?")[:10]))
    L.append("")
    return "\n".join(L) + "\n"


def cmd_index(root):
    base = os.path.join(root, "reports", "growth", "archive")
    months = {}
    if os.path.isdir(base):
        for y in sorted(os.listdir(base)):
            yd = os.path.join(base, y)
            if not os.path.isdir(yd):
                continue
            for m in sorted(os.listdir(yd)):
                md = os.path.join(yd, m)
                if not os.path.isdir(md):
                    continue
                reps = sorted(f for f in os.listdir(md) if f.endswith(".md") and f != "index.md")
                if reps:
                    months["%s-%s" % (y, m)] = ["%s/%s/%s" % (y, m, f) for f in reps]
    L = ["# Growth report archive", ""]
    if not months:
        L.append("No archived reports yet.")
    else:
        for month in sorted(months, reverse=True):
            L.append("## %s" % month)
            L.extend("- [%s](%s)" % (os.path.basename(p)[:-3], p) for p in months[month])
            L.append("")
    return "\n".join(L) + "\n"


def main(argv):
    mode = argv[1] if len(argv) > 1 else "report"
    root, day, repo, out = os.getcwd(), date.today(), None, None
    i = 2
    while i < len(argv):
        if argv[i] == "--repo-root" and i + 1 < len(argv):
            root, i = argv[i + 1], i + 2
        elif argv[i] == "--date" and i + 1 < len(argv):
            y, m, d = map(int, argv[i + 1].split("-"))
            day, i = date(y, m, d), i + 2
        elif argv[i] == "--repo" and i + 1 < len(argv):
            repo, i = argv[i + 1], i + 2
        elif argv[i] == "--out" and i + 1 < len(argv):
            out, i = argv[i + 1], i + 2
        else:
            i += 1
    if repo is None:
        try:
            url = sh(["git", "config", "--get", "remote.origin.url"], root).stdout.strip()
            m = re.search(r"github\.com[:/](.+?)(?:\.git)?$", url)
            repo = m.group(1) if m else "unknown/unknown"
        except RuntimeError:
            repo = "unknown/unknown"
    text = cmd_report(root, repo, day) if mode == "report" else (
        cmd_index(root) if mode == "index" else None)
    if text is None:
        raise SystemExit("unknown mode: " + mode)
    if out:
        with open(out, "w", encoding="utf-8", newline="") as f:
            f.write(text)
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main(sys.argv)
