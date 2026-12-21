# Dossier Hardcore Changelog

## 1.0.0

- First release: survival-state checks for WoW Forever Hardcore.
- Five catastrophic-risk checks on every level-up and on demand (`/dhc check`): gear vs level, zone range vs level, consumable counts, unspent talent points, equipment durability.
- Verdict is READY or FIX BEFORE CONTINUING, worst flag first; results persist per character.
- Targeted export answering "Am I in a good state to keep going with Hardcore, or do I need to fix something?", shown in Dossier's copy window.
- Reads equipment, bags, and identity from Dossier (required dependency); zone text and unspent points are its own guarded reads.
- The Core tab registration (Hardcore tab, home card, settings panel, `/dossier hardcore`) ships with Dossier's 5.0 variant platform as a separate Core prep step.
