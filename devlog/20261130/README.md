# November 30, 2026: the third QA pass

The user asked for a QA pass on balance, useless features and fun. This time a bot played whole voyages under the real
rules: it knows every island's true prices and the whole chart, so it is an upper bound on a careful trader, not a
model of a person. It played 24 worlds for each strategy (12 for long voyages).

What it found: rats decided survival (up to 250 aboard, eating 12 rations a turn; Thieves starved in 9 of 24 voyages,
long voyages in 7 of 12), crew cost more than they earned, bigger ships did not pay, taking command made no
difference, storms almost never caught a ship on a course, and deliveries, businesses and Ula's blessing were weak.
The user went through the findings one at a time and chose:

- **Rats:** a hunt takes one turn, and every hunt kills at least one or two whatever the Track skill. Rats breed half
  as often (4% a turn) and peak at 100. A **ship's cat** at the shipyard (150) halves the chance rats board and catches
  one in four turns.
- **Crew:** wages are counted per 15 turns instead of 10, a third less.
- **Ships:** about 30% cheaper. Junk 1,000, brig 2,100, extra hold 280, copper 420, cabin 200, timbers 350.
- **Taking command:** left as it is.
- **Deliveries and passengers** pay twice as much. **Blessings** cost 60 favour, not 100. **Businesses** cost 10
  months' output, not 16.
- **Professions:** to be measured again after the rat changes (below).
- **Pirates** leave a ship alone unless its cargo is worth 100 or more at base value (rations don't count).
- **Storms** drift twice as fast, so a course can still be caught.
- **Save version 17** adds the cat. Older saves load without one, with any swarm over 100 cut to 100.
- 134 tests (four new).

## The bot again, after the changes

| Strategy (normal voyage unless noted) | Before | After |
|---|---|---|
| Trade and deliver, sloop | 3,375 | 5,028 |
| Trade only | 3,974 | 4,618 |
| Junk | 3,350 | 5,955 |
| Brig with two extra holds | 2,598 | 3,738 |
| Copper | 3,594 | 5,319 |
| Three crew | 1,032 | 1,729 |
| Businesses | 3,227 | 7,119 |
| Hunter / Thief / Warrior | 4,814 / 3,033 / 3,889 | 5,051 / 4,465 / 4,300 |
| With a cat | | 4,711 |
| Short voyage | 2,289 | 2,827 |
| Long voyage | 3,714 | 7,960 |

Nobody starved on a normal or long voyage without crew (before: 3 of 24, and 7 of 12 long). The professions are now
within about 15% of each other. Storms cost about 4 to 6 hull a voyage on a course (before, about 1). Still weak:
crew for a trader, and the brig with extra holds, since a bigger cargo still moves prices against you (the user kept
the markets as they are).
