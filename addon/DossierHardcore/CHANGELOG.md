# Dossier Hardcore Changelog

## 1.1.1

- Run check and Export the answer sit side by side inside the window again, at their intended sizes.

## 1.1.0

- The Hardcore tab: registers through Dossier 4.2's variant platform and
  docks after the content tabs. The question at the top, the verdict big
  and plain, the five checks as pass/flag rows worst first, Run check and
  Export the answer buttons. Last run renders on open; a fresh character
  sees an honest empty state.
- Home card registration, a settings section on Core's Options page, and
  `/dossier hardcore` (plus `/dossier hardcore check` to run it) — with
  `/dhc` and `/dossierhardcore` working exactly as before.
- Update-either-way promise: works with Dossier 4.1 and newer; the
  Hardcore tab appears with Dossier 4.2+. Without the platform the addon
  behaves exactly as 1.0 — no errors, no nagging.
- No check or threshold changes. The export keeps its structure; only the
  version line reads 1.1.0.

## 1.0.0

- First release: survival-state checks for WoW Forever Hardcore.
- Five catastrophic-risk checks on every level-up and on demand (`/dhc check`): gear vs level, zone range vs level, consumable counts, unspent talent points, equipment durability.
- Verdict is READY or FIX BEFORE CONTINUING, worst flag first; results persist per character.
- Targeted export answering "Am I in a good state to keep going with Hardcore, or do I need to fix something?", shown in Dossier's copy window.
- Reads equipment, bags, and identity from Dossier (required dependency); zone text and unspent points are its own guarded reads.
- The Core tab registration (Hardcore tab, home card, settings panel, `/dossier hardcore`) ships with Dossier's 5.0 variant platform as a separate Core prep step.
