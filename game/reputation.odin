package game

// Island reputation (Phase 10; the user chose "earned by dealings", November 28, 2026). Each island regards you from
// -100 to +100. Trading there, delivering to it on time, offerings at its temple and owning its business raise it;
// (since the QA pass of November 29, 2026, trading counts sales only, and not a good sold back where it was last
// bought); late or abandoned deliveries, crew deserting there and attacking merfolk near it lower it. Every 25 points is a
// step: prices move 2% your way a step (never so far that buying and selling back pays), good regard raises delivery
// rewards and bad regard thins the offers. It drifts a point back toward 0 every REGARD_DRIFT turns.

REGARD_MAX :: 100
REGARD_STEP :: 25
REGARD_PRICE :: 2 // percent a step
REGARD_DRIFT :: 50
REGARD_TRADE :: 200 // money traded at an island for a point
REGARD_ON_TIME :: 5
REGARD_LATE :: -5
REGARD_ABANDON :: -10
REGARD_DESERTION :: -5
REGARD_MERFOLK :: -10
REGARD_OFFERING :: 2
REGARD_BUSINESS :: 10

regard :: proc(g: ^Game, i: int, delta: int) {
	if i < 0 || i >= g.n_islands {return}
	g.regard[i] = clamp(g.regard[i] + delta, -REGARD_MAX, REGARD_MAX)
}

// Whole steps of regard, -4 ..= 4.
regard_step :: proc(g: ^Game, i: int) -> int {
	if i < 0 || i >= g.n_islands {return 0}
	return g.regard[i] / REGARD_STEP
}

// Money traded at an island counts toward its regard: a point per REGARD_TRADE.
traded :: proc(g: ^Game, i: int, amount: int) {
	if i < 0 || i >= g.n_islands {return}
	g.trade_credit[i] += amount
	for g.trade_credit[i] >= REGARD_TRADE {
		g.trade_credit[i] -= REGARD_TRADE
		regard(g, i, 1)
	}
}

// Every REGARD_DRIFT turns each island's regard moves a point toward 0. Called from tick.
drift_regard :: proc(g: ^Game) {
	if g.turn % REGARD_DRIFT != 0 {return}
	for i in 0 ..< g.n_islands {
		if g.regard[i] > 0 {g.regard[i] -= 1} else if g.regard[i] < 0 {g.regard[i] += 1}
	}
}

REGARD_WORDS := [9]string{"hated", "hostile", "cold", "wary", "neutral", "friendly", "warm", "honoured", "beloved"}

regard_word :: proc(g: ^Game, i: int) -> string {return REGARD_WORDS[regard_step(g, i) + 4]}

// The island nearest the ship (charted or not), for deeds at sea: merfolk are its neighbours.
nearest_island :: proc(g: ^Game) -> int {
	best, d := NO_ISLAND, f32(1e9)
	for i in 0 ..< g.n_islands {
		if e := island_distance(g, i, g.ship.x, g.ship.y); e < d {best, d = i, e}
	}
	return best
}
