# November 28, 2026: Phase 9, wind, calendar, storms and rats

Not posted. A working record.

- The user chose **storms drawn on the map**, a **moderate wind**, seasons that change **wind, storms and prices**,
  and rats that **come aboard in port**.
- **Calendar:** a turn is a day, a month thirty days, and a voyage starts on 1 March, so 2,500 turns is about seven
  years. The HUD has a fourth line with the date and season (gold in autumn and winter), the wind, and any rats; it
  is left off while a card or sheet is drawn over the sea view.
- **Wind:** a direction and a force (calm, light, fresh, strong). Running before a strong wind is 130% of speed and
  beating into it 60%; a calm is 70% whatever the heading. The speed line shows the result whenever it differs from
  the sail set. The wind veers and backs, and its force rises and falls, more in autumn and winter.
- **Storms:** form 12 to 30 tiles from the ship (most often in autumn and winter, twice as often in a strong wind),
  last 60 to 150 turns, and drift downwind. In view they are drawn as dark cloud and rain, on the chart too. Sighting
  one stops sailing like sighting an island, and so does sailing into one. Each turn inside costs 2 to 6 hull (2 more
  in a strong wind, halved by a Pilot roll) and the wind drives the ship before it. Docked ships are safe. A course
  from Head for steers round storms in view, and straight through only if they close every way. Simulated: a ship
  sailing blind loses about 35 hull a voyage to storms.
- **Seasonal prices:** grain 110% in spring, 80% after the harvest and 125% in winter; wool cheap after the shearing;
  fish, timber and wool dearer in winter; spice up a little in autumn. Rations follow grain.
- **Rats:** a 25% chance that 2 to 6 come aboard each time you dock. Aboard they breed, eat a ration a turn for every
  twenty, and spoil flour, salt fish, rope, sailcloth and woolens ("Rats spoiled 3 cargo."). **Hunt rats** takes two
  turns, and each of the crew who makes a Track roll kills a few.
- Fishing and hunting rats moved into a new **Orders** item in the crew menu, so a full crew still fits in nine items.
  Orders shows at sea, or in port when there are rats.
- The weather has its own generator, saved with the voyage, so it never changes the rolls for fights, offers and
  markets. Save version 11 (86 bytes more). Older saves get the voyage's first weather, no storms and no rats.
- Checked in the browser pane: the HUD, a storm sighted, drawn and sailed into, the Orders menu, a rat hunt, the
  chart, and the whale encounter screen. 96 native tests.
- **HUD rework** (the user asked, as the top-left panel was crowded): two lines at the top (Food, Health, Hull;
  Money, Hold, Crew), a third only when something needs attention (Fed below 100, the dirtier hull side's cleanliness
  below 90%), and a strip along the bottom with the date and season, the wind, and rats aboard. The strip hides while a
  card covers the sea view.
- **Fixed a money glitch** (the user's report: buy 50 flour, sell it straight back, come out ahead). Buying raised the
  island's demand while selling raised its supply; demand multiplies the price and supply divides it, so where demand
  was low a round trip paid. Now buying draws down the supply, and a sale is priced with its unit already added back,
  so selling retraces the prices paid, less the 10% spread (bargaining tops out at 4%). A new test tries every good
  across markets from glutted to starved with the best bargainer aboard; the old code failed it.
- **Street vendor** (the user's request, like the sea goods): it shows only purchases you can make (money, stock and
  ration room), drops off the port menu when there is nothing you can buy, and sends you back to the port after the
  last lot you can buy.
- **Market trade menu** (the user's request): buys show only when you can afford them and have room (Buy 10 only for
  ten, Buy max only for more than one, prices rising as you buy), sales only when you have the goods (Sell 10 only
  with ten aboard), the same for rations. Picking a good with nothing to buy or sell says so and stays in the market;
  doing the last thing you can with a good goes back to the market.
- **Captain's log opens on its newest page** (the user's report: two crew died and the log did not show it). The
  deaths were written; the log opened on page one, the oldest fourteen entries, so on a long voyage they were pages
  away. It now opens on the latest page, from the chart and on the voyage's end screen; Page still cycles.
- **A full log keeps the crew's fates.** The log holds 64 entries; once full, each new one pushed out the oldest after
  "Sailed from", so on a long voyage early deaths could vanish under landfalls and sales. Now the oldest routine entry
  (landfall, delivery, alley win, sale, fares) goes first, and deaths, desertions, hirings, pay-offs, fights and ships
  stay. Every way a crew member leaves the ship (killed in a fight, starved, unpaid, hungry, paid off) writes an entry.
- **Seeing the cargo** (the user's request; they chose all three): a **Cargo** panel, from the chart at sea and the
  ship menu in port (both top menus are full at nine), lists each good aboard with its count, tons and worth at base
  price, sea goods in gold, then rations and the total. The market draws the same list over the sea, and its list
  shows how many you carry beside each good's prices ("Salt fish 10/9 (10)") when the label fits, and rations held.
- **Careening in a submenu** (the user's request): the ship menu's two careen lines were too long to fit; now one
  "Careen, 87% clean" item (the dirtier side) opens Port side / Starboard, and careening or Back returns to the ship
  menu.
- **Training** (the user's request; they approved Claude's design): a third of the islands (four to eight) have a
  school or master (a navigators' school, a pilots' guild, a master shipwright, a lookouts' tower, a hunters' lodge, a
  merchants' hall, a card sharp, a fencing master), and the eight skills are dealt out among them, so each is taught
  somewhere and a school teaches one or two. Docking (and the home port) says "Taught here: Track." Pick anyone aboard,
  captain included, from Crew: their menu offers "Train Track 10%, 15" for each skill taught there that you can pay
  for. A lesson adds 5 points (to at most 95), costs 10 + skill²/20 (15 at 10%, 135 at 50%, 330 at 80%), and takes
  three turns in port. Logged as "trained at". Schools come from the world seed, so saves are unchanged. Checked in
  the browser: Doni's Track 10% to 15%.
- **Crew skills at a glance** (the user's request): the Crew list's panel now shows each person's health and all
  eight skills (Na Pi Re Sp Tr Ba Ga Me), each column's best in gold, and a Best row beneath, since the best aboard
  is what counts. Trades show beside the names in the menu, and wages on each member's card.

## After the critique (the user's decisions, November 28, 2026)

Claude made the case against the game at the user's request; the user picked what to act on, and chose each design.

- **Careening beaches by season:** each island's beach is rated none, poor, fair or good for each season (from the
  world seed; winter is often a step worse). A fair beach takes half again as long and leaves the side 90% clean, a
  poor one twice as long and 75%; with none there, Careen is not offered. Docking says "A fair beach for careening."
  and the bottom strip shows the beach in port. Careening happens in port only (the old sea path was unreachable).
- **A bad name costs wages:** each crew member who dies or leaves unpaid or hungry adds 10% to the wages sailors ask,
  everywhere (to at most 200%), fading a point every 20 turns. Paying someone off is no mark. The tavern shows it.
  Save version 12 (2 bytes more).
- **800×480:** twice the old size. The sea view and chart draw at double size; text keeps its pixel size, so the panel
  holds 20 menu items (the nine-item limit is gone; keys 1 to 9 reach the first nine) and 8 log lines, the stats fit
  on one line, the captain's log shows 28 entries a page, and the crew table spans the sea view with trades, wages and
  all eight skills. Older boxes (cards, letters, the shipyard) sit centred over the sea. Cargo moved to the main menus.
- **Tactical battles:** "Take command" (or "Lead the hunt") beside Fight: each person aboard, captain first, chooses
  Attack (Melee, or Track against a whale), Aimed shot (Spot less 15, harder hits), Defend (half the wounds this
  round) or Patch hull (Repair, against foes that strike the hull); "All attack" finishes the round, and "Back to
  orders" returns to the quick menu at a round's start. Then the foe acts as in a quick round. Not saved mid-battle.
- Checked in the browser: the 800×480 layout, the crew table, the market, the chart, and a battle with a sea monster
  (guards, a miss, the foe's turn, Patch hull offered once damaged). 106 native tests.

## Phase 10: Island life

The user chose: reputation earned by dealings; businesses bought, then collected; offerings buy blessings; and add
ageing (November 28, 2026).

- **Reputation:** each island regards you from -100 to +100 (hated to beloved). Trade there (a point per 200 money),
  on-time deliveries (+5), temple offerings (+2) and buying its business (+10) raise it; late deliveries (-5),
  abandoned ones (-10, at the island that waited), crew deserting there (-5) and attacking merfolk near it (-10) lower
  it. Each step of 25 moves its prices 2% your way, with a sale capped at what the island asks for that same unit, so
  buying and selling back still never pays (the round-trip test now runs at -100, 0 and +100 regard). Good regard
  raises delivery rewards 5% a step; from -50 there is one offer fewer, and none at -100. Merfolk deal by the regard
  of the nearest island. It drifts a point toward 0 every 50 turns. The port panel says how they find you.
- **Businesses:** about half the islands sell one (a mill, a sawmill, a distillery...) making a good that island
  trades: about 100 a month at base value, priced at 15 months' output, stockpiling up to three months'. Docking
  collects what fits in the hold. Sell it back for half; it counts toward your score at half its price.
- **Demigods:** Ula of the harvest (blessing: no hunger; her curse: double hunger; she also lifts food poisoning) and
  Tamaro of years (blessing: ageless; his curse: double ageing), with three temples each. Offerings: 20 or 100 money
  (a point of favour per 5), or up to ten of a good they like (counting double). A blessing costs 100 favour and lasts
  300 turns; lifting a curse costs 50. Favour fades a point every 20 turns; once you reach 100 with one, letting it
  fall to nothing brings that one's curse for 200 turns, and a desertion has a 15% chance of a curse. Street food
  poisons one purchase in ten (health falls a point a turn but never to 0). Plights show on the stats bar.
- **Ageing:** the captain starts 35 to 50 and ages a year every 360 turns. From 50, each birthday costs two points of
  every skill and five of the most health recovered. Age shows in the bottom strip and on the captain's card.
- Port menus now run past nine items (Temple of ..., business). Save version 13 (147 bytes more).
- Checked in the browser (QA seed 6): the port panel's regard, age, the temple and an offering, the business for sale.
  111 native tests.
