package game

import "core:fmt"
import "core:slice"

// Things at sea and combat (Phase 8). The user chose encounters sprung while sailing, about one every fifty turns under
// way; fights in menu rounds; a lost fight costs hull, crew and cargo; and merfolk who trade pearls and coral
// (November 27, 2026).
//
// An encounter stops the ship. A Spot roll sees it coming, and then you may steer away or close. Each round you pick
// from a short menu; your crew's Melee (Track for whales) and the foe's attacks are rolled, and the foe acts after you.
// Pirates who beat your crew (your fighters fall below 60% of their health at the start) take half your money and
// cargo and leave. A monster's blows fall on the hull. The voyage ends only if the ship sinks or the captain falls.

MER_PEARLS_MIN :: 3 // merfolk carry 3 to 8 pearls
MER_PEARLS_SPREAD :: 6
MER_CORAL_MIN :: 2 // and 2 to 6 coral
MER_CORAL_SPREAD :: 5
MER_WANTS :: 10 // and buy at most ten of your goods
ENCOUNTER_CHANCE :: 2 // percent a turn under way: about one every fifty turns
PIRATE_PRIZE :: 100 // pirates leave alone a hold worth less than this at base value (the third QA pass, November 30, 2026)
BEATEN_PERCENT :: 60
BREAK_OFF_PERCENT :: 70 // Fight it out stops below this (the QA pass, December 2, 2026), and before a round that could see you beaten

Foe_Kind :: enum u8 {
	None,
	Pirates,
	Monster,
	Whale,
	Merfolk,
}

Foe_Info :: struct {
	name:        string,
	hp_min:      int,
	hp_spread:   int,
	attacks:     int, // a round
	chance:      int, // percent each attack lands
	hull_lo:     int, // hull damage a landed attack (0 for none)
	hull_hi:     int,
	wound_lo:    int, // a crew member's wound a landed attack (0 for none)
	wound_hi:    int,
	weight:      int, // how often it is the one met
}

FOES := [Foe_Kind]Foe_Info {
	.None    = {},
	.Pirates = {"Pirates", 45, 41, 4, 45, 1, 4, 6, 15, 35},
	.Monster = {"A sea monster", 50, 41, 1, 65, 6, 14, 0, 0, 20},
	.Whale   = {"A whale", 30, 21, 1, 35, 4, 10, 0, 0, 25},
	.Merfolk = {"Merfolk", 30, 21, 3, 40, 0, 0, 5, 12, 20},
}

Foe_State :: enum u8 {
	Distant, // seen coming: steer away or close
	Close, // in reach: the round menu
	Trading, // merfolk, trading
}

Encounter :: struct {
	kind:     Foe_Kind,
	state:    Foe_State,
	hp:       int,
	hp_max:   int,
	strength: int, // your fighters' health when it began
	parleyed: bool, // merfolk: the parley is spent (and Bargain applied if it went well)
	friendly: bool, // merfolk: the parley went well
	hostile:  bool, // merfolk: fighting
	pearls:   int, // merfolk: what they have to sell (the QA pass, November 29, 2026: a windfall, not a trade route)
	coral:    int,
	wants:    int, // merfolk: how many of your goods they will still buy
	odds:     int, // percent of practice fights won from here, for the encounter card (not saved; worked out again)
	cost_hull: int, // the practice fights' median hull and crew health lost (the QA pass, December 2, 2026; not saved)
	cost_crew: int,
}

is_sea_good :: proc(good: Good) -> bool {return good >= .Whale_Oil}

// Rolled once a turn under way, from g.rng. True when an encounter begins.
maybe_encounter :: proc(g: ^Game) -> bool {
	if g.tutorial > 0 {return tutorial_encounter(g)} // the tutorial's own pirates, and nothing else
	if g.foe.kind != .None || rng_below(&g.rng, 100) >= ENCOUNTER_CHANCE {return false}
	total := 0
	for k in Foe_Kind {total += FOES[k].weight}
	r := rng_below(&g.rng, total)
	kind := Foe_Kind.Pirates
	for k in Foe_Kind {
		if FOES[k].weight == 0 {continue}
		if r < FOES[k].weight {
			kind = k
			break
		}
		r -= FOES[k].weight
	}
	if kind == .Pirates && !worth_robbing(g) {return false}
	begin_encounter(g, kind)
	return true
}

// True when the cargo is worth a pirate's while: PIRATE_PRIZE or more at base value (rations do not count).
worth_robbing :: proc(g: ^Game) -> bool {
	v := 0
	for good in Good {v += g.cargo[good] * base_value(good)}
	return v >= PIRATE_PRIZE
}

begin_encounter :: proc(g: ^Game, kind: Foe_Kind) {
	info := FOES[kind]
	hp := info.hp_min + rng_below(&g.rng, info.hp_spread)
	g.foe = {
		kind     = kind,
		state    = roll_plus(g, .Spot, spot_bonus(g)) ? .Distant : .Close,
		hp       = hp,
		hp_max   = hp,
		strength = fighting_strength(g),
	}
	if kind == .Merfolk {
		g.foe.pearls = MER_PEARLS_MIN + rng_below(&g.rng, MER_PEARLS_SPREAD)
		g.foe.coral = MER_CORAL_MIN + rng_below(&g.rng, MER_CORAL_SPREAD)
		g.foe.wants = MER_WANTS
	}
	g.foe.odds = fight_odds(g)
	g.sub = .Encounter
	g.cursor = 0
}

end_encounter :: proc(g: ^Game) {
	g.foe = {}
	g.battle = {}
	g.guardian = 0
	g.cursor = 0
	if g.screen == .Sea {
		g.sub = .None
		if !simulating {safe_sea_cursor(g)}
	}
}

// Everyone's health together: the captain's and the crew's.
fighting_strength :: proc(g: ^Game) -> int {
	s := g.health
	for k in 1 ..< g.n_crew {s += g.crew[k].hp}
	return s
}

// Your round of blows: each of the crew rolls Melee (Track against a whale); a hit does 3 to 8, more with skill.
crew_attack :: proc(g: ^Game) -> int {
	skill := g.foe.kind == .Whale ? Skill.Track : Skill.Melee
	total := 0
	for k in 0 ..< max(g.n_crew, 1) {
		v := g.crew[k].skills[skill]
		if g.foe.kind == .Whale {v = max(v, g.crew[k].skills[.Melee])}
		if 1 + rng_below(&g.rng, 100) <= v {total += 3 + rng_below(&g.rng, 6) + v / 25}
	}
	g.foe.hp = max(g.foe.hp - total, 0)
	return total
}

// The foe's round. Returns hull damage and wounds dealt. May end the voyage (sunk, or the captain killed).
foe_attack :: proc(g: ^Game) -> (hull, wounds: int) {
	info := FOES[g.foe.kind]
	nb: [NAME_LEN]u8
	for _ in 0 ..< info.attacks {
		if rng_below(&g.rng, 100) >= info.chance {continue}
		if info.hull_hi > 0 {hull += info.hull_lo + rng_below(&g.rng, info.hull_hi - info.hull_lo + 1)}
		if info.wound_hi > 0 {
			w := info.wound_lo + rng_below(&g.rng, info.wound_hi - info.wound_lo + 1)
			k := rng_below(&g.rng, max(g.n_crew, 1))
			w = guarded(g, k, w) // a defender in a tactical battle takes half
			wounds += w
			if k == 0 {
				g.health = max(g.health - w, 0)
			} else {
				g.crew[k].hp -= w
				if g.crew[k].hp <= 0 {
					logf(g, "%s is killed!", member_name(g.crew[k], nb[:]))
					note(g, .Died, NO_ISLAND, int(g.crew[k].name_seed))
					notorious(g)
					remove_member(g, k)
				}
			}
		}
	}
	if hull > 0 {damage_hull(g, hull)}
	if g.screen == .Over {return}
	if g.health == 0 {end_voyage(g, .Killed)}
	return
}

// The odds of winning a fight from here (the second QA pass, November 29, 2026: a lone captain lost every fight
// with pirates and the game never said so): ODDS_TRIALS quick fights to the end on a copy of the game, each with its
// own dice, so the real game and its generator are untouched. Returns the percent won.
ODDS_TRIALS :: 40
ODDS_ROUNDS :: 60

@(private = "file")
simulating: bool // inside fight_odds: rounds there do not work out odds of their own

fight_odds :: proc(g: ^Game) -> int {
	@(static) sim: Game
	if g.foe.kind == .None || simulating {return 0}
	simulating = true
	defer simulating = false
	won := 0
	hulls, crews: [ODDS_TRIALS]int
	for k in 0 ..< ODDS_TRIALS {
		sim = g^
		sim.rng = rng_make(g.rng.state ~ u64(k + 1) * 0x9E37_79B9_7F4A_7C15)
		sim.foe.state = .Close
		money := sim.money
		for _ in 0 ..< ODDS_ROUNDS {if fight_round(&sim) {break}}
		if sim.screen != .Over && sim.foe.kind == .None && sim.money >= money {won += 1}
		hulls[k] = max(g.hull - sim.hull, 0)
		crews[k] = max(fighting_strength(g) - fighting_strength(&sim), 0)
	}
	// What a fight usually costs (the QA pass, December 2, 2026: a whale at 100% took a quarter of the hull).
	slice.sort(hulls[:])
	slice.sort(crews[:])
	g.foe.cost_hull = hulls[ODDS_TRIALS / 2]
	g.foe.cost_crew = crews[ODDS_TRIALS / 2]
	return won * 100 / ODDS_TRIALS
}

ODDS_WORDS := [3]string{"poor", "fair", "good"}

odds_word :: proc(odds: int) -> string {return ODDS_WORDS[odds >= 70 ? 2 : (odds >= 35 ? 1 : 0)]}

// Fight a round. Returns true when the encounter is over.
fight_round :: proc(g: ^Game) -> bool {
	defer if g.foe.kind != .None && !simulating {g.foe.odds = fight_odds(g)}
	dealt := crew_attack(g)
	if g.foe.hp == 0 {
		win_fight(g)
		return true
	}
	hull, wounds := foe_attack(g)
	if g.screen == .Over {return true}
	log_round(g, dealt, hull, wounds)
	if g.foe.kind == .Pirates || g.foe.kind == .Merfolk {
		if fighting_strength(g) * 100 < g.foe.strength * BEATEN_PERCENT {
			beaten(g)
			return true
		}
	}
	return false
}

// A round in words, leaving out what came to nothing (the quality-of-life pass, December 1, 2026: "Hit 0. Hull -0,
// crew -0.").
log_round :: proc(g: ^Game, dealt, hull, wounds: int) {
	if simulating {return}
	hurt: [32]u8
	h := hurt_words(hurt[:], hull, wounds)
	switch {
	case dealt == 0 && h == "": logf(g, "Both miss.")
	case dealt == 0: logf(g, "You miss. %s", h)
	case h == "": logf(g, "Hit %d; it misses.", dealt)
	case: logf(g, "Hit %d. %s", dealt, h)
	}
}

// "Hull -3, crew -5.", leaving out a part that is nothing; "" when both are.
hurt_words :: proc(buf: []u8, hull, wounds: int) -> string {
	switch {
	case hull > 0 && wounds > 0: return fmt.bprintf(buf, "Hull -%d, crew -%d.", hull, wounds)
	case hull > 0: return fmt.bprintf(buf, "Hull -%d.", hull)
	case wounds > 0: return fmt.bprintf(buf, "Crew -%d.", wounds)
	}
	return ""
}

// Fight it out (the quality-of-life pass, December 1, 2026: a whale took ten presses): rounds until the encounter
// ends, breaking off after a round that leaves the hull or the captain below a third, or the fighters below 70% of
// their strength, and against pirates and merfolk before any round whose worst could see you beaten, so you can
// still flee or pay.
FIGHT_ROUNDS :: 60
Fight_End :: enum u8 {Over, Broke_Off}

fight_out :: proc(g: ^Game) -> Fight_End {
	for _ in 0 ..< FIGHT_ROUNDS {
		// Against pirates and merfolk, not a round that could see you beaten (the QA pass, December 2, 2026: breaking
		// off after the round was too late, as one round can take 60 health).
		if could_be_beaten(g) {
			sound(g, .Deny)
			logf(g, "You break off: one bad round and they'd win.")
			return .Broke_Off
		}
		if g.foe.kind == .Merfolk {attack_merfolk(g)}
		if fight_round(g) {return .Over}
		low := ""
		switch {
		case g.hull * 3 < hull_max(g): low = "the hull"
		case g.health * 3 < STAT_MAX: low = "your health"
		case fighting_strength(g) * 100 < g.foe.strength * BREAK_OFF_PERCENT: low = "the crew"
		}
		if low != "" {
			sound(g, .Deny)
			logf(g, "You break off: %s is low.", low)
			return .Broke_Off
		}
	}
	return .Broke_Off
}

// True when the foe's worst round would leave your fighters below the line where pirates and merfolk beat you.
could_be_beaten :: proc(g: ^Game) -> bool {
	if g.foe.kind != .Pirates && g.foe.kind != .Merfolk {return false}
	info := FOES[g.foe.kind]
	return (fighting_strength(g) - info.attacks * info.wound_hi) * 100 < g.foe.strength * BEATEN_PERCENT
}

win_fight :: proc(g: ^Game) {
	sound(g, .Win)
	switch g.foe.kind {
	case .Pirates:
		loot := 30 + rng_below(&g.rng, 71) + g.foe.hp_max
		g.money = min(g.money + loot, MONEY_MAX)
		logf(g, "Pirates beaten! Loot: %d.", loot)
		note(g, .Victory, NO_ISLAND, int(Foe_Kind.Pirates))
	case .Monster:
		salvage := 50 + rng_below(&g.rng, 101)
		g.money = min(g.money + salvage, MONEY_MAX)
		logf(g, "Monster slain! Salvage %d.", salvage)
		if g.guardian > 0 {
			logf(g, "The wreck lies open below.")
			guardian_beaten(g)
		}
		note(g, .Victory, NO_ISLAND, int(Foe_Kind.Monster))
	case .Whale:
		n := stow(g, .Whale_Oil, 4 + rng_below(&g.rng, 5))
		logf(g, "Whale taken: %d oil.", n)
		note(g, .Victory, NO_ISLAND, int(Foe_Kind.Whale))
	case .Merfolk:
		n := stow(g, .Pearls, 1 + rng_below(&g.rng, 3))
		logf(g, "Merfolk flee: %d pearls.", n)
		note(g, .Victory, NO_ISLAND, int(Foe_Kind.Merfolk))
	case .None:
	}
	end_encounter(g)
}

// Beaten by pirates (or merfolk): they take half the money and half of each good, and leave.
beaten :: proc(g: ^Game) {
	sound(g, .Lose)
	taken := g.money / 2
	g.money -= taken
	if g.foe.kind == .Pirates {
		for good in Good {g.cargo[good] -= g.cargo[good] / 2}
		logf(g, "Robbed of %d and cargo!", taken)
	} else {
		logf(g, "Robbed of %d!", taken)
	}
	note(g, .Robbed, NO_ISLAND, taken)
	end_encounter(g)
}

// As many as fit in the hold, up to n. Returns how many.
stow :: proc(g: ^Game, good: Good, n: int) -> int {
	k := 0
	for k < n && hold_used(g) + GOODS[good].tons <= hold_tons(g) && g.cargo[good] < CARGO_MAX {
		g.cargo[good] += 1
		k += 1
	}
	return k
}

// Flee: a Pilot roll, easier in a faster ship. A failure gives the foe a free round. True when away.
flee :: proc(g: ^Game) -> bool {
	chance := best(g, .Pilot) + int(ship_speed(g) * 30) // a sloop with a base pilot: 35%
	if g.foe.state == .Distant || 1 + rng_below(&g.rng, 100) <= chance {
		logf(g, "You get away.")
		end_encounter(g)
		return true
	}
	hull, wounds := foe_attack(g)
	if g.screen != .Over {
		hurt: [32]u8
		h := hurt_words(hurt[:], hull, wounds)
		if h == "" {logf(g, "Caught, but it misses.")} else {logf(g, "Caught! %s", h)}
	}
	return false
}

// Parley: a Bargain roll. Pirates let you go; merfolk deal better. A bad failure with merfolk starts a fight.
parley :: proc(g: ^Game) {
	r := 1 + rng_below(&g.rng, 100)
	ok := r <= best(g, .Bargain) + 20
	switch g.foe.kind {
	case .Pirates:
		if ok {
			logf(g, "They let you pass.")
			end_encounter(g)
		} else {
			logf(g, "They laugh, and attack.")
			foe_attack(g)
		}
	case .Merfolk:
		g.foe.parleyed = true
		if ok {
			g.foe.friendly = true
			logf(g, "The merfolk warm to you.")
		} else if r > 90 {
			logf(g, "Insulted, they attack!")
			g.foe.hostile = true
			foe_attack(g)
		} else {
			logf(g, "They hear you out.")
		}
	case .None, .Monster, .Whale:
	}
}

bribe_cost :: proc(g: ^Game) -> int {return max(20, g.money / 10)}

bribe :: proc(g: ^Game) -> bool {
	c := bribe_cost(g)
	if c > g.money {return false}
	g.money -= c
	logf(g, "Paid %d to pass.", c)
	end_encounter(g)
	return true
}

// Merfolk prices: they sell their pearls and coral cheaply and buy your goods dearly; better after a good parley, and
// better or worse with the regard of the nearest island, their neighbours (Phase 10).
merfolk_sells :: proc(g: ^Game, good: Good) -> int {
	pct := (g.foe.friendly ? 50 : 60) - REGARD_PRICE * regard_step(g, nearest_island(g))
	return max(1, base_value(good) * pct / 100)
}

merfolk_pays :: proc(g: ^Game, good: Good) -> int {
	pct := (g.foe.friendly ? 130 : 120) + REGARD_PRICE * regard_step(g, nearest_island(g))
	return max(1, base_value(good) * pct / 100)
}

// Attacking merfolk: the nearest island, their neighbours, thinks the less of you.
attack_merfolk :: proc(g: ^Game) {
	if g.foe.hostile {return}
	g.foe.hostile = true
	regard(g, nearest_island(g), REGARD_MERFOLK)
}

// What the merfolk would take of your land goods: up to g.foe.wants, the dearest to them first. Returns the money
// and how many of each.
merfolk_deal :: proc(g: ^Game) -> (v: int, take: [Good]int) {
	left := g.foe.wants
	for left > 0 {
		pick, best_p := Good.Flour, -1
		for good in Good {
			if is_sea_good(good) || g.cargo[good] - take[good] <= 0 {continue}
			if p := merfolk_pays(g, good); p > best_p {pick, best_p = good, p}
		}
		if best_p < 0 {break}
		k := min(left, g.cargo[pick] - take[pick])
		take[pick] += k
		v += k * best_p
		left -= k
	}
	return
}

merfolk_offer :: proc(g: ^Game) -> int {
	v, _ := merfolk_deal(g)
	return v
}

merfolk_stock :: proc(g: ^Game, good: Good) -> int {
	#partial switch good {
	case .Pearls: return g.foe.pearls
	case .Coral: return g.foe.coral
	}
	return 0
}

merfolk_buy :: proc(g: ^Game, good: Good) -> bool {
	p := merfolk_sells(g, good)
	if merfolk_stock(g, good) <= 0 || p > g.money || hold_used(g) + GOODS[good].tons > hold_tons(g) || g.cargo[good] >= CARGO_MAX {return false}
	g.money -= p
	g.cargo[good] += 1
	if good == .Pearls {g.foe.pearls -= 1} else {g.foe.coral -= 1}
	return true
}

merfolk_sell_all :: proc(g: ^Game) -> int {
	v, take := merfolk_deal(g)
	n := 0
	for good in Good {
		g.cargo[good] -= take[good]
		n += take[good]
	}
	g.foe.wants -= n
	g.money = min(g.money + v, MONEY_MAX)
	return v
}
