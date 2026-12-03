# December 3, 2026: the finishing pass

The user asked whether anything in the game looked or felt unfinished. I found six things, and the user went through
them one at a time:

- **A tutorial** (the user: "i think a full on tutorial is appropriate for a game of this depth"). Tutorial on the
  title (and end) menu sails a guided first voyage on a fixed world, in 31 steps:
  - the voyage length and the captain;
  - the market, buying flour cheap, and rations;
  - taking a delivery;
  - half sail with fishing lines, Head for and Sail there;
  - pirates sighted far off, steered away from;
  - docking where the delivery pays, selling the flour at a profit;
  - careening a side;
  - the chart.

  A card along the foot of the view says what each step is and why; the choice to make is marked with a gold arrow,
  the cursor is put on it, and every other choice is greyed and refused (the user chose to lock it to the step).
  "Leave tutorial" (or Back to title) is on every menu and puts back whatever voyage you had, exactly. Nothing is
  saved while it runs. At the end it becomes a real short voyage; if you already had one, the last card asks whether
  to keep sailing (replacing it) or go back to the old one. No random encounters during it, only its own pirates, so
  it plays the same every time; a test plays it through with Enter alone.
- **The end screen** says what happened: "STARVED / The food ran out", "SUNK / Sunk by pirates", "KILLED / You
  drowned diving a wreck" and so on, then the turn and the best. Drowning on a dive used to be logged as "You fell in
  the fight."
- **The skills card** on Choose a captain lists each skill with what it does now. It used to end "Melee: fights (to
  come)".
- **Rough edges:**
  - The chart, price book and log say what they are in port, as at sea, not "Docked at …".
  - Sea goods has its own header.
  - The tavern reads "Onosov, Warrior, wage 3".
  - The merfolk log "Bought a pearl for 36."
  - The new-voyage cards are sized to what they say.
- **The six itch screenshots** retaken from this build (seed 164, the same scenes): the title with Tutorial, the port,
  the market, the alley, the sea, and the chart's dark unexplored sea with district symbols.
- **The itch page text:** additions approved by the user ("Approve the copy"): the tutorial, the dark chart with its
  symbols, and slow sail.

No save change (still version 18): the tutorial is never saved, and the end screen's cause is set as the voyage ends.
152 tests (four new).

## The bot

The rules are unchanged and the bot never takes the tutorial. Its five rows came out exactly as before (trade and
deliver, sloop: median 5,028; 3 crew with Fight it out: 2,066).
