# Auction House history upkeep (`data/ah-history.json`)

Price history for the Auction House Insights page, sourced ONLY from wowfah's
published daily Americas auction house reports (`https://wowfah.com/reports/us/YYYY-MM-DD`).
Butler's own scan data stays private and is never used here.

- Metric: the **Average price** column of the report's "Top sellers in Americas"
  table (items with 20 or more units sold).
- One point per item per completed day: `{date, avg_price_copper, units_sold, gold_traded, source}`.
- Prices and gold traded are **integer copper** (1g = 100s = 10,000c). Convert
  wowfah's g/s/c display strings exactly.
- Americas table first. The dated US Normal ruleset report described in the
  original spec does not exist (dated reports are per-region only; the Rulesets
  links lead to live market pages), so an item absent from the Americas table
  is recorded as a gap — no fallback, no substituted source.
- **Never ingest the current day** — it is partial until the next morning.
  Never pad, estimate, or invent a point. A day with no report, or an item
  absent from the table, is a gap: missing days render as breaks in the line.
- Backfill range: 2026-11-15 through 2026-12-20 (first wowfah reports; 2026-11-08
  through 2026-11-14 return 404). Append new completed days going forward.
