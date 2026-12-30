# Dossier Hardcore Changelog

## 2.4.0

- F6 Deathlog integration: a read-only pull of Deathlog 0.7.4's own saved tables (`deathlog_data` per realm, `deathlog_personal_data`, `deathlog_char_data` identity) powers a new Deathlog Records band whose All Deaths section lists every pulled death latest-first (realm deaths grouped by realm, then personal deaths), with the fields Deathlog actually stores (name, level, date, guild, killer source, zone, x/y, playtime, last words). Nothing is written to Deathlog's tables; no new SavedVariables. Empty tables render an honest empty state.
- F7 The Deadliest: a new Records panel beside The Fallen ranking the pulled deaths' killers first (kill count, ties prefer the smaller zone), each entry carrying Killer and Zone labels, its preferred killer-vs-zone pair, and full per-zone counts, mirroring Deathlog's own most-deadly-by-zone statistics. Above the live rows sits the historical layer: aggregate counts only (top-10 creatures, top-10 zones, seven level bands) from the Deathlog db_vanilla dataset (snapshot 2026-03-22, 1,237,635 deaths, README-permitted reuse), with the snapshot date credited on the panel wherever the numbers show.
- Nothing else changes: recording behavior (The Fallen, Close Calls, Long Life, Danger Ledger), the Guardian, checks, prompt content, and the frozen export shape. Core is untouched.

## 2.3.5

- Shown-state family re-asserts itself on every render: every Records band line (Close Calls, Long Life, The Fallen, Danger Ledger) with its band header, and the builder's output box with its scroll and panel, are re-shown whenever their page renders. Cody's failing run measured section pages selected while the main frame stayed closed (creation under a hidden parent); a line hidden after creation now returns on re-render too. Nothing else changes about selection, nav, or sizing.
- Ranged weapon row is slot-scoped, never class-listed: the client answers slot existence through GetInventorySlotInfo("RangedSlot"), and what sits in that slot answers equipped through GetInventoryItemLink, with the equip-location scan (now including INVTYPE_THROWN) behind both. Classes with no ranged slot carry no ranged row at all - absent, not "Not checked" - and the verdict ignores them. A slot with nothing equipped vetoes only hunters; other classes pass with an honest optional note. Where the client cannot answer, the pre-2.3.5 Hunter-gated behavior is preserved exactly.
- The in-game selftest is removed: `/dhc selftest` and its check code are gone (the slash routes unknown words to help, as before), and the help output no longer advertises it. The build suite carries the same proofs directly. The settings card now describes the full eight-row survival scan including the slot-scoped ranged row.
- Nothing else changes: recording behavior, the Guardian, level-up and home-card routes, prompt content, and the frozen export shape. No new SavedVariables. Core is untouched.

- The Forever context block that opens the builder prompt now reads "an official Blizzard release — not retail WoW and not Classic Era" (was "a custom World of Warcraft server"). Nothing else in the prompt changes.

## 2.3.3

- Survival Check text is one standard step larger: check names and evidence lines move from GameFontHighlightSmall to GameFontHighlight; verdict, question, and buttons do not change. Short-fixture rows that wrap past one line (zone, consumables) still fit the measured content with no overlap.
- The verdict banner wears its own muted pair: deep desaturated red on a veto, deep desaturated green when READY. Verdict text, wording, icon, and placement do not change.
- Trinkets sit out the gear-vs-level check: both trinket slots are excluded from the average, the counted slots, and the worst slot, like shirt and tabard already were. A same-gap piece in a real armor slot still vetoes exactly as before.
- Above the band passes with honest words: a character over a zone's maximum now renders "above the band" instead of "inside the range". Thresholds and flags are untouched (below vetoes, thin margin warns, thin-or-better passes).
- Wheel clamp on every scroller: page scrolls and the builder's two inner scrollers (type list, prompt output) read the real scroll range, ignore the wheel when it is 0, and clamp the offset into [0, range] - the same contract as Core's CreatePlainScroll (Hardcore keeps its 20px step). Short pages no longer scroll; tall pages stop exactly at their end and top.
- Nothing else changes: recording behavior (The Fallen, Close Calls, Long Life, Danger Ledger), the Guardian, the frozen 1.x export block (byte-identical apart from the version line and the two excluded-slot deltas), and prompt content. No new SavedVariables. Core is untouched.

## 2.3.2

- Survival Check rows share one left edge: the first row indents 16px past the verdict so its icon starts at the verdict banner's left edge, and every later row chains straight down instead of staircasing 24px per row. The shared renderer serves the rail-section and legacy pages alike, so both get the fix.
- Unreadable is not a pass: any check whose data route returned unreadable now renders "Not checked: <reason>" in the neutral color with no Pass wording - zone with no verdict, unspent points unreadable, durability with no gear list, bag space unreadable, hearthstone unreadable, ranged with no verdict. Unreadable never flags, never vetoes, never moves the verdict; the frozen export is byte-identical apart from the version line.
- Prompt Builder drops the Update prompt button and fills live like Core's builder: selecting a type assembles its prompt immediately, and typing in the question box re-assembles on every keystroke. Copy prompt is unchanged (focus output, select all). Types, Guide fold-in, and prompt content are unchanged.
- Builder type rows drive Core's selected state, so their stock icons render readable: the five icon strings were always valid (the same pool Core 5.1.2 renders), but the chips kept Core's near-black header tint because SetSelected was never called; the active type is now marked selected like Core's builder.
- Nothing else changes: recording behavior (The Fallen, Close Calls, Long Life, Danger Ledger), the Guardian, the 2.1.2 event-error fixes, the 2.3.0 scroll fixes, and the frozen 1.x export block (byte-identical apart from the version line). No new SavedVariables. Core is untouched.

## 2.3.1

- Records bands span the pane: the first title pins both top corners, so no band can inherit a text-sized width again, and each header bar (title plus live count) carries its entries one per line. Leftover narrowing found in testing (bodies chained from the inset titles) now chains from the full-width bars.
- Section scroll has no floor: each page sizes to its measured chain filled to the viewport, so short pages carry no phantom range. The 400 survives only for degenerate (unmeasurable) sections. RenderTabPage sizes again after the refresh lands, never before.
- Survival Check is a designed report on the shared renderer: verdict banner (crimson on a veto), one icon row per check with its evidence, crimson vetoes, amber warnings, neutral passes. New route-backed checks: free bag slots (vetoes on zero), hearthstone cooldown (warns, never vetoes), hunter ranged weapon (vetoes). Bandage-vs-target, drink split, and oils/stones were rejected on the route rule (already covered or no ID list, never invented). The five original checks, their evidence, and the verdict wording do not change; new vetoes ride the existing flag list, so the frozen export is byte-identical apart from the version line.
- Survival Check rail icon is the sword (INV_Sword_01), no longer Help's question mark; the letter chip remains only Core's load-failure fallback. Type buttons carry five distinct stock icons from the same proven pool.
- Prompt Builder mirrors Core 5.1.2's Build a prompt geometry (search box, scrollable type list, question box, output filling the right side, Copy focusing and selecting all) with two deliberate deltas: no optional-section row (Hardcore has none) and a chromeless output scroll (no visible sliders). The HC builder output renders within 10% of Core's at the same window size.
- Nothing else changes: Guardian behavior, the 2.1.2/2.3.0 event/guard fixes, recording behavior, no new SavedVariables. Core is untouched.

## 2.3.0

- Guide folded into the builder: the level_route prompt type carries the full Survival Guide as its own block (intent still quoted verbatim); every other type assembles exactly as before, and the export block is byte-identical apart from the version line. The Guide section leaves Core's rail; the legacy stacked page keeps its guide panel.
- Builder fill fixed on section pages: type clicks fill every page that owns a builder output (was: first tab page in iteration order, usually a silent no-op). Copy path, button order, and the 2.2 closure fix unchanged.
- Section scroll measured per page from the anchor chain (no more screen-geometry reads that return nil on hidden pages): the 1400px fallback is gone, floor stays 400.
- Records redesigned as four full-width titled bands (The Fallen, Close calls, Long Life, Danger Ledger); each band clamps to the pane and wraps.
- Survival Check is a designed report: every check row renders its name, Flag/Pass, one-line reason, and the numbers it used. New checks: hunter pet food (Combat pet diet route), hunter ammo (ammo slot), warlock soul shards, carried hearthstone; unspent points quote their route (client API, derived, unreadable). Each new veto flips the verdict.
- Real rail icons per section (client stock textures rendered by Core's rail builder); the tab keeps its emblem.
- Nothing else changes: the five checks and verdict wording, band targets, the parent-zone route, derived unspent points, event/guard fixes, Guardian behavior, no new SavedVariables. Core is untouched.

## 2.2.0

- Sections move into Core's left rail on Dossier Core 5.1.0 (PLATFORM_API 2): group CHECK holds Survival Check; group SURVIVAL holds Records, Survival Guide, Prompt Builder. Each section is its own full page; opening the tab lands on Survival Check. Requires Core 5.1.0 for the rail sections; Core itself is untouched.
- Empty pages fixed: switching sections on the legacy in-page list now resets the page scroll; a stale offset could leave a short panel's content above the viewport (correct marker, blank pane). Section pages own their scroll each, so the class cannot recur there.
- On older Cores the tab keeps the 2.1.2 in-page section list exactly (labels working), plus the scroll reset.
- Nothing else changes: the five checks and verdict wording, band targets, the builder and its closure fix, the parent-zone route, derived unspent points, the 2.1.2 event/guard fixes, Guardian behavior, the 1.x export block byte-identical, no new SavedVariables.

## 2.1.2

- Event spam fixed: a failing health or Guardian handler used to print an "event problem" line on every event. The failure sites now run guarded, and the guard prints at most once per event per session - repeats count silently while tracking continues.
- Nothing else changes: the five checks and verdict wording, close-call thresholds, Guardian transition rules, the builder, navigation, the parent-zone and unspent-points routes, and the export work exactly as 2.1.1.

## 2.1.1

- Section list renders its labels: group headers CHECK and SURVIVAL, rows Survival Check, Records, Survival Guide, Prompt Builder. The paint wrote through native button text, which has no visible sink on the client's buttons; it now writes the label FontString child, the way Core paints its own rail.
- Nothing else changes: panels, switching, the builder, the check, the export, and the settings work exactly as 2.1.0.

## 2.1.0

- Section navigation: the Hardcore page is now two collapsible groups (Check, Survival) with four sections - Survival Check, Records, Survival Guide, Prompt Builder - one visible at a time. Records holds all four bands (Fallen, close calls, Long Life, ledger), and the guide gets the full page at last (no more fixed-height slot). The old single-page render still works underneath.
- Prompt builder buttons fixed: each of the five ready-made prompts now fills the builder with its own question. (On the live client every button was assembling the last prompt instead.)
- Inn checks now resolve the parent zone: an inn inside a subzone (a Lakeshire inn inside Redridge) checks against the parent zone's level band.
- Unspent talent points are reported honestly: the client reading first, then earned-minus-spent, else a plain line saying the client could not be read.
- Nothing else changes: the check, the records, the export, and the settings work exactly as 2.0.1.

## 2.0.1

- The Hardcore tab fits the window now. The Survival Guide poured ~40 lines straight down the page, over the watermark and past the bottom edge. The guide lives in a fixed-height scroll box instead — all six bands stay reachable by mousewheel — and the whole tab scrolls, so every section is reachable at any window size. The center watermark is gone (the header emblem stays).
- Nothing else changes: the check, the records, the builder, and the export work exactly as 2.0.0.

## 2.0.0

- Dossier Hardcore is now a survival companion, not just a checklist: it remembers your dead, counts your close calls, banks your time alive, and maps your most dangerous zones.
- The Fallen: when a flagged Hardcore character dies, the death is recorded with name, level, class, zone, and time. One entry per death, kept on the tab.
- Close calls: dropping to 10% health or below (5% and below in combat) is recorded with the zone and time, keeping the 50 most recent.
- Long Life: the addon banks your time alive as you play and notes a snapshot at each 10-level milestone.
- Danger Ledger: the tab lists your most dangerous zones from deaths and close calls, so you can see where the risk really is.
- Prompt builder: five ready-made prompts (Should I go on? Level safely? Gear for survival? I nearly died? Next session?) built from your real character data, with a box for your own question and a Copy button.
- Survival Guide: target potion, bandage, food, and water stocks for your level band, with your own band marked.
- Guardian: warns in chat when a new check flag appears, plus a heads-up when you enter a zone where you have died or nearly died before. On by default; switch it in settings.
- Settings: "This character is Hardcore" marks a character for the memorial until the February 4 launch signal lands; "Guardian warnings" switches the chat warnings.
- The export now appends memorial, records, guide, prompt-data, and ledger sections when there is something to say; empty sections stay out of the report.
- No killer names: the game does not report what killed you, so the memorial records the death, never a guess at the cause.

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
