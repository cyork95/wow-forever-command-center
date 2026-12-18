# Other addons

Dossier does not have a Companions tab. One Options switch, **Other addons**, lets Dossier read character data another addon already saved and fold it into the normal report. `/dossier off companions` stops those reads. Saved data stays. See [[Options]].

If a companion addon changes how it saves data, its block says it could not be read. The rest of the export still works.

## What each one adds

| Addon | What it adds |
| --- | --- |
| Syndicator | Your mail, and your bank contents while the bank is closed |
| AllTheThings | Deaths, quests, areas explored, time played, and mount, pet, toy, and title counts |
| Questie | Quest history from its journey for this character: accepts, completions, abandonments, and level-ups, as its own export section |
| PriceTracker (Auctionator) | Auction prices for items in your bags and bank, most valuable first, plus a total, as its own export section |
| Auction House Advice | Item-by-item advice from PriceTracker data — what to sell on the auction house this week, what to sell to a vendor, and what to keep — plus convert-before-selling and expected disenchant value. Default OFF with its own switch; advisory text only, never posts or moves anything. Needs several days of PriceTracker data before its advice is well-founded. See below |
| Kerzo's Gold Tracker | Latest known gold per character, the account total, and a summary by category, as its own export section |
| Total RP 3 | This character's linked roleplay profile, capped, as its own export section. No linked profile means no section |
| AllTheThings | Collection summary: per-category completion counts for this character, plus the account-wide source count, as its own export section (counts only, no percentages) |
| TheFishingLog | Fishing log: spots fished per zone and recorded catches, as its own export section |
| ForeverDungeonJournal | Dungeon journal: bosses killed per dungeon, maps unlocked, Scarlet Monastery doors found, and runs logged, as its own export section |
| Nova Instance Tracker | Your saved lockouts and recent instance runs |
| Profession Master | Every recipe you know, grouped by profession |
| Auctionator | The auction price of each stack in your bags, plus a total |
| Talents Forever | Your planned talent build and saved builds for your class |
| KillDex | Total kills, creature types, your top 15 creatures, and items seen dropping. Shown as **Built into Dossier** and left out once Dossier has kills of its own. See [[Kills]] |
| Memento | The boss kills it recorded. Shown as **Built into Dossier** while the Screenshotter is on and Memento is not loaded. See [[Screenshotter]] |

Until Dossier has saved the bank itself, the Bank section can use Syndicator's copy. Until it has saved a profession, Profession Details can use Profession Master's recipes. Those fallbacks are labeled with where the copy came from. See [[Making an export]].

## Auction House Advice

This is the opt-in section fed by PriceTracker data (its own switch under Options, in the Auction House group, default OFF). With the switch off, PriceTracker absent, or no usable price data, the section is omitted entirely and the rest of the export reads exactly as it would without it. The same advice shows on the Auction House tab in the main window, with a Refresh button; the tab says plainly which of the three cases holds.

Each held item lands in exactly one bucket: **Sell on the Auction House** (the 7-day listed-price average, net of the 5% auction cut, beats the vendor price by at least 10% with recent data and estimated sales), **Sell to a Vendor** (the net average is at or below the vendor price, or there are no recent listings), or **Keep / Hold** (with the reason: trending up, too little history, or listed but with no estimated sales). PriceTracker records listed prices, not sales, and the section says so; wording never claims sales volume or speed. "Est. sold/day" is inferred from day-to-day changes in listed quantity, not a record of actual sales.

**Convert before selling** compares selling raw ore as-is against smelting first on the player's actual quantities, using the Classic/Forever smelting yields (Copper/Tin/Silver/Iron/Gold/Mithril/Thorium 1:1, Bronze 1 Copper Bar + 1 Tin Bar into 2 Bronze Bars). A line appears only when converting wins by at least 10% and the character knows Mining plus the smelt — otherwise it reads "needs a miner".

**Disenchant instead** gives the expected material value of disenchanting held green/blue/purple weapons and armor (an average over many disenchants, never guaranteed), and **Buy to disenchant** lists unheld deals whose listed price sits below their expected value. Lines without Enchanting read "needs an enchanter".

Want another addon covered? Ask in the comments on the CurseForge project. Dossier only reads character data another addon already stores. It does not take actions for you.
