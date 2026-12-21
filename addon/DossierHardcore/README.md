# Dossier Hardcore

Survival-state checks for WoW Forever Hardcore, built on top of Dossier.

Dossier answers "what is my character." Dossier Hardcore answers one question:
"Am I in a good state to keep going with Hardcore, or do I need to fix something?"

- Requires Dossier (declared dependency, co-installed, never modifies it).
- Runs a five-check survival scan on every level-up and on demand (`/dhc check`).
- Verdict is READY or FIX BEFORE CONTINUING; the last run persists per character.
- `/dhc check` shows the targeted export in Dossier's copy window.

Status: with Dossier 4.2+ the Hardcore tab, home card, settings panel,
and `/dossier hardcore` dock through Core's variant platform. Against
Dossier 4.1 the addon behaves exactly as 1.0: checks, verdict, `/dhc
check`, and chat-print on flagged level-ups.
