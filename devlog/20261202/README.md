# December 2, 2026: another QA round

The user asked for another QA round. I played about 150 turns (seed 58, a custom captain with Bargain 65 and one
hired hand): trading, three deliveries (one late), a whale, merfolk, and pirates twice. I found 14 things; the user
went through them one at a time and chose:

- **Fight it out never broke off against pirates.** They beat you below 60% of your fighters' strength, and it only
  stopped below 50%, so it ran on to the robbery (four rounds, "Robbed of 169 and cargo!"). The user chose to break
  off first, at 70%. In testing that was not enough: one pirate round can take 60 health, and 25 of 40 lone-captain
  fights still ended in a robbery. So against pirates and merfolk, Fight it out now also stops **before** any round
  whose worst could see you beaten ("You break off: one bad round and they'd win."), and is greyed when that is
  already so. In 40 fights each, a lone captain is never robbed, and a crew of five fights some rounds first and is
  never robbed either. The 70% line stays for the rest.
- **After Sell all** the cursor goes onto Back. Before, it stayed on line 3, which had become "Buy max", so one more
  Enter bought it all back.
- **The fight card** marks the line on your bar where pirates and merfolk beat you, with "They beat you below 60"
  under it, and gives what a fight usually costs under the odds, from the same practice fights: "Usually costs: hull
  20, crew 10" (the median).
- **The price book** shows your own prices: where you are docked, just what the market's "Buy 1 at" and "Sell 1 at"
  say; elsewhere, the price recorded when you docked, after your bargaining and the island's regard for you. It is
  recorded on arrival only, so your own buying no longer makes a source look dear.
- **The cargo panel** gives the total on its own line, "Worth at the nearest buyers: 225", and says "No goods aboard."
  when only rations are.
- **The log** names spoiled goods ("Rats spoiled 1 flour, 2 salt fish.") and says when a delivery or a passenger was
  late: "Delivered 1, late: paid 112 (half)."
- **District symbols:** a little symbol for each shipyard, tavern, dark alley, delivery service, street vendor,
  temple, school and business, after the island in Head for and under its name on the chart, with a key along the
  chart's foot. Only for islands you have docked at (the user's idea: both places, with symbols).
- **No number keys** (the user's call: "abandon the number shortcuts, and just deal with the menu"). Menus are
  arrows, Enter, Esc and taps; the numbers are gone from the menus, the page's key line and the itch copy's "How to
  play".
- **Labels:** the one-round choices are "Fight a round" and, for a whale, "Strike once", beside "Fight it out" and
  "Hunt it down".
- **Pay them** is greyed when you can't afford it.
- **Costs on every buy and sell:** "Buy 10 for 183", "Buy 100 for 40", "Buy 500 for 205", "Sell 10 for 170", "Sell
  all: 13 for 217".
- **Esc** on the port and sea menus does nothing; Back to title is on the menu. Before, one stray Esc left the voyage.
- **Island names** stay between the top bar and the bottom one.

No save change (still version 17): the district symbols come from the seed and the islands you have docked at, the
price book still records the asked price, and the fight's cost is worked out again like the odds. 146 tests (six
new).

## The bot

The bot from the third QA pass, 24 worlds a row:

| Strategy | Median score | Sank |
|---|---|---|
| Trade and deliver, sloop | 5,028 | 0 |
| The same with Fight it out | 5,291 | 1 |
| 3 crew, fighting pirates (a round at a time) | 1,729 | 3 |
| 3 crew, fighting pirates (Fight it out) | 2,066 (was 1,233) | 1 (2 starved) |

# Later the same day: the user's manual QA pass

The user played it themself and sent three findings, planned together and approved:

- **New voyage in two steps** ("there should be one dialog for length of game, then a dialog for character
  creation"). First "How long a voyage": Short, Normal, Long and Marathon with their turns, each with a card giving
  its own best, the cursor on the last length chosen. Then "Choose a captain" (Quick start, the four professions,
  Custom), the chosen voyage named at the top. Esc steps back a dialog at a time: Custom to the captains, the
  captains to the lengths, the lengths to the title.
- **Unexplored sea is darker on the chart** ("any place i have not explored should show up darker than the ocean").
  The game now keeps the sea you have seen, a bit a tile, marked wherever the lookout's circle has been. The chart
  draws that in ocean blue and the rest dark; islands known from a letter show as land in the dark. **Save version
  18** adds the 1,800-byte record; older saves load with the sea around the ship and around every island you have
  docked at marked seen.
- **The sail settings have a purpose** ("is there any real reason to set speed for the ship? i never change it"). Before,
  slower sail only made you slower, with the same encounters and fouling every turn. The user chose all four uses,
  each growing from full sail (none) to quarter sail (all):
  - storms batter you less: a quarter of the damage at quarter sail, half at half sail;
  - the hull fouls in proportion to the sail, so about the same a league;
  - the lookout sees up to 3 tiles further and is up to 40% likelier to see trouble coming in time to steer away;
  - at half sail or less the crew trail lines and bring in a share of a standing turn's fishing ("Lines brought in 2
    rations."; the bottom bar says "Lines out").
  The Set speed menu shows a card with what the highlighted setting does.

148 tests (two new). The bot sails at full sail, and its five rows came out exactly as before (trade and deliver, sloop: median 5,028; 3 crew with Fight it out: 2,066).
