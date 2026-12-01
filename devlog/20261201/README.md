# December 1, 2026: the quality-of-life pass

The user asked for a QA round looking for quality-of-life improvements. I played a voyage of about 120 turns (seed
21) and found 14 places where the game cost keypresses or kept information back. The user went through them one at a
time and chose:

- **Keys acting on a changed menu.** When an encounter ends, the cursor now lands on **Sail there** if a course is
  set, or **Sail** if not, instead of Set heading, where a stray Enter used to drop the course. Arriving alongside
  puts it on **Dock**, arriving over a wreck puts it on **Dive**, and setting a course (Head for, or steering for a
  wreck) puts it on Sail there.
- **Buying** goes back to the goods list with that good highlighted. Before, the cursor landed on Sell all, so one
  more Enter sold everything back at a loss.
- **Sail there**, a new sea menu choice while a course is set, sails until you arrive. It stops for anything that
  stops sailing now (encounters, entering a storm, land, the edge of the chart) and when the food runs out.
- **The course line** gives the distance and the bearing: "For Olopul, 54 leagues NE".
- **Food** says about how long it lasts with everyone aboard eating, rats included: "Food 247 (197 turns)". The top
  bar is now laid out by text width, so the longer line fits.
- **Chart, price book and captain's log** can be opened in port (Chart is on the port menu).
- **Cargo a market doesn't want** is listed, greyed: "Woolens: not wanted here". Choosing it says so.
- **Buy max** says how many and for what: "Buy max: 15 for 237".
- **The cargo panel** shows what each line would sell for at this market (or "not wanted"); at sea the column is
  "Base value".
- **Delivery and passage lists** give leagues, turns left and pay: "To Pima, 66 lg, 132 turns, 378". The carried
  list does the same, or says "late".
- **Fight it out** (Hunt it down for a whale) fights rounds until the encounter ends. It breaks off after a round that
  leaves the hull or the captain below a third, or the fighters below half their strength, with the cursor on Flee
  (Let it go for a whale).
- **The log** leaves out what came to nothing: "Both miss.", "Hit 5; it misses.", "You miss. Hull -9.",
  "Caught, but it misses." A line that repeats counts up instead: "Heading 000 N. (x4)".
- **Visual:** the top bar's second line ("Hull clean 86%") no longer shows through the market's panel, and island
  names at the edge of the sea view stay inside it.

Not chosen: a summary page for the price book, a hint where unwanted cargo sells, and Buy max keeping money back.

No save change (still version 17). 140 tests (six new).

## The bot

The bot from the third QA pass played 24 worlds with each new choice in place of the old one:

| Strategy | Median score | Sank |
|---|---|---|
| Trade and deliver, sloop (Sail 5 turns at a time) | 5,028 | 0 |
| The same with Sail there | 5,028 | 0 |
| The same with Fight it out | 5,291 | 1 |
| 3 crew, fighting pirates (Fight) | 1,729 | 3 |
| 3 crew, fighting pirates (Fight it out) | 1,233 | 1 |

Sail there plays out turn for turn as repeated sailing does, so its voyages come out the same. Fight it out changes
little: breaking off saves some ships, and running from a won-looking fight costs some prizes.
