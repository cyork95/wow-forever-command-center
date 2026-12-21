# Dossier Hardcore

Survival-state checks for WoW Forever Hardcore, built on top of Dossier.

Dossier answers "what is my character." Dossier Hardcore answers one question:
"Am I in a good state to keep going with Hardcore, or do I need to fix something?"

- Requires Dossier (declared dependency, co-installed, never modifies it).
- Runs a five-check survival scan on every level-up and on demand (`/dhc check`).
- Verdict is READY or FIX BEFORE CONTINUING; the last run persists per character.
- `/dhc check` shows the targeted export in Dossier's copy window.

Status: v1 runs checks, verdict, export, and slash command. The Core window
tab (plus home card, settings panel, and `/dossier hardcore`) docks through
Dossier's 5.0 variant tab registration, which is a separate Core prep step.
Until then the flagged level-up surfaces in chat.
