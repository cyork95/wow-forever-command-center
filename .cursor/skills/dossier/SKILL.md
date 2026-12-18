---
name: dossier
description: Reads a pasted Dossier character report from World of Warcraft Forever. Use when the user pastes text that starts with "Exported By: Dossier" or "Exported By: AIExport" (its old name), or contains "Character:" and "Biography:" lines.
---

# Dossier report

The user pastes a text report made in game with /dossier.

## Check the paste

- It must start with "Exported By: Dossier" and a "Character: Name-Realm (Level N Class)" identity line. If it does not, ask the user to run /dossier, press Create Export, and paste the whole text.
- One report is one character. If there are two "Exported By:" lines, treat each block as its own character.
- Do not invent data. If a section is missing or says "unavailable", "cached", or "Saved copy from", say so instead of guessing.

## Save it

If you can write files, save the paste unchanged as exports/<name>-<realm>-YYYY-MM-DD.txt using today's date. Add -2, -3 if the file exists. Keep older files; they are the history.

## Read it

- Level, zone, gold, and XP come from "Character Stats:" and "Location:".
- Gear is under "Equipment:", one line per slot with item level, quality, and stats.
- Professions are under "Skills:" (with Class Skills, Languages, and the other panel categories as their own subsections) and "Profession Details:". Learned recipes are grouped by difficulty color: Orange and Yellow still give skill-ups, Green rarely, Grey never.
- The "Biography:" section is a dated timeline. Each line is "HH:MM event". Use it to see what happened since the last report: levels gained, deaths, new zones, quests turned in, profession gains.
- "Kills:" lists total kills, kills by creature type, the most-killed creatures, and items seen dropping. A pet or guardian killing blow is included in that character's totals.
- "Combat pet:" is the summoned hunter beast, warlock demon, or other combat pet. Status is Out or Dismissed. Family, level, diet, happiness, and abilities are included when the game provides them. "Stable" lists the other pets that character can call. "No combat pet." means none. Battle pets stay in Collections. Use the pet that is out, and the stable, when suggesting a pet or a different tactic.
- "Sessions:" starts with "This session:", the current play session with hourly rates. "== Gathered ==" lists lifetime gathering by type, and "== Recent sessions ==" has one dated line per past session.
- "Shopping list:" is what the player plans to gather or buy. Short items come first, one line each with what they have and need; "Crafting:" lines are recipes they plan to make, and "Ready:" lists what is done.
- "Statistics:" holds the game's own lifetime counters, one "== Category ==" block each. A statistic that is not listed has no value yet.
- "Gold, last 7 days" and "Saved standings" come from Journalator and Altoholic when Other addons is on. "Profession:" and "Rare:" stay when those switches are on.
- "Quest history:" comes from Questie's journey when Other addons and its Questie switch are both on. Each line is a dated accept, completion, abandonment, or level-up for this character; "Quest <id>" means the name was not available.
- "Other addons in this export:" lists which companion integrations were active for that report: Questie, PriceTracker, Auction House Advice, Kerzo's Gold Tracker, Total RP 3, AllTheThings, TheFishingLog, ForeverDungeonJournal. New sections appear only for the ones listed: "Auction prices:" (most valuable held items with bags/bank location, price each, and total), "Gold tracker:" (latest known gold per character, account total, and a by-category summary), "Roleplay profile:" (the linked Total RP 3 profile, capped; absent means none linked), "Collection summary:" (per-category counts, no percentages), "Fishing log:" (spots per zone and catch totals), "Dungeon journal:" (bosses killed per dungeon, maps unlocked, Scarlet Monastery doors, runs logged). A section that is missing means its switch is off, its addon is not loaded, or it has nothing recorded.
- "Auction House Advice:" appears only when its switch (Options, under Auction House, default off) is on and PriceTracker has data. It advises per held item: "Sell on the Auction House", "Sell to a Vendor", or "Keep / Hold", each line with quantity, vendor price, the 7-day average of listed prices, estimated sold/day, and trend. Prices are listed prices, never confirmed sales; "est. sold/day" is inferred from day-to-day changes in listed quantity. "Convert before selling" compares selling raw materials as-is against smelting first (needs a miner with the smelt known, marked otherwise). "Disenchant instead" gives the expected value of disenchanting held greens/blues/purples (needs an enchanter, marked otherwise); "Buy to disenchant" lists unheld deals PriceTracker has seen. Expected values are averages over many disenchants, never guaranteed.

## Answer

Start with a short recap of the session from the Biography, then answer what the user asked. Name real quests, zones, and items from the report. Keep advice to things the character can do at its current level. Suggest a pet or a tactic only from the Combat pet section and the stable, not from a pet the report does not list.
