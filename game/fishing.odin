package game

import "core:math"

// Fishing grounds (the user's design after the QA pass, November 29, 2026: fishing is useful but a desperate choice;
// some waters are good and some poor, and the good ones move about slowly). A Fish order takes one turn. GROUNDS
// shoals wander the sea on slow circles worked out from the seed and the turn, so they need no save space. How rich the
// water is falls off with the distance to the nearest shoal's heart; the crew can tell good water from fair or poor
// where they are, but the grounds are not on any chart. A crew of four eats four rations a turn: poor water gives
// about one, fair about breaks even, and good water with a fair Track gives a few to spare.

GROUNDS :: 4
GROUND_REACH :: 8 // tiles from a shoal's heart to where the water turns poor
GROUND_PACE :: 20 // turns a shoal takes to move a tile
GROUND_ORBIT_MIN :: 10 // the radius, in tiles, of the circle a shoal wanders
GROUND_ORBIT_SPREAD :: 16

Waters :: enum u8 {
	Poor,
	Fair,
	Good,
}

WATERS_NAMES := [Waters]string {
	.Poor = "poor",
	.Fair = "fair",
	.Good = "good",
}

// Where shoal k's heart is on turn t.
ground_at :: proc(g: ^Game, k: int, t: int) -> (x, y: f32) {
	r := rng_make(g.seed ~ 0xF1_54_00_00 ~ u64(k) * 0x9E37)
	cx := f32(20 + rng_below(&r, WORLD_SIZE - 40))
	cy := f32(20 + rng_below(&r, WORLD_SIZE - 40))
	orbit := f32(GROUND_ORBIT_MIN + rng_below(&r, GROUND_ORBIT_SPREAD))
	phase := f32(rng_below(&r, 360)) * math.PI / 180
	dir := rng_below(&r, 2) == 0 ? f32(1) : f32(-1)
	// A tile every GROUND_PACE turns along a circle of radius orbit.
	a := phase + dir * f32(t) / (GROUND_PACE * orbit)
	return cx + orbit * math.cos(a), cy + orbit * math.sin(a)
}

// How rich the water is at a point now: 1 at a shoal's heart, falling to 0 at GROUND_REACH.
richness :: proc(g: ^Game, x, y: f32) -> f32 {
	best := f32(0)
	for k in 0 ..< GROUNDS {
		gx, gy := ground_at(g, k, g.turn)
		d := math.sqrt((gx - x) * (gx - x) + (gy - y) * (gy - y))
		best = max(best, 1 - d / GROUND_REACH)
	}
	return best
}

waters_here :: proc(g: ^Game) -> Waters {
	r := richness(g, g.ship.x, g.ship.y)
	if r >= 0.5 {return .Good}
	if r > 0 {return .Fair}
	return .Poor
}

// The rations a turn's fishing brings in on average here: about one in poor water, more with richness and Track.
fish_expected :: proc(g: ^Game) -> f32 {
	return 1 + richness(g, g.ship.x, g.ship.y) * (6 + f32(best(g, .Track)) / 10)
}

// Lines out: at half sail or less the crew trail lines under way, catching that share of a standing turn's fishing
// (the user, December 2, 2026). Rolled on the weather's dice, so the encounters are not moved.
LINES_SPEED :: 50

lines_out :: proc(g: ^Game) -> bool {return g.screen == .Sea && g.ship.speed > 0 && g.ship.speed <= LINES_SPEED}

lines_expected :: proc(g: ^Game) -> f32 {
	if !lines_out(g) {return 0}
	return fish_expected(g) * f32(100 - g.ship.speed) / 100
}

// A turn under way with lines out. Returns the rations stowed.
trail_lines :: proc(g: ^Game) -> int {
	if !lines_out(g) {return 0}
	n := rng_below(&g.weather, int(2 * lines_expected(g)) + 1)
	return stow_rations(g, n)
}

// A turn's fishing: the catch (what fits in the hold), then the turn passes. Returns the rations caught.
fish :: proc(g: ^Game) -> int {
	e := fish_expected(g)
	n := rng_below(&g.rng, int(2 * e) + 1)
	caught := stow_rations(g, n)
	tick(g, false)
	return caught
}
