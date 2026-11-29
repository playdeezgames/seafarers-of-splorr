package game

// Businesses (Phase 10; the user chose "buy, then collect", November 28, 2026; changed after the QA pass, November 29,
// 2026, to "output feeds the market"). About half the islands have a business for sale, making one of the goods that
// island trades. It costs BUSINESS_PRICE_MONTHS times a month's output at base value. Each month its output is sold
// into its own island's market, a unit at a time as the month goes, and the takings come straight to you: a flooded
// market pays less, and makes that good cheaper to buy there. Owning one raises the island's regard; it counts toward
// your score at its resale value, half its price, and you may sell it back for that. Which islands, and what they
// make, come from the world seed.
//
// Upkeep (the second QA pass, November 29, 2026: on long voyages a business returned up to ten times its price). At
// the start of each month a business costs BUSINESS_UPKEEP plus BUSINESS_UPKEEP_RISE for every year you have owned it,
// as the building and tools wear; around the eighth year the upkeep overtakes the takings, so when to sell is a
// decision. One month in BUSINESS_BAD_ODDS is a bad one (fire, blight, a poor catch): nothing is made, and the upkeep
// is still due. Upkeep you cannot pay loses you the business: the island takes it back, with nothing in return.

BUSINESS_CHANCE :: 50
BUSINESS_MONTH_VALUE :: 100 // a month's output at base value, roughly
BUSINESS_PRICE_MONTHS :: 16 // 15 at first, 25 after the first QA pass, 16 with upkeep (the second): about 2x at best
BUSINESS_UPKEEP :: 10 // a month, the first year
BUSINESS_UPKEEP_RISE :: 10 // more a month for each year owned
BUSINESS_BAD_ODDS :: 8 // one month in eight brings nothing

BUSINESS_NAMES := [Good]string {
	.Flour      = "a mill",
	.Salt_Fish  = "a fish-salting shed",
	.Timber     = "a sawmill",
	.Rope       = "a ropewalk",
	.Sailcloth  = "a sail loft",
	.Woolens    = "a weaving shed",
	.Nails      = "a nail forge",
	.Iron_Tools = "a smithy",
	.Rum        = "a distillery",
	.Dyes       = "a dye works",
	.Cutlasses  = "a swordsmith's",
	.Pepper     = "a pepper farm",
	.Whale_Oil  = "",
	.Pearls     = "",
	.Coral      = "",
}

generate_businesses :: proc(g: ^Game) {
	r := rng_make(g.seed ~ 0xB0_51_4E_55)
	g.has_business = {}
	for i in 0 ..< g.n_islands {
		roll := rng_below(&r, 100)
		n := card(g.trades[i])
		pick := rng_below(&r, max(n, 1))
		if roll >= BUSINESS_CHANCE || n == 0 {continue}
		for good in g.trades[i] {
			if pick == 0 {
				g.business_good[i] = good
				break
			}
			pick -= 1
		}
		g.has_business[i] = true
	}
}

// A month's output in units: enough for about BUSINESS_MONTH_VALUE at base value, at least two.
business_output :: proc(good: Good) -> int {return max(2, BUSINESS_MONTH_VALUE / max(base_value(good), 1))}

business_price :: proc(g: ^Game, i: int) -> int {
	good := g.business_good[i]
	return BUSINESS_PRICE_MONTHS * business_output(good) * base_value(good)
}

// Each owned business sells its month's output into its island's market over the month, paying you the takings.
// Called from tick.
run_businesses :: proc(g: ^Game) {
	for i in 0 ..< g.n_islands {
		if !g.owned[i] {continue}
		good := g.business_good[i]
		// A new month: the upkeep, and whether it is a bad one.
		if g.turn % MONTH_TURNS == 0 {
			up := business_upkeep(g, i)
			if up > g.money {
				g.owned[i] = false
				g.business_bad[i] = false
				g.business_paid[i] = 0
				logf(g, "Upkeep unpaid at %s:", island_name(g, i))
				logf(g, "%s is taken back.", BUSINESS_NAMES[good])
				continue
			}
			g.money -= up
			g.business_paid[i] -= up
			// Each anniversary, a word if the upkeep now outruns what it makes.
			owned := g.turn - g.business_since[i]
			if owned > 0 && owned % YEAR_TURNS == 0 && up > business_month(g, i) {
				logf(g, "%s at %s", BUSINESS_NAMES[good], island_name(g, i))
				logf(g, "now costs more than it makes.")
			}
			g.business_bad[i] = rng_below(&g.rng, BUSINESS_BAD_ODDS) == 0
		}
		if g.business_bad[i] {continue}
		// Spread a month's output evenly: a unit whenever turn × output ÷ month ticks over.
		out := business_output(good)
		made := g.turn * out / MONTH_TURNS - (g.turn - 1) * out / MONTH_TURNS
		for _ in 0 ..< made {
			p := take_price(g, i, good)
			g.money = min(g.money + p, MONEY_MAX)
			g.business_paid[i] += p
			nudge(&g.markets[i].supply, GOODS[good].recipe, 1)
		}
	}
}

// Whole years owned, and this month's upkeep for it.
business_years :: proc(g: ^Game, i: int) -> int {return max(g.turn - g.business_since[i], 0) / YEAR_TURNS}

business_upkeep :: proc(g: ^Game, i: int) -> int {return BUSINESS_UPKEEP + BUSINESS_UPKEEP_RISE * business_years(g, i)}

// What a business would fetch for a month's output at its island's prices now.
business_month :: proc(g: ^Game, i: int) -> int {
	good := g.business_good[i]
	m := g.markets[i]
	v := 0
	for _ in 0 ..< business_output(good) {
		nudge(&m.supply, GOODS[good].recipe, 1)
		v += max(1, market_price(g, &m, good) * (100 - DISCOUNT) / 100)
	}
	return v
}

buy_business :: proc(g: ^Game) -> bool {
	i := g.docked
	if i == NO_ISLAND || !g.has_business[i] || g.owned[i] || business_price(g, i) > g.money {return false}
	g.money -= business_price(g, i)
	g.owned[i] = true
	g.business_paid[i] = 0
	g.business_since[i] = g.turn
	g.business_bad[i] = false
	regard(g, i, REGARD_BUSINESS)
	return true
}

sell_business :: proc(g: ^Game) -> int {
	i := g.docked
	if i == NO_ISLAND || !g.owned[i] {return 0}
	v := business_price(g, i) / 2
	g.owned[i] = false
	g.business_paid[i] = 0 // a save refuses takings for a business you do not own
	g.business_bad[i] = false
	g.money = min(g.money + v, MONEY_MAX)
	return v
}

// What your businesses add to your score: their resale value, half their price.
business_worth :: proc(g: ^Game) -> int {
	v := 0
	for i in 0 ..< g.n_islands {if g.owned[i] {v += business_price(g, i) / 2}}
	return v
}
