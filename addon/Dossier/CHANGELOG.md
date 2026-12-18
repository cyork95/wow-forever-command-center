# Changelog

## 4.1.0 — "The Beautify Update"

- The redesign: the main window keeps the game's own look, with the
  character's portrait, name, level, class, and realm in the header band,
  icon sidebar tabs (including the new Auction House tab), and a status
  footer with the addon version and the last export's token size. The
  Export tab has a preset bar on top and section cards showing each
  section's token size; Create Export is the amber action. Section
  switches on the Options tab are styled toggles, grouped with plain
  labels. Suggested by user_uiufuh50g5zpv9a6, who also reported the name
  and Lockpicking issues below.
- Export presets: save the current section selection as a named group,
  apply it in one click, delete it when done. Presets live on the
  account; applying one sets the current character's selection. Three
  defaults ship (Full Report, Character, Inventory), seeded once on the
  first 4.1 load and ordinary presets afterwards.
- The Auction House tab shows the same Auction House Advice the export
  computes, from the same numbers: Sell on the Auction House, Sell to a
  Vendor, Keep/Hold, Convert before selling, Disenchant instead, and Buy
  to disenchant, with the listings-not-sales honesty labels intact. It
  refreshes when the tab opens and on the Refresh button, never live,
  and says plainly when the Advice switch is off, PriceTracker is
  missing, or there is not enough data yet.
- Settings are grouped: Display, Core sections, Other addons (the
  integration switches together again), and Auction House. Nothing was
  renamed and no defaults changed — a 4.0.0 setup loads exactly as it was.
- The minimap button registers through LibDBIcon-1.0 when it is present,
  so button-bag addons can collect it. Clicks are unchanged (left opens
  the panel, right toggles the kill panel), and the same toggle and
  per-character angle are reused.
- The export header always carries the character's name, level, class,
  and realm now, even with every section switched off. Reported by
  user_uiufuh50g5zpv9a6: the name used to ride only with Character Stats.
- Skills completeness: the export lists every skill category the client
  panel shows, under its own heading — Class Skills (Lockpicking on
  rogues, reported by user_uiufuh50g5zpv9a6), Languages (Comprehension),
  and the rest — in the same line style as Professions and Secondary
  Skills.
- Usability: a first export lands on the Export tab with one hint line
  that never shows again once an export exists; "View last export"
  re-opens the current character's most recent export text without
  regenerating it; /dossier help prints the slash commands, and
  /dossier export and /dossier auction jump straight to their tabs.
- Signature art, placed from Cody-approved textures: the header emblem
  and the Export-tab watermark ship in the addon's Textures folder and
  render through the load-safe slots (still hidden without error if the
  files are ever absent).

- Fix pass 1 (Cody's in-game test): the Options page layout collapsed
  because one cursor tracked both container and card coordinates — rows
  landed on titles and on each other, cards and the scroll area sized
  wrong, descriptions clipped, and piled toggles read as amber bars. The
  layout now keeps strictly separate coordinate spaces with wrapped
  descriptions and content-sized cards; keys, defaults, and behavior
  unchanged. Sidebar tabs use the game's own icon textures with letter
  chips as fallback. The export ships three default presets (Full
  Report, Character, Inventory), seeded once on the first 4.1 load and
  ordinary presets afterwards, and the preset empty-state copy points
  below the bar where the cards are.

## 4.0.0

- Auction House Advice (new Other-addons switch, default OFF): 7-day
  rolling averages of PriceTracker's listed prices for items in bags and
  bank; one bucket per item (Sell on the Auction House, Sell to a Vendor,
  Keep / Hold) with the 10% vendor margin, fresh-data, and movement gates;
  est. sold/day as a labelled net-movement estimate (day-to-day changes in
  listed quantity, never confirmed sales); convert-before-selling for
  smeltable ore (Mining plus the smelt known, otherwise "needs a miner");
  expected disenchant value for held greens/blues/purples plus
  buy-to-disenchant deals (Enchanting required, otherwise "needs an
  enchanter"); the listings-not-sales caveat on every line. The feature
  needs several days of PriceTracker data before its advice is
  well-founded. With the switch off it leaves the export byte-for-byte
  unchanged.
- Price-history plumbing behind it: suffixed-gear ("gr:") price keys now
  join for the 2.3.x auction-price annotation too (previously only plain
  item IDs matched, so suffixed gear never priced); per-item daily series
  with the median/upstreamMin/minSeen daily-price rule; Dossier-owned
  30-day price snapshots (internal only, never exported).
- Export size reductions, same facts in less bulk: Biography keeps the
  most recent 7 days or 500 events verbatim and rolls older days up per
  day; Quest history caps at the 100 most recent (counts stay full
  totals); AddOns trims to one counts line plus loaded names (integrated
  addons keep versions). Timestamp-based biography consumers only see the
  recent tier now.
- Integrations since 2.2.18: PriceTracker annotations, Kerzo's Gold
  Tracker gold section, Total RP 3 profiles (read from TRP3_Profiles),
  AllTheThings counts, TheFishingLog (exact counter keys),
  ForeverDungeonJournal counts, and Questie Journey; formatter integer
  hardening for large values; the TRP3 profile-reader fix.

## 2.3.2

- Fixed the Total RP 3 reader looking in the wrong place: it read TRP3_Register.profiles (the client's runtime aggregation) instead of the TRP3_Profiles saved variables, so a linked profile could be missed and the Roleplay profile section silently stayed out of the export. The reader now goes TRP3_Characters to the profile ID to TRP3_Profiles, with the runtime table as fallback, and also picks up the profileName field sparse profiles carry.

## 2.3.1

- Fixed the whole export failing with "integer overflow attempting to store 716641504673" (nothing exported at all). The Fishing log reader added up every number in TheFishingLog's data whose name sounded counter-like, including first/last-catch timestamps and a microsecond fishing-time total, and the formatter then fed that 12-digit sum to a 32-bit integer slot. Catch totals now come only from fields that unambiguously mean fish caught, and every export number that can outgrow 32 bits prints as an exact decimal string, so this class of failure cannot abort an export again.
- This changes one Fishing log line on affected characters: "Recorded catches" is the true catch count now, not the absorbed timestamp/duration sum.

## 2.3.0

- New export sections from other addons, each with its own switch under Other addons and each left out of the report unless that switch is on and the addon is loaded. Requested on CurseForge by Kincayd: Auction prices from Auctionator's PriceTracker (what your held items are worth, most valuable first, plus a total), Kerzo's Gold Tracker (latest known gold per character, the account total, and a summary by category), and Total RP 3 (this character's linked roleplay profile, capped; no linked profile means no section).
- Also new: Collection summary from AllTheThings (per-category counts for this character and the account-wide source count; no percentages, since the saved data holds no totals), Fishing log from TheFishingLog (spots fished per zone and recorded catches, never a coordinate dump), and Dungeon journal from ForeverDungeonJournal (bosses killed per dungeon, maps unlocked, Scarlet Monastery doors found, and runs logged; boss entries are NPC IDs the journal's own tables would name, so the export reports dungeons and kill counts instead).
- The export header now lists which Other addons integrations were active for that export, so a reader (human or AI) knows what the report includes.

## 2.2.19

- The export can include Quest history from Questie's journey: when each quest was accepted, completed, or abandoned and at what level, plus level-ups. It needs Questie installed, and it stays out of the report unless Other addons and its Questie switch are both on.

## 2.2.18

- A hunter pet or a warlock demon kill counts for that character when the pet's target dies, the same as your own killing blow. A creature another player tagged first is not counted.
- The export can include the combat pet that is out, or the last one dismissed, and the pets in the stable. Combat pet can be switched off on the Options tab, or left out of one export.

## 2.2.13

- Marking a task done greys out that button and changes the line from Due today to Done today. A small Undo under the button puts it back on the schedule.

## 2.2.12

- A task can repeat each month or each year, as well as each day, each week, or just once. Marking it done keeps it done until that month or year ends.
- Each note has a title and a body. Two notes sit on a line, and the body wraps so the whole note shows.

## 2.2.11

- Notes are their own tab. Each note is a box you can add, edit, or delete. The Tasks tab and the task panel no longer hold notes.

## 2.2.10

- The task panel uses the same choices as the session panel: show it, lock it, pick which lines, and set the background. The lines are colored instead of plain text.

## 2.2.9

- The Quests tab is gone. Dossier no longer records a completed-quest list. Saved rows stay. Questie still has the journey, on the site and in game. A turn-in is still a Biography line, and it can still mark a task done.
- Each task can be marked done for the day or the week, edited, or deleted. The list says "Due today" and "Done this week" instead of "open" and "daily".
- Notes on the Tasks tab are boxes you can add, edit, and delete.

## 2.2.8

- The Professions tab is gone. Dossier no longer records skill ranks. Saved rows stay. Altoholic still shows them on the site, and opening a profession window still fills the recipe section of an export.
- The window is shorter, and each tab sits inset from both sides of the rail so the labels that remain fit.
- Options lists the switches that are still in the addon: Biography, Kills, Session, Mail, Lockouts, Tasks, Quests, Shopping list, Screenshotter, and Other addons.
