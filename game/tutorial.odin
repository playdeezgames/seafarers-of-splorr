package game

// The tutorial (the finishing pass, December 3, 2026: the user, "i think a full on tutorial is appropriate for a game
// of this depth"). A guided first voyage on a fixed world, locked to one menu choice a step: the card says what to do
// and why, the choice to make is marked, and anything else is refused, except Back to title, which leaves it. It
// covers the start, the market, food, a delivery, the sail settings, Head for and Sail there, a pirate sighting (steer
// away), docking and selling, careening and the chart. When it is done it becomes a real short voyage; if there was a
// voyage already, the last step asks which to keep. Nothing is saved while it runs.

import "core:strings"

TUTORIAL_SEED :: u64(6) // a Sailor; flour to an island 18 leagues off (a search: the first world the script plays through on)

Tutorial_Step :: struct {
	cmd:  Cmd,
	arg:  int, // used unless pick is set
	pick: proc(g: ^Game) -> int, // the arg, from the world (the good, the island, the offer)
	done: proc(g: ^Game) -> bool, // the step stays until this holds (nil: done once chosen)
	text: string, // {good}, {island} and {home} are filled in
}

TUTORIAL_LINES :: 6 // the most lines a step's text wraps to on the card

// What to buy, where to take it, and where it starts: worked out when the tutorial voyage begins.
@(private = "file")
pick_good :: proc(g: ^Game) -> int {return int(g.tutorial_good)}
@(private = "file")
pick_island :: proc(g: ^Game) -> int {return g.tutorial_island}
@(private = "file")
pick_offer :: proc(g: ^Game) -> int {
	for k in 0 ..< g.n_offers {if g.offers[k].to == g.tutorial_island {return k}}
	return -1
}
@(private = "file")
met_pirates :: proc(g: ^Game) -> bool {return g.foe.kind == .Pirates}
@(private = "file")
alongside :: proc(g: ^Game) -> bool {
	near: [ISLAND_MAX]int
	return g.screen == .Sea && g.foe.kind == .None && dockable(g, near[:]) > 0
}
@(private = "file")
in_port :: proc(g: ^Game) -> bool {return g.screen == .Docked && g.sub == .None}

TUTORIAL_STEPS := [?]Tutorial_Step {
	{cmd = .Length, arg = int(Voyage_Length.Short), text = "Welcome aboard! This tutorial sails a short voyage with you, a step at a time. The item to choose is marked; arrows and Enter (or a tap) choose it. First, how long a voyage: choose Short."},
	{cmd = .Begin, arg = QUICK, text = "Now a captain. Each profession is good at different skills; the best skill aboard is the one that counts. Choose Quick start."},
	{cmd = .Open, arg = int(Sub.Market), text = "You are docked at {home}, your home port. The top bar shows your money, your food and how many turns it lasts, and the hull. Open the Market."},
	{cmd = .Pick_Good, pick = pick_good, text = "Each line is a good: what you pay here / what you are paid here. {good} is cheap here and fetches more at {island}. Choose {good}."},
	{cmd = .Buy, arg = 10, text = "Buy 10. Goods take room in the hold; the panel shows what you carry and what it would fetch."},
	{cmd = .Pick_Good, arg = RATIONS, text = "Everyone aboard eats a ration a turn. Run out at sea and you starve. Choose Rations."},
	{cmd = .Buy, arg = 1, text = "Buy 10 rations. Watch the food line in the top bar: it says how many turns your food will last."},
	{cmd = .Back, text = "Back to the port."},
	{cmd = .Open, arg = int(Sub.Deliveries), text = "The delivery service pays you to carry letters and parcels. Open it."},
	{cmd = .Pick_Offer, pick = pick_offer, text = "Each offer: where to, how far, the turns left and the pay. One goes to {island}, where the {good} is going too. Choose it."},
	{cmd = .Accept, text = "Accept it. On time it pays in full; late, half. Taking a letter also puts its island on your chart."},
	{cmd = .Back, text = "Back to the port."},
	{cmd = .Undock, text = "Ready to sail. Cast off."},
	{cmd = .Open, arg = int(Sub.Speed), text = "At sea. The ring around the ship is how far your lookout sees. Open Set speed."},
	{cmd = .Set_Speed, arg = 50, text = "Full sail is fastest. Slower sail is safer in storms, fouls the hull less, sees further, and at half sail or less the crew trail fishing lines. Choose Half sail."},
	{cmd = .Open, arg = int(Sub.Head_For), text = "Head for lists the islands you know, with distance and bearing, and symbols for what the ones you have visited have. Open it."},
	{cmd = .Head_For, pick = pick_island, text = "The star marks a delivery's island. Choose {island}."},
	{cmd = .Sail_There, done = met_pirates, text = "Sail there sails until you arrive, stopping for anything that needs you. Choose Sail there."},
	{cmd = .Flee, text = "Pirates! Seen far off, you can always steer away. Up close you must flee (a chance), pay, parley or fight. The card shows your odds and what a fight usually costs. Steer away."},
	{cmd = .Sail_There, done = alongside, text = "Clear of them. Sail there again."},
	{cmd = .Dock, arg = NO_ISLAND, text = "Alongside {island}. Dock."},
	{cmd = .Open, arg = int(Sub.Market), text = "The delivery was paid as you docked: the log says so. Now sell the {good}. Open the Market."},
	{cmd = .Pick_Good, pick = pick_good, text = "Choose {good}."},
	{cmd = .Sell, arg = 10, text = "Sell 10. What it fetches over what it cost is your profit; prices differ from island to island, and buying and selling move them."},
	{cmd = .Back, done = in_port, text = "Back to the port."},
	{cmd = .Open, arg = int(Sub.Ship), text = "Weed and shells foul a hull and slow it: the top bar's \"Hull clean\" shows how much. Open Ship."},
	{cmd = .Open, arg = int(Sub.Careen), text = "Careening beaches the ship to scrape a side clean. It takes turns, and needs a beach fit for it this season. Open Careen."},
	{cmd = .Careen, arg = int(Side.Port), text = "Careen the port side. A poorer beach takes longer and leaves some growth behind."},
	{cmd = .Back, text = "Back to the port."},
	{cmd = .Open, arg = int(Sub.Chart), text = "Open the Chart."},
	{cmd = .Back, text = "The sea you have seen is blue and the rest dark. Symbols under the islands you have visited show what they have; the key is along the foot. Back to the port."},
}

TUTORIAL_DONE :: len(TUTORIAL_STEPS) + 1 // g.tutorial on the last card (steps count from 1)

TUTORIAL_DONE_TEXT :: "That's the basics! Retire as rich as you can: when the turns run out you are scored on what you are worth. Still to find: the tavern, the dark alley, temples, schools, wrecks, whales and merfolk. Good sailing!"

// The voyage in hand when the tutorial began, put back if you leave it (a copy of the whole game, not a field of
// Game, which fight_odds copies).
@(private = "file")
tutorial_backup: Game

tutorial_on :: proc(g: ^Game) -> bool {return g.tutorial > 0}

// The step's choice: its command and arg. ok is false off the steps (and on the last card).
tutorial_target :: proc(g: ^Game) -> (cmd: Cmd, arg: int, ok: bool) {
	if g.tutorial < 1 || g.tutorial > len(TUTORIAL_STEPS) {return}
	s := TUTORIAL_STEPS[g.tutorial - 1]
	arg = s.pick != nil ? s.pick(g) : s.arg
	return s.cmd, arg, true
}

// True for the item the step wants.
tutorial_wants :: proc(g: ^Game, item: Item) -> bool {
	cmd, arg, ok := tutorial_target(g)
	return ok && item.cmd == cmd && item.arg == arg
}

// The step's card text with the names filled in.
tutorial_text :: proc(g: ^Game, buf: []u8) -> string {
	text := TUTORIAL_DONE_TEXT
	if g.tutorial >= 1 && g.tutorial <= len(TUTORIAL_STEPS) {text = TUTORIAL_STEPS[g.tutorial - 1].text}
	b := strings.builder_from_bytes(buf)
	for i := 0; i < len(text); {
		if text[i] == '{' {
			if j := strings.index_byte(text[i:], '}'); j > 0 {
				key := text[i + 1:i + j]
				switch key {
				case "good": strings.write_string(&b, GOODS[g.tutorial_good].name)
				case "island": strings.write_string(&b, island_name(g, g.tutorial_island))
				case "home": strings.write_string(&b, island_name(g, g.tutorial_home))
				}
				i += j + 1
				continue
			}
		}
		strings.write_byte(&b, text[i])
		i += 1
	}
	return strings.to_string(b)
}

// Starts the tutorial from the title (or the end of a voyage): the voyage in hand is kept aside, and the start
// screens follow, locked to Short and Quick start on the tutorial's world.
start_tutorial :: proc(g: ^Game) {
	tutorial_backup = g^
	g.tutorial = 1
	g.next_seed = TUTORIAL_SEED
	g.screen = .Start
	g.sub = .None
	g.spent = {}
	cursor_on(g, .Length, int(Voyage_Length.Short))
}

// Leaves the tutorial and puts back the voyage you had (or none). Sound settings stay as they are now.
leave_tutorial :: proc(g: ^Game) {
	muted := g.muted
	g^ = tutorial_backup
	g.muted = muted
	g.tutorial = 0
	g.screen = .Title
	g.sub = .None
	g.cursor = 0
	logf(g, "Tutorial left.")
}

// The tutorial is over and this voyage is yours: it saves from now on and can set a best.
keep_tutorial_voyage :: proc(g: ^Game) {
	g.tutorial = 0
	g.want_save = true
	logf(g, "The voyage is yours. Good sailing!")
	g.cursor = 0
}

// True when a voyage was in hand as the tutorial began (the last card asks before replacing it).
tutorial_had_voyage :: proc() -> bool {return tutorial_backup.has_voyage}

// After the tutorial voyage begins: what the lesson buys, where it goes, and where it starts. ok is false when this
// world will not do (no delivery service at home, no offer to an island with a beach that buys a good from home at a
// clear profit, near enough).
tutorial_pick :: proc(g: ^Game) -> (good: Good, island: int, ok: bool) {
	h := g.docked
	if h == NO_ISLAND || .Delivery_Service not_in g.districts[h] {return}
	best_gain := 0
	for k in 0 ..< g.n_offers {
		i := g.offers[k].to
		d := leagues_between(g, h, i)
		if d < 12 || d > 30 || g.beaches[i][season(g.turn + d * 2)] == .None {continue}
		for gd in Good {
			if is_sea_good(gd) || gd not_in g.trades[h] || gd not_in g.trades[i] {continue}
			cost, take := your_cost(g, h, gd), your_take(g, i, gd)
			if cost * 10 * 2 > g.money || take * 100 < cost * 130 {continue}
			if gain := take - cost; gain > best_gain {good, island, best_gain, ok = gd, i, gain, true}
		}
	}
	return
}

// Called after the tutorial's chosen command ran: moves on when the step is done.
tutorial_advance :: proc(g: ^Game) {
	if g.tutorial < 1 || g.tutorial > len(TUTORIAL_STEPS) {return}
	s := TUTORIAL_STEPS[g.tutorial - 1]
	if s.done == nil || s.done(g) {
		g.tutorial += 1
		g.tutorial_mark = g.turn
		if s.cmd == .Begin {
			good, island, ok := tutorial_pick(g)
			g.tutorial_good, g.tutorial_island, g.tutorial_home = good, ok ? island : g.docked, g.docked
		}
	}
	// The cursor onto the choice to make, whether the step moved on or stays (a Back that is not home yet).
	if cmd, arg, ok := tutorial_target(g); ok {cursor_on(g, cmd, arg)}
}

// The tutorial's own pirates: on the first Sail there, a few turns out, always seen far off. No other encounters.
tutorial_encounter :: proc(g: ^Game) -> bool {
	cmd, _, ok := tutorial_target(g)
	if !ok || cmd != .Sail_There || TUTORIAL_STEPS[g.tutorial - 1].done != met_pirates || g.turn - g.tutorial_mark < 3 {
		return false
	}
	begin_encounter(g, .Pirates)
	g.foe.state = .Distant
	return true
}
