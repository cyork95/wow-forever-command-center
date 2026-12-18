# Window and commands

Type `/dossier` or left-click the minimap button to open the window. Right-click the minimap button to show or hide the live session panel.

`/aixport` is the old command from when the addon was called AIExport. It still works.

## Tabs

The header band always says whose dossier it is: portrait, name, level, class, and realm. The tabs down the left side have icons plus labels. A feature you turn off on the Options tab also hides its tab. Export, Auction House, Help, and Options stay.

| Tab | What it is |
| --- | --- |
| Export | The report sections, grouped into cards with token sizes, a preset bar, and **Create Export** |
| Auction House | The same Auction House Advice the export computes, with **Refresh** |
| Biography | Your timeline, 40 lines per page |
| Kills | Every creature you have killed, with drops and gold |
| Session | The timer, this session's rates, and the live panel options |
| Shopping | Items and recipes you plan to gather or buy |
| Screenshotter | Automatic screenshots at big moments |
| Ledger, Mail, Professions, Lockouts, Tasks, Quests | Gold, letters, skills, instances, tasks, and completed quests |
| Options | Display, Core sections, Other addons, and Auction House switch groups |
| Help | The in-game guide, and **Copy guide** |

A status footer shows the addon version and the last export's token size.

The same options are in the game's Settings, under **AddOns > Dossier**.

## Commands

| Command | What it does |
| --- | --- |
| `/dossier` | Open the Dossier window |
| `/dossier export` | Open the Export tab |
| `/dossier auction` | Open the Auction House tab |
| `/dossier bio` | Open the Biography tab |
| `/dossier kills` | Open the Kills tab |
| `/dossier session` | Open the Session tab |
| `/dossier panel` | Show or hide the live session panel |
| `/dossier shop` | Open the Shopping tab |
| `/dossier shots` | Open the Screenshotter tab |
| `/dossier shot` | Take a screenshot now |
| `/dossier ledger` | Open the Ledger tab |
| `/dossier tasks` | Open Tasks and the zone window |
| `/dossier options` | Open the Options tab |
| `/dossier settings` | Open Dossier's page in the game's Settings |
| `/dossier help` | Print the commands, and open the in-game guide |

## Turning a feature off

`/dossier off <feature>` stops that part. `/dossier on <feature>` turns it back on. The names you can use:

| You can type | Feature |
| --- | --- |
| `bio` or `biography` | Biography |
| `kills` or `kill` | Kills |
| `session`, `sessions`, or `panel` | Session |
| `shop` or `shopping` | Shopping list |
| `pet`, `pets`, or `stable` | Combat pet |
| `shots`, `screenshots`, `screenshotter`, or `shot` | Screenshotter |
| `companions` or `companion` | Other addons |

Examples: `/dossier off kills`, `/dossier on shop`.

A feature that is off stops watching the game. Its tab is hidden, its section on the Export tab is greyed out with `(off)` and left out of the report, and its commands say how to turn it back on. Nothing it already saved is deleted. The switches apply to every character on the account. Details are on [[Options]].
