package game

// Staying alive (Phase 2): rations, satiety and health, hull fouling, careening, and the end of the voyage.

TURN_LIMIT :: 2500 // a normal voyage ends in retirement when the turn count reaches this
TURN_MAX :: 10_000 // the longest voyage
START_RATIONS :: 300 // three tons (rations take hold space since the QA pass, November 29, 2026)
RATIONS_A_TON :: 100

// Voyage lengths (the user's request after the QA pass, November 29, 2026). Each keeps its own best score.
Voyage_Length :: enum u8 {
	Normal,
	Short,
	Long,
	Marathon,
}

LENGTH_TURNS := [Voyage_Length]int {
	.Short    = 1000,
	.Normal   = TURN_LIMIT,
	.Long     = 5000,
	.Marathon = TURN_MAX,
}

LENGTH_NAMES := [Voyage_Length]string {
	.Short    = "short",
	.Normal   = "normal",
	.Long     = "long",
	.Marathon = "marathon",
}

// The Start screen's order and names (the user, December 2, 2026: the length has a step of its own).
LENGTH_ORDER := [4]Voyage_Length{.Short, .Normal, .Long, .Marathon}
LENGTH_TITLES := [Voyage_Length]string {
	.Short    = "Short",
	.Normal   = "Normal",
	.Long     = "Long",
	.Marathon = "Marathon",
}
LENGTH_TURN_WORDS := [Voyage_Length]string {
	.Short    = "1,000",
	.Normal   = "2,500",
	.Long     = "5,000",
	.Marathon = "10,000",
}

turn_limit :: proc(g: ^Game) -> int {return LENGTH_TURNS[g.length]}

// The tons the rations take: a ton for every RATIONS_A_TON or part of one.
ration_tons :: proc(rations: int) -> int {return (rations + RATIONS_A_TON - 1) / RATIONS_A_TON}
RATIONS_MAX :: 100_000
STAT_MAX :: 100 // satiety and health run 0 ..= 100
FOUL_PER_TURN :: 5 // fouling per side per turn under way, in ten-thousandths
FOUL_MAX :: 2500 // per side: both sides at the maximum halve the speed
CAREEN_TURNS :: 10

Side :: enum u8 {
	Port,
	Starboard,
}

Outcome :: enum u8 {
	None,
	Retired,
	Starved,
	Sank, // the hull gave out (from Phase 8's fights and Phase 9's storms)
	Killed, // the captain fell in a fight
}

// What ended a voyage that was not retired (the finishing pass, December 3, 2026: the end screen said "LOST AT SEA"
// for starving and falling alike). Set by end_voyage; not saved, since the save is cleared when the voyage ends.
Loss_Cause :: enum u8 {
	None,
	Food,
	Storm,
	Pirates,
	Monster,
	Whale,
	Merfolk,
	Guardian, // a wreck's guardian
	Diving, // drowned diving a wreck
}

LOSS_HEADLINES := [Outcome]string {
	.None    = "",
	.Retired = "RETIRED",
	.Starved = "STARVED",
	.Sank    = "SUNK",
	.Killed  = "KILLED",
}

// The cause, from what was going on when the voyage ended.
loss_cause :: proc(g: ^Game, o: Outcome) -> Loss_Cause {
	#partial switch o {
	case .Starved: return .Food
	case .Sank, .Killed:
		if g.foe.kind != .None {
			if g.guardian > 0 {return .Guardian}
			switch g.foe.kind {
			case .Pirates: return .Pirates
			case .Monster: return .Monster
			case .Whale: return .Whale
			case .Merfolk: return .Merfolk
			case .None:
			}
		}
		return o == .Killed ? .Diving : .Storm
	}
	return .None
}

// How the voyage ended, in a few words, for the end screen and the log.
loss_reason :: proc(g: ^Game) -> string {
	sank := g.outcome == .Sank
	switch g.lost_to {
	case .None: return ""
	case .Food: return "The food ran out"
	case .Storm: return "A storm sank your ship"
	case .Pirates: return sank ? "Sunk by pirates" : "You fell fighting pirates"
	case .Monster: return sank ? "Sunk by a sea monster" : "You fell to a sea monster"
	case .Whale: return sank ? "Stove in by a whale" : "Killed by a whale"
	case .Merfolk: return sank ? "Sunk by merfolk" : "You fell fighting merfolk"
	case .Guardian: return sank ? "Sunk by a wreck's guardian" : "You fell to a wreck's guardian"
	case .Diving: return "You drowned diving a wreck"
	}
	return ""
}

// The ship's speed after fouling, skill, the ship and the wind, in percent of full sail.
effective_speed :: proc(g: ^Game) -> f32 {
	foul := f32(g.foul[.Port] + g.foul[.Starboard]) / 10000
	return f32(g.ship.speed) * (1 - foul) * speed_factor(g) * ship_speed(g) * wind_factor(g)
}

// How clean one side of the hull is, 0 ..= 100 percent.
hull_clean :: proc(g: ^Game, s: Side) -> int {
	return 100 - g.foul[s] * 100 / FOUL_MAX
}

// About how many turns the rations last with everyone (and every rat) aboard eating; ok is false when nobody eats
// (the quality-of-life pass, December 1, 2026).
food_turns :: proc(g: ^Game) -> (turns: int, ok: bool) {
	per := f32((max(g.n_crew, 1) + g.n_passengers) * hunger(g)) + f32(g.rats) / RAT_APPETITE
	if per <= 0 {return 0, false}
	return int(f32(g.rations) / per), true
}

// One turn passes: everyone aboard eats a ration, the hull fouls if under way, wages mount, the weather turns (and a
// storm may batter the ship), and the voyage may end.
// Returns false when it ended.
tick :: proc(g: ^Game, under_way: bool) -> bool {
	eaters := (max(g.n_crew, 1) + g.n_passengers) * hunger(g) // none blessed, twice cursed (Phase 10)
	if g.rations >= eaters {
		g.rations -= eaters
		g.satiety = min(g.satiety + 1, STAT_MAX)
	} else if g.rations > 0 || g.satiety > 0 {
		g.rations = 0 // not enough to go round
		g.satiety = max(g.satiety - 1, 0)
	} else {
		g.health = max(g.health - 1, 0)
		crew_starve(g)
	}
	if g.satiety == STAT_MAX {
		g.health = min(g.health + 1, health_max(g)) // less with age
		crew_recover(g)
	}
	drift_markets(g)
	weather_turn(g)
	drift_regard(g)
	run_businesses(g)
	plight_turn(g)
	if g.notoriety > 0 && g.turn % NOTORIETY_FADE == 0 {g.notoriety -= 1}
	if under_way {
		// In proportion to the sail you carry, so about the same a league (the user, December 2, 2026).
		for s in Side {g.foul[s] = min(g.foul[s] + (foul_per_turn(g) * g.ship.speed + 50) / 100, FOUL_MAX)}
	}
	g.wage_turns = min(g.wage_turns + 1, TURN_MAX)
	g.turn += 1
	if in_storm(g) {
		n := storm_hit(g)
		if g.screen == .Over {return false}
		sound(g, .Storm)
		logf(g, "Storm! Hull -%d.", n)
	}
	if g.rations == 0 && g.satiety == 0 && g.health > 0 && g.health % 20 == 0 {
		logf(g, "Starving! Health %d.", g.health)
	} else if g.rations == 0 && g.satiety == 50 {
		logf(g, "The rations are gone.")
	}
	if g.health == 0 {
		end_voyage(g, .Starved)
		return false
	}
	if g.turn >= turn_limit(g) {
		end_voyage(g, .Retired)
		return false
	}
	return true
}

// Net worth: money plus everything at what it would sell for (the user's choice after the QA pass, November 29, 2026;
// it was money and the cargo at base value): the cargo at the nearest island that buys it, businesses at resale, and
// the ship, fittings and diving bell at trade-in.
score :: proc(g: ^Game) -> int {
	return g.money + cargo_worth(g) + business_worth(g) + ship_worth(g)
}

// What the cargo would fetch, each good sold at the nearest island that buys it (at base value with no islands).
cargo_worth :: proc(g: ^Game) -> int {
	v := 0
	for good in Good {
		n := g.cargo[good]
		if n == 0 {continue}
		at, d := NO_ISLAND, f32(1e9)
		for i in 0 ..< g.n_islands {
			if !is_sea_good(good) && good not_in g.trades[i] {continue}
			if e := island_distance(g, i, g.ship.x, g.ship.y); e < d {at, d = i, e}
		}
		if at == NO_ISLAND {
			v += n * base_value(good)
			continue
		}
		v += sale_value(g, at, good, n)
	}
	return v
}

// What n of a good would fetch at island i, the price falling with each one sold, as sell would.
sale_value :: proc(g: ^Game, i: int, good: Good, n: int) -> (v: int) {
	saved := g.markets[i]
	for _ in 0 ..< n {
		v += your_take(g, i, good)
		nudge(&g.markets[i].supply, GOODS[good].recipe, 1)
	}
	g.markets[i] = saved
	return
}

// The ship, its fittings and the diving bell at trade-in: half their price (a damaged bell less its mending).
ship_worth :: proc(g: ^Game) -> int {
	v := trade_in(g)
	for f in Fitting {v += g.fitted[f] * FITTINGS[f].price * TRADE_IN_PERCENT / 100}
	switch g.bell {
	case .None:
	case .Sound: v += BELL_PRICE * TRADE_IN_PERCENT / 100
	case .Damaged: v += (BELL_PRICE - BELL_MEND) * TRADE_IN_PERCENT / 100
	}
	if g.cat {v += CAT_PRICE * TRADE_IN_PERCENT / 100}
	return v
}

end_voyage :: proc(g: ^Game, o: Outcome) {
	g.outcome = o
	g.lost_to = loss_cause(g, o)
	g.screen = .Over
	g.sub = .None
	g.cursor = 0
	g.has_voyage = false
	g.docked = NO_ISLAND
	g.want_save = true // the page clears the stored voyage
	g.new_best = false
	g.log_page = logbook_pages(g) - 1 // the newest page first: how the voyage ended
	switch o {
	case .Retired:
		sound(g, .Retire)
		logf(g, "You retire from the sea.")
		if s := score(g); s > g.best || !g.has_best {
			g.best, g.has_best, g.new_best = s, true, true
			g.bests[g.length], g.has_bests[g.length] = s, true
			g.want_best = true
		}
	case .Starved, .Sank, .Killed:
		sound(g, .Lose)
		logf(g, "%s.", loss_reason(g))
	case .None:
	}
}

// Careening needs a beach: docked, at an island whose beach this season is fit for it.
can_careen :: proc(g: ^Game) -> bool {return beach_here(g) != .None}

// The turns careening a side takes here: the crew's (Repair) time, longer on a poorer beach.
careen_here :: proc(g: ^Game) -> int {return (careen_turns(g) * BEACH_TURNS[beach_here(g)] + 99) / 100}

careen :: proc(g: ^Game, s: Side) {
	if !can_careen(g) {
		sound(g, .Deny)
		logf(g, "No beach to careen on.")
		return
	}
	b := beach_here(g) // the beach when the work began
	for _ in 0 ..< careen_here(g) {
		if !tick(g, false) {return}
	}
	g.foul[s] = min(g.foul[s], FOUL_MAX * BEACH_LEFT[b] / 100)
	if BEACH_LEFT[b] == 0 {
		logf(g, "%s side scraped clean.", s == .Port ? "Port" : "Starboard")
	} else {
		logf(g, "%s side scraped, %d%% clean.", s == .Port ? "Port" : "Starboard", hull_clean(g, s))
	}
}
