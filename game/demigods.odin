package game

// Demigods, temples, favour and plights; and the captain's age (Phase 10; the user chose "offerings buy blessings" and
// "add ageing", November 28, 2026).
//
// Two demigods each keep temples on a few islands. Offerings there, of money or of the goods the demigod likes, build
// favour with them. Favour buys a blessing for a long stretch, or lifts that demigod's curse. A demigod who has
// favoured you and is then let fall to nothing sends a curse, and so may a crew member's desertion. Bad street food
// poisons. The plights:
//   Ula of the harvest:  blesses with hunger immunity; curses with double hunger; lifts food poisoning too.
//   Tamaro of years:     blesses with ageing immunity; curses with double ageing.
//
// The captain ages a year every YEAR_TURNS turns (twice as fast cursed, not at all blessed). From AGE_DECLINE, each
// birthday costs two points of every skill and lowers the most health the captain can recover to.

Demigod :: enum u8 {
	Ula,
	Tamaro,
}

DEMIGOD_NAMES := [Demigod]string {
	.Ula    = "Ula of the harvest",
	.Tamaro = "Tamaro of years",
}

DEMIGOD_SHORT := [Demigod]string {
	.Ula    = "Ula",
	.Tamaro = "Tamaro",
}

// Goods each delights in: they count double as offerings.
LIKED := [Demigod]bit_set[Good] {
	.Ula    = {.Flour, .Salt_Fish, .Rum},
	.Tamaro = {.Pepper, .Dyes, .Pearls, .Coral},
}

Plight :: enum u8 {
	Hunger_Immunity,
	Ageing_Immunity,
	Double_Hunger,
	Double_Ageing,
	Food_Poisoning,
}

PLIGHT_NAMES := [Plight]string {
	.Hunger_Immunity = "no hunger",
	.Ageing_Immunity = "ageless",
	.Double_Hunger   = "double hunger",
	.Double_Ageing   = "double ageing",
	.Food_Poisoning  = "food poisoning",
}

BLESSINGS :: bit_set[Plight]{.Hunger_Immunity, .Ageing_Immunity}

BLESSING := [Demigod]Plight {
	.Ula    = .Hunger_Immunity,
	.Tamaro = .Ageing_Immunity,
}
CURSE := [Demigod]Plight {
	.Ula    = .Double_Hunger,
	.Tamaro = .Double_Ageing,
}
// What each can lift.
LIFTS := [Demigod]bit_set[Plight] {
	.Ula    = {.Double_Hunger, .Food_Poisoning},
	.Tamaro = {.Double_Ageing},
}

TEMPLES_EACH :: 3
FAVOUR_MAX :: 500
FAVOURED :: 100 // favour that marks you as one of theirs: let it fall to nothing and they curse you
FAVOUR_FADE :: 20 // turns a point of favour lasts
OFFERING_RATE :: 5 // money for a point of favour (liked goods at base value count double)
BLESSING_COST :: 100
LIFT_COST :: 50
BLESSING_TURNS :: 300
CURSE_TURNS :: 200
DESERTION_CURSE :: 15 // percent chance a desertion brings a curse
POISON_CHANCE :: 10 // percent a street-food purchase poisons
PLIGHT_MAX :: 2000

YEAR_TURNS :: 12 * MONTH_TURNS
AGE_START_MIN :: 35
AGE_START_SPREAD :: 16 // 35 to 50 at the start
AGE_DECLINE :: 50
AGE_SKILL_LOSS :: 2
AGE_HEALTH_LOSS :: 5 // the most health the captain recovers to drops this much a year past AGE_DECLINE - 1

generate_temples :: proc(g: ^Game) {
	r := rng_make(g.seed ~ 0x7E_3B_1E_50)
	g.temple = {}
	g.has_temple = {}
	for d in Demigod {
		placed := 0
		for tries := 0; placed < TEMPLES_EACH && tries < 200 && g.n_islands > 0; tries += 1 {
			i := rng_below(&r, g.n_islands)
			if g.has_temple[i] {continue}
			g.has_temple[i] = true
			g.temple[i] = d
			placed += 1
		}
	}
}

// The captain's age at the start of a voyage, from the world seed.
start_age :: proc(g: ^Game) {
	r := rng_make(g.seed ~ 0xA6_E0_0D_A1)
	g.age_days = (AGE_START_MIN + rng_below(&r, AGE_START_SPREAD)) * YEAR_TURNS
}

age_years :: proc(g: ^Game) -> int {return g.age_days / YEAR_TURNS}

// The most health the captain recovers to: lower each year from AGE_DECLINE.
health_max :: proc(g: ^Game) -> int {
	past := age_years(g) - (AGE_DECLINE - 1)
	return past > 0 ? max(STAT_MAX - AGE_HEALTH_LOSS * past, 20) : STAT_MAX
}

has :: proc(g: ^Game, p: Plight) -> bool {return g.plight[p] > 0}

afflict :: proc(g: ^Game, p: Plight, turns: int) {g.plight[p] = min(g.plight[p] + turns, PLIGHT_MAX)}

// How many rations each mouth eats this turn: none blessed, two cursed.
hunger :: proc(g: ^Game) -> int {
	if has(g, .Hunger_Immunity) {return 0}
	return has(g, .Double_Hunger) ? 2 : 1
}

// A turn of the gods and the years. Called from tick, after the turn's eating.
plight_turn :: proc(g: ^Game) {
	// Age: a day a turn, two cursed, none blessed.
	rate := has(g, .Ageing_Immunity) ? 0 : (has(g, .Double_Ageing) ? 2 : 1)
	for _ in 0 ..< rate {
		g.age_days += 1
		if g.age_days % YEAR_TURNS == 0 {birthday(g)}
	}
	if has(g, .Food_Poisoning) {g.health = max(g.health - 1, 1)} // it weakens but does not kill
	g.health = min(g.health, health_max(g))
	for p in Plight {
		if g.plight[p] > 0 {
			g.plight[p] -= 1
			if g.plight[p] == 0 {logf(g, p in BLESSINGS ? "The blessing (%s) ends." : "The %s passes.", PLIGHT_NAMES[p])}
		}
	}
	// Favour fades; a demigod who favoured you and is let fall to nothing sends a curse.
	if g.turn % FAVOUR_FADE == 0 {
		for d in Demigod {
			if g.favour[d] > 0 {g.favour[d] -= 1}
			if g.favour[d] == 0 && d in g.favoured {
				g.favoured -= {d}
				afflict(g, CURSE[d], CURSE_TURNS)
				logf(g, "%s feels neglected: %s!", DEMIGOD_SHORT[d], PLIGHT_NAMES[CURSE[d]])
			}
		}
	}
}

birthday :: proc(g: ^Game) {
	age := age_years(g)
	if age < AGE_DECLINE {return}
	for s in Skill {g.crew[0].skills[s] = max(g.crew[0].skills[s] - AGE_SKILL_LOSS, 0)}
	logf(g, "You turn %d. The years tell.", age)
}

// A desertion may anger a demigod.
desertion_curse :: proc(g: ^Game) {
	if rng_below(&g.rng, 100) >= DESERTION_CURSE {return}
	d := Demigod(rng_below(&g.rng, len(Demigod)))
	afflict(g, CURSE[d], CURSE_TURNS)
	logf(g, "%s frowns: %s.", DEMIGOD_SHORT[d], PLIGHT_NAMES[CURSE[d]])
}

// The temple at the docked island, if any.
temple_here :: proc(g: ^Game) -> (d: Demigod, ok: bool) {
	i := g.docked
	if i == NO_ISLAND || !g.has_temple[i] {return}
	return g.temple[i], true
}

favour :: proc(g: ^Game, d: Demigod, points: int) {
	g.favour[d] = min(g.favour[d] + points, FAVOUR_MAX)
	if g.favour[d] >= FAVOURED {g.favoured += {d}}
}

// An offering of money at the docked island's temple. Returns the favour gained.
offer_money :: proc(g: ^Game, amount: int) -> int {
	d, ok := temple_here(g)
	if !ok || amount <= 0 || amount > g.money {return 0}
	g.money -= amount
	pts := amount / OFFERING_RATE
	favour(g, d, pts)
	regard(g, g.docked, REGARD_OFFERING)
	return pts
}

// An offering of up to n of a liked good. Returns the favour gained.
offer_goods :: proc(g: ^Game, good: Good, n: int) -> int {
	d, ok := temple_here(g)
	if !ok || good not_in LIKED[d] {return 0}
	k := min(n, g.cargo[good])
	if k <= 0 {return 0}
	g.cargo[good] -= k
	pts := 2 * k * base_value(good) / OFFERING_RATE
	favour(g, d, pts)
	regard(g, g.docked, REGARD_OFFERING)
	return pts
}

can_bless :: proc(g: ^Game) -> bool {
	d, ok := temple_here(g)
	return ok && g.favour[d] >= BLESSING_COST
}

bless :: proc(g: ^Game) -> bool {
	if !can_bless(g) {return false}
	d, _ := temple_here(g)
	g.favour[d] -= BLESSING_COST
	afflict(g, BLESSING[d], BLESSING_TURNS)
	return true
}

// A curse the docked temple's demigod could lift now, if any.
liftable :: proc(g: ^Game) -> (p: Plight, ok: bool) {
	d, here := temple_here(g)
	if !here || g.favour[d] < LIFT_COST {return}
	for q in LIFTS[d] {if has(g, q) {return q, true}}
	return
}

lift :: proc(g: ^Game) -> bool {
	p, ok := liftable(g)
	if !ok {return false}
	d, _ := temple_here(g)
	g.favour[d] -= LIFT_COST
	g.plight[p] = 0
	return true
}
