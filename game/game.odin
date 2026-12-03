// Rules and state for Seafarers of SPLORR!!. No browser code here: the web layer in src/web draws and feeds input.
package game

import "core:fmt"
import "core:math"
import "core:strings"

// 800 by 480 since November 28, 2026 (the user's choice: twice 400 by 240). The sea view and the chart are drawn at
// twice their size; text keeps its pixel size, so the panel and the boxes over the sea have four times the room.
LOGICAL_W :: 800
LOGICAL_H :: 480
TILE :: 10 // Bountiful Bits tiles are 10 by 10
VIEW_TILES :: 24 // the sea view is 24 by 24 tiles on the left
PANEL_X :: 480 // the menu panel fills the rest
LINE :: 14 // m6x11 line height
MENU_Y :: 64 // baseline of the first menu line
MENU_MAX :: 20 // arrows, Enter or a tap (the number keys went in the QA pass of December 2, 2026)
MENU_TEXT :: 44
LOG_LINES :: 8
LOG_Y :: LOGICAL_H - 4 - (LOG_LINES - 1) * LINE // baseline of the oldest log line
LOG_LEN :: 50

Screen :: enum u8 {
	Title,
	Start, // choosing the captain (Phase 6)
	Sea,
	Docked,
	Over, // retired or dead: the score
}

// A submenu open over the sea screen.
Sub :: enum u8 {
	None,
	Heading,
	Adjust,
	Speed,
	Sail,
	Head_For,
	Dock,
	Chart,
	Careen,
	Market, // the goods this island trades, and rations
	Trade, // buy or sell one good (g.trade_good)
	Deliveries, // the delivery service: offers, and what you carry
	Offer, // one offer (g.pick), shown as a letter
	Carried, // the deliveries aboard
	Carried_Detail, // one carried delivery (g.pick)
	Vendor, // the street vendor
	Book, // the price book for g.book_good, opened from the chart
	Alley, // the dark alley's card table
	Custom, // spending a custom captain's points (on the Start screen)
	Crew, // the crew list
	Member, // one crew member (g.pick)
	Tavern, // sailors for hire
	Candidate, // one sailor for hire (g.pick)
	Logbook, // the captain's log, opened from the chart
	Ship, // docked: careening, and the shipyard if there is one
	Ships, // the shipyard's ships
	Fittings, // the shipyard's fittings
	Fare, // one passenger asking for passage (g.pick)
	Passengers, // the passengers aboard
	Passenger, // one passenger aboard (g.pick)
	Encounter, // something met at sea (g.foe)
	Sea_Goods, // docked: selling whale oil, pearls and coral
	Orders, // the crew's jobs: fishing and hunting rats
	Business, // the docked island's business: buy, collect, sell (Phase 10)
	Temple, // the docked island's temple: offerings, blessings, lifting curses (Phase 10)
	Cargo, // what is in the hold (the user's request, November 28, 2026): on the main menu at sea and in port
	Captain, // the Start screen's second step: choosing the captain, after the voyage length (the user, December 2, 2026)
}

// Keyboard and gamepad commands; order matches ACTION in web/index.html.
Action :: enum i32 {
	Up,
	Down,
	Confirm,
	Back,
}

// Sound effects; order matches SOUNDS in web/index.html.
Sound :: enum u8 {
	Move,
	Select,
	Deny,
	Sighted,
	Dock,
	Retire,
	Lose,
	Coins,
	Deal,
	Win,
	Bust,
	Bell,
	Clash, // a round of blows
	Storm, // a turn in a storm
}

Cmd :: enum u8 {
	New_Voyage,
	Continue,
	Sound_Toggle,
	To_Title,
	Open, // arg: Sub
	Back,
	Set_Heading, // arg: degrees
	Adjust, // arg: degrees to add
	Set_Speed, // arg: percent
	Sail, // arg: turns
	Head_For, // arg: island
	Dock, // arg: island, or NO_ISLAND to dock at the only one in range or choose
	Undock,
	Careen, // arg: Side
	Pick_Good, // arg: Good, or RATIONS
	Buy, // arg: how many (a large number for "max")
	Sell, // arg: how many (a large number for "all")
	Pick_Offer, // arg: offer index
	Accept,
	Pick_Carried, // arg: carried index
	Abandon,
	Vendor_Buy, // arg: lots
	Book_Step, // arg: +1 or -1 through the goods
	Deal,
	Bet, // arg: times the minimum stake
	Fold,
	Next_Page, // Head for: the next page of islands
	Begin, // arg: Profession, or QUICK
	Spend, // arg: Skill, a custom captain's next SKILL_STEP points
	Pick_Member, // arg: crew index
	Dismiss,
	Fish,
	Pick_Candidate, // arg: candidate index
	Hire,
	Log_Page, // the captain's log: the next page
	Repair,
	Buy_Ship, // arg: Ship_Type
	Fit, // arg: Fitting
	Pick_Fare, // arg: fare offer index
	Take_Fare,
	Pick_Passenger, // arg: passenger index
	Put_Ashore,
	Close_In,
	Fight,
	Flee,
	Parley,
	Bribe,
	Sail_On, // leave a whale or merfolk be
	Mer_Trade, // arg 1 opens the merfolk's wares, 0 closes them
	Mer_Buy, // arg: Good
	Mer_Sell,
	Hunt_Rats,
	Train, // arg: Skill, for crew member g.pick
	Command, // take command of the fight: a tactical battle
	Buy_Business,
	Offer, // arg: money
	Offer_Goods, // arg: Good
	Bless,
	Lift,
	Sell_Business,
	Act, // arg: Act, for the battle's current actor
	Buy_Piece, // the dark alley's map piece (Phase 11)
	Buy_Bell, // a diving bell, or mending it, at a shipyard
	Buy_Cat, // a ship's cat, at a shipyard (the third QA pass)
	Dive,
	Steer_Wreck, // arg: wreck
	Length, // the Start screen: the next voyage length
	Return_Relic, // arg: wreck, at a temple of its demigod
	Sail_There, // sail the course set until you arrive (the quality-of-life pass, December 1, 2026)
	Fight_Out, // fight rounds until the encounter ends, breaking off if the hull or the crew runs low
	Tutorial, // start the tutorial (the finishing pass, December 3, 2026)
	Tutorial_End, // its last card: arg 0 keeps the voyage, 1 goes back to the one you had
}

HEAD_FOR_PAGE :: MENU_MAX - 2 // islands a page when they do not all fit: leaves room for More and Back

SAIL_THERE_MAX :: 2000 // turns Sail there may run (it stops on arriving, or for anything that stops sailing)

RATIONS :: -1 // Pick_Good's arg for the rations stall
ALL :: 1_000_000 // Buy and Sell's arg for "as many as possible"


Item :: struct {
	label: string,
	cmd:   Cmd,
	arg:   int,
	dim:   bool, // shown greyed: there for information (a carried good this market does not want)
	marks: bit_set[Mark], // little symbols after the label: what an island has (Head for)
}

Menu :: struct {
	items: [MENU_MAX]Item,
	n:     int,
}

Ship :: struct {
	x, y:    f32, // true position in tiles; the centre of tile (tx, ty) is (tx + 0.5, ty + 0.5)
	heading: int, // degrees, 0 is north, clockwise, 0 ..< 360
	speed:   int, // percent of full sail, 0 ..= 100
}

Game :: struct {
	seed:       u64,
	next_seed:  u64, // the world New voyage builds; ?seed=N sets it for QA
	rng:        Rng,
	screen:     Screen,
	sub:        Sub,
	turn:       int,
	ship:       Ship,
	docked:     int, // island index, or NO_ISLAND at sea
	islands:    [ISLAND_MAX]Island,
	n_islands:  int,
	land:       [WORLD_SIZE * WORLD_SIZE]u8, // 0 water, else island index + 1
	cursor:     int,
	has_voyage: bool, // a voyage exists (started or loaded) that Continue returns to
	money:      int,
	rations:    int,
	satiety:    int,
	health:     int,
	foul:       [Side]int, // ten-thousandths, 0 ..= FOUL_MAX
	outcome:    Outcome,
	tutorial:   int, // the tutorial's step from 1, TUTORIAL_DONE on its last card, 0 when not in it (not saved)
	tutorial_mark: int, // the turn the step began
	tutorial_good: Good, // what the tutorial buys, where it takes it, and where it starts
	tutorial_island: int,
	tutorial_home: int,
	lost_to:    Loss_Cause, // what ended a lost voyage (not saved)
	best:       int, // best retirement score on this browser
	has_best:   bool,
	new_best:   bool,
	want_best:  bool,
	cargo:      [Good]int,
	markets:    [ISLAND_MAX]Market, // current, saved
	usual:      [ISLAND_MAX]Market, // from the seed: where markets drift back to
	trades:     [ISLAND_MAX]bit_set[Good], // from the seed
	trade_good: int, // the good open in the Trade submenu, or RATIONS
	districts:  [ISLAND_MAX]bit_set[District], // from the seed
	explored:   [EXPLORED_BYTES]u8, // the sea you have seen, a bit a tile (saved from version 18)
	schools:    [ISLAND_MAX]bit_set[Skill], // what each island teaches, from the seed (training)
	beaches:    [ISLAND_MAX][Season]Beach, // each island's careening beach by season, from the seed
	has_business:  [ISLAND_MAX]bool, // a business for sale there, from the seed (Phase 10)
	business_good: [ISLAND_MAX]Good, // and what it makes
	owned:      [ISLAND_MAX]bool, // businesses you own
	business_paid: [ISLAND_MAX]int, // and what each has paid you since you bought it, less its upkeep
	business_since: [ISLAND_MAX]int, // the turn each was bought (its upkeep rises with the years)
	business_bad: [ISLAND_MAX]bool, // this month is a bad one: nothing made
	has_temple: [ISLAND_MAX]bool, // a temple there, from the seed (Phase 10)
	temple:     [ISLAND_MAX]Demigod, // and to whom
	favour:     [Demigod]int,
	favoured:   bit_set[Demigod], // reached FAVOURED (saved; it no longer brings a curse, since the QA pass)
	plight:     [Plight]int, // turns left of each blessing and curse
	age_days:   int, // the captain's age in turns (a year is YEAR_TURNS)
	wrecks:     [WRECKS]Wreck, // from the seed (Phase 11)
	wreck_state: [WRECKS]Wreck_State,
	map_offer:  Map_Offer, // the dark alley's map seller
	bell:       Bell,
	cat:        bool, // a ship's cat aboard: fewer rats come aboard, and it catches some (the third QA pass)
	guardian:   int, // the encounter is wreck guardian-1's guardian; 0 for none
	wreck_course: int, // the wreck a course is set for, or -1
	length:     Voyage_Length, // the voyage's length (and the next one's, on the title and Start screens)
	bests:      [Voyage_Length]int, // best retirement score for each length, on this browser
	has_bests:  [Voyage_Length]bool,
	last_call:  [ISLAND_MAX]int, // the turn each island's port business last refreshed, NEVER_SEEN for never
	bought_at:  [Good]int, // the island where each good was last bought, or NO_ISLAND (regard counts sales only elsewhere)
	quiet_port: bool, // docked within PORT_REFRESH of the last call: nothing new here
	offers:     [OFFERS_MAX]Delivery, // at the docked island's delivery service
	n_offers:   int,
	carried:    [CARRY_MAX]Delivery,
	n_carried:  int,
	deliveries_made: int,
	vendor_stock: int, // lots left at the docked island's street vendor
	pick:       int, // the offer or carried delivery open in a submenu
	seen:       [ISLAND_MAX]Seen, // the price book
	book_good:  Good,
	stakes:     [ISLAND_MAX]int, // the dark alley's minimum stake, from the seed
	hand:       [3]int,
	hand_state: Hand_State,
	hand_won:   bool,
	bet:        int,
	page:       int, // Head for page
	crew:       [CREW_MAX]Member, // crew[0] is the captain
	n_crew:     int,
	regard:     [ISLAND_MAX]int, // each island's regard for you, -100 ..= 100 (Phase 10)
	trade_credit: [ISLAND_MAX]int, // money traded toward the next point of regard (not saved)
	notoriety:  int, // percent added to the wages sailors ask (deaths and desertions); fades
	candidates: [CANDIDATES_MAX]Member, // at the docked island's tavern
	n_candidates: int,
	wage_turns: int, // turns since wages were last paid
	logbook:    [LOGBOOK_MAX]Log_Entry,
	n_logbook:  int,
	log_page:   int,
	spent:      [Skill]int, // a custom captain's points, while choosing
	palmed:     bool, // the last alley hand's third card was swapped
	course:     int, // the island Head for is piloting to, or NO_ISLAND
	ship_type:  Ship_Type,
	fitted:     [Fitting]int,
	hull:       int, // 0 ..= hull_max
	fare_offers: [FARE_OFFERS_MAX]Passenger, // at the docked island's delivery service
	n_fare_offers: int,
	passengers: [CABINS_MAX]Passenger,
	n_passengers: int,
	foe:        Encounter,
	battle:     Battle, // a tactical battle in progress (not saved)
	weather:    Rng, // the weather's own generator (Phase 9)
	wind_dir:   int, // degrees the wind blows from
	wind_force: Wind_Force,
	storms:     [STORMS_MAX]Storm,
	n_storms:   int,
	rats:       int,
	spoiled:    [Good]int, // cargo the rats have spoiled since the last report, by good (not saved)
	weather_off: bool, // tests: no wind, storms or rats
	muted:      bool, // mirrors the page's mute setting, for the menu label
	// Requests to the web layer, cleared by it.
	want_save:  bool,
	want_mute:  bool,
	sounds:     [8]Sound,
	n_sounds:   int,
	log:        [LOG_LINES][LOG_LEN]u8,
	log_len:    [LOG_LINES]int,
	log_repeat: int, // times the newest log line has come again in a row, shown as "(x3)" (not saved)
	menu_text:  [MENU_MAX][MENU_TEXT]u8, // storage for menu labels built on the fly
}

// A fresh game on the title screen; the title shows the world New voyage will build.
title :: proc(g: ^Game, seed: u64) {
	muted, length, bests, has_bests := g.muted, g.length, g.bests, g.has_bests
	g^ = {}
	g.muted, g.length, g.bests, g.has_bests = muted, length, bests, has_bests
	g.best, g.has_best = bests[length], has_bests[length]
	g.next_seed = seed
	start_world(g, seed)
	logf(g, "Welcome aboard.")
}

// Builds the world for seed and puts the ship at its home port, the first island, docked.
start_world :: proc(g: ^Game, seed: u64) {
	g.seed = seed
	g.turn = 0 // before the home port's prices and offers are stamped with it
	g.rng = rng_make(seed)
	generate_world(g)
	g.ship = {x = WORLD_SIZE / 2, y = WORLD_SIZE / 2, heading = 0, speed = 100}
	g.docked = NO_ISLAND
	g.money = START_MONEY
	g.cargo = {}
	generate_markets(g)
	generate_districts(g)
	generate_schools(g)
	generate_beaches(g)
	generate_businesses(g)
	generate_temples(g)
	generate_wrecks(g)
	generate_stakes(g)
	g.hand_state = .None
	for i in 0 ..< ISLAND_MAX {g.seen[i] = {turn = NEVER_SEEN}}
	g.n_offers, g.n_carried, g.deliveries_made = 0, 0, 0
	g.vendor_stock = VENDOR_STOCK
	g.rations = START_RATIONS
	g.satiety = STAT_MAX
	g.health = STAT_MAX
	g.foul = {}
	g.outcome = .None
	plain_captain(g)
	g.course = NO_ISLAND
	g.ship_type, g.fitted = .Sloop, {}
	g.hull = hull_max(g)
	g.n_fare_offers, g.n_passengers = 0, 0
	g.foe = {}
	start_weather(g)
	g.notoriety = 0
	g.regard, g.trade_credit = {}, {}
	g.owned, g.business_paid, g.business_since, g.business_bad = {}, {}, {}, {}
	g.favour, g.favoured, g.plight = {}, {}, {}
	start_age(g)
	g.wreck_state, g.bell, g.guardian, g.wreck_course = {}, .None, 0, -1
	g.map_offer = {wreck = -1}
	for i in 0 ..< ISLAND_MAX {g.last_call[i] = NEVER_SEEN}
	for good in Good {g.bought_at[good] = NO_ISLAND}
	g.quiet_port = false
	g.n_candidates, g.n_logbook, g.wage_turns, g.log_page = 0, 0, 0, 0
	if g.n_islands > 0 {
		if x, y, ok := mooring(g, 0); ok {
			g.ship.x, g.ship.y = x, y
			g.docked = 0
		}
	}
	look(g)
	make_offers(g)
	if g.docked != NO_ISLAND {g.last_call[g.docked] = g.turn}
	record_prices(g)
}

add :: proc(g: ^Game, m: ^Menu, label: string, cmd: Cmd, arg := 0) {
	assert(m.n < MENU_MAX, "menu overflow")
	m.items[m.n] = {label = label, cmd = cmd, arg = arg}
	m.n += 1
}

addf :: proc(g: ^Game, m: ^Menu, cmd: Cmd, arg: int, format: string, args: ..any) {
	if m.n == MENU_MAX {return}
	label := fmt.bprintf(g.menu_text[m.n][:], format, ..args)
	add(g, m, label, cmd, arg)
}

// The menu for the screen, with the tutorial's lock shown: every choice but the step's (and Back to title) greyed, and
// on its last card only the choice of which voyage to keep.
menu :: proc(g: ^Game) -> (m: Menu) {
	if g.tutorial == TUTORIAL_DONE {
		had := tutorial_had_voyage()
		add(g, &m, had ? "Keep sailing (replaces your saved voyage)" : "Keep sailing", .Tutorial_End, 0)
		if had {add(g, &m, "Back to title (keep your old voyage)", .Tutorial_End, 1)}
		return
	}
	m = menu_of(g)
	if g.tutorial > 0 {
		leave := false
		for i in 0 ..< m.n {
			if m.items[i].cmd == .To_Title {leave = true} else if !tutorial_wants(g, m.items[i]) {m.items[i].dim = true}
		}
		if !leave && m.n < MENU_MAX {add(g, &m, "Leave tutorial", .To_Title)} // a way out from every menu
	}
	return
}

menu_of :: proc(g: ^Game) -> (m: Menu) {
	sound_label := g.muted ? "Sound: off" : "Sound: on"

	switch g.screen {
	case .Title:
		if g.has_voyage {add(g, &m, "Continue voyage", .Continue)}
		add(g, &m, "New voyage", .New_Voyage)
		add(g, &m, "Tutorial", .Tutorial)
		add(g, &m, sound_label, .Sound_Toggle)
	case .Over:
		add(g, &m, "New voyage", .New_Voyage)
		add(g, &m, "Tutorial", .Tutorial)
		if logbook_pages(g) > 1 {addf(g, &m, .Log_Page, 0, "Log: page %d of %d", g.log_page % logbook_pages(g) + 1, logbook_pages(g))}
		add(g, &m, sound_label, .Sound_Toggle)
	case .Start:
		if g.sub == .Custom {
			for s in Skill {
				addf(g, &m, .Spend, int(s), "%s %d%%", SKILL_NAMES[s], BASE_SKILL[s] + g.spent[s])
			}
			addf(g, &m, .Begin, int(Profession.Custom), "Set sail (%d left)", points_left(g))
			return
		}
		// Two steps (the user, December 2, 2026: "one dialog for length of game, then a dialog for character
		// creation"): the voyage length, then the captain.
		if g.sub == .Captain {
			add(g, &m, "Quick start", .Begin, QUICK)
			for p in Profession.Hunter ..= Profession.Warrior {add(g, &m, PROFESSION_NAMES[p], .Begin, int(p))}
			add(g, &m, "Custom", .Open, int(Sub.Custom))
			add(g, &m, "Back", .Back)
			return
		}
		for l in LENGTH_ORDER {addf(g, &m, .Length, int(l), "%s, %s turns", LENGTH_TITLES[l], LENGTH_TURN_WORDS[l])}
		add(g, &m, "Back", .To_Title)
	case .Docked:
		if g.sub == .Careen {
			addf(g, &m, .Careen, int(Side.Port), "Port side %d%%, %d turns", hull_clean(g, .Port), careen_here(g))
			addf(g, &m, .Careen, int(Side.Starboard), "Starboard %d%%, %d turns", hull_clean(g, .Starboard), careen_here(g))
			add(g, &m, "Back", .Back)
			return
		}
		switch g.sub {
		case .Market:
			i := g.docked
			for good in Good {
				if good in g.trades[i] {
					// With how many you carry, when it fits (the user's request, November 28, 2026).
					tmp: [64]u8
					cost, take, have := your_cost(g, i, good), your_take(g, i, good), g.cargo[good]
					if have > 0 && len(fmt.bprintf(tmp[:], "%s %d/%d (%d)", GOODS[good].name, cost, take, have)) < MENU_TEXT {
						addf(g, &m, .Pick_Good, int(good), "%s %d/%d (%d)", GOODS[good].name, cost, take, have)
					} else {
						addf(g, &m, .Pick_Good, int(good), "%s %d/%d", GOODS[good].name, cost, take)
					}
				}
			}
			// Carried goods it does not trade, greyed (the quality-of-life pass, December 1, 2026).
			for good in Good {
				if is_sea_good(good) || good in g.trades[i] || g.cargo[good] == 0 {continue}
				addf(g, &m, .Pick_Good, int(good), "%s: not wanted here", GOODS[good].name)
				m.items[m.n - 1].dim = true
			}
			if carries_sea_goods(g) {add(g, &m, "Sea goods", .Open, int(Sub.Sea_Goods))}
			addf(g, &m, .Pick_Good, RATIONS, "Rations %d (%d)", ration_price(g, i), g.rations)
			add(g, &m, "Back", .Back)
			return
		case .Sea_Goods:
			for good in Good.Whale_Oil ..= Good.Coral {
				if g.cargo[good] > 0 {addf(g, &m, .Pick_Good, int(good), "%s %d (%d)", GOODS[good].name, your_take(g, g.docked, good), g.cargo[good])}
			}
			add(g, &m, "Back", .Back)
			return
		case .Trade:
			trade_menu(g, &m)
			add(g, &m, "Back", .Back)
			return
		case .Deliveries:
			for k in 0 ..< g.n_offers {
				o := g.offers[k]
				addf_fit(g, &m, .Pick_Offer, k, "To %s, %d lg, %d turns, %d", "To %s, %d lg, %dt, %d", island_name(g, o.to), leagues_between(g, g.docked, o.to), o.due - g.turn, o.reward)
			}
			for k in 0 ..< g.n_fare_offers {
				p := g.fare_offers[k]
				addf_fit(g, &m, .Pick_Fare, k, "Passage to %s, %d lg, %d turns, %d", "To %s, %d lg, %dt, %d", island_name(g, p.to), leagues_between(g, g.docked, p.to), p.due - g.turn, p.fare)
			}
			addf(g, &m, .Open, int(Sub.Carried), "Carried: %d of %d", g.n_carried, CARRY_MAX)
			if g.fitted[.Cabin] > 0 {addf(g, &m, .Open, int(Sub.Passengers), "Passengers: %d of %d", g.n_passengers, g.fitted[.Cabin])}
			add(g, &m, "Back", .Back)
			return
		case .Offer:
			add(g, &m, "Accept", .Accept)
			add(g, &m, "Back", .Back)
			return
		case .Carried:
			for k in 0 ..< g.n_carried {
				d := g.carried[k]
				left := d.due - g.turn
				lg := g.docked != NO_ISLAND ? leagues_between(g, g.docked, d.to) : int(math.round(island_distance(g, d.to, g.ship.x, g.ship.y)))
				if left < 0 {
					addf(g, &m, .Pick_Carried, k, "%s, %d lg, late, %d", island_name(g, d.to), lg, pay_for(g, d))
				} else {
					addf_fit(g, &m, .Pick_Carried, k, "%s, %d lg, %d turns, %d", "%s, %d lg, %dt, %d", island_name(g, d.to), lg, left, pay_for(g, d))
				}
			}
			add(g, &m, "Back", .Back)
			return
		case .Carried_Detail:
			add(g, &m, "Abandon it", .Abandon)
			add(g, &m, "Back", .Back)
			return
		case .Alley:
			stake := g.stakes[g.docked]
			if g.hand_state == .Dealt {
				for k in BET_STEPS {addf(g, &m, .Bet, k, "Bet %d", k * stake)}
				add(g, &m, "Fold", .Fold)
			} else {
				addf(g, &m, .Deal, 0, g.hand_state == .Shown ? "Deal again (ante %d)" : "Deal (ante %d)", stake)
				if can_buy_piece(g) {addf(g, &m, .Buy_Piece, 0, "Buy the map piece, %d", g.map_offer.price)}
				add(g, &m, "Back", .Back)
			}
			return
		case .Crew, .Member, .Tavern, .Candidate, .Orders:
			crew_menu(g, &m)
			return
		case .Chart, .Book, .Logbook:
			chart_menu(g, &m)
			return
		case .Ship, .Ships, .Fittings, .Fare, .Passengers, .Passenger, .Cargo:
			ship_menu(g, &m)
			return
		case .Temple:
			d, _ := temple_here(g)
			for amount in ([2]int{20, 100}) {
				if amount <= g.money {addf(g, &m, .Offer, amount, "Offer %d", amount)}
			}
			for good in LIKED[d] {
				if g.cargo[good] > 0 {addf(g, &m, .Offer_Goods, int(good), "Offer %d %s", min(g.cargo[good], 10), GOODS[good].name)}
			}
			if can_bless(g) {addf(g, &m, .Bless, 0, "Ask a blessing (%d favour)", BLESSING_COST)}
			if p, ok := liftable(g); ok {addf(g, &m, .Lift, 0, "Lift %s (%d)", PLIGHT_NAMES[p], LIFT_COST)}
			if w, ok := relic_for_temple(g); ok {addf(g, &m, .Return_Relic, w, "Return %s", relic_name(g, w))}
			add(g, &m, "Back", .Back)
			return
		case .Business:
			i := g.docked
			if g.owned[i] {
				addf(g, &m, .Sell_Business, 0, "Sell it, %d", business_price(g, i) / 2)
			} else if business_price(g, i) <= g.money {
				addf(g, &m, .Buy_Business, 0, "Buy it, %d", business_price(g, i))
			}
			add(g, &m, "Back", .Back)
			return
		case .Vendor:
			// Only what you can buy (the user's request, November 28, 2026).
			lots := vendor_lots(g)
			if lots >= 1 {addf(g, &m, .Vendor_Buy, 1, "Buy %d rations at %d", VENDOR_LOT, vendor_price(g, g.docked))}
			if lots >= 5 {addf(g, &m, .Vendor_Buy, 5, "Buy %d", 5 * VENDOR_LOT)}
			add(g, &m, "Back", .Back)
			return
		case .None, .Heading, .Adjust, .Speed, .Sail, .Head_For, .Dock, .Careen, .Custom, .Encounter, .Captain:
		}
		ds := g.districts[g.docked] if g.docked != NO_ISLAND else {}
		add(g, &m, "Cast off", .Undock)
		add(g, &m, "Market", .Open, int(Sub.Market))
		if .Delivery_Service in ds {add(g, &m, "Delivery service", .Open, int(Sub.Deliveries))}
		if .Street_Vendor in ds && vendor_lots(g) > 0 {add(g, &m, "Street vendor", .Open, int(Sub.Vendor))}
		if .Dark_Alley in ds {add(g, &m, "Dark alley", .Open, int(Sub.Alley))}
		if .Tavern in ds {add(g, &m, "Tavern", .Open, int(Sub.Tavern))}
		add(g, &m, .Shipyard in ds ? "Ship and shipyard" : "Ship", .Open, int(Sub.Ship))
		add(g, &m, "Crew", .Open, int(Sub.Crew))
		add(g, &m, "Cargo", .Open, int(Sub.Cargo))
		add(g, &m, "Chart", .Open, int(Sub.Chart)) // in port too (the quality-of-life pass, December 1, 2026)
		if d, ok := temple_here(g); ok {addf(g, &m, .Open, int(Sub.Temple), "Temple of %s", DEMIGOD_SHORT[d])}
		if g.docked != NO_ISLAND && g.has_business[g.docked] {
			addf(g, &m, .Open, int(Sub.Business), g.owned[g.docked] ? "Your business" : "A business for sale")
		}
		add(g, &m, "Back to title", .To_Title)
	case .Sea:
		switch g.sub {
		case .None:
			add(g, &m, "Set heading", .Open, int(Sub.Heading))
			add(g, &m, "Adjust heading", .Open, int(Sub.Adjust))
			add(g, &m, "Set speed", .Open, int(Sub.Speed))
			add(g, &m, "Sail", .Open, int(Sub.Sail))
			if g.course != NO_ISLAND || g.wreck_course >= 0 {add(g, &m, "Sail there", .Sail_There)}
			if any_charted(g) {add(g, &m, "Head for", .Open, int(Sub.Head_For))}
			near: [ISLAND_MAX]int
			if dockable(g, near[:]) > 0 {add(g, &m, "Dock", .Dock, NO_ISLAND)}
			if _, here := wreck_here(g); here {
				add(g, &m, "Dive on the wreck", .Dive)
			} else {
				for w in 0 ..< WRECKS {
					if wreck_known(g, w) {addf(g, &m, .Steer_Wreck, w, "Steer for wreck %d, %d %s", w + 1, int(math.round(wreck_distance(g, w))), compass(wreck_bearing(g, w)))}
				}
			}
			add(g, &m, "Chart", .Open, int(Sub.Chart))
			add(g, &m, "Crew", .Open, int(Sub.Crew))
			add(g, &m, "Cargo", .Open, int(Sub.Cargo))
			add(g, &m, "Back to title", .To_Title)
		case .Heading:
			for p in 0 ..< 8 {addf(g, &m, .Set_Heading, p * 45, "%s %03d", compass(p * 45), p * 45)}
			add(g, &m, "Back", .Back)
		case .Adjust:
			for d in ([6]int{-10, -5, -1, 1, 5, 10}) {
				addf(g, &m, .Adjust, d, "%s %d", d < 0 ? "Port" : "Starboard", abs(d))
			}
			add(g, &m, "Back", .Back)
		case .Speed:
			add(g, &m, "Full sail", .Set_Speed, 100)
			add(g, &m, "Three quarters", .Set_Speed, 75)
			add(g, &m, "Half sail", .Set_Speed, 50)
			add(g, &m, "Quarter sail", .Set_Speed, 25)
			add(g, &m, "All stop", .Set_Speed, 0)
			add(g, &m, "Back", .Back)
		case .Sail:
			for t in ([5]int{1, 3, 5, 10, 25}) {addf(g, &m, .Sail, t, "%d turn%s", t, t == 1 ? "" : "s")}
			add(g, &m, "Back", .Back)
		case .Head_For:
			near: [ISLAND_MAX]int
			n := charted_by_distance(g, near[:])
			first, last := 0, n // all of them when they fit with Back
			pages := 1
			if n > MENU_MAX - 1 {
				pages = (n + HEAD_FOR_PAGE - 1) / HEAD_FOR_PAGE
				first = (g.page % pages) * HEAD_FOR_PAGE
				last = min(first + HEAD_FOR_PAGE, n)
			}
			for j in first ..< last {
				i := near[j]
				d := int(math.round(island_distance(g, i, g.ship.x, g.ship.y)))
				addf(g, &m, .Head_For, i, "%s%s %d %s", is_destination(g, i) ? "*" : "", island_name(g, i), d, compass(bearing_to(g, i)))
				m.items[m.n - 1].marks = island_marks(g, i)
			}
			if pages > 1 {addf(g, &m, .Next_Page, 0, "More (page %d of %d)", g.page % pages + 1, pages)}
			add(g, &m, "Back", .Back)
		case .Dock:
			near: [MENU_MAX - 1]int
			n := dockable(g, near[:])
			for j in 0 ..< n {add(g, &m, island_name(g, near[j]), .Dock, near[j])}
			add(g, &m, "Back", .Back)
		case .Chart, .Book, .Logbook:
			chart_menu(g, &m)
		case .Cargo:
			add(g, &m, "Back", .Back)
		case .Crew, .Member, .Tavern, .Candidate, .Orders:
			crew_menu(g, &m)
		case .Passengers, .Passenger:
			ship_menu(g, &m)
		case .Ship, .Ships, .Fittings, .Fare, .Sea_Goods:
			add(g, &m, "Back", .Back)
		case .Encounter:
			encounter_menu(g, &m)
		case .Careen, .Market, .Trade, .Deliveries, .Offer, .Carried, .Carried_Detail, .Vendor, .Alley, .Custom, .Business, .Temple, .Captain:
			add(g, &m, "Back", .Back)
		}
	}
	return
}

// The chart, the price book and the captain's log, at sea or in port.
chart_menu :: proc(g: ^Game, m: ^Menu) {
	#partial switch g.sub {
	case .Chart:
		add(g, m, "Price book", .Open, int(Sub.Book))
		add(g, m, "Captain's log", .Open, int(Sub.Logbook))
	case .Book:
		add(g, m, "Next good", .Book_Step, 1)
		add(g, m, "Previous good", .Book_Step, -1)
	case .Logbook:
		if logbook_pages(g) > 1 {addf(g, m, .Log_Page, 0, "Page %d of %d", g.log_page % logbook_pages(g) + 1, logbook_pages(g))}
	}
	add(g, m, "Back", .Back)
}

// Adds the long label when it fits, else the short one (both take the same arguments).
addf_fit :: proc(g: ^Game, m: ^Menu, cmd: Cmd, arg: int, long, short: string, args: ..any) {
	tmp: [96]u8
	if len(fmt.bprintf(tmp[:], long, ..args)) < MENU_TEXT {
		addf(g, m, cmd, arg, long, ..args)
	} else {
		addf(g, m, cmd, arg, short, ..args)
	}
}

// Puts the cursor on the menu's item for cmd (and arg), if it has one; else at the top.
cursor_on :: proc(g: ^Game, cmd: Cmd, arg := 0) {
	m := menu(g)
	g.cursor = 0
	for i in 0 ..< m.n {
		if m.items[i].cmd == cmd && m.items[i].arg == arg {
			g.cursor = i
			return
		}
	}
}

// After an encounter, the sea menu's harmless choice: Sail there on a course, else Sail (the quality-of-life pass,
// December 1, 2026: presses meant for the fight fell on Set heading and dropped the course).
safe_sea_cursor :: proc(g: ^Game) {
	if g.course != NO_ISLAND || g.wreck_course >= 0 {
		cursor_on(g, .Sail_There)
	} else {
		cursor_on(g, .Open, int(Sub.Sail))
	}
}

// The crew, member, tavern and candidate submenus, at sea or docked.
crew_menu :: proc(g: ^Game, m: ^Menu) {
	put :: proc(g: ^Game, m: ^Menu, cmd: Cmd, arg: int, label: string) {
		assert(m.n < MENU_MAX, "menu overflow")
		m.items[m.n] = {label = label, cmd = cmd, arg = arg}
		m.n += 1
	}
	nb: [NAME_LEN]u8
	#partial switch g.sub {
	case .Crew:
		for k in 0 ..< g.n_crew {
			c := g.crew[k]
			name := member_name(c, nb[:])
			label := k == 0 ? fmt.bprintf(g.menu_text[m.n][:], "Capt. %s", name) : fmt.bprintf(g.menu_text[m.n][:], "%s, %s", name, PROFESSION_NAMES[c.profession])
			put(g, m, .Pick_Member, k, label)
		}
		if g.screen == .Sea || g.rats > 0 {put(g, m, .Open, int(Sub.Orders), "Orders")}
	case .Orders:
		if g.screen == .Sea {put(g, m, .Fish, 0, fmt.bprintf(g.menu_text[m.n][:], "Fish a turn (%s water)", WATERS_NAMES[waters_here(g)]))}
		if g.rats > 0 {put(g, m, .Hunt_Rats, 0, "Hunt rats a turn")}
	case .Member:
		// Lessons this member can take here (only those you can pay for, below the cap).
		for s in Skill {
			if can_train(g, g.pick, s) {
				put(g, m, .Train, int(s), fmt.bprintf(g.menu_text[m.n][:], "Train %s %d%%, %d", SKILL_NAMES[s], g.crew[g.pick].skills[s], lesson_fee(g.crew[g.pick].skills[s])))
			}
		}
		if g.screen == .Docked && g.pick >= 1 && g.pick < g.n_crew {put(g, m, .Dismiss, 0, "Pay off and dismiss")}
	case .Tavern:
		for k in 0 ..< g.n_candidates {
			c := g.candidates[k]
			// The wage named (the finishing pass, December 3, 2026: "Warrior 3" read like a rank).
			put(g, m, .Pick_Candidate, k, fmt.bprintf(g.menu_text[m.n][:], "%s, %s, wage %d", member_name(c, nb[:]), PROFESSION_NAMES[c.profession], c.wage))
		}
	case .Candidate:
		if g.pick < g.n_candidates {put(g, m, .Hire, 0, fmt.bprintf(g.menu_text[m.n][:], "Hire (wage %d)", g.candidates[g.pick].wage))}
	}
	put(g, m, .Back, 0, "Back")
}

// The Ship menu and the shipyard's, and passengers, docked (passengers at sea too).
ship_menu :: proc(g: ^Game, m: ^Menu) {
	put :: proc(m: ^Menu, cmd: Cmd, arg: int, label: string) {
		assert(m.n < MENU_MAX, "menu overflow")
		m.items[m.n] = {label = label, cmd = cmd, arg = arg}
		m.n += 1
	}
	text :: proc(g: ^Game, m: ^Menu, format: string, args: ..any) -> string {
		return fmt.bprintf(g.menu_text[m.n][:], format, ..args)
	}
	nb: [NAME_LEN]u8
	#partial switch g.sub {
	case .Ship:
		// Careening in its own submenu (the user's request, November 28, 2026): the two sides' labels did not fit.
		if can_careen(g) {
			put(m, .Open, int(Sub.Careen), text(g, m, "Careen, %s beach, %d%%", BEACH_NAMES[beach_here(g)], min(hull_clean(g, .Port), hull_clean(g, .Starboard))))
		}
		if at_shipyard(g) {
			if g.hull < hull_max(g) {put(m, .Repair, 0, text(g, m, "Repair hull, %d", repair_cost(g)))}
			put(m, .Open, int(Sub.Ships), "Ships")
			put(m, .Open, int(Sub.Fittings), "Fittings")
		}
	case .Ships:
		for s in Ship_Type {
			if s == g.ship_type {
				put(m, .Buy_Ship, int(s), text(g, m, "%s (yours)", SHIPS[s].name))
			} else {
				put(m, .Buy_Ship, int(s), text(g, m, "%s, %d", SHIPS[s].name, ship_cost(g, s)))
			}
		}
	case .Fittings:
		for f in Fitting {
			info := FITTINGS[f]
			if info.most == 1 {
				put(m, .Fit, int(f), g.fitted[f] > 0 ? text(g, m, "%s: fitted", info.short) : text(g, m, "%s, %d", info.short, info.price))
			} else {
				put(m, .Fit, int(f), text(g, m, "%s, %d (%d/%d)", info.short, info.price, g.fitted[f], info.most))
			}
		}
		switch g.bell {
		case .None: put(m, .Buy_Bell, 0, text(g, m, "Diving bell, %d", BELL_PRICE))
		case .Sound: put(m, .Buy_Bell, 0, "Diving bell: fitted")
		case .Damaged: put(m, .Buy_Bell, 0, text(g, m, "Mend the diving bell, %d", BELL_MEND))
		}
		put(m, .Buy_Cat, 0, g.cat ? "Ship's cat: aboard" : text(g, m, "Ship's cat, %d", CAT_PRICE))
	case .Fare:
		if g.pick < g.n_fare_offers {put(m, .Take_Fare, 0, "Take aboard")}
	case .Passengers:
		for k in 0 ..< g.n_passengers {
			p := g.passengers[k]
			put(m, .Pick_Passenger, k, text(g, m, "%s to %s", member_name(Member{name_seed = p.name_seed}, nb[:]), island_name(g, p.to)))
		}
	case .Passenger:
		if g.screen == .Docked && g.pick < g.n_passengers {put(m, .Put_Ashore, 0, "Put ashore here")}
	}
	put(m, .Back, 0, "Back")
}

// The trade menu for the picked good: only the buys you can afford and have room for, and only the sales you have
// the goods for (the user's request, November 28, 2026). Returns how many items it added.
trade_menu :: proc(g: ^Game, m: ^Menu) -> int {
	n0 := m.n
	if g.trade_good == RATIONS {
		// Each with its cost (the QA pass, December 2, 2026).
		lots := ration_lots(g, 50)
		if lots >= 1 {addf(g, m, .Buy, 1, "Buy 10 rations for %d", lot_cost(g, 1))}
		if lots >= 10 {addf(g, m, .Buy, 10, "Buy 100 for %d", lot_cost(g, 10))}
		if lots >= 50 {addf(g, m, .Buy, 50, "Buy 500 for %d", lot_cost(g, 50))}
		return m.n - n0
	}
	good := Good(g.trade_good)
	if !is_sea_good(good) {
		can := buyable(g, good, 11)
		if can >= 1 {addf(g, m, .Buy, 1, "Buy 1 at %d", your_cost(g, g.docked, good))}
		if can >= 10 {
			_, cost := buyable_cost(g, good, 10)
			addf(g, m, .Buy, 10, "Buy 10 for %d", cost)
		}
		if can >= 2 && can != 10 {
			n, cost := buyable_cost(g, good, ALL)
			addf(g, m, .Buy, ALL, "Buy max: %d for %d", n, cost)
		}
	}
	have := g.cargo[good]
	if have >= 1 {addf(g, m, .Sell, 1, "Sell 1 at %d", your_take(g, g.docked, good))}
	if have >= 10 {addf(g, m, .Sell, 10, "Sell 10 for %d", sale_value(g, g.docked, good, 10))}
	if have >= 2 && have != 10 {addf(g, m, .Sell, ALL, "Sell all: %d for %d", have, sale_value(g, g.docked, good, have))}
	return m.n - n0
}

lot_cost :: proc(g: ^Game, n: int) -> int {
	_, cost := ration_lots_cost(g, n)
	return cost
}

// True when the trade menu for the picked good has anything in it.
can_trade :: proc(g: ^Game) -> bool {
	m: Menu
	return trade_menu(g, &m) > 0
}

carries_sea_goods :: proc(g: ^Game) -> bool {
	for good in Good.Whale_Oil ..= Good.Coral {if g.cargo[good] > 0 {return true}}
	return false
}

// The round menu for whatever was met at sea.
encounter_menu :: proc(g: ^Game, m: ^Menu) {
	put :: proc(m: ^Menu, cmd: Cmd, arg: int, label: string, dim := false) {
		assert(m.n < MENU_MAX, "menu overflow")
		m.items[m.n] = {label = label, cmd = cmd, arg = arg, dim = dim}
		m.n += 1
	}
	f := &g.foe
	if g.battle.on && g.battle.actor < g.n_crew {
		// A tactical battle: this person's turn.
		k := g.battle.actor
		s, v := attack_skill(g, k)
		put(m, .Act, int(Act.Attack), fmt.bprintf(g.menu_text[m.n][:], "Attack (%s %d%%)", SKILL_NAMES[s], v))
		put(m, .Act, int(Act.Aim), fmt.bprintf(g.menu_text[m.n][:], "Aimed shot (Spot %d%%)", max(g.crew[k].skills[.Spot] - AIM_PENALTY, 0)))
		put(m, .Act, int(Act.Defend), "Defend")
		if patch_useful(g) {put(m, .Act, int(Act.Patch), fmt.bprintf(g.menu_text[m.n][:], "Patch hull (Repair %d%%)", g.crew[k].skills[.Repair]))}
		put(m, .Act, int(Act.All), "All attack")
		if k == 0 {put(m, .Back, 0, "Back to orders")}
		return
	}
	if f.state == .Distant {
		put(m, .Flee, 0, "Steer away")
		put(m, .Close_In, 0, "Close with it")
		return
	}
	switch f.kind {
	case .Pirates:
		put(m, .Fight, 0, "Fight a round")
		put(m, .Fight_Out, 0, "Fight it out", could_be_beaten(g)) // greyed when a round could lose it
		put(m, .Command, 0, "Take command")
		put(m, .Flee, 0, "Flee")
		if !f.parleyed {put(m, .Parley, 0, "Parley")}
		put(m, .Bribe, 0, fmt.bprintf(g.menu_text[m.n][:], "Pay them %d", bribe_cost(g)), g.money < bribe_cost(g)) // greyed when you can't (the QA pass, December 2, 2026)
	case .Monster:
		put(m, .Fight, 0, "Fight a round")
		put(m, .Fight_Out, 0, "Fight it out", could_be_beaten(g)) // greyed when a round could lose it
		put(m, .Command, 0, "Take command")
		put(m, .Flee, 0, "Flee")
	case .Whale:
		put(m, .Fight, 0, "Strike once")
		put(m, .Fight_Out, 0, "Hunt it down")
		put(m, .Command, 0, "Lead the hunt")
		put(m, .Sail_On, 0, "Let it go")
	case .Merfolk:
		if f.hostile {
			put(m, .Fight, 0, "Fight a round")
			put(m, .Fight_Out, 0, "Fight it out", could_be_beaten(g)) // greyed when a round could lose it
			put(m, .Command, 0, "Take command")
			put(m, .Flee, 0, "Flee")
		} else if f.state == .Trading {
			if f.pearls > 0 {put(m, .Mer_Buy, int(Good.Pearls), fmt.bprintf(g.menu_text[m.n][:], "Buy a pearl, %d (%d left)", merfolk_sells(g, .Pearls), f.pearls))}
			if f.coral > 0 {put(m, .Mer_Buy, int(Good.Coral), fmt.bprintf(g.menu_text[m.n][:], "Buy coral, %d (%d left)", merfolk_sells(g, .Coral), f.coral))}
			if v := merfolk_offer(g); v > 0 {put(m, .Mer_Sell, 0, fmt.bprintf(g.menu_text[m.n][:], "Sell them cargo, %d", v))}
			put(m, .Mer_Trade, 0, "Done trading")
		} else {
			put(m, .Mer_Trade, 1, "Trade")
			if !f.parleyed {put(m, .Parley, 0, "Parley")}
			put(m, .Fight, 0, "Attack them")
			put(m, .Sail_On, 0, "Sail on")
		}
	case .None:
		put(m, .Sail_On, 0, "Sail on")
	}
}

refusal_text :: proc(r: Refusal) -> string {
	switch r {
	case .None: return ""
	case .No_Shipyard: return "No shipyard here."
	case .Money: return "Not enough money."
	case .Same: return "That ship is yours."
	case .Hold: return "Your cargo won't fit."
	case .Most: return "No room for more."
	}
	return ""
}

points_left :: proc(g: ^Game) -> int {
	n := SKILL_POINTS
	for s in Skill {n -= g.spent[s]}
	return n
}

any_charted :: proc(g: ^Game) -> bool {
	for i in 0 ..< g.n_islands {
		if g.islands[i].charted {return true}
	}
	return false
}

input :: proc(g: ^Game, a: Action) {
	m := menu(g)
	g.cursor = clamp(g.cursor, 0, max(m.n - 1, 0))
	switch a {
	case .Up:
		g.cursor = (g.cursor + m.n - 1) % m.n
		sound(g, .Move)
	case .Down:
		g.cursor = (g.cursor + 1) % m.n
		sound(g, .Move)
	case .Confirm:
		choose(g, g.cursor)
	case .Back:
		if g.tutorial > 0 {
			// Locked to the step: Esc only when the step is Back.
			if cmd, _, ok := tutorial_target(g); ok && cmd == .Back {
				do_cmd(g, .Back, 0)
				tutorial_advance(g)
			} else {
				sound(g, .Deny)
			}
		} else if g.sub != .None {
			do_cmd(g, .Back, 0)
		} else if g.screen == .Sea || g.screen == .Docked {
			// Nowhere further back: Back to title is on the menu (the QA pass, December 2, 2026: one stray Esc left the
			// voyage).
			sound(g, .Deny)
		} else if g.screen != .Title {
			do_cmd(g, .To_Title, 0)
		} else {
			sound(g, .Deny)
		}
	}
}

// Pick menu item i (a tap or Confirm).
choose :: proc(g: ^Game, i: int) {
	m := menu(g)
	if i < 0 || i >= m.n {
		sound(g, .Deny)
		return
	}
	g.cursor = i
	if g.tutorial > 0 && g.tutorial < TUTORIAL_DONE {
		// Locked to the step; Back to title leaves the tutorial.
		item := m.items[i]
		if item.cmd == .To_Title {
			sound(g, .Select)
			leave_tutorial(g)
		} else if tutorial_wants(g, item) {
			do_cmd(g, item.cmd, item.arg)
			tutorial_advance(g)
		} else {
			sound(g, .Deny)
		}
		return
	}
	do_cmd(g, m.items[i].cmd, m.items[i].arg)
}

click :: proc(g: ^Game, x, y: int) {
	if x < PANEL_X {return}
	m := menu(g)
	for i in 0 ..< m.n {
		base := MENU_Y + i * LINE
		if y > base - LINE + 2 && y <= base + 2 {
			choose(g, i)
			return
		}
	}
}

open :: proc(g: ^Game, s: Sub) {
	if g.sub == .Alley && s != .Alley {fold(g)} // leaving the table folds the hand
	if s == .Head_For && g.sub != .Head_For {g.page = 0}
	if s == .Logbook && g.sub != .Logbook {g.log_page = logbook_pages(g) - 1} // the newest page first
	if s == .Custom && g.sub != .Custom {g.spent = {}}
	switch {
	case s == .Sea_Goods && !carries_sea_goods(g): g.sub = .Market // nothing left to sell: back to the market
	case s == .Vendor && vendor_lots(g) == 0: g.sub = .None // nothing you can buy: back to the port
	case: g.sub = s
	}
	g.cursor = 0
}

do_cmd :: proc(g: ^Game, cmd: Cmd, arg: int) {
	sound(g, .Select)
	switch cmd {
	case .New_Voyage:
		// Choose a captain first; the voyage (and the world) only starts with Begin, so backing out keeps the old one.
		g.screen = .Start
		g.sub = .None
		g.spent = {}
		cursor_on(g, .Length, int(g.length)) // the last length chosen
	case .Length:
		if g.screen != .Start || g.sub != .None || arg < 0 || arg > int(max(Voyage_Length)) {return}
		g.length = Voyage_Length(arg)
		g.best, g.has_best = g.bests[g.length], g.has_bests[g.length]
		open(g, .Captain)
	case .Begin:
		if g.screen != .Start || (g.sub != .Captain && g.sub != .Custom) {return}
		if arg == QUICK {
			r := rng_make(g.next_seed ~ 0x0C_1C_C5_7A)
			p := Profession(rng_below(&r, 4))
			begin_voyage(g, p, profession_skills(p))
		} else if arg == int(Profession.Custom) {
			if g.sub != .Custom {
				open(g, .Custom)
				return
			}
			skills := BASE_SKILL
			for s in Skill {skills[s] += g.spent[s]}
			begin_voyage(g, .Custom, skills)
		} else if arg >= 0 && arg < int(Profession.Custom) {
			begin_voyage(g, Profession(arg), profession_skills(Profession(arg)))
		} else {
			return
		}
		nb: [NAME_LEN]u8
		logf(g, "%s takes command.", member_name(g.crew[0], nb[:]))
	case .Spend:
		if g.sub != .Custom || arg < 0 || arg > int(max(Skill)) {return}
		s := Skill(arg)
		if points_left(g) < SKILL_STEP || BASE_SKILL[s] + g.spent[s] + SKILL_STEP > SKILL_CAP {
			sound(g, .Deny)
			return
		}
		g.spent[s] += SKILL_STEP
	case .Pick_Member:
		if arg < 0 || arg >= g.n_crew {return}
		g.pick = arg
		open(g, .Member)
	case .Train:
		if g.sub != .Member || arg < 0 || arg > int(max(Skill)) {return}
		nb: [NAME_LEN]u8
		name := member_name(g.crew[g.pick], nb[:])
		fee := lesson_fee(g.crew[g.pick].skills[Skill(arg)])
		before, after := train(g, g.pick, Skill(arg))
		if after == before {
			sound(g, .Deny)
			return
		}
		sound(g, .Coins)
		logf(g, "%s: %s %d%% to %d%%.", name, SKILL_NAMES[Skill(arg)], before, after)
		logf(g, "Lesson %d, %d turns.", fee, LESSON_TURNS)
		g.want_save = true
	case .Dismiss:
		if g.sub != .Member {return}
		nb: [NAME_LEN]u8
		name := member_name(g.crew[g.pick], nb[:])
		if !dismiss(g, g.pick) {
			sound(g, .Deny)
			return
		}
		logf(g, "%s goes ashore.", name)
		open(g, .Crew)
		g.want_save = true
	case .Fish:
		if g.screen != .Sea || g.sub != .Orders {return}
		n := fish(g)
		report_spoiled(g)
		if g.screen == .Sea {
			if n > 0 {
				logf(g, "Caught %d rations.", n)
			} else {
				logf(g, "Nothing biting.")
			}
			sound(g, .Bell)
		}
		g.want_save = true
	case .Hunt_Rats:
		if g.sub != .Orders || g.rats == 0 {return}
		n := hunt_rats(g)
		if g.screen == .Over {return}
		if g.rats == 0 {
			logf(g, "Killed %d: no rats left.", n)
			open(g, .Crew)
		} else if n > 0 {
			logf(g, "Killed %d rats; %d left.", n, g.rats)
		} else {
			logf(g, "The rats get away.")
		}
		report_spoiled(g)
		sound(g, .Bell)
		g.want_save = true
	case .Pick_Candidate:
		if g.screen != .Docked || arg < 0 || arg >= g.n_candidates {return}
		g.pick = arg
		open(g, .Candidate)
	case .Hire:
		if g.sub != .Candidate {return}
		c := g.candidates[g.pick]
		if !hire(g, g.pick) {
			sound(g, .Deny)
			logf(g, "No room: %d aboard.", CREW_MAX)
			return
		}
		nb: [NAME_LEN]u8
		logf(g, "%s signs on.", member_name(c, nb[:]))
		open(g, .Tavern)
		g.want_save = true
	case .Log_Page:
		g.log_page += 1
		g.cursor = 0
	case .Repair:
		if g.sub != .Ship {return}
		n := repair(g)
		if n == 0 {
			sound(g, .Deny)
			logf(g, g.hull >= hull_max(g) ? "The hull is sound." : "Not enough money.")
			return
		}
		sound(g, .Coins)
		logf(g, "Hull mended: %d for %d.", n, n * REPAIR_COST)
		g.want_save = true
	case .Buy_Ship:
		if g.sub != .Ships || arg < 0 || arg > int(max(Ship_Type)) {return}
		if r := buy_ship(g, Ship_Type(arg)); r != .None {
			sound(g, .Deny)
			logf(g, refusal_text(r))
			return
		}
		sound(g, .Coins)
		logf(g, "Your new %s!", SHIPS[g.ship_type].name)
		g.want_save = true
	case .Fit:
		if g.sub != .Fittings || arg < 0 || arg > int(max(Fitting)) {return}
		if r := fit(g, Fitting(arg)); r != .None {
			sound(g, .Deny)
			logf(g, refusal_text(r))
			return
		}
		sound(g, .Coins)
		logf(g, "Fitted: %s.", FITTINGS[Fitting(arg)].name)
		if Fitting(arg) == .Cabin {make_fare_offers(g)}
		g.want_save = true
	case .Pick_Fare:
		if g.screen != .Docked || arg < 0 || arg >= g.n_fare_offers {return}
		g.pick = arg
		open(g, .Fare)
	case .Take_Fare:
		if g.sub != .Fare {return}
		if !take_fare(g, g.pick) {
			sound(g, .Deny)
			logf(g, "No free cabin.")
			return
		}
		p := g.passengers[g.n_passengers - 1]
		logf(g, "For %s by turn %d.", island_name(g, p.to), p.due)
		open(g, .Deliveries)
		g.want_save = true
	case .Pick_Passenger:
		if arg < 0 || arg >= g.n_passengers {return}
		g.pick = arg
		open(g, .Passenger)
	case .Close_In:
		if g.sub != .Encounter || g.foe.state != .Distant {return}
		g.foe.state = .Close
		g.cursor = 0
	case .Fight:
		if g.sub != .Encounter || g.foe.state == .Distant || g.foe.state == .Trading || g.battle.on {return}
		if g.foe.kind == .Merfolk {attack_merfolk(g)}
		sound(g, .Clash)
		if !fight_round(g) {g.cursor = 0} // when it ended, end_encounter chose the cursor
		g.want_save = true
	case .Fight_Out:
		if g.sub != .Encounter || g.foe.state == .Distant || g.foe.state == .Trading || g.battle.on || g.foe.kind == .Merfolk && !g.foe.hostile {return}
		sound(g, .Clash)
		if fight_out(g) == .Broke_Off {cursor_on(g, g.foe.kind == .Whale ? .Sail_On : .Flee)}
		g.want_save = true
	case .Sail_There:
		if g.screen != .Sea || g.sub != .None || (g.course == NO_ISLAND && g.wreck_course < 0) {return}
		sail(g, SAIL_THERE_MAX, true)
		g.want_save = true
	case .Command:
		if !can_command(g) || g.battle.on {return}
		sound(g, .Clash)
		take_command(g)
		logf(g, "You take command.")
	case .Act:
		if !g.battle.on || g.sub != .Encounter || arg < 0 || arg > int(max(Act)) {return}
		if Act(arg) == .Patch && !patch_useful(g) {return}
		sound(g, .Clash)
		act(g, Act(arg))
		refresh_odds(g)
		g.cursor = 0
		g.want_save = true
	case .Flee:
		if g.sub != .Encounter || g.battle.on {return}
		flee(g)
		refresh_odds(g)
		g.want_save = true
	case .Parley:
		if g.sub != .Encounter || (g.foe.kind != .Pirates && g.foe.kind != .Merfolk) || g.foe.parleyed || g.foe.hostile {return}
		if g.foe.kind == .Pirates {g.foe.parleyed = true}
		parley(g)
		refresh_odds(g)
		g.cursor = 0
		g.want_save = true
	case .Bribe:
		if g.sub != .Encounter || g.foe.kind != .Pirates || g.foe.state != .Close {return}
		if !bribe(g) {
			sound(g, .Deny)
			logf(g, "You can't pay that.")
		}
		g.want_save = true
	case .Sail_On:
		if g.sub != .Encounter || g.foe.kind == .Pirates || g.foe.kind == .Monster || g.foe.hostile {return}
		logf(g, "You sail on.")
		end_encounter(g)
		g.want_save = true
	case .Mer_Trade:
		if g.sub != .Encounter || g.foe.kind != .Merfolk || g.foe.hostile || g.foe.state == .Distant {return}
		g.foe.state = arg == 1 ? .Trading : .Close
		g.cursor = 0
	case .Mer_Buy:
		if g.sub != .Encounter || g.foe.state != .Trading || (arg != int(Good.Pearls) && arg != int(Good.Coral)) {return}
		price := merfolk_sells(g, Good(arg))
		if !merfolk_buy(g, Good(arg)) {
			sound(g, .Deny)
			logf(g, "Not enough money or room.")
			return
		}
		sound(g, .Coins)
		logf(g, "Bought %s for %d.", Good(arg) == .Pearls ? "a pearl" : "coral", price) // as the menu says it (December 3, 2026)
		g.want_save = true
	case .Mer_Sell:
		if g.sub != .Encounter || g.foe.state != .Trading {return}
		v := merfolk_sell_all(g)
		sound(g, .Coins)
		logf(g, "Sold them goods: %d.", v)
		g.want_save = true
	case .Put_Ashore:
		if g.sub != .Passenger || !put_ashore(g, g.pick) {return}
		logf(g, "Put ashore, unpaid.")
		open(g, .Passengers)
		g.want_save = true
	case .Continue:
		if !g.has_voyage {return}
		g.screen = g.docked == NO_ISLAND ? .Sea : .Docked
		g.sub = g.foe.kind != .None && g.screen == .Sea ? .Encounter : .None // an encounter waits for you
		g.cursor = 0
	case .Sound_Toggle:
		g.want_mute = true
	case .Tutorial:
		if g.screen != .Title && g.screen != .Over {return}
		start_tutorial(g)
	case .Tutorial_End:
		if g.tutorial != TUTORIAL_DONE {return}
		if arg == 1 {leave_tutorial(g)} else {keep_tutorial_voyage(g)}
	case .To_Title:
		if g.tutorial > 0 {
			leave_tutorial(g)
			return
		}
		g.screen = .Title
		g.sub = .None
		g.cursor = 0
	case .Open:
		if arg < 0 || arg > int(max(Sub)) {return}
		if Sub(arg) == .Custom && (g.screen != .Start || g.sub != .Captain) {return} // from the captain step only
		open(g, Sub(arg))
	case .Back:
		#partial switch g.sub {
		case .Trade:
			if g.trade_good >= 0 && is_sea_good(Good(g.trade_good)) {open(g, .Sea_Goods)} else {open(g, .Market)}
		case .Sea_Goods: open(g, .Market)
		case .Encounter:
			if g.battle.on && g.battle.actor == 0 {
				g.battle = {} // back to the quick orders, at a round's start only
				g.cursor = 0
				logf(g, "Back to your orders.")
			} else {
				sound(g, .Deny) // settle it first
			}
		case .Offer, .Carried: open(g, .Deliveries)
		case .Carried_Detail: open(g, .Carried)
		case .Book, .Logbook: open(g, .Chart)
		case .Member, .Orders: open(g, .Crew)
		case .Candidate: open(g, .Tavern)
		case .Ships, .Fittings, .Careen: open(g, .Ship)
		case .Fare: open(g, .Deliveries)
		case .Passengers: open(g, g.screen == .Docked ? .Deliveries : .Crew)
		case .Passenger: open(g, .Passengers)
		case .Custom: open(g, g.screen == .Start ? .Captain : .None)
		case .Captain:
			open(g, .None)
			cursor_on(g, .Length, int(g.length))
		case: open(g, .None)
		}
	case .Set_Heading:
		drop_course(g)
		g.ship.heading = wrap_heading(arg)
		logf(g, "Heading %03d %s.", g.ship.heading, compass(g.ship.heading))
		open(g, .None)
		g.want_save = true
	case .Adjust:
		drop_course(g)
		g.ship.heading = wrap_heading(g.ship.heading + arg)
		logf(g, "Heading %03d %s.", g.ship.heading, compass(g.ship.heading))
		g.want_save = true
	case .Set_Speed:
		drop_course(g)
		g.ship.speed = clamp(arg, 0, 100)
		if g.ship.speed == 0 {
			logf(g, "All stop.")
		} else {
			logf(g, "Speed %d%%.", g.ship.speed)
		}
		open(g, .None)
		g.want_save = true
	case .Sail:
		sail(g, clamp(arg, 1, 100))
		g.want_save = true
	case .Head_For:
		if arg < 0 || arg >= g.n_islands || !g.islands[arg].charted {return}
		open(g, .None)
		g.wreck_course = -1
		g.course = arg
		if arrived(g) {
			g.course = NO_ISLAND
			logf(g, "%s is alongside.", island_name(g, arg))
			return
		}
		h, _, ok := steer(g, arg)
		if !ok {
			g.course = NO_ISLAND
			sound(g, .Deny)
			logf(g, "No way to %s.", island_name(g, arg))
			return
		}
		g.ship.heading = h
		if g.ship.speed == 0 {g.ship.speed = 100}
		logf(g, "Course for %s.", island_name(g, arg))
		cursor_on(g, .Sail_There) // not Set heading, which would drop the course
		g.want_save = true
	case .Dock:
		near: [ISLAND_MAX]int
		n := dockable(g, near[:])
		target := NO_ISLAND
		if arg == NO_ISLAND {
			if n == 1 {
				target = near[0]
			} else if n > 1 {
				open(g, .Dock)
				return
			}
		} else {
			for j in 0 ..< n {if near[j] == arg {target = arg}}
		}
		if target == NO_ISLAND {
			sound(g, .Deny)
			logf(g, "Nothing to dock at.")
			return
		}
		// Coming alongside takes a turn (the QA pass, November 29, 2026).
		if !tick(g, false) {return}
		report_spoiled(g)
		g.docked = target
		g.course, g.wreck_course = NO_ISLAND, -1
		g.screen = .Docked
		open(g, .None)
		sound(g, .Dock)
		logf(g, "Docked at %s.", island_name(g, target))
		if g.schools[target] != {} {
			sb: [48]u8
			logf(g, "Taught here: %s.", school_skills(g, target, sb[:]))
		}
		log_beach(g)
		if g.seen[target].turn == NEVER_SEEN {note(g, .Landfall, target, 0)}
		if done, paid, late := complete_deliveries(g); done > 0 {
			sound(g, .Coins)
			// Saying so when late, at half pay (the QA pass, December 2, 2026).
			switch {
			case late == 0: logf(g, "Delivered %d: paid %d.", done, paid)
			case late == done: logf(g, "Delivered %d, late: paid %d (half).", done, paid)
			case: logf(g, "Delivered %d, %d late (half pay): paid %d.", done, late, paid)
			}
			note(g, .Delivered, target, paid)
		}
		if landed, fares, late := land_passengers(g); landed > 0 {
			sound(g, .Coins)
			switch {
			case late == 0: logf(g, "Landed %d: fares %d.", landed, fares)
			case late == landed: logf(g, "Landed %d, late: fares %d (half).", landed, fares)
			case: logf(g, "Landed %d, %d late (half fare): fares %d.", landed, late, fares)
			}
			note(g, .Passage, target, fares)
		}
		if w := settle_crew(g); w > 0 {logf(g, "Wages paid: %d.", w)}
		if rats_board(g) > 0 {logf(g, "Rats come aboard!")}
		// The port's business (offers, passengers, sailors, the map seller, the vendor's stock) is new only after
		// PORT_REFRESH turns away, so docking again at once rerolls nothing (the QA pass, November 29, 2026).
		g.quiet_port = g.last_call[target] != NEVER_SEEN && g.turn - g.last_call[target] < PORT_REFRESH
		if g.quiet_port {
			g.n_offers, g.n_candidates, g.n_fare_offers = 0, 0, 0
			g.map_offer = {wreck = -1}
			g.vendor_stock = 0
			logf(g, "Nothing new since your last call:")
			logf(g, "new business in %d turns.", port_wait(g, target))
		} else {
			g.last_call[target] = g.turn
			make_offers(g)
			make_candidates(g)
			make_fare_offers(g)
			make_map_offer(g)
			g.vendor_stock = VENDOR_STOCK
		}
		record_prices(g)
		g.want_save = true
	case .Careen:
		if arg < 0 || arg > int(max(Side)) {return}
		careen(g, Side(arg))
		report_spoiled(g)
		if g.screen != .Over {open(g, .Ship)}
		g.want_save = true
	case .Pick_Good:
		if g.docked == NO_ISLAND {return}
		if arg != RATIONS && (arg < 0 || arg > int(max(Good))) {return}
		if arg != RATIONS && Good(arg) not_in g.trades[g.docked] && !(is_sea_good(Good(arg)) && g.cargo[Good(arg)] > 0) {
			sound(g, .Deny)
			logf(g, "%s: not wanted here.", GOODS[Good(arg)].name)
			return
		}
		was := g.trade_good
		g.trade_good = arg
		if !can_trade(g) {
			g.trade_good = was
			sound(g, .Deny)
			logf(g, "Nothing to buy or sell.")
			return
		}
		open(g, .Trade)
	case .Buy:
		if g.docked == NO_ISLAND || g.sub != .Trade {return}
		n, cost: int
		if g.trade_good != RATIONS && is_sea_good(Good(g.trade_good)) {return}
		if g.trade_good == RATIONS {
			n, cost = buy_rations(g, arg)
			n *= RATION_LOT
		} else {
			n, cost = buy(g, Good(g.trade_good), arg)
		}
		if n > 0 {
			sound(g, .Coins)
			logf(g, "Bought %d for %d.", n, cost)
			g.want_save = true
			// Back to the goods with this one under the cursor (the quality-of-life pass, December 1, 2026: the cursor
			// sat on Sell all, and one more Enter sold it all back at a loss).
			open(g, .Market)
			cursor_on(g, .Pick_Good, g.trade_good)
		} else {
			sound(g, .Deny)
			full := g.trade_good != RATIONS && hold_used(g) + GOODS[Good(g.trade_good)].tons > hold_tons(g)
			logf(g, full ? "The hold is full." : "Not enough money.")
		}
	case .Sell:
		if g.docked == NO_ISLAND || g.sub != .Trade || g.trade_good == RATIONS {return}
		n, takings := sell(g, Good(g.trade_good), arg)
		if n > 0 {
			sound(g, .Coins)
			logf(g, "Sold %d for %d.", n, takings)
			if takings >= BIG_SALE {note(g, .Sold, g.docked, takings)}
			g.want_save = true
			// Nothing more you can do with it: back to the market (for a sea good, the sea goods, or the market when there
			// are none left).
			if !can_trade(g) {
				open(g, is_sea_good(Good(g.trade_good)) ? .Sea_Goods : .Market)
			} else if g.cargo[Good(g.trade_good)] == 0 {
				// None left, but you could buy: the cursor onto Back, not onto Buy max (the QA pass, December 2, 2026: one
				// more Enter after Sell all bought it all back).
				cursor_on(g, .Back)
			}
		} else {
			sound(g, .Deny)
			logf(g, "None aboard to sell.")
		}
	case .Pick_Offer:
		if g.screen != .Docked || arg < 0 || arg >= g.n_offers {return}
		g.pick = arg
		open(g, .Offer)
	case .Accept:
		if g.sub != .Offer {return}
		if !accept_offer(g, g.pick) {
			sound(g, .Deny)
			logf(g, "You carry %d already.", CARRY_MAX)
			return
		}
		d := g.carried[g.n_carried - 1]
		logf(g, "For %s by turn %d.", island_name(g, d.to), d.due)
		open(g, .Deliveries)
		g.want_save = true
	case .Pick_Carried:
		if arg < 0 || arg >= g.n_carried {return}
		g.pick = arg
		open(g, .Carried_Detail)
	case .Offer:
		if g.sub != .Temple {return}
		if pts := offer_money(g, arg); pts > 0 {
			d, _ := temple_here(g)
			logf(g, "%s is pleased: +%d favour.", DEMIGOD_SHORT[d], pts)
			g.want_save = true
		} else {
			sound(g, .Deny)
		}
	case .Offer_Goods:
		if g.sub != .Temple || arg < 0 || arg > int(max(Good)) {return}
		if pts := offer_goods(g, Good(arg), 10); pts > 0 {
			d, _ := temple_here(g)
			logf(g, "%s delights in it: +%d favour.", DEMIGOD_SHORT[d], pts)
			g.want_save = true
		} else {
			sound(g, .Deny)
		}
	case .Bless:
		if g.sub != .Temple {return}
		d, _ := temple_here(g)
		if !bless(g) {
			sound(g, .Deny)
			return
		}
		sound(g, .Win)
		logf(g, "%s blesses you: %s.", DEMIGOD_SHORT[d], PLIGHT_NAMES[BLESSING[d]])
		g.want_save = true
	case .Lift:
		if g.sub != .Temple {return}
		p, ok := liftable(g)
		if !ok || !lift(g) {
			sound(g, .Deny)
			return
		}
		sound(g, .Win)
		logf(g, "The %s is lifted.", PLIGHT_NAMES[p])
		g.want_save = true
	case .Return_Relic:
		if g.sub != .Temple {return}
		d, _ := temple_here(g)
		if !return_relic(g, arg) {
			sound(g, .Deny)
			return
		}
		sound(g, .Win)
		logf(g, "%s rejoices: +%d favour,", DEMIGOD_SHORT[d], RELIC_FAVOUR)
		logf(g, "and their islands honour you.")
		g.want_save = true
	case .Buy_Business:
		if g.sub != .Business || !buy_business(g) {
			sound(g, .Deny)
			return
		}
		sound(g, .Coins)
		logf(g, "You own %s here.", BUSINESS_NAMES[g.business_good[g.docked]])
		g.want_save = true
	case .Sell_Business:
		if g.sub != .Business {return}
		if v := sell_business(g); v > 0 {
			sound(g, .Coins)
			logf(g, "Sold for %d.", v)
			g.want_save = true
		}
	case .Abandon:
		if g.sub != .Carried_Detail || g.pick < 0 || g.pick >= g.n_carried {return}
		to := g.carried[g.pick].to
		if !abandon(g, g.pick) {return}
		regard(g, to, REGARD_ABANDON) // the island that waited for it hears
		logf(g, "Delivery abandoned.")
		open(g, .Carried)
		g.want_save = true
	case .Vendor_Buy:
		if g.sub != .Vendor {return}
		n, cost := buy_from_vendor(g, arg)
		if n > 0 {
			sound(g, .Coins)
			logf(g, "Bought %d for %d.", n * VENDOR_LOT, cost)
			if rng_below(&g.rng, 100) < POISON_CHANCE {
				afflict(g, .Food_Poisoning, 10 + rng_below(&g.rng, 21))
				logf(g, "Bad street food: food poisoning!")
			}
			g.want_save = true
			if vendor_lots(g) == 0 {open(g, .Vendor)} // nothing more you can buy: back to the port
		} else {
			sound(g, .Deny)
			logf(g, g.vendor_stock == 0 ? "Sold out today." : "Not enough money.")
		}
	case .Next_Page:
		g.page += 1
		g.cursor = 0
	case .Deal:
		if g.sub != .Alley || g.hand_state == .Dealt {return}
		if !deal(g) {
			sound(g, .Deny)
			logf(g, "The ante is %d.", g.stakes[g.docked])
			return
		}
		sound(g, .Deal)
		g.cursor = 0
		// A hand takes a turn (the QA pass, November 29, 2026): gambling competes with sailing.
		if !tick(g, false) {return}
		report_spoiled(g)
		if is_pair(g.hand[0], g.hand[1]) {logf(g, "A pair: any bet loses.")}
		g.want_save = true
	case .Bet:
		if g.sub != .Alley || g.hand_state != .Dealt {return}
		if !place_bet(g, arg) {
			sound(g, .Deny)
			logf(g, "You can't cover that.")
			return
		}
		sound(g, g.hand_won ? .Win : .Bust)
		if g.palmed {logf(g, "A card is swapped...")}
		logf(g, g.hand_won ? "Between! Won %d." : "Not between: lost %d.", g.bet)
		if g.hand_won && g.bet >= BIG_WIN {note(g, .Won, g.docked, g.bet)}
		g.cursor = 0
		g.want_save = true
	case .Fold:
		if g.hand_state != .Dealt {return}
		fold(g)
		logf(g, "Folded.")
		g.cursor = 0
	case .Book_Step:
		g.book_good = Good((int(g.book_good) + LAND_GOODS + (arg < 0 ? -1 : 1)) % LAND_GOODS)
	case .Buy_Piece:
		if g.sub != .Alley || g.hand_state == .Dealt {return}
		w := g.map_offer.wreck
		switch buy_piece(g) {
		case .None:
			sound(g, .Deny)
			return
		case .Fake:
			sound(g, .Bust)
			logf(g, "The ink smears: a forgery!")
		case .Piece:
			sound(g, .Coins)
			logf(g, "A piece of wreck %d's map: %d of %d.", w + 1, card(g.wreck_state[w].pieces), PIECES)
		case .Whole:
			sound(g, .Win)
			logf(g, "Wreck %d's map is whole!", w + 1)
			logf(g, "It lies %d leagues %s.", int(math.round(wreck_distance(g, w))), compass(wreck_bearing(g, w)))
		}
		g.cursor = 0
		g.want_save = true
	case .Buy_Bell:
		if g.sub != .Fittings {return}
		was := g.bell
		if buy_bell(g) == 0 {
			sound(g, .Deny)
			logf(g, g.bell == .Sound ? "Your bell is sound." : "Not enough money.")
			return
		}
		sound(g, .Coins)
		logf(g, was == .None ? "Fitted: a diving bell." : "The diving bell is mended.")
		g.want_save = true
	case .Buy_Cat:
		if g.sub != .Fittings {return}
		if !buy_cat(g) {
			sound(g, .Deny)
			logf(g, g.cat ? "You have a cat." : "Not enough money.")
			return
		}
		sound(g, .Coins)
		logf(g, "A ship's cat comes aboard.")
		g.want_save = true
	case .Steer_Wreck:
		if g.screen != .Sea || arg < 0 || arg >= WRECKS || !wreck_known(g, arg) {return}
		drop_course(g)
		h, _, ok := steer(g, NO_ISLAND, arg)
		if !ok {
			sound(g, .Deny)
			logf(g, "No way to wreck %d.", arg + 1)
			return
		}
		g.wreck_course = arg
		g.ship.heading = h
		if g.ship.speed == 0 {g.ship.speed = 100}
		logf(g, "Course for wreck %d.", arg + 1)
		cursor_on(g, .Sail_There)
		g.want_save = true
	case .Dive:
		if g.screen != .Sea || g.sub != .None {return}
		if _, here := wreck_here(g); !here {return}
		if g.bell != .Sound {
			sound(g, .Deny)
			logf(g, g.bell == .None ? "You need a diving bell." : "The diving bell needs mending.")
			return
		}
		rep := dive(g)
		report_spoiled(g)
		nb: [NAME_LEN]u8
		who := rep.who == 0 ? "You" : member_name(Member{name_seed = rep.who}, nb[:])
		switch rep.result {
		case .None:
			sound(g, .Deny)
			return
		case .Guardian:
			sound(g, .Sighted)
			logf(g, "A guardian rises from the wreck!")
		case .Treasure:
			sound(g, .Win)
			logf(g, "Treasure! %d in gold,", rep.chest)
			logf(g, "%d pearls and %d coral,", rep.pearls, rep.coral)
			logf(g, "and %s, sacred to %s.", relic_name(g, rep.wreck), DEMIGOD_SHORT[g.wrecks[rep.wreck].relic])
		case .Failed:
			if g.screen == .Sea {
				sound(g, .Bell)
				logf(g, "%s found nothing this time.", who)
			}
		case .Drowned:
			sound(g, .Lose)
			if rep.who == 0 {
				if g.screen == .Sea {logf(g, "You nearly drown!")}
			} else {
				logf(g, "%s drowns in the wreck!", who)
			}
		}
		if rep.worn && g.screen == .Sea {logf(g, "The diving bell is damaged.")}
		g.want_save = true
	case .Undock:
		if g.docked != NO_ISLAND {logf(g, "Cast off from %s.", island_name(g, g.docked))}
		g.docked = NO_ISLAND
		g.course, g.wreck_course = NO_ISLAND, -1
		g.n_offers = 0 // offers stay at the island
		g.n_candidates = 0 // and so do the sailors at the tavern
		g.n_fare_offers = 0 // and the travellers
		g.map_offer = {wreck = -1} // and the map seller
		g.quiet_port = false
		g.screen = .Sea
		open(g, .None)
		g.want_save = true
		if tick(g, false) {report_spoiled(g)} // casting off takes a turn (the QA pass, November 29, 2026)
	}
}

// Turns until island i's port has new business (the second QA pass).
port_wait :: proc(g: ^Game, i: int) -> int {
	if g.last_call[i] == NEVER_SEEN {return 0}
	return max(PORT_REFRESH - (g.turn - g.last_call[i]), 0)
}

// The encounter card's odds, after anything that changed the fight.
refresh_odds :: proc(g: ^Game) {
	if g.foe.kind != .None && g.screen == .Sea {g.foe.odds = fight_odds(g)}
}

// Tells of cargo the rats spoiled since the last report.
// Naming the goods (the QA pass, December 2, 2026: "Rats spoiled 1 cargo.").
report_spoiled :: proc(g: ^Game) {
	if g.spoiled == {} || g.screen == .Over {
		g.spoiled = {}
		return
	}
	buf: [96]u8
	at := copy(buf[:], "Rats spoiled")
	first := true
	for good in Good {
		n := g.spoiled[good]
		if n == 0 {continue}
		at += len(fmt.bprintf(buf[at:], first ? " %d " : ", %d ", n))
		name := GOODS[good].name
		for c, j in transmute([]u8)name {
			if at >= len(buf) - 1 {break}
			buf[at] = j == 0 && c >= 'A' && c <= 'Z' ? c + 32 : c
			at += 1
		}
		first = false
	}
	logf(g, "%s.", string(buf[:min(at, len(buf) - 1)]))
	g.spoiled = {}
}

drop_course :: proc(g: ^Game) {
	if g.course != NO_ISLAND {
		logf(g, "Course for %s dropped.", island_name(g, g.course))
		g.course = NO_ISLAND
	}
	if g.wreck_course >= 0 {
		logf(g, "Course for wreck %d dropped.", g.wreck_course + 1)
		g.wreck_course = -1
	}
}

// Sail up to turns turns along the heading at the current speed. Stops early at land, at the edge of the charts, or
// on sighting a new island. At all stop the turns simply pass. On a course the ship steers itself each turn, keeps
// going past sightings, and stops alongside its island.
sail :: proc(g: ^Game, turns: int, until_there := false) {
	defer report_spoiled(g)
	lines := 0
	defer if lines > 0 {logf(g, "Lines brought in %d ration%s.", lines, lines == 1 ? "" : "s")}
	for t in 0 ..< turns {
		if g.screen != .Sea {return}
		if until_there && g.course == NO_ISLAND && g.wreck_course < 0 {return} // the course was lost
		fed := g.rations > 0
		was_in_storm := in_storm(g)
		step := effective_speed(g) / 100
		if g.course != NO_ISLAND && g.ship.speed > 0 {
			h, run, ok := steer(g, g.course)
			if !ok {
				sound(g, .Deny)
				logf(g, "No way to %s.", island_name(g, g.course))
				g.course = NO_ISLAND
				return
			}
			g.ship.heading = h
			step = min(step, max(run, 0.05)) // never past the point steered for
		} else if g.wreck_course >= 0 && g.ship.speed > 0 {
			h, run, ok := steer(g, NO_ISLAND, g.wreck_course)
			if !ok {
				sound(g, .Deny)
				logf(g, "No way to wreck %d.", g.wreck_course + 1)
				g.wreck_course = -1
				return
			}
			g.ship.heading = h
			step = min(step, max(run, 0.05))
		}
		rad := f32(g.ship.heading) * math.PI / 180
		nx := g.ship.x + math.sin(rad) * step
		ny := g.ship.y - math.cos(rad) * step
		if nx < 0 || ny < 0 || nx >= WORLD_SIZE || ny >= WORLD_SIZE {
			sound(g, .Deny)
			logf(g, "The edge of the charts.")
			return
		}
		if is_land(g, int(nx), int(ny)) {
			sound(g, .Deny)
			logf(g, "Land ahead!")
			return
		}
		g.ship.x, g.ship.y = nx, ny
		if !tick(g, g.ship.speed > 0) {return}
		lines += trail_lines(g)
		if s := look(g); s != NO_ISLAND {
			sound(g, .Sighted)
			logf(g, "Sighted %s!", island_name(g, s))
			if g.course == NO_ISLAND && g.wreck_course < 0 {return}
		}
		if k := look_storms(g); k >= 0 {
			sound(g, .Sighted)
			logf(g, "A storm to the %s!", compass(storm_bearing(g, k)))
			if g.course == NO_ISLAND && g.wreck_course < 0 {return}
		}
		if !was_in_storm && in_storm(g) {
			logf(g, "Into the storm!")
			return
		}
		if g.wreck_course >= 0 && wreck_distance(g, g.wreck_course) <= WRECK_RANGE {
			sound(g, .Bell)
			logf(g, "Over wreck %d.", g.wreck_course + 1)
			g.wreck_course = -1
			open(g, .None) // so Dive is on the menu
			cursor_on(g, .Dive)
			return
		}
		if g.course != NO_ISLAND && arrived(g) {
			sound(g, .Bell)
			logf(g, "Alongside %s.", island_name(g, g.course))
			g.course = NO_ISLAND
			open(g, .None) // so Dock is on the menu
			cursor_on(g, .Dock, NO_ISLAND)
			return
		}
		if g.ship.speed > 0 && maybe_encounter(g) {
			sound(g, .Sighted)
			if g.foe.state == .Distant {
				logf(g, "%s ahead!", FOES[g.foe.kind].name)
			} else {
				logf(g, "%s upon you!", FOES[g.foe.kind].name)
			}
			return
		}
		if until_there && fed && g.rations == 0 {
			sound(g, .Deny)
			logf(g, "The food is gone!")
			return
		}
		if t == turns - 1 {
			if g.ship.speed == 0 {
				logf(g, "Waited %d turn%s.", turns, turns == 1 ? "" : "s")
			} else {
				logf(g, "Sailed %d turn%s %s.", turns, turns == 1 ? "" : "s", compass(g.ship.heading))
			}
			sound(g, .Bell)
		}
	}
}

wrap_heading :: proc(h: int) -> int {
	return ((h % 360) + 360) % 360
}

compass :: proc(h: int) -> string {
	NAMES := [8]string{"N", "NE", "E", "SE", "S", "SW", "W", "NW"}
	return NAMES[((wrap_heading(h) + 22) / 45) % 8]
}

sound :: proc(g: ^Game, s: Sound) {
	if g.n_sounds < len(g.sounds) {
		g.sounds[g.n_sounds] = s
		g.n_sounds += 1
	}
}

// Add a line to the message log, dropping the oldest. Lines longer than LOG_LEN are cut.
logf :: proc(g: ^Game, format: string, args: ..any) {
	// The same line again in a row counts up instead (the quality-of-life pass, December 1, 2026).
	tmp: [LOG_LEN]u8
	s := fmt.bprintf(tmp[:], format, ..args)
	last := LOG_LINES - 1
	if g.log_len[last] > 0 && g.log_repeat > 0 {
		base := log_line(g, last)
		if g.log_repeat > 1 {
			if k := strings.last_index(base, " (x"); k >= 0 {base = base[:k]}
		}
		if base == s {
			g.log_repeat += 1
			n := copy(tmp[:], s)
			line := fmt.bprintf(g.log[last][:], "%s (x%d)", string(tmp[:n]), g.log_repeat)
			g.log_len[last] = len(line)
			return
		}
	}
	g.log_repeat = 1
	for i in 0 ..< LOG_LINES - 1 {
		g.log[i] = g.log[i + 1]
		g.log_len[i] = g.log_len[i + 1]
	}
	g.log_len[last] = copy(g.log[last][:], s)
}

log_line :: proc(g: ^Game, i: int) -> string {
	return string(g.log[i][:g.log_len[i]])
}
