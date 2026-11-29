package game

import "core:math"

// Sunken treasure (Phase 11; the user's answers, November 29, 2026: three wrecks a world; a dive risks turns, a failed
// dive, the diver's life, a guardian and wear on the diving bell; fakes exist and a good Bargain spots them; the
// treasure is money and rare goods).
//
// Each world hides WRECKS wrecks at sea, placed from the seed. Each has a map in three pieces, sold one at a time by a
// seller in the dark alleys. A seller may offer a forgery; the best Bargain aboard may spot it before you pay,
// otherwise you find out once your money is gone. With all three pieces the wreck is marked on the chart and the sea
// view, and you can steer for it. Diving needs a diving bell from a shipyard. Some wrecks are watched by a guardian, a
// sea monster that must be beaten before anyone goes down. Each dive takes DIVE_TURNS turns; the diver (the crew member
// with the best Spot, or the captain sailing alone) succeeds on a roll that Spot helps. A failed dive may drown the
// diver, and every dive may damage the bell, which a shipyard mends.
//
// Relics (the user's addition after the QA pass, November 29, 2026): each wreck also holds a relic sacred to one of the
// demigods. Raised with the treasure, it takes no hold space; returned at any temple of its demigod, it wins
// RELIC_FAVOUR favour and RELIC_REGARD regard at every island with one of their temples.

WRECKS :: 3
PIECES :: 3
MAP_SELLER_CHANCE :: 50 // percent a dark alley has a piece for sale when you dock
PIECE_PRICE_MIN :: 120
PIECE_PRICE_SPREAD :: 81 // 120 to 200
FAKE_CHANCE :: 25
SPOT_FAKE_BONUS :: 10 // added to the best Bargain to spot a forgery
GUARDED_CHANCE :: 40 // percent of wrecks with a guardian
GUARDIAN_HP_PERCENT :: 150
WRECK_RANGE :: 1.5 // tiles: close enough to dive
WRECK_CLEAR :: 4 // no land this close to a wreck
DIVE_TURNS :: 4
DIVE_BASE :: 30 // percent, plus half the diver's Spot
DIVE_MOST :: 85
DROWN_CHANCE :: 15 // percent a failed dive drowns a crew member
CAPTAIN_DROWN_WOUND :: 25 // the captain, diving alone, is hurt instead
BELL_PRICE :: 800
BELL_MEND :: 150
BELL_WEAR :: 20 // percent a dive damages the bell
CHEST_MIN :: 500
CHEST_SPREAD :: 501 // 500 to 1,000
RELIC_FAVOUR :: 200
RELIC_REGARD :: 25

RELIC_NAMES := [Demigod][WRECKS]string {
	.Ula    = {"the Golden Sickle", "the Sheaf of Plenty", "the Granary Seal"},
	.Tamaro = {"the Hourglass of Years", "the Ageless Mask", "the Ring of Seasons"},
}

Bell :: enum u8 {
	None,
	Sound,
	Damaged,
}

// From the seed: where each wreck lies, whether it is guarded and what its chest holds.
Wreck :: struct {
	x, y:    f32,
	guarded: bool,
	chest:   int,
	pearls:  int,
	coral:   int,
	relic:   Demigod, // whose relic lies in it
}

// Saved: what you have of each wreck.
Wreck_State :: struct {
	pieces:   bit_set[0 ..< PIECES; u8],
	salvaged: bool,
	beaten:   bool, // its guardian is beaten
	relic:    bool, // its relic is aboard, raised and not yet returned
}

// The dark alley's map seller, made when you dock.
Map_Offer :: struct {
	wreck:   int, // -1 for no seller
	piece:   int,
	price:   int,
	fake:    bool,
	spotted: bool, // the forgery is seen for what it is
}

generate_wrecks :: proc(g: ^Game) {
	r := rng_make(g.seed ~ 0x5E_A1_7E_A5)
	g.wrecks = {}
	for w in 0 ..< WRECKS {
		x, y := WORLD_SIZE / 2, WORLD_SIZE / 2
		for _ in 0 ..< 500 {
			x = WRECK_CLEAR + rng_below(&r, WORLD_SIZE - 2 * WRECK_CLEAR)
			y = WRECK_CLEAR + rng_below(&r, WORLD_SIZE - 2 * WRECK_CLEAR)
			if clear_water(g, x, y) {break}
		}
		g.wrecks[w] = {
			x       = f32(x) + 0.5,
			y       = f32(y) + 0.5,
			guarded = rng_below(&r, 100) < GUARDED_CHANCE,
			chest   = CHEST_MIN + rng_below(&r, CHEST_SPREAD),
			pearls  = 2 + rng_below(&r, 4),
			coral   = 2 + rng_below(&r, 4),
			relic   = Demigod(rng_below(&r, len(Demigod))),
		}
	}
}

// No land within WRECK_CLEAR tiles.
clear_water :: proc(g: ^Game, x, y: int) -> bool {
	for ty in y - WRECK_CLEAR ..= y + WRECK_CLEAR {
		for tx in x - WRECK_CLEAR ..= x + WRECK_CLEAR {
			if is_land(g, tx, ty) {return false}
		}
	}
	return true
}

map_whole :: proc(g: ^Game, w: int) -> bool {return card(g.wreck_state[w].pieces) == PIECES}

// A wreck you can find: its map is whole and it is not yet salvaged.
wreck_known :: proc(g: ^Game, w: int) -> bool {return map_whole(g, w) && !g.wreck_state[w].salvaged}

wreck_distance :: proc(g: ^Game, w: int) -> f32 {
	dx, dy := g.wrecks[w].x - g.ship.x, g.wrecks[w].y - g.ship.y
	return math.sqrt(dx * dx + dy * dy)
}

wreck_bearing :: proc(g: ^Game, w: int) -> int {
	dx, dy := g.wrecks[w].x - g.ship.x, g.wrecks[w].y - g.ship.y
	return wrap_heading(int(math.round(math.atan2(dx, -dy) * 180 / math.PI)))
}

// The known wreck in diving range, if any.
wreck_here :: proc(g: ^Game) -> (w: int, ok: bool) {
	if g.screen != .Sea {return}
	for k in 0 ..< WRECKS {
		if wreck_known(g, k) && wreck_distance(g, k) <= WRECK_RANGE {return k, true}
	}
	return
}

// Pieces still to be had, over every wreck not yet salvaged.
pieces_wanted :: proc(g: ^Game) -> int {
	n := 0
	for w in 0 ..< WRECKS {
		if !g.wreck_state[w].salvaged {n += PIECES - card(g.wreck_state[w].pieces)}
	}
	return n
}

// On docking: the dark alley may have a piece of a map you lack.
make_map_offer :: proc(g: ^Game) {
	g.map_offer = {wreck = -1}
	i := g.docked
	if i == NO_ISLAND || .Dark_Alley not_in g.districts[i] {return}
	wanted := pieces_wanted(g)
	if wanted == 0 || rng_below(&g.rng, 100) >= MAP_SELLER_CHANCE {return}
	k := rng_below(&g.rng, wanted)
	for w in 0 ..< WRECKS {
		if g.wreck_state[w].salvaged {continue}
		for p in 0 ..< PIECES {
			if p in g.wreck_state[w].pieces {continue}
			if k == 0 {
				fake := rng_below(&g.rng, 100) < FAKE_CHANCE
				g.map_offer = {
					wreck   = w,
					piece   = p,
					price   = PIECE_PRICE_MIN + rng_below(&g.rng, PIECE_PRICE_SPREAD),
					fake    = fake,
					spotted = fake && 1 + rng_below(&g.rng, 100) <= best(g, .Bargain) + SPOT_FAKE_BONUS,
				}
				return
			}
			k -= 1
		}
	}
}

// The seller has a piece you would buy: not a spotted forgery, and you can pay.
can_buy_piece :: proc(g: ^Game) -> bool {
	o := g.map_offer
	return g.screen == .Docked && o.wreck >= 0 && !o.spotted && o.price <= g.money
}

Piece_Result :: enum u8 {
	None, // refused
	Piece,
	Whole, // the last piece: the map is whole
	Fake,
}

buy_piece :: proc(g: ^Game) -> Piece_Result {
	if !can_buy_piece(g) {return .None}
	o := g.map_offer
	g.money -= o.price
	g.map_offer = {wreck = -1}
	if o.fake {return .Fake}
	g.wreck_state[o.wreck].pieces += {o.piece}
	if map_whole(g, o.wreck) {
		note(g, .Map, g.docked, o.wreck)
		return .Whole
	}
	return .Piece
}

// The diver: the crew member with the best Spot, or the captain sailing alone.
diver :: proc(g: ^Game) -> int {
	if g.n_crew <= 1 {return 0}
	k := 1
	for j in 2 ..< g.n_crew {if g.crew[j].skills[.Spot] > g.crew[k].skills[.Spot] {k = j}}
	return k
}

dive_chance :: proc(g: ^Game) -> int {return min(DIVE_BASE + g.crew[diver(g)].skills[.Spot] / 2, DIVE_MOST)}

bell_word :: proc(g: ^Game) -> string {
	switch g.bell {
	case .None: return "no diving bell"
	case .Sound: return "diving bell sound"
	case .Damaged: return "diving bell damaged"
	}
	return ""
}

// At a shipyard: buy a diving bell, or mend a damaged one. Returns the cost paid (0 when refused).
buy_bell :: proc(g: ^Game) -> int {
	if !at_shipyard(g) || g.bell == .Sound {return 0}
	cost := g.bell == .None ? BELL_PRICE : BELL_MEND
	if cost > g.money {return 0}
	g.money -= cost
	g.bell = .Sound
	return cost
}

Dive_Result :: enum u8 {
	None, // refused: no wreck here, or no sound bell
	Guardian, // a guardian rises: an encounter has begun
	Treasure,
	Failed,
	Drowned, // failed, and the diver drowned (or the captain was hurt)
}

Dive_Report :: struct {
	result: Dive_Result,
	wreck:  int,
	who:    u32, // the diver's name seed (0 for the captain)
	chest:  int,
	pearls: int, // stowed: what did not fit is lost
	coral:  int,
	worn:   bool, // the bell was damaged
}

// A dive on the wreck in range. The turns pass first; the voyage may end in them.
dive :: proc(g: ^Game) -> (rep: Dive_Report) {
	w, ok := wreck_here(g)
	if !ok || g.bell != .Sound || g.foe.kind != .None {return}
	rep.wreck = w
	st := &g.wreck_state[w]
	if g.wrecks[w].guarded && !st.beaten {
		begin_encounter(g, .Monster)
		g.foe.state = .Close
		g.foe.hp = min(g.foe.hp * GUARDIAN_HP_PERCENT / 100, 255)
		g.foe.hp_max = g.foe.hp
		g.guardian = w + 1
		rep.result = .Guardian
		return
	}
	rep.result = .Failed
	for _ in 0 ..< DIVE_TURNS {
		if !tick(g, false) {return}
	}
	if g.screen != .Sea {return}
	k := diver(g)
	if k > 0 {rep.who = g.crew[k].name_seed}
	chance := dive_chance(g)
	rep.worn = rng_below(&g.rng, 100) < BELL_WEAR
	if rep.worn {g.bell = .Damaged}
	if 1 + rng_below(&g.rng, 100) <= chance {
		st.salvaged = true
		st.relic = true
		wr := g.wrecks[w]
		g.money = min(g.money + wr.chest, MONEY_MAX)
		rep.result = .Treasure
		rep.chest = wr.chest
		rep.pearls = stow(g, .Pearls, wr.pearls)
		rep.coral = stow(g, .Coral, wr.coral)
		note(g, .Treasure, NO_ISLAND, wr.chest)
		return
	}
	if rng_below(&g.rng, 100) >= DROWN_CHANCE {return}
	rep.result = .Drowned
	if k == 0 {
		g.health = max(g.health - CAPTAIN_DROWN_WOUND, 0)
		if g.health == 0 {end_voyage(g, .Killed)}
	} else {
		note(g, .Died, NO_ISLAND, int(g.crew[k].name_seed))
		notorious(g)
		remove_member(g, k)
	}
	return
}

relic_name :: proc(g: ^Game, w: int) -> string {return RELIC_NAMES[g.wrecks[w].relic][w]}

// A relic aboard that the docked island's temple would take, if any.
relic_for_temple :: proc(g: ^Game) -> (w: int, ok: bool) {
	d, here := temple_here(g)
	if !here {return}
	for k in 0 ..< WRECKS {
		if g.wreck_state[k].relic && g.wrecks[k].relic == d {return k, true}
	}
	return
}

// Return relic w at the docked temple: favour, and regard at every island with a temple of its demigod.
return_relic :: proc(g: ^Game, w: int) -> bool {
	d, here := temple_here(g)
	if !here || w < 0 || w >= WRECKS || !g.wreck_state[w].relic || g.wrecks[w].relic != d {return false}
	g.wreck_state[w].relic = false
	favour(g, d, RELIC_FAVOUR)
	for i in 0 ..< g.n_islands {
		if g.has_temple[i] && g.temple[i] == d {regard(g, i, RELIC_REGARD)}
	}
	note(g, .Relic, g.docked, w)
	return true
}

// A guardian beaten: its wreck is open to divers. Called when a fight is won.
guardian_beaten :: proc(g: ^Game) {
	if g.guardian <= 0 || g.guardian > WRECKS {return}
	g.wreck_state[g.guardian - 1].beaten = true
	g.guardian = 0
}
