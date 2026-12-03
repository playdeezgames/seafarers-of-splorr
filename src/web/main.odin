// Thin browser layer: input, drawing and the frame loop. Rules and state live in package game.
#+build js
package main

import "base:runtime"
import "core:fmt"
import "core:math"
import "sos:game"

foreign import canvas "canvas"
@(default_calling_convention = "contextless")
foreign canvas {
	// rgb is 0xRRGGBB; coordinates are logical pixels, y down.
	fill_rect :: proc(x, y, w, h: f32, rgb: u32, alpha: f32) ---
	// One 10 by 10 tile of the Bountiful Bits Natural sheet (col, row) at x, y.
	draw_tile :: proc(col, row: i32, x, y: f32) ---
	// The ship, centred on x, y, turned to heading degrees (0 north, clockwise).
	draw_ship :: proc(x, y, heading: f32) ---
	// Scale and offset for what follows (1, 0, 0 is the logical canvas).
	set_view :: proc(scale, dx, dy: f32) ---
	// Bitmap text (m6x11). y is the baseline; scale is a whole number; x is the centre when centered.
	draw_text :: proc(x, y: f32, text: string, rgb: u32, scale: i32, centered: bool) ---
	// The same, word-wrapped to width w; returns the baseline after the last line.
	draw_text_wrapped :: proc(x, y, w: f32, text: string, rgb: u32) -> f32 ---
	// The width draw_text would give the text, in pixels (0 before the font loads).
	text_width :: proc(text: string, scale: i32) -> f32 ---
	play_sound :: proc(sound: i32) ---
	// Writes the save bytes to localStorage.
	store_save :: proc(data: []u8) ---
	// Flips the page's mute setting and returns the new value.
	toggle_mute :: proc() -> bool ---
	// Removes the stored voyage (it ended).
	clear_save :: proc() ---
	// The best retirement score kept in localStorage.
	store_best :: proc(length, score: i32) ---
}

WHITE :: 0xf4ecd8
DIM :: 0x8a9ab0
FAINT :: 0x5a6a80
GOLD :: 0xf5c542
SEA :: 0x24508a
UNEXPLORED :: 0x0f2340 // the chart's sea you have not seen
SEA_FLECK :: 0x3a6aa8
DEEP :: 0x0e1a2e
PANEL :: 0x141c2a
EDGE :: 0x3a4a62
HILITE :: 0x2a3a58
FELT :: 0x0e3a24
CARD_BACK :: 0x6a1a2a
CARD_BACK_INNER :: 0x8a2a3a
TRUMP_INK :: 0x6a2a8a
LATE_LIGHT :: 0xff7a5a
PAPER :: 0xe8dcb8
INK :: 0x3a2a18
INK_DIM :: 0x7a6a50
LATE :: 0xa02a1a
RED :: 0xe0533a
LAND :: 0xb4532a
STORM :: 0x2a2e3a
RAIN :: 0xa8b8d0

ctx: runtime.Context
state: game.Game
booted: bool
qa: bool // ?seed=N: a repeatable world that neither loads nor overwrites the real save
load_buf: [game.SAVE_SIZE]u8

main :: proc() {
	ctx = context
}

// Where the page writes a stored save before calling boot.
@(export)
save_buffer :: proc "c" () -> rawptr {
	return &load_buf
}

@(export)
save_size :: proc "c" () -> i32 {
	return i32(game.SAVE_SIZE)
}

// Called once by the page after the wasm is running. seed_hi and seed_lo make the world seed; seeded is true for
// ?seed=N. save_len is the number of bytes the page wrote into save_buffer (0 when there is no save).
@(export)
boot :: proc "c" (seed_hi, seed_lo: i32, seeded, muted: bool, save_len: i32, best, best_short, best_long, best_marathon: i32) {
	context = ctx
	hi := u64(u32(seed_hi))
	lo := u64(u32(seed_lo))
	state.muted = muted
	bests := [game.Voyage_Length]i32{.Normal = best, .Short = best_short, .Long = best_long, .Marathon = best_marathon}
	for l in game.Voyage_Length {
		if bests[l] >= 0 {state.bests[l], state.has_bests[l] = int(bests[l]), true}
	}
	game.title(&state, hi << 32 | lo)
	qa = seeded
	if !qa && save_len > 0 {
		err := game.Load_Error.Size // longer than the buffer: the page wrote only its first bytes
		if int(save_len) <= len(load_buf) {err = game.save_decode(&state, load_buf[:save_len])}
		if err == .Version {
			game.logf(&state, "Old save: the sea")
			game.logf(&state, "has changed. Sorry!")
		} else if err != .None {
			game.logf(&state, "Bad save (%v).", err)
		} else {
			game.logf(&state, "Voyage restored.")
		}
	}
	if qa {game.logf(&state, "QA seed %d.", hi << 32 | lo)}
	booted = true
}

@(export)
input :: proc "c" (action: i32) {
	context = ctx
	if !booted || action < 0 || action > i32(max(game.Action)) {return}
	game.input(&state, game.Action(action))
}

@(export)
click :: proc "c" (x, y: i32) {
	context = ctx
	if booted {game.click(&state, int(x), int(y))}
}

// The page's M key flips mute itself and tells the game, so the menu label follows.
@(export)
set_muted :: proc "c" (muted: bool) {
	context = ctx
	state.muted = muted
}

@(export)
step :: proc(dt: f64, c: runtime.Context) -> bool {
	context = ctx
	if !booted {return true}
	g := &state
	if g.want_mute {
		g.muted = toggle_mute()
		g.want_mute = false
	}
	if g.want_save {
		if !qa && g.tutorial == 0 { // nothing saved while the tutorial runs (December 3, 2026)
			if g.has_voyage {
				buf: [game.SAVE_SIZE]u8
				game.save_encode(g, &buf)
				store_save(buf[:])
			} else {
				clear_save()
			}
		}
		g.want_save = false
	}
	if g.want_best {
		if !qa && g.tutorial == 0 {store_best(i32(g.length), i32(g.best))}
		g.want_best = false
	}
	for i in 0 ..< g.n_sounds {play_sound(i32(g.sounds[i]))}
	g.n_sounds = 0
	draw(g)
	return true
}

// The sea view and the chart are drawn at twice their size; the boxes laid out for the old 240 by 240 view sit at
// BOX, centred in the larger one; the full panels (log, cargo, price book) and the HUD use the whole area.
SEA_SCALE :: f32(2)
BOX :: f32(game.PANEL_X / 4)
BOX_W :: f32(game.PANEL_X / 2) // the box is 240 square

sea_view :: proc() {set_view(SEA_SCALE, 0, 0)}
box_view :: proc() {set_view(1, BOX, BOX)}
plain_view :: proc() {set_view(1, 0, 0)}

draw :: proc(g: ^game.Game) {
	plain_view()
	if (g.screen == .Sea || g.screen == .Docked) && g.sub == .Chart {
		sea_view()
		draw_chart(g)
		plain_view()
		draw_island_names(g, 0, 0, 2 * SEA_SCALE, 0, game.LOGICAL_H - 28, true)
		draw_mark_legend()
	} else if g.screen == .Docked && g.sub == .Alley {
		fill_rect(0, 0, game.PANEL_X, game.LOGICAL_H, FELT, 1)
		box_view()
		draw_alley(g)
		plain_view()
	} else if (g.screen == .Sea || g.screen == .Docked) && g.sub == .Book {
		fill_rect(0, 0, game.PANEL_X, game.LOGICAL_H, DEEP, 1)
		draw_book(g, g.book_good, 16)
	} else if g.screen == .Over || ((g.screen == .Sea || g.screen == .Docked) && g.sub == .Logbook) {
		draw_logbook(g)
	} else if g.sub == .Cargo {
		fill_rect(0, 0, game.PANEL_X, game.LOGICAL_H, DEEP, 1)
		draw_cargo(g, 16)
	} else if g.screen == .Start {
		sea_view()
		draw_sea(g)
		box_view()
		draw_start(g)
		plain_view()
	} else {
		sea_view()
		draw_sea(g)
		plain_view()
		half := f32(game.VIEW_TILES) / 2
		draw_island_names(g, g.ship.x - half, g.ship.y - half, f32(game.TILE) * SEA_SCALE, g.screen == .Sea || g.screen == .Docked ? hud_height(g) : 0, game.LOGICAL_H - 15)
		hud_h := f32(17)
		if g.screen == .Sea || g.screen == .Docked {hud_h = draw_hud(g)}
		box_view()
		if g.screen == .Docked && (g.sub == .Offer || g.sub == .Carried_Detail) {draw_letter(g)}
		if g.sub == .Encounter && g.foe.kind != .None && !g.battle.on {draw_encounter(g)}
		if g.screen == .Sea && g.sub == .Speed {draw_sail_card(g)}
		if g.sub == .Ships {draw_ships(g)}
		if g.sub == .Fittings {draw_fittings(g)}
		if g.sub == .Fare && g.pick < g.n_fare_offers {draw_passage(g, g.fare_offers[g.pick], false)}
		if g.sub == .Passenger && g.pick < g.n_passengers {draw_passage(g, g.passengers[g.pick], true)}
		if g.sub == .Member && g.pick < g.n_crew {
			m := g.crew[g.pick]
			if g.pick == 0 {m.hp = g.health}
			rb: [32]u8
			draw_sheet(m, g.pick == 0 ? fmt.bprintf(rb[:], "Captain, age %d", game.age_years(g)) : game.PROFESSION_NAMES[m.profession], g.pick == 0)
		}
		if g.sub == .Candidate && g.pick < g.n_candidates {
			draw_sheet(g.candidates[g.pick], "For hire", false)
		}
		plain_view()
		if g.sub == .Crew {draw_roster(g)}
		if g.sub == .Encounter && g.battle.on {draw_battle(g)}
		if g.screen == .Docked && (g.sub == .Market || g.sub == .Sea_Goods) {
			fill_rect(0, hud_h, game.PANEL_X, game.LOGICAL_H - hud_h, DEEP, 0.88)
			draw_cargo(g, 50)
		}
		if g.screen == .Docked && g.sub == .Trade && g.trade_good != game.RATIONS && !game.is_sea_good(game.Good(g.trade_good)) {
			fill_rect(0, hud_h, game.PANEL_X, game.LOGICAL_H - hud_h, DEEP, 0.88)
			draw_book(g, game.Good(g.trade_good), 50)
		}
	}
	plain_view()
	if g.tutorial > 0 {draw_tutorial_card(g)}
	draw_panel(g)
}

// The tutorial's card along the foot of the view: the step and what to do (the finishing pass, December 3, 2026).
draw_tutorial_card :: proc(g: ^game.Game) {
	X, W :: 12, game.PANEL_X - 24
	buf: [512]u8
	text := game.tutorial_text(g, buf[:])
	done := g.tutorial == game.TUTORIAL_DONE
	h := 24 + wrapped_height(W - 16, text) + (done ? 4 : 18)
	y := game.LOGICAL_H - (g.sub == .Chart ? 52 : 22) - h // above the chart's key
	fill_rect(X + 3, y + 3, W, h, 0x000000, 0.5)
	fill_rect(X, y, W, h, PANEL, 0.97)
	fill_rect(X, y, W, 1, GOLD, 1)
	tb: [48]u8
	title := done ? "Tutorial: done" : fmt.bprintf(tb[:], "Tutorial, step %d of %d", g.tutorial, len(game.TUTORIAL_STEPS))
	draw_text(X + 8, y + 16, title, GOLD, 1, false)
	after := draw_text_wrapped(X + 8, y + 32, W - 16, text, WHITE)
	if !done {draw_text(X + 8, after + 4, "Back to title or Leave tutorial ends it, keeping nothing.", DIM, 1, false)}
}

// Coastline tiles from the Bountiful Bits Natural sheet, by land_mask (1 north, 2 east, 4 south, 8 west). Islands are
// built so only these nine masks occur; anything else falls back to the lone patch.
coast_tile :: proc(mask, h: int) -> (col, row: i32) {
	switch mask {
	case 6: return 17, 11 // north-west corner
	case 12: return 18, 11 // north-east corner
	case 3: return 16, 14 // south-west corner
	case 9: return 20, 13 // south-east corner
	case 7: return 17, 12 // west shore
	case 14: return 19, 12 // north shore
	case 11: return 17, 14 // south shore
	case 13: return 19, 14 // east shore
	case 15:
		INNER := [5][2]i32{{18, 13}, {17, 13}, {19, 13}, {18, 12}, {18, 14}}
		v := INNER[h % 5]
		return v.x, v.y
	}
	return 14, 10
}

// The sea view: the ship stays in the centre and the world scrolls under it. Beyond the view distance the sea is hazed
// and only charted islands show.
draw_sea :: proc(g: ^game.Game) {
	T :: f32(game.TILE)
	half := f32(game.VIEW_TILES) / 2
	fx := g.ship.x - half // world tile at the view's left edge (fractional)
	fy := g.ship.y - half
	tx0, ty0 := int(math.floor(fx)), int(math.floor(fy))
	view := game.view_distance(g)
	for ty in ty0 ..= ty0 + game.VIEW_TILES {
		for tx in tx0 ..= tx0 + game.VIEW_TILES {
			px := math.round((f32(tx) - fx) * T)
			py := math.round((f32(ty) - fy) * T)
			inside := tx >= 0 && ty >= 0 && tx < game.WORLD_SIZE && ty < game.WORLD_SIZE
			if !inside {
				fill_rect(px, py, T, T, DEEP, 1)
				continue
			}
			fill_rect(px, py, T, T, SEA, 1)
			h := tile_hash(tx, ty)
			if h % 5 == 0 {fill_rect(px + f32(h / 5 % 7), py + f32(h / 35 % 8), 3, 1, SEA_FLECK, 1)}
			if i := game.land_at(g, tx, ty); i != game.NO_ISLAND && g.islands[i].charted {
				mask := game.land_mask(g, tx, ty)
				c, r := coast_tile(mask, h)
				draw_tile(c, r, px, py)
				if mask == 15 && h % 3 == 0 {draw_tile(i32(22 + h / 3 % 6), 1, px, py)} // a tree
			}
			dx, dy := f32(tx) + 0.5 - g.ship.x, f32(ty) + 0.5 - g.ship.y
			if dx * dx + dy * dy > view * view {
				fill_rect(px, py, T, T, DEEP, 0.4)
			} else if game.storm_at(g, f32(tx) + 0.5, f32(ty) + 0.5) >= 0 {
				// A storm in view: dark cloud and rain that shifts each turn.
				fill_rect(px, py, T, T, STORM, 0.6)
				r := tile_hash(tx + g.turn * 7, ty - g.turn * 3)
				fill_rect(px + f32(r % 9), py + f32(r / 9 % 7), 1, 3, RAIN, 0.7)
				if r % 3 == 0 {fill_rect(px + f32(r / 63 % 9), py + f32(r / 7 % 6), 1, 3, RAIN, 0.5)}
			}
		}
	}
	// Known wrecks: a red cross on the water (Phase 11).
	for w in 0 ..< game.WRECKS {
		if !game.wreck_known(g, w) {continue}
		px := math.round((g.wrecks[w].x - fx) * T)
		py := math.round((g.wrecks[w].y - fy) * T)
		if px < -T || py < -T || px > (f32(game.VIEW_TILES) + 1) * T || py > (f32(game.VIEW_TILES) + 1) * T {continue}
		draw_cross(px, py, 3, RED)
	}
	draw_ship(half * T, half * T, f32(g.ship.heading))
}

draw_cross :: proc(x, y, r: f32, colour: u32) {
	n := int(r)
	for k in -n ..= n {
		d := f32(k)
		fill_rect(x + d - 0.5, y + d - 0.5, 1, 1, colour, 1)
		fill_rect(x + d - 0.5, y - d - 0.5, 1, 1, colour, 1)
	}
}

// The district symbols (the QA pass, December 2, 2026): five by five, each in its own colour.
MARK_GLYPHS := [game.Mark][5]string {
	.Shipyard         = {"..#..", ".###.", "..#..", "#.#.#", ".###."}, // an anchor
	.Tavern           = {"####.", "#..##", "#..##", "#..#.", "####."}, // a mug
	.Dark_Alley       = {"..#..", ".###.", "#####", ".###.", "..#.."}, // a diamond, for the cards
	.Delivery_Service = {"#####", "##.##", "#.#.#", "#...#", "#####"}, // a letter
	.Street_Vendor    = {".#.#.", "#####", "#...#", "#...#", "#####"}, // a basket
	.Temple           = {"..#..", ".###.", "#####", "#.#.#", "#####"}, // a temple
	.School           = {"..#..", "#####", ".###.", ".###.", "....."}, // a mortarboard
	.Business         = {".###.", "#.#.#", "##.##", "#.#.#", ".###."}, // a coin
}
MARK_COLOURS := [game.Mark]u32 {
	.Shipyard         = 0x8fd0ff,
	.Tavern           = GOLD,
	.Dark_Alley       = RED,
	.Delivery_Service = WHITE,
	.Street_Vendor    = 0x9ad66a,
	.Temple           = 0xd9a0ff,
	.School           = 0x7fe0d0,
	.Business         = 0xf09a40,
}
MARK_STEP :: f32(7)

draw_mark :: proc(k: game.Mark, x, y: f32) {
	for row, r in MARK_GLYPHS[k] {
		for c, col in transmute([]u8)row {
			if c == '#' {fill_rect(x + f32(col), y + f32(r), 1, 1, MARK_COLOURS[k], 1)}
		}
	}
}

// A row of an island's symbols from (x, y), y the top; returns the width drawn.
draw_marks :: proc(marks: bit_set[game.Mark], x, y: f32) -> f32 {
	at := x
	for k in game.Mark {
		if k not_in marks {continue}
		fill_rect(at - 1, y - 1, 7, 7, 0x000000, 0.55)
		draw_mark(k, at, y)
		at += MARK_STEP
	}
	return at - x
}

// The key to the symbols, two rows along the chart's foot.
draw_mark_legend :: proc() {
	H :: f32(28)
	fill_rect(0, game.LOGICAL_H - H, game.PANEL_X, H, DEEP, 0.85)
	fill_rect(0, game.LOGICAL_H - H, game.PANEL_X, 1, EDGE, 1)
	for k, j in game.Mark {
		x := 8 + f32(j % 4) * 118
		y := game.LOGICAL_H - H + 6 + f32(j / 4) * 12
		draw_mark(k, x, y)
		draw_text(x + 9, y + 6, game.MARK_NAMES[k], DIM, 1, false)
	}
}

// Island names over the charted islands (the user's request, November 29, 2026), "????" until you have docked there.
// (x0, y0) is the world tile at the screen's top left and ppt the screen pixels a tile, in the plain view.
draw_island_names :: proc(g: ^game.Game, x0, y0, ppt: f32, bar_top, bar_bottom: f32, marks := false) {
	for i in 0 ..< g.n_islands {
		is := g.islands[i]
		if !is.charted {continue}
		lo, hi, top := f32(1e9), f32(-1e9), f32(1e9)
		for ty in is.y - game.ISLAND_REACH ..= is.y + game.ISLAND_REACH + 1 {
			for tx in is.x - game.ISLAND_REACH ..= is.x + game.ISLAND_REACH + 1 {
				if game.land_at(g, tx, ty) != i {continue}
				lo, hi, top = min(lo, f32(tx)), max(hi, f32(tx) + 1), min(top, f32(ty))
			}
		}
		if lo > hi {continue}
		cx := math.round(((lo + hi) / 2 - x0) * ppt)
		y := math.round((top - y0) * ppt) - 3
		if cx < -40 || cx > game.PANEL_X + 40 || y < 10 || y > game.LOGICAL_H + 10 {continue}
		name := g.seen[i].turn == game.NEVER_SEEN ? "????" : game.island_name(g, i)
		// Kept inside the sea view (the quality-of-life pass, December 1, 2026: names at the edge were cut off).
		half := math.ceil(text_width(name, 1) / 2) + 2
		cx = clamp(cx, half, game.PANEL_X - half)
		// And between the top bar and the bottom one (the QA pass, December 2, 2026: names hid under them).
		y = clamp(y, bar_top + 11, bar_bottom - (marks ? 12 : 4))
		draw_text(cx + 1, y + 1, name, 0x000000, 1, true)
		draw_text(cx, y, name, game.is_destination(g, i) ? GOLD : WHITE, 1, true)
		// On the chart, the island's symbols under its name (the QA pass, December 2, 2026).
		if ms := game.island_marks(g, i); marks && ms != {} {
			w := f32(card(ms)) * MARK_STEP - 2
			draw_marks(ms, math.round(clamp(cx - w / 2, 2, game.PANEL_X - w - 2)), y + 3)
		}
	}
}

// The whole world at two pixels a tile: charted land, the ship and its view.
draw_chart :: proc(g: ^game.Game) {
	S :: f32(2)
	// Unexplored sea darker than the ocean (the user, December 2, 2026); explored runs drawn a row at a time.
	fill_rect(0, 0, game.PANEL_X / SEA_SCALE, game.LOGICAL_H / SEA_SCALE, UNEXPLORED, 1)
	for ty in 0 ..< game.WORLD_SIZE {
		run := -1
		for tx in 0 ..= game.WORLD_SIZE {
			seen := tx < game.WORLD_SIZE && game.explored_at(g, tx, ty)
			if seen && run < 0 {run = tx}
			if !seen && run >= 0 {
				fill_rect(f32(run) * S, f32(ty) * S, f32(tx - run) * S, S, SEA, 1)
				run = -1
			}
		}
	}
	for ty in 0 ..< game.WORLD_SIZE {
		for tx in 0 ..< game.WORLD_SIZE {
			if i := game.land_at(g, tx, ty); i != game.NO_ISLAND && g.islands[i].charted {
				fill_rect(f32(tx) * S, f32(ty) * S, S, S, game.is_destination(g, i) ? GOLD : LAND, 1)
			}
		}
	}
	// Storms in view.
	for k in 0 ..< g.n_storms {
		if !game.storm_in_view(g, k) {continue}
		st := g.storms[k]
		for ty in int(st.y - st.radius) ..= int(st.y + st.radius) {
			for tx in int(st.x - st.radius) ..= int(st.x + st.radius) {
				if game.storm_at(g, f32(tx) + 0.5, f32(ty) + 0.5) == k {fill_rect(f32(tx) * S, f32(ty) * S, S, S, STORM, 0.7)}
			}
		}
	}
	for w in 0 ..< game.WRECKS {
		if game.wreck_known(g, w) {draw_cross(math.round(g.wrecks[w].x * S), math.round(g.wrecks[w].y * S), 2, RED)}
	}
	sx, sy := g.ship.x * S, g.ship.y * S
	r := game.view_distance(g) * S
	fill_rect(sx - r, sy - r, 2 * r, 1, WHITE, 0.25)
	fill_rect(sx - r, sy + r, 2 * r, 1, WHITE, 0.25)
	fill_rect(sx - r, sy - r, 1, 2 * r, WHITE, 0.25)
	fill_rect(sx + r, sy - r, 1, 2 * r, WHITE, 0.25)
	fill_rect(math.round(sx) - 1, math.round(sy) - 1, 3, 3, WHITE, 1)
}

// The price book for one good: every island you have docked at that trades it, dearest first, with what it asked
// (Buy), what it would pay (Sell) and how long ago you saw it.
draw_book :: proc(g: ^game.Game, good: game.Good, y0: f32) {
	buf: [48]u8
	draw_text(8, y0, fmt.bprintf(buf[:], "%s: prices seen", game.GOODS[good].name), GOLD, 1, false)
	y := y0 + f32(game.LINE) + 2
	draw_text(8, y, "Island", DIM, 1, false)
	draw_text(104, y, "Buy", DIM, 1, false)
	draw_text(140, y, "Sell", DIM, 1, false)
	draw_text(180, y, "Seen", DIM, 1, false)
	fill_rect(6, y + 3, game.PANEL_X - 12, 1, EDGE, 1)
	rows: [game.ISLAND_MAX]int
	n := game.book_rows(g, good, rows[:])
	if n == 0 {
		draw_text(8, y + f32(game.LINE) + 2, "None seen yet: dock", WHITE, 1, false)
		draw_text(8, y + 2 * f32(game.LINE) + 2, "where it is traded.", WHITE, 1, false)
		return
	}
	for k in 0 ..< n {
		y += f32(game.LINE)
		if y > game.LOGICAL_H - 4 {break}
		i := rows[k]
		seen := g.seen[i]
		here := i == g.docked
		colour: u32 = here ? GOLD : WHITE
		draw_text(8, y, game.island_name(g, i), colour, 1, false)
		draw_text(104, y, fmt.bprintf(buf[:], "%d", game.book_buy(g, i, good)), colour, 1, false)
		draw_text(140, y, fmt.bprintf(buf[:], "%d", game.book_sell(g, i, good)), colour, 1, false)
		age := here ? 0 : g.turn - seen.turn
		draw_text(180, y, age == 0 ? "now" : fmt.bprintf(buf[:], "%d ago", age), age > 200 ? FAINT : DIM, 1, false)
	}
}

// What is in the hold (the user's request, November 28, 2026): each good aboard with its count, tons and worth at base
// price, then rations. A full panel from the chart or the ship menu, and over the sea in the market.
draw_cargo :: proc(g: ^game.Game, y0: f32) {
	buf: [48]u8
	draw_text(8, y0, fmt.bprintf(buf[:], "Cargo: %d of %d tons", game.hold_used(g), game.hold_tons(g)), GOLD, 1, false)
	y := y0 + f32(game.LINE) + 2
	draw_text(8, y, "Good", DIM, 1, false)
	draw_text(104, y, "Aboard", DIM, 1, false)
	draw_text(152, y, "Tons", DIM, 1, false)
	docked := g.docked != game.NO_ISLAND
	draw_text(188, y, docked ? "Sells here for" : "Base value", DIM, 1, false)
	fill_rect(6, y + 3, game.PANEL_X - 12, 1, EDGE, 1)
	total, rows := 0, 0
	for good in game.Good {
		n := g.cargo[good]
		if n == 0 {continue}
		worth := n * game.base_value(good)
		wanted := !docked || game.is_sea_good(good) || good in g.trades[g.docked]
		if docked && wanted {worth = game.sale_value(g, g.docked, good, n)}
		total += worth
		y += f32(game.LINE)
		if y > game.LOGICAL_H - 3 * f32(game.LINE) {continue} // keep room for the last lines; still count the worth
		rows += 1
		colour: u32 = game.is_sea_good(good) ? GOLD : WHITE
		draw_text(8, y, game.GOODS[good].name, colour, 1, false)
		draw_text(104, y, fmt.bprintf(buf[:], "%d", n), colour, 1, false)
		draw_text(152, y, fmt.bprintf(buf[:], "%d", n * game.GOODS[good].tons), colour, 1, false)
		draw_text(188, y, wanted ? fmt.bprintf(buf[:], "%d", worth) : "not wanted", wanted ? colour : FAINT, 1, false)
	}
	if rows == 0 {
		y += f32(game.LINE)
		draw_text(8, y, "No goods aboard.", WHITE, 1, false) // rations may be (the QA pass, December 2, 2026)
	}
	y = min(y, game.LOGICAL_H - 3 * f32(game.LINE)) + f32(game.LINE)
	draw_text(8, y, fmt.bprintf(buf[:], "Rations %d (%d t)", g.rations, game.ration_tons(g.rations)), DIM, 1, false)
	// What it would sell for at the nearest island that buys it, as the score counts it (the second QA pass), on a line
	// of its own (the QA pass, December 2, 2026: beside the rations it read as their worth).
	if total > 0 {
		y += f32(game.LINE)
		draw_text(8, y, fmt.bprintf(buf[:], "Worth at the nearest buyers: %d", game.cargo_worth(g)), DIM, 1, false)
	}
	// Treasure maps (Phase 11): pieces held of each wreck's.
	n := 0
	for w in 0 ..< game.WRECKS {n += card(g.wreck_state[w].pieces)}
	if n > 0 {
		at := 0
		at += copy(buf[at:], "Maps:")
		for w in 0 ..< game.WRECKS {
			st := g.wreck_state[w]
			at += len(st.salvaged ? fmt.bprintf(buf[at:], " raised") : fmt.bprintf(buf[at:], " %d/%d", card(st.pieces), game.PIECES))
		}
		draw_text(300, y, string(buf[:at]), GOLD, 1, false)
	}
	// Relics aboard, above the last line.
	ry := y - f32(game.LINE)
	for w in 0 ..< game.WRECKS {
		if !g.wreck_state[w].relic {continue}
		draw_text(300, ry, fmt.bprintf(buf[:], "Relic: %s", game.relic_name(g, w)), GOLD, 1, false)
		ry -= f32(game.LINE)
	}
}

// The dark alley's table: the two cards up, the third once the bet is in, and the rule.
draw_alley :: proc(g: ^game.Game) {
	draw_text(BOX_W / 2, 18, "THE DARK ALLEY", GOLD, 1, true)
	CW :: 66
	xs := [3]f32{10, 87, 164}
	for k in 0 ..< 3 {
		up := g.hand_state == .Shown || (g.hand_state == .Dealt && k < 2)
		draw_card(g.hand[k], xs[k], 30, up)
	}
	buf: [48]u8
	y := f32(140)
	switch g.hand_state {
	case .None:
		draw_text(BOX_W / 2, y, fmt.bprintf(buf[:], "Ante %d to deal.", g.stakes[g.docked]), WHITE, 1, true)
	case .Dealt:
		if game.is_pair(g.hand[0], g.hand[1]) {
			draw_text(BOX_W / 2, y, "A pair: any bet loses.", LATE_LIGHT, 1, true)
		} else {
			draw_text(BOX_W / 2, y, "Bet, or fold and lose the ante.", WHITE, 1, true)
		}
	case .Shown:
		if g.hand_won {
			draw_text(BOX_W / 2, y, fmt.bprintf(buf[:], "Between! You win %d.", g.bet), GOLD, 1, true)
		} else {
			draw_text(BOX_W / 2, y, fmt.bprintf(buf[:], "Not between. You lose %d.", g.bet), LATE_LIGHT, 1, true)
		}
	}
	draw_text(8, 186, "Win if the third card falls", DIM, 1, false)
	draw_text(8, 200, "strictly between. Ties lose.", DIM, 1, false)
	draw_text(8, 214, "Trumps beat suits; suits are", DIM, 1, false)
	draw_text(8, 228, "equal. A win pays even money.", DIM, 1, false)
}

draw_card :: proc(card: int, x, y: f32, up: bool) {
	W, H :: 66, 96
	fill_rect(x + 2, y + 2, W, H, 0x000000, 0.4)
	if !up {
		fill_rect(x, y, W, H, CARD_BACK, 1)
		fill_rect(x + 4, y + 4, W - 8, H - 8, CARD_BACK_INNER, 1)
		for k in 0 ..< 5 {fill_rect(x + 12 + f32(k) * 9, y + 44, 5, 5, CARD_BACK, 1)}
		return
	}
	fill_rect(x, y, W, H, PAPER, 1)
	fill_rect(x + 2, y + 2, W - 4, 1, INK_DIM, 1)
	fill_rect(x + 2, y + H - 3, W - 4, 1, INK_DIM, 1)
	if game.is_trump(card) {
		t := card - game.MINORS
		draw_text(x + 5, y + 15, game.NUMERALS[t], TRUMP_INK, 1, false)
		draw_text_wrapped(x + 5, y + 44, W - 8, game.TRUMPS[t], TRUMP_INK)
		draw_text(x + W / 2, y + H - 8, "TRUMP", TRUMP_INK, 1, true)
		return
	}
	SUIT_INK := [4]u32{0x2e7a2e, 0x2a5aa8, 0x505a6a, 0xa07a10}
	ink := SUIT_INK[game.card_suit(card)]
	draw_text(x + 5, y + 15, game.SHORT_RANKS[card % 14], ink, 1, false)
	draw_text(x + W / 2, y + 46, game.RANKS[card % 14], ink, 1, true)
	draw_text(x + W / 2, y + 60, "of", INK_DIM, 1, true)
	draw_text(x + W / 2, y + 74, game.SUITS[game.card_suit(card)], ink, 1, true)
}

// A delivery shown as a letter over the sea view.
draw_letter :: proc(g: ^game.Game) {
	d: game.Delivery
	if g.sub == .Offer {
		if g.pick >= g.n_offers {return}
		d = g.offers[g.pick]
	} else {
		if g.pick >= g.n_carried {return}
		d = g.carried[g.pick]
	}
	X, Y, W, H :: 16, 62, 208, 104
	fill_rect(X + 3, Y + 3, W, H, 0x000000, 0.4)
	fill_rect(X, Y, W, H, PAPER, 1)
	fill_rect(X, Y, W, 1, INK_DIM, 1)
	fill_rect(X, Y + H - 1, W, 1, INK_DIM, 1)
	buf: [200]u8
	y := draw_text_wrapped(X + 8, Y + 16, W - 16, game.delivery_text(g, d, buf[:]), INK)
	lb: [64]u8
	y += 6
	draw_text(X + 8, y, fmt.bprintf(lb[:], "From %s, %d leagues.", game.island_name(g, d.from), game.leagues_between(g, d.from, d.to)), INK_DIM, 1, false)
	y += f32(game.LINE)
	left := d.due - g.turn
	if left >= 0 {
		draw_text(X + 8, y, fmt.bprintf(lb[:], "Pays %d by turn %d (%d left).", d.reward, d.due, left), INK, 1, false)
	} else {
		draw_text(X + 8, y, fmt.bprintf(lb[:], "Late! Now pays %d.", game.pay_for(g, d)), LATE, 1, false)
	}
}

// The ship's state over the sea view (reworked at the user's request, November 28, 2026: four lines were too crowded).
// The top bar has stores and the ship on two lines, plus a third only when satiety or a hull side needs attention. A
// strip along the bottom has the date, the wind and any rats; it is hidden while a card or sheet covers the sea view.
CLEAN_WARN :: 90 // percent: the dirtier side's cleanliness shows below this
// The top bar's height: a second line only when Fed or the hull needs attention, or a plight is on you.
hud_height :: proc(g: ^game.Game) -> f32 {
	clean := min(game.hull_clean(g, .Port), game.hull_clean(g, .Starboard))
	plighted := false
	for p in game.Plight {if g.plight[p] > 0 {plighted = true}}
	return g.satiety < game.STAT_MAX || clean < CLEAN_WARN || plighted ? 31 : 17
}

draw_hud :: proc(g: ^game.Game) -> f32 {
	buf: [48]u8
	clean := min(game.hull_clean(g, .Port), game.hull_clean(g, .Starboard))
	plighted := false
	for p in game.Plight {if g.plight[p] > 0 {plighted = true}}
	bar := hud_height(g)
	fill_rect(0, 0, game.PANEL_X, bar, DEEP, 0.7)
	// One line across: Food, Health, Hull, Money, Hold, Crew; a second only when Fed or the hull needs attention.
	food: u32 = g.rations == 0 ? RED : (g.rations < 100 ? GOLD : WHITE)
	// Laid out by width, since the food now says about how many turns it lasts (the quality-of-life pass,
	// December 1, 2026).
	x := f32(4)
	item :: proc(x: ^f32, s: string, colour: u32) {
		draw_text(x^, 12, s, colour, 1, false)
		x^ += text_width(s, 1) + 9
	}
	if n, ok := game.food_turns(g); ok {
		item(&x, fmt.bprintf(buf[:], "Food %d (%d turns)", g.rations, n), food)
	} else {
		item(&x, fmt.bprintf(buf[:], "Food %d", g.rations), food)
	}
	item(&x, fmt.bprintf(buf[:], "Health %d", g.health), g.health < 50 ? RED : WHITE)
	item(&x, fmt.bprintf(buf[:], "Hull %d/%d", g.hull, game.hull_max(g)), g.hull * 2 < game.hull_max(g) ? RED : WHITE)
	item(&x, fmt.bprintf(buf[:], "Money %d", g.money), GOLD)
	used := game.hold_used(g)
	item(&x, fmt.bprintf(buf[:], "Hold %d/%d", used, game.hold_tons(g)), used >= game.hold_tons(g) ? GOLD : WHITE)
	item(&x, fmt.bprintf(buf[:], "Crew %d", g.n_crew), WHITE)
	if bar > 17 {
		if g.satiety < game.STAT_MAX {draw_text(4, 26, fmt.bprintf(buf[:], "Fed %d", g.satiety), g.satiety < 50 ? RED : GOLD, 1, false)}
		if clean < CLEAN_WARN {draw_text(84, 26, fmt.bprintf(buf[:], "Hull clean %d%%", clean), clean < 60 ? GOLD : DIM, 1, false)}
		// Blessings in gold, curses in red, with the turns left.
		x = 200
		for p in game.Plight {
			if g.plight[p] == 0 {continue}
			label := fmt.bprintf(buf[:], "%s %d", game.PLIGHT_NAMES[p], g.plight[p])
			draw_text(x, 26, label, p in game.BLESSINGS ? GOLD : RED, 1, false)
			x += f32(len(label) * 6 + 12)
		}
	}

	OVERLAID :: bit_set[game.Sub]{.Trade, .Market, .Sea_Goods}
	if g.sub in OVERLAID {return bar}
	y := f32(game.LOGICAL_H)
	fill_rect(0, y - 15, game.PANEL_X, 15, DEEP, 0.7)
	s := game.season(g.turn)
	draw_text(4, y - 4, fmt.bprintf(buf[:], "%d %s %s", game.day_of_month(g.turn), game.MONTH_NAMES[game.month(g.turn)], game.SEASON_NAMES[s]), s == .Autumn || s == .Winter ? GOLD : DIM, 1, false)
	draw_text(120, y - 4, fmt.bprintf(buf[:], "Wind %s %s", game.compass(g.wind_dir), game.WIND_NAMES[g.wind_force]), g.wind_force == .Strong ? GOLD : WHITE, 1, false)
	if g.rats > 0 {draw_text(240, y - 4, fmt.bprintf(buf[:], "Rats %d", g.rats), g.rats >= 50 ? RED : GOLD, 1, false)}
	age := game.age_years(g)
	draw_text(424, y - 4, fmt.bprintf(buf[:], "Age %d", age), age >= game.AGE_DECLINE ? GOLD : DIM, 1, false)
	if g.docked != game.NO_ISLAND {
		b := game.beach_here(g)
		draw_text(330, y - 4, fmt.bprintf(buf[:], "Beach %s", game.BEACH_NAMES[b]), b == .None ? DIM : WHITE, 1, false)
	} else {
		// The fishing where you are (the QA pass): the crew can tell, though the grounds are on no chart.
		w := game.waters_here(g)
		draw_text(game.lines_out(g) ? 312 : 330, y - 4, fmt.bprintf(buf[:], game.lines_out(g) ? "Lines out, %s" : "Fishing %s", game.WATERS_NAMES[w]), w == .Good ? GOLD : (w == .Fair ? WHITE : DIM), 1, false)
	}
	return bar
}

// One person's skills over the sea view.
draw_sheet :: proc(m: game.Member, role: string, captain: bool) {
	X, Y, W, H :: 12, 50, 216, 182
	fill_rect(X + 3, Y + 3, W, H, 0x000000, 0.4)
	fill_rect(X, Y, W, H, PANEL, 0.96)
	fill_rect(X, Y, W, 1, EDGE, 1)
	fill_rect(X, Y + H - 1, W, 1, EDGE, 1)
	buf: [48]u8
	nb: [game.NAME_LEN]u8
	name := game.member_name(m, nb[:])
	draw_text(X + 8, Y + 16, captain ? fmt.bprintf(buf[:], "Captain %s", name) : name, GOLD, 1, false)
	prof := captain && m.profession != .Custom ? fmt.bprintf(buf[:], "%s, once a %s", role, game.PROFESSION_NAMES[m.profession]) : role
	draw_text(X + 8, Y + 30, prof, DIM, 1, false)
	stats := captain ? fmt.bprintf(buf[:], "Health %d", m.hp) : fmt.bprintf(buf[:], "Health %d   Wage %d", m.hp, m.wage)
	draw_text(X + 8, Y + 44, stats, m.hp < 50 ? RED : WHITE, 1, false)
	draw_skills(m.skills, X + 8, Y + 64)
}

draw_skills :: proc(skills: [game.Skill]int, x, y0: f32) {
	buf: [16]u8
	y := y0
	for s in game.Skill {
		v := skills[s]
		raised := v > game.BASE_SKILL[s]
		draw_text(x, y, game.SKILL_NAMES[s], raised ? WHITE : DIM, 1, false)
		draw_text(x + 64, y, fmt.bprintf(buf[:], "%d%%", v), raised ? GOLD : DIM, 1, false)
		fill_rect(x + 96, y - 6, 100, 4, DEEP, 1)
		fill_rect(x + 96, y - 6, f32(v), 4, raised ? GOLD : FAINT, 1)
		y += 14
	}
}

// What the highlighted sail setting does (the user, December 2, 2026: the speeds needed a purpose).
draw_sail_card :: proc(g: ^game.Game) {
	m := game.menu(g)
	if g.cursor >= m.n || m.items[g.cursor].cmd != .Set_Speed {return}
	speed := m.items[g.cursor].arg
	X, Y, W, H :: 12, 52, 216, 120
	fill_rect(X + 3, Y + 3, W, H, 0x000000, 0.4)
	fill_rect(X, Y, W, H, PANEL, 0.96)
	fill_rect(X, Y, W, 1, EDGE, 1)
	buf: [64]u8
	slack := game.slack_at(speed)
	draw_text(X + 8, Y + 16, m.items[g.cursor].label, GOLD, 1, false)
	draw_text(X + 8, Y + 30, speed == 0 ? "Hove to: no way on" : fmt.bprintf(buf[:], "%d%% of the speed", speed), DIM, 1, false)
	y := f32(Y + 50)
	line :: proc(y: ^f32, text: string, colour: u32) {
		draw_text(X + 8, y^, text, colour, 1, false)
		y^ += 14
	}
	line(&y, fmt.bprintf(buf[:], "Storms: about %d%% of the battering", int(math.round((1 - game.STORM_EASE * slack) * 100))), slack > 0 ? WHITE : DIM)
	line(&y, speed == 0 ? "Fouling: none" : fmt.bprintf(buf[:], "Fouling: %d%% a turn", speed), slack > 0 ? WHITE : DIM)
	line(&y, fmt.bprintf(buf[:], "Lookout: +%.1f tiles, +%d%% to see trouble", game.LOOKOUT_TILES * slack, int(game.LOOKOUT_SPOT * slack + 0.5)), slack > 0 ? WHITE : DIM)
	if speed > 0 && speed <= game.LINES_SPEED {
		line(&y, fmt.bprintf(buf[:], "Lines out: about %.1f rations a turn here", game.fish_expected(g) * f32(100 - speed) / 100), GOLD)
	} else {
		line(&y, speed == 0 ? "Lines: use Fish a turn" : "Lines: at half sail or less", DIM)
	}
}

// Whatever was met at sea: what it is, how it stands, and how your crew stands.
draw_encounter :: proc(g: ^game.Game) {
	X, Y, W, H :: 12, 52, 216, 180
	f := g.foe
	fill_rect(X + 3, Y + 3, W, H, 0x000000, 0.4)
	fill_rect(X, Y, W, H, PANEL, 0.96)
	fill_rect(X, Y, W, 1, f.state == .Distant ? EDGE : RED, 1)
	buf: [96]u8
	draw_text(X + 8, Y + 16, game.FOES[f.kind].name, GOLD, 1, false)
	BLURB := [game.Foe_Kind]string {
		.None    = "",
		.Pirates = "A black flag and a boarding crew. Fight, run, talk, or pay.",
		.Monster = "Something vast rises beside the hull. Its blows fall on the ship.",
		.Whale   = "A great whale blows close by. Its oil fetches a price in port.",
		.Merfolk = "Merfolk surface, curious. They trade pearls and coral, and pay well for goods.",
	}
	y := draw_text_wrapped(X + 8, Y + 32, W - 16, BLURB[f.kind], WHITE)
	// The odds in a quick fight, from practice fights on a copy of the game (the second QA pass).
	// And under it what a fight usually costs, from the same practice fights (the QA pass, December 2, 2026).
	odds_line :: proc(f: game.Encounter) {
		buf: [48]u8
		colour: u32 = f.odds >= 70 ? GOLD : (f.odds >= 35 ? WHITE : RED)
		draw_text(X + 8, Y + H - 82, fmt.bprintf(buf[:], "Your odds in a fight: %s (%d%%)", game.odds_word(f.odds), f.odds), colour, 1, false)
		cost: string
		switch {
		case f.cost_hull > 0 && f.cost_crew > 0: cost = fmt.bprintf(buf[:], "Usually costs: hull %d, crew %d", f.cost_hull, f.cost_crew)
		case f.cost_hull > 0: cost = fmt.bprintf(buf[:], "Usually costs: hull %d", f.cost_hull)
		case f.cost_crew > 0: cost = fmt.bprintf(buf[:], "Usually costs: crew %d", f.cost_crew)
		case: cost = "Usually costs nothing"
		}
		draw_text(X + 8, Y + H - 68, cost, DIM, 1, false)
	}
	if f.state == .Distant {
		draw_text_wrapped(X + 8, y + 6, W - 16, "Your lookout saw it in time: you can steer away.", DIM)
		if f.kind != .Merfolk {odds_line(f)}
		return
	}
	if f.kind == .Merfolk && !f.hostile {
		y += 6
		draw_text(X + 8, y, f.friendly ? "They are friendly: better prices." : "They watch you warily.", f.friendly ? GOLD : DIM, 1, false)
		y += 14
		draw_text(X + 8, y, fmt.bprintf(buf[:], "Pearls %d, coral %d.", game.merfolk_sells(g, .Pearls), game.merfolk_sells(g, .Coral)), WHITE, 1, false)
		y += 14
		draw_text(X + 8, y, fmt.bprintf(buf[:], "For your cargo: %d.", game.merfolk_offer(g)), WHITE, 1, false)
		return
	}
	// The two sides' health.
	bar :: proc(x, y: f32, label: string, v, most: int, colour: u32) {
		buf: [32]u8
		draw_text(x, y, label, DIM, 1, false)
		fill_rect(x + 70, y - 7, 110, 6, DEEP, 1)
		if most > 0 {fill_rect(x + 70, y - 7, 110 * f32(clamp(v, 0, most)) / f32(most), 6, colour, 1)}
		draw_text(x + 184, y, fmt.bprintf(buf[:], "%d", v), WHITE, 1, false)
	}
	odds_line(f)
	y = Y + H - 48
	bar(X + 8, y, f.kind == .Pirates || f.kind == .Merfolk ? "Them" : "It", f.hp, f.hp_max, RED)
	bar(X + 8, y + 16, "Your crew", game.fighting_strength(g), max(f.strength, 1), GOLD)
	// Pirates and merfolk beat you below 60% of your fighters' strength: a tick on the bar where (the QA pass,
	// December 2, 2026: "Them 48, Your crew 200" read as a sure win at 0%).
	if f.kind == .Pirates || f.kind == .Merfolk {
		line := f.strength * game.BEATEN_PERCENT / 100
		fill_rect(X + 8 + 70 + 110 * f32(line) / f32(max(f.strength, 1)), y + 16 - 9, 1, 10, WHITE, 1)
		draw_text(X + 8, y + 32, fmt.bprintf(buf[:], "They beat you below %d", line), DIM, 1, false)
	}
}

// A tactical battle: the foe, then everyone aboard with their health, whose turn it is, and who stands guard.
draw_battle :: proc(g: ^game.Game) {
	X, Y, W :: 16, 40, game.PANEL_X - 32
	f := g.foe
	b := g.battle
	H := f32(86 + 16 * g.n_crew)
	fill_rect(X + 3, Y + 3, W, H, 0x000000, 0.4)
	fill_rect(X, Y, W, H, PANEL, 0.96)
	fill_rect(X, Y, W, 1, RED, 1)
	buf: [48]u8
	nb: [game.NAME_LEN]u8
	bar :: proc(x, y, w: f32, v, most: int, colour: u32) {
		fill_rect(x, y - 7, w, 6, DEEP, 1)
		if most > 0 {fill_rect(x, y - 7, w * f32(clamp(v, 0, most)) / f32(most), 6, colour, 1)}
	}
	draw_text(X + 10, Y + 18, game.FOES[f.kind].name, GOLD, 1, false)
	bar(X + 150, Y + 18, 200, f.hp, f.hp_max, RED)
	draw_text(X + 360, Y + 18, fmt.bprintf(buf[:], "%d/%d", f.hp, f.hp_max), WHITE, 1, false)
	draw_text(X + 10, Y + 36, fmt.bprintf(buf[:], "Hull %d/%d", g.hull, game.hull_max(g)), g.hull * 2 < game.hull_max(g) ? RED : DIM, 1, false)
	fill_rect(X + 6, Y + 44, W - 12, 1, EDGE, 1)
	for k in 0 ..< g.n_crew {
		y := Y + 62 + f32(16 * k)
		m := g.crew[k]
		hp := k == 0 ? g.health : m.hp
		turn := k == b.actor
		if turn {fill_rect(X + 4, y - 12, W - 8, 16, HILITE, 1)}
		draw_text(X + 10, y, turn ? ">" : " ", GOLD, 1, false)
		draw_text(X + 22, y, game.member_name(m, nb[:]), turn ? GOLD : WHITE, 1, false)
		draw_text(X + 90, y, k == 0 ? "Captain" : game.PROFESSION_NAMES[m.profession], DIM, 1, false)
		bar(X + 150, y, 140, hp, game.STAT_MAX, hp < 50 ? RED : GOLD)
		draw_text(X + 298, y, fmt.bprintf(buf[:], "%d", hp), WHITE, 1, false)
		status := b.guard[k] ? "on guard" : (k < b.actor ? "done" : "")
		draw_text(X + 340, y, status, DIM, 1, false)
	}
	y := Y + 62 + f32(16 * g.n_crew) + 6
	draw_text(X + 10, y, "Each takes a turn, then the foe strikes.", DIM, 1, false)
}

// The shipyard's ships side by side, with your own in gold.
draw_ships :: proc(g: ^game.Game) {
	X, Y, W, H :: 8, 50, 224, 132
	fill_rect(X, Y, W, H, PANEL, 0.94)
	fill_rect(X, Y, W, 1, EDGE, 1)
	draw_text(X + 6, Y + 14, "Ship", DIM, 1, false)
	draw_text(X + 56, Y + 14, "Hold", DIM, 1, false)
	draw_text(X + 96, Y + 14, "Hull", DIM, 1, false)
	draw_text(X + 136, Y + 14, "Speed", DIM, 1, false)
	draw_text(X + 180, Y + 14, "Price", DIM, 1, false)
	buf: [16]u8
	y := f32(Y + 30)
	for s in game.Ship_Type {
		info := game.SHIPS[s]
		c: u32 = s == g.ship_type ? GOLD : WHITE
		draw_text(X + 6, y, info.name, c, 1, false)
		draw_text(X + 56, y, fmt.bprintf(buf[:], "%d", info.hold), c, 1, false)
		draw_text(X + 96, y, fmt.bprintf(buf[:], "%d", info.hull), c, 1, false)
		draw_text(X + 136, y, fmt.bprintf(buf[:], "%d%%", int(info.speed * 100 + 0.5)), c, 1, false)
		draw_text(X + 180, y, fmt.bprintf(buf[:], "%d", info.price), c, 1, false)
		y += 14
	}
	y += 6
	lb: [64]u8
	y = draw_text_wrapped(X + 6, y, W - 12, fmt.bprintf(lb[:], "Yours goes in part exchange for %d.", game.trade_in(g)), DIM)
	draw_text_wrapped(X + 6, y, W - 12, "Fittings move to the new ship.", DIM)
}

draw_fittings :: proc(g: ^game.Game) {
	X, Y, W, H :: 8, 40, 224, 190
	fill_rect(X, Y, W, H, PANEL, 0.94)
	fill_rect(X, Y, W, 1, EDGE, 1)
	WHAT := [game.Fitting]string {
		.Extra_Hold = "25 more tons; two at most.",
		.Copper     = "Halves the fouling under way.",
		.Cabin      = "One passenger each; three at most.",
		.Timbers    = "50 more points of hull.",
	}
	y := f32(Y + 14)
	for f in game.Fitting {
		draw_text(X + 6, y, game.FITTINGS[f].name, g.fitted[f] > 0 ? GOLD : WHITE, 1, false)
		draw_text(X + 6, y + 13, WHAT[f], DIM, 1, false)
		y += 30
	}
	draw_text(X + 6, y, "Diving bell", g.bell == .Sound ? GOLD : (g.bell == .Damaged ? RED : WHITE), 1, false)
	draw_text(X + 6, y + 13, g.bell == .Damaged ? "Damaged: mend it to dive." : "For diving on wrecks.", DIM, 1, false)
	y += 30
	draw_text(X + 6, y, "Ship's cat", g.cat ? GOLD : WHITE, 1, false)
	draw_text(X + 6, y + 13, "Fewer rats board; it catches some.", DIM, 1, false)
}

// A passenger asking for passage, or one aboard.
draw_passage :: proc(g: ^game.Game, p: game.Passenger, aboard: bool) {
	X, Y, W, H :: 16, 62, 208, 90
	fill_rect(X + 3, Y + 3, W, H, 0x000000, 0.4)
	fill_rect(X, Y, W, H, PAPER, 1)
	fill_rect(X, Y, W, 1, INK_DIM, 1)
	fill_rect(X, Y + H - 1, W, 1, INK_DIM, 1)
	buf: [96]u8
	nb: [game.NAME_LEN]u8
	name := game.member_name(game.Member{name_seed = p.name_seed}, nb[:])
	line := aboard ? fmt.bprintf(buf[:], "%s is bound for %s.", name, game.island_name(g, p.to)) : fmt.bprintf(buf[:], "%s seeks passage to %s, %d leagues.", name, game.island_name(g, p.to), game.leagues_between(g, p.from, p.to))
	y := draw_text_wrapped(X + 8, Y + 16, W - 16, line, INK)
	y += 6
	lb: [64]u8
	left := p.due - g.turn
	if left >= 0 {
		draw_text(X + 8, y, fmt.bprintf(lb[:], "Fare %d by turn %d (%d left).", p.fare, p.due, left), INK, 1, false)
	} else {
		draw_text(X + 8, y, fmt.bprintf(lb[:], "Late! Now pays %d.", game.fare_for(g, p)), LATE, 1, false)
	}
	draw_text(X + 8, y + f32(game.LINE), "Eats a ration a turn.", INK_DIM, 1, false)
}

// The crew at a glance.
draw_roster :: proc(g: ^game.Game) {
	// Everyone's skills at a glance (the user's request, November 28, 2026), and the best aboard, which is what counts.
	// Drawn across the whole sea view.
	X, Y, W :: 8, 40, game.PANEL_X - 16
	SX :: 214 // the first skill column
	SW :: 30 // and their spacing
	ABBR := [game.Skill]string{.Navigate = "Nav", .Pilot = "Pil", .Repair = "Rep", .Spot = "Spo", .Track = "Tra", .Bargain = "Bar", .Gaming = "Gam", .Melee = "Mel"}
	H := f32(36 + 14 * (g.n_crew + 1) + 4)
	fill_rect(X, Y, W, H, PANEL, 0.94)
	fill_rect(X, Y, W, 1, EDGE, 1)
	draw_text(X + 6, Y + 14, "Name", DIM, 1, false)
	draw_text(X + 62, Y + 14, "Trade", DIM, 1, false)
	draw_text(X + 132, Y + 14, "Hlth", DIM, 1, false)
	draw_text(X + 168, Y + 14, "Wage", DIM, 1, false)
	for s in game.Skill {draw_text(X + SX + f32(SW * int(s)), Y + 14, ABBR[s], DIM, 1, false)}
	buf: [16]u8
	nb: [game.NAME_LEN]u8
	best: [game.Skill]int
	for s in game.Skill {best[s] = game.best(g, s)}
	for k in 0 ..< g.n_crew {
		m := g.crew[k]
		y := Y + 30 + f32(14 * k)
		hp := k == 0 ? g.health : m.hp
		draw_text(X + 6, y, game.member_name(m, nb[:]), WHITE, 1, false) // gold is for the best
		draw_text(X + 62, y, k == 0 ? "Captain" : game.PROFESSION_NAMES[m.profession], DIM, 1, false)
		draw_text(X + 132, y, fmt.bprintf(buf[:], "%d", hp), hp < 50 ? RED : WHITE, 1, false)
		draw_text(X + 168, y, k == 0 ? "-" : fmt.bprintf(buf[:], "%d", m.wage), WHITE, 1, false)
		for s in game.Skill {
			v := m.skills[s]
			draw_text(X + SX + f32(SW * int(s)), y, fmt.bprintf(buf[:], "%d", v), v == best[s] ? GOLD : DIM, 1, false)
		}
	}
	y := Y + 30 + f32(14 * g.n_crew) + 4
	fill_rect(X + 4, y - 11, W - 8, 1, EDGE, 1)
	draw_text(X + 6, y, "Best aboard", WHITE, 1, false)
	for s in game.Skill {draw_text(X + SX + f32(SW * int(s)), y, fmt.bprintf(buf[:], "%d", best[s]), GOLD, 1, false)}
}

// The second and third header lines for the chart, the price book and the log, at sea or in port. False for other subs.
book_header :: proc(g: ^game.Game, tx: f32) -> bool {
	buf: [48]u8
	#partial switch g.sub {
	case .Logbook:
		draw_text(tx, 28, "The captain's log", GOLD, 1, false)
		draw_text(tx, 42, fmt.bprintf(buf[:], "%d entr%s", g.n_logbook, g.n_logbook == 1 ? "y" : "ies"), DIM, 1, false)
	case .Book:
		draw_text(tx, 28, "The price book", GOLD, 1, false)
		draw_text(tx, 42, "Turns since seen", DIM, 1, false)
	case .Chart:
		n := 0
		for i in 0 ..< g.n_islands {if g.islands[i].charted {n += 1}}
		draw_text(tx, 28, "The chart", GOLD, 1, false)
		draw_text(tx, 42, fmt.bprintf(buf[:], "%d of %d islands", n, g.n_islands), DIM, 1, false)
	case:
		return false
	}
	return true
}

// How tall draw_text_wrapped would make the text, wrapping the same way as the page (0 before the font loads).
wrapped_height :: proc(w: f32, text: string) -> f32 {
	lines := 0
	line_start, last_space := 0, -1
	i := 0
	for i <= len(text) {
		if i == len(text) || text[i] == ' ' {
			if last_space >= 0 && text_width(text[line_start:i], 1) > w {
				lines += 1
				line_start = last_space + 1
			}
			last_space = i
		}
		i += 1
	}
	if line_start < len(text) {lines += 1}
	return f32(lines * game.LINE)
}

// The card beside the start menus, sized to what it says (the finishing pass, December 3, 2026: no empty space).
start_card :: proc(h: f32) {
	X, Y, W :: 12, 20, 216
	fill_rect(X + 3, Y + 3, W, h, 0x000000, 0.4)
	fill_rect(X, Y, W, h, PANEL, 0.96)
	fill_rect(X, Y, W, 1, EDGE, 1)
}

// What each skill does: the best aboard counts (the finishing pass, December 3, 2026: the old line still said fights
// were to come).
SKILL_USES := [game.Skill]string {
	.Navigate = "speed",
	.Pilot    = "fouling, fleeing, storms",
	.Repair   = "careening, patching",
	.Spot     = "land, trouble, aimed shots",
	.Track    = "fishing, whales",
	.Bargain  = "prices, parley, maps",
	.Gaming   = "the alley",
	.Melee    = "fights",
}

// Choosing a captain: the profession under the cursor, or the custom captain's points.
draw_start :: proc(g: ^game.Game) {
	X, Y, W :: 12, 20, 216
	SKILLS_H :: 8 * 14
	buf: [48]u8
	if g.sub == .Custom {
		skills := game.BASE_SKILL
		for s in game.Skill {skills[s] += g.spent[s]}
		start_card(54 + SKILLS_H + 14)
		draw_text(X + 8, Y + 16, "A captain of your own", GOLD, 1, false)
		draw_text(X + 8, Y + 30, fmt.bprintf(buf[:], "%d points left, %d a pick", game.points_left(g), game.SKILL_STEP), DIM, 1, false)
		draw_skills(skills, X + 8, Y + 54)
		draw_text(X + 8, Y + 54 + SKILLS_H + 4, "You sail alone; hire crew in port.", DIM, 1, false)
		return
	}
	m := game.menu(g)
	if g.cursor >= m.n {return}
	item := m.items[g.cursor]
	// A title and a wrapped paragraph under it.
	note :: proc(title, text: string) {
		X, Y, W :: 12, 20, 216
		start_card(34 + wrapped_height(W - 16, text) - 4)
		draw_text(X + 8, Y + 16, title, GOLD, 1, false)
		draw_text_wrapped(X + 8, Y + 34, W - 16, text, WHITE)
	}
	if item.cmd == .Begin && item.arg >= 0 && item.arg < int(game.Profession.Custom) {
		p := game.Profession(item.arg)
		BLURB := [4]string{"Finds food and spots land.", "Fast and clean under sail.", "Sharp at trade and cards.", "Ready for a fight."}
		start_card(54 + SKILLS_H + 14)
		draw_text(X + 8, Y + 16, game.PROFESSION_NAMES[p], GOLD, 1, false)
		draw_text(X + 8, Y + 30, BLURB[item.arg], DIM, 1, false)
		draw_skills(game.profession_skills(p), X + 8, Y + 54)
		draw_text(X + 8, Y + 54 + SKILLS_H + 4, "You sail alone; hire crew in port.", DIM, 1, false)
	} else if item.cmd == .Begin {
		note("Quick start", "A captain of a profession chosen for you, sailing alone. Hire crew in any port with a tavern; pay them when you dock.")
	} else if item.cmd == .Length {
		// The length step (the user, December 2, 2026): the highlighted length and its own best.
		l := game.Voyage_Length(item.arg)
		TEXT :: "You retire when the turns run out, scored on what you are worth. Each length keeps its own best."
		h := 52 + wrapped_height(W - 16, TEXT) - 4
		if g.has_bests[l] {h += 18}
		start_card(h)
		draw_text(X + 8, Y + 16, fmt.bprintf(buf[:], "A %s voyage", game.LENGTH_NAMES[l]), GOLD, 1, false)
		draw_text(X + 8, Y + 30, fmt.bprintf(buf[:], "%s turns", game.LENGTH_TURN_WORDS[l]), DIM, 1, false)
		y := draw_text_wrapped(X + 8, Y + 52, W - 16, TEXT, WHITE)
		if g.has_bests[l] {draw_text(X + 8, y + 4, fmt.bprintf(buf[:], "Best %s voyage: %d", game.LENGTH_NAMES[l], g.bests[l]), DIM, 1, false)}
	} else if item.cmd == .To_Title {
		note("How long a voyage", "Choose a length, then a captain. Back to the title from here.")
	} else if item.cmd == .Open {
		note("Custom", "Spend 120 points across the eight skills yourself.")
	} else {
		start_card(34 + SKILLS_H - 4)
		draw_text(X + 8, Y + 16, "The best skill aboard counts", GOLD, 1, false)
		y := Y + f32(34)
		for s in game.Skill {
			draw_text(X + 8, y, game.SKILL_NAMES[s], WHITE, 1, false)
			draw_text(X + 72, y, SKILL_USES[s], DIM, 1, false)
			y += 14
		}
	}
}

// The captain's log, a page at a time.
draw_logbook :: proc(g: ^game.Game) {
	fill_rect(0, 0, game.PANEL_X, game.LOGICAL_H, DEEP, 1)
	buf: [64]u8
	pages := game.logbook_pages(g)
	page := g.log_page % pages
	draw_text(8, 16, pages > 1 ? fmt.bprintf(buf[:], "Captain's log, page %d of %d", page + 1, pages) : "Captain's log", GOLD, 1, false)
	fill_rect(6, 20, game.PANEL_X - 12, 1, EDGE, 1)
	if g.n_logbook == 0 {
		draw_text(8, 36, "Nothing written yet.", DIM, 1, false)
		return
	}
	y := f32(34)
	for k in page * game.LOGBOOK_PAGE ..< min((page + 1) * game.LOGBOOK_PAGE, g.n_logbook) {
		draw_text(8, y, game.logbook_text(g, g.logbook[k], buf[:]), WHITE, 1, false)
		y += f32(game.LINE) + 1
	}
}

tile_hash :: proc(x, y: int) -> int {
	h := u32(x) * 73856093 ~ u32(y) * 19349663
	h ~= h >> 13
	h *= 0x5bd1e995
	return int(h >> 8 & 0xffff)
}

// The panel's three status lines for the crew and tavern submenus. False for anything else.
crew_panel :: proc(g: ^game.Game, tx: f32) -> bool {
	buf: [48]u8
	#partial switch g.sub {
	case .Crew, .Member:
		draw_text(tx, 14, "The crew", GOLD, 1, false)
		draw_text(tx, 28, fmt.bprintf(buf[:], "%d of %d aboard", g.n_crew, game.CREW_MAX), WHITE, 1, false)
		draw_text(tx, 42, fmt.bprintf(buf[:], "Wages %d per %d turns", game.wages(g), game.WAGE_PERIOD), DIM, 1, false)
		return true
	case .Orders:
		draw_text(tx, 14, "Orders", GOLD, 1, false)
		draw_text(tx, 28, fmt.bprintf(buf[:], "Rations %d", g.rations), WHITE, 1, false)
		draw_text(tx, 42, g.rats > 0 ? fmt.bprintf(buf[:], "Rats aboard: %d", g.rats) : "No rats aboard", g.rats > 0 ? RED : DIM, 1, false)
		return true
	case .Tavern, .Candidate:
		draw_text(tx, 14, "Tavern", GOLD, 1, false)
		draw_text(tx, 28, fmt.bprintf(buf[:], "Crew %d of %d", g.n_crew, game.CREW_MAX), WHITE, 1, false)
		if g.notoriety > 0 {
			draw_text(tx, 42, fmt.bprintf(buf[:], "Your name: wages +%d%%", g.notoriety), RED, 1, false)
		} else {
			draw_text(tx, 42, fmt.bprintf(buf[:], "Wages per %d turns", game.WAGE_PERIOD), DIM, 1, false)
		}
		return true
	}
	return false
}

draw_panel :: proc(g: ^game.Game) {
	x0 := f32(game.PANEL_X)
	fill_rect(x0, 0, game.LOGICAL_W - x0, game.LOGICAL_H, PANEL, 1)
	fill_rect(x0, 0, 1, game.LOGICAL_H, EDGE, 1)
	tx := x0 + 6
	buf: [48]u8

	switch g.screen {
	case .Start:
		draw_text(tx, 14, "A new voyage", GOLD, 1, false)
		draw_text(tx, 28, g.sub == .Custom ? "Spend your points" : (g.sub == .Captain ? "Choose a captain" : "How long a voyage"), WHITE, 1, false)
		if g.sub == .None {
			draw_text(tx, 42, "Esc to go back", DIM, 1, false)
		} else {
			draw_text(tx, 42, fmt.bprintf(buf[:], "%s voyage, %s turns", game.LENGTH_TITLES[g.length], game.LENGTH_TURN_WORDS[g.length]), DIM, 1, false)
		}
	case .Title:
		draw_text(x0 + 160, 18, "SEAFARERS", GOLD, 1, true)
		draw_text(x0 + 160, 32, "of SPLORR!!", WHITE, 1, true)
		draw_text(x0 + 160, 46, "sail, trade, retire", DIM, 1, true)
	case .Over:
		if g.outcome == .Retired {
			draw_text(tx, 14, "RETIRED", GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "Net worth %d", game.score(g)), WHITE, 1, false)
			if g.new_best {
				draw_text(tx, 42, "A new best!", GOLD, 1, false)
			} else {
				draw_text(tx, 42, fmt.bprintf(buf[:], "Best %d", g.best), DIM, 1, false)
			}
		} else {
			// A headline and how it happened (the finishing pass, December 3, 2026).
			draw_text(tx, 14, game.LOSS_HEADLINES[g.outcome], RED, 1, false)
			draw_text(tx, 28, game.loss_reason(g), WHITE, 1, false)
			if g.has_best {
				draw_text(tx, 42, fmt.bprintf(buf[:], "On turn %d; best %d", g.turn, g.best), DIM, 1, false)
			} else {
				draw_text(tx, 42, fmt.bprintf(buf[:], "On turn %d", g.turn), DIM, 1, false)
			}
		}
	case .Docked:
		if crew_panel(g, tx) {break}
		#partial switch g.sub {
		case .Ship, .Ships, .Fittings, .Cargo:
			draw_text(tx, 14, game.at_shipyard(g) ? "Shipyard" : "Your ship", GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "%s, hull %d/%d", game.SHIPS[g.ship_type].name, g.hull, game.hull_max(g)), WHITE, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "Money %d", g.money), DIM, 1, false)
		case .Deliveries, .Offer, .Carried, .Carried_Detail, .Fare, .Passengers, .Passenger:
			draw_text(tx, 14, "Delivery service", GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "Carrying %d of %d", g.n_carried, game.CARRY_MAX), WHITE, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "Delivered %d so far", g.deliveries_made), DIM, 1, false)
		case .Alley:
			draw_text(tx, 14, "Dark alley", GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "Stakes %d; money %d", g.stakes[g.docked], g.money), WHITE, 1, false)
			o := g.map_offer
			if o.wreck < 0 {
				draw_text(tx, 42, "No maps for sale today", DIM, 1, false)
			} else if o.spotted {
				draw_text(tx, 42, fmt.bprintf(buf[:], "A wreck %d map piece: forged!", o.wreck + 1), RED, 1, false)
			} else {
				draw_text(tx, 42, fmt.bprintf(buf[:], "A wreck %d map piece, %d", o.wreck + 1, o.price), GOLD, 1, false)
			}
		case .Business:
			i := g.docked
			good := g.business_good[i]
			draw_text(tx, 14, g.owned[i] ? "Your business" : "A business for sale", GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "%s: %d %s a month", game.BUSINESS_NAMES[good], game.business_output(good), game.GOODS[good].name), WHITE, 1, false)
			if g.owned[i] {
				draw_text(tx, 42, fmt.bprintf(buf[:], "Net %d; %d a month, upkeep %d", g.business_paid[i], game.business_month(g, i), game.business_upkeep(g, i)), g.business_bad[i] ? RED : DIM, 1, false)
			} else {
				draw_text(tx, 42, fmt.bprintf(buf[:], "Price %d; %d a month now", game.business_price(g, i), game.business_month(g, i)), DIM, 1, false)
			}
		case .Temple:
			d, _ := game.temple_here(g)
			draw_text(tx, 14, fmt.bprintf(buf[:], "Temple of %s", game.DEMIGOD_NAMES[d]), GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "Favour %d; blessing %d", g.favour[d], game.BLESSING_COST), WHITE, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "Grants %s", game.PLIGHT_NAMES[game.BLESSING[d]]), DIM, 1, false)
		case .Vendor:
			draw_text(tx, 14, "Street vendor", GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "Money %d", g.money), WHITE, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "%d lots left today", g.vendor_stock), DIM, 1, false)
		}
		if g.sub == .Deliveries || g.sub == .Offer || g.sub == .Carried || g.sub == .Carried_Detail || g.sub == .Vendor || g.sub == .Alley || g.sub == .Business || g.sub == .Temple {break}
		if g.sub == .Fare || g.sub == .Passengers || g.sub == .Passenger || g.sub == .Ship || g.sub == .Ships || g.sub == .Fittings || g.sub == .Cargo {break}
		if g.sub == .Market || g.sub == .Trade || g.sub == .Sea_Goods {
			draw_text(tx, 14, fmt.bprintf(buf[:], "Money %d", g.money), GOLD, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "Hold %d of %d tons", game.hold_used(g), game.hold_tons(g)), WHITE, 1, false)
			if g.sub == .Market {
				draw_text(tx, 42, "Price: buy / sell", DIM, 1, false)
			} else if g.sub == .Sea_Goods {
				draw_text(tx, 42, "Sea goods: price (aboard)", DIM, 1, false)
			} else if g.trade_good == game.RATIONS {
				draw_text(tx, 42, fmt.bprintf(buf[:], "Rations: %d", g.rations), WHITE, 1, false)
			} else {
				good := game.Good(g.trade_good)
				draw_text(tx, 42, fmt.bprintf(buf[:], "%s: %d aboard", game.GOODS[good].name, g.cargo[good]), WHITE, 1, false)
			}
			break
		}
		draw_text(tx, 14, fmt.bprintf(buf[:], "Turn %d of %d", g.turn, game.turn_limit(g)), WHITE, 1, false)
		if book_header(g, tx) {break} // the chart, price book and log say what they are in port too (December 3, 2026)
		if g.docked != game.NO_ISLAND {
			i := g.docked
			draw_text(tx, 28, fmt.bprintf(buf[:], "Docked at %s", game.island_name(g, i)), GOLD, 1, false)
			step := game.regard_step(g, i)
			draw_text(tx, 42, fmt.bprintf(buf[:], "They find you %s (%+d)", game.regard_word(g, i), g.regard[i]), step > 0 ? GOLD : (step < 0 ? RED : DIM), 1, false)
		}
	case .Sea:
		if crew_panel(g, tx) {break}
		if g.sub == .Encounter && g.foe.kind != .None && g.battle.on && g.battle.actor < g.n_crew {
			nb: [game.NAME_LEN]u8
			draw_text(tx, 14, "In command", RED, 1, false)
			draw_text(tx, 28, fmt.bprintf(buf[:], "%s's turn", game.member_name(g.crew[g.battle.actor], nb[:])), GOLD, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "%d of %d to act", g.battle.actor + 1, g.n_crew), DIM, 1, false)
			break
		}
		if g.sub == .Encounter && g.foe.kind != .None {
			draw_text(tx, 14, g.foe.state == .Distant ? "Sighted" : "At close quarters", g.foe.state == .Distant ? GOLD : RED, 1, false)
			draw_text(tx, 28, game.FOES[g.foe.kind].name, WHITE, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "Hull %d/%d", g.hull, game.hull_max(g)), g.hull * 2 < game.hull_max(g) ? RED : DIM, 1, false)
			break
		}
		draw_text(tx, 14, fmt.bprintf(buf[:], "Turn %d of %d", g.turn, game.turn_limit(g)), WHITE, 1, false)
		if g.sub == .Cargo {
			draw_text(tx, 28, "The cargo", GOLD, 1, false)
			draw_text(tx, 42, fmt.bprintf(buf[:], "Money %d", g.money), DIM, 1, false)
		} else if book_header(g, tx) {
		} else {
			if g.wreck_course >= 0 {
				d := int(math.round(game.wreck_distance(g, g.wreck_course)))
				draw_text(tx, 28, fmt.bprintf(buf[:], "For wreck %d, %d leagues %s", g.wreck_course + 1, d, game.compass(game.wreck_bearing(g, g.wreck_course))), GOLD, 1, false)
			} else if g.course != game.NO_ISLAND {
				d := int(math.round(game.island_distance(g, g.course, g.ship.x, g.ship.y)))
				draw_text(tx, 28, fmt.bprintf(buf[:], "For %s, %d leagues %s", game.island_name(g, g.course), d, game.compass(game.bearing_to(g, g.course))), GOLD, 1, false)
			} else {
				draw_text(tx, 28, fmt.bprintf(buf[:], "Heading %03d %s", g.ship.heading, game.compass(g.ship.heading)), WHITE, 1, false)
			}
			eff := int(game.effective_speed(g) + 0.5)
			speed := g.ship.speed == 0 ? "All stop" : (eff != g.ship.speed ? fmt.bprintf(buf[:], "Speed %d%% (%d)", g.ship.speed, eff) : fmt.bprintf(buf[:], "Speed %d%%", g.ship.speed))
			draw_text(tx, 42, speed, WHITE, 1, false)
		}
	}
	fill_rect(x0 + 4, game.MENU_Y - game.LINE - 2, game.LOGICAL_W - x0 - 8, 1, EDGE, 1)

	m := game.menu(g)
	for i in 0 ..< m.n {
		y := f32(game.MENU_Y + i * game.LINE)
		on := i == g.cursor
		if on {fill_rect(x0 + 3, y - 11, game.LOGICAL_W - x0 - 6, game.LINE, HILITE, 1)}
		// No numbers: the number keys are gone (the QA pass, December 2, 2026: they moved as items came and went).
		// The tutorial marks the step's choice with a gold arrow (December 3, 2026).
		wanted := game.tutorial_wants(g, m.items[i])
		if wanted {
			for k in 0 ..< 4 {fill_rect(x0 + 4 + f32(k), y - 8 + f32(k), 1, f32(7 - 2 * k), GOLD, 1)}
		}
		draw_text(tx + 4, y, m.items[i].label, m.items[i].dim ? FAINT : (on || wanted ? GOLD : WHITE), 1, false)
		if m.items[i].marks != {} {draw_marks(m.items[i].marks, tx + 4 + text_width(m.items[i].label, 1) + 6, y - 7)}
	}

	fill_rect(x0 + 4, game.LOG_Y - game.LINE + 1, game.LOGICAL_W - x0 - 8, 1, EDGE, 1)
	for i in 0 ..< game.LOG_LINES {
		draw_text(tx, f32(game.LOG_Y + i * game.LINE), game.log_line(g, i), i == game.LOG_LINES - 1 ? WHITE : DIM, 1, false)
	}
}
