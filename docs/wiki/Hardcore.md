# Hardcore

Dossier Hardcore is a survival companion for WoW Forever Hardcore. It runs five catastrophic-risk checks on every level-up and on demand (`/dhc check`): gear vs level, zone range vs level, consumable counts, unspent talent points, and equipment durability. The verdict is READY or FIX BEFORE CONTINUING, worst flag first.

## The Hardcore tab

Open it with `/dossier hardcore`. The question at the top, the verdict big and plain, the five checks as pass/flag rows worst first, Run check and Export the answer buttons. A fresh character sees an honest empty state.

Below the checks, the tab keeps your records:

- **Records** — your Fallen count, your close calls, and your banked time alive.
- **Survival Guide** — target potion, bandage, food, and water stocks for your level band, with your own band marked. Water targets are for mana classes.
- **Prompt builder** — five ready-made prompts built from your real character data. Pick one, type your own question, and Copy prompt puts the finished prompt in the export window.
- **Danger Ledger** — your most dangerous zones from deaths and close calls, worst first.

## The Fallen

When a flagged Hardcore character dies, the death is recorded with name, level, class, zone, and time. One entry per death. The game does not report what killed you, so the memorial never guesses at a cause.

Only characters flagged with **This character is Hardcore** in settings are recorded, until the February 4 launch signal lands.

## Close calls

Dropping to 10% health or below (5% and below in combat) is recorded with the zone and time. The 50 most recent are kept; sealing one banks it into your history.

## Long Life

The addon banks your time alive as you play and notes a snapshot at each 10-level milestone.

## Guardian

Guardian warns in chat when a new check flag appears — one warning per flag until it clears — and gives a heads-up when you enter a zone where you have died or nearly died before. On by default; switch **Guardian warnings** off in settings to silence it.

## The export

The export answers "Am I in a good state to keep going with Hardcore, or do I need to fix something?" When your records have something to say, it appends the memorial, close calls, Long Life, Survival Guide, prompt data, and Danger Ledger sections. Empty sections stay out of the report.

## Turning it off

Turning Hardcore off in settings hides its tab and home card. Saved results stay, and `/dhc check` keeps working while hidden.
