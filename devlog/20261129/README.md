# November 29, 2026: Phase 11, sunken treasure

Not posted. A working record.

- The user chose **three wrecks a world**; dives that risk **turns and failure, the diver's life, a guardian and wear
  on the bell**; **forgeries a good Bargain spots**; and treasure of **money and rare goods**.
- **Wrecks:** three per world, placed from the seed in open water (no land within four tiles). Each holds a chest of
  500 to 1,000 in gold, 2 to 5 pearls and 2 to 5 coral; two in five are watched by a guardian.
- **Maps:** each wreck's map is in three pieces. When you dock at an island with a dark alley, there is an even chance
  a seller has a piece you lack, for 120 to 200. One in four is a forgery: the best Bargain aboard, plus ten, is the
  chance to spot it, and a spotted forgery is not for sale; otherwise you find out when the ink smears and the money is
  gone. The alley's panel says what the seller has.
- **A whole map** marks the wreck with a red cross on the chart and the sea view, logs it in the captain's log, and
  adds "Steer for wreck N" to the sea menu, with the distance and bearing. It sets a course like Head for (round
  islands and seen storms) and stops over the wreck; a straight heading ran into islands in the browser check.
- **The diving bell:** 800 at a shipyard (under Fittings); every dive has a one-in-five chance of damaging it, and a
  damaged bell is mended at a shipyard for 150.
- **Diving:** beside the wreck the sea menu offers "Dive on the wreck". A guarded wreck's guardian rises first: a sea
  monster half again as strong, fought (or fled) as any encounter; once beaten it stays beaten. A dive takes four
  turns. The diver is the crew member with the best Spot (the captain when sailing alone), and succeeds on 30% plus
  half their Spot, at most 85%. A failed dive drowns the diver one time in seven or so (the captain, alone, is badly
  hurt instead). Raised, the gold goes to your purse and the pearls and coral to the hold, as much as fits.
- **Save version 14** adds the wrecks' pieces, salvage and guardians, the bell, the encounter's guardian and the alley
  seller. Older saves load with none of these.
- **Island names** (the user's request, November 29, 2026): each charted island's name is written over it in the sea
  view and on the chart, gold for a delivery's destination, and "????" until you have docked there.
- **Fix:** the dark alley's table text had been centred on the old 240-wide view since the move to 800 by 480; it is
  centred on its box again.
- 119 tests (eight new).

## The QA pass (the user's decisions, November 29, 2026)

Before Phase 12 the user asked for a thorough QA pass: exploits, fun against chores, meaningful trade-offs, and
whether each system belongs. Claude measured every money source with a native harness running the real rules over
twenty worlds. It found free rerolls in port, unlimited merfolk pearls, a positive dark alley at top Gaming,
reputation for sale by buying and selling back, a score inflated by cheap cargo, and businesses as the obvious buy;
treasure about broke even. The user chose:

- **Port time: both.** Docking and casting off each take a turn, and an island's offers, passengers, sailors, map
  seller and vendor stock are new only after 20 turns away ("Nothing new since your last call").
- **Merfolk: a capped windfall.** They carry 3 to 8 pearls and 2 to 6 coral and buy at most ten of your goods, the
  dearest to them first; a meeting is worth a few hundred.
- **Score: money plus sale value.** Cargo at the nearest island that buys it, businesses at resale (half their
  price), and the ship, fittings and diving bell at trade-in (half).
- **Treasure: relics.** Each wreck also holds a relic sacred to Ula or Tamaro (no hold space). Returned at any of
  that demigod's temples it wins 200 favour and 25 regard at every island with one of their temples.
- **Businesses: output feeds the market.** No stockpile or collecting: each month's output is sold into the island's
  market a unit at a time and the takings come straight to you, so a flooded market pays less and the good gets
  cheaper there. Price raised to 25 months' output. Over a normal voyage one bought at the start returned 1.1 to 3.9
  times its price in the harness, depending on its market.
- **Gods and age:** no curse for letting favour lapse; every captain starts at 40.
- **Voyage lengths:** short (1,000 turns), normal (2,500), long (5,000) or marathon (10,000), chosen on the Start
  screen; each keeps its own best score on the browser (normal keeps its old key).
- **Grinds:** a dark-alley hand takes a turn; regard comes only from sales, and not from selling a good back at the
  island where it was last bought.
- **Rations take hold space:** a ton for every hundred. A voyage starts with 300 (three tons).
- **Fishing** (the user's design): useful but desperate. Four fishing grounds wander the sea on slow circles (about a
  tile every 20 turns), worked out from the seed and the turn. The water is good near a ground's heart, fair further
  out and poor beyond; the HUD's bottom line says which where you are, but the grounds are on no chart. A Fish order
  takes one turn: about a ration in poor water, about three in fair, and six to eleven in good water depending on
  Track, against the four a crew of four eats.
- **The captain sails alone at first** (the user's note that three crew made the start harder): hire crew at a
  tavern when you can afford them.
- **Save version 15** adds the voyage length, each island's last call, where each good was last bought, the merfolk's
  stock, each business's takings and relics aboard. Older saves load as normal voyages.
- 125 tests (six new for the QA pass, and the fishing test rewritten).

## Phase 12: release materials (November 29, 2026)

- The user chose the **plain-slug page** (https://thegrumpygamedev.itch.io/seafarers-of-splorr, the 2021 game's,
  restricted) to carry the port; Classic's page is retired later on the user's yes naming it.
- **Cover:** `tools/make_cover.py` draws `assets/cover.png` (630 by 500) from the game's own Bountiful Bits coast tiles
  and the m6x11 font: two islands, the ship under sail, a wreck's red cross, and the title.
- **Screenshots:** `assets/screenshots/01-title.png` to `06-chart.png`, taken from the 800 by 480 canvas.
- **Page copy:** `ITCH_DESCRIPTION.md` rewritten for the finished game (short description, page text with the Latest
  version line, AI disclosure, credits, page settings); approved by the user. The ship is booked in Coxswain for
  December 8, 2026 (#45).
- **Feedback:** LootLocker game 109153 "Seafarers of SPLORR!!" made in the user's Chrome at their word (Guest Login;
  CORS for Pages, itch and `http://localhost:8317`; game categories Suggestion, Bug, Other). The user pasted the
  key; the "Send feedback" link under the game now shows, and one test report from localhost arrived and was
  resolved.
- **Fix:** the cargo panel's "Worth ... at base" no longer runs into the rations line (found while taking shots).

## The second QA pass (November 29, 2026)

With the first pass's changes in, the user asked for another pass on the same criteria. The harness found the first
round's exploits still closed, treasure now paying (about 2,230 in, 3,040 out, plus three relics), and training
competitive for a captain sailing alone (434 to take a skill from 10 to 50, against about 1,000 in wages for a sailor
of 55). New: businesses returned 1.5 times their price on a short voyage but 10 times on a marathon; a lone captain
breaks even fishing in poor water; ageing only matters on long voyages; a lone captain lost all 300 fights with
pirates with nothing saying so. The user chose:

- **Businesses: upkeep.** At the start of each month a business costs 10, plus 10 for every year owned, as it wears;
  one month in eight is a bad one (nothing made, upkeep still due); unpaid upkeep loses the business. Price lowered
  to 16 months' output. Measured over six worlds: about 1.4 times its price on a short voyage and 1.9 times at best on
  the others, if sold once the upkeep overtakes the takings (a yearly line in the log says when). The business panel
  shows its net takings, a month's takings now and the upkeep.
- **Fight odds:** the encounter card says "Your odds in a fight: poor, fair or good (n%)", from forty quick practice
  fights on a copy of the game (the real dice untouched), worked out again after each round, flight, parley or act.
- **The cargo panel** shows what the cargo would sell for, as the score counts it.
- **Quiet ports** say how long until new business: "new business in 18 turns."
- Ageing and fishing left as they are (the user's choice).
- **Bug fixed:** selling a business back left its takings behind, and the save's range check then refused the whole
  save. Selling (or losing) a business now clears them, and a version 15 save with the leftovers loads with them
  cleared.
- **Save version 16** adds each business's purchase turn and bad-month flag, and stores takings signed.
- 130 tests (five new).
