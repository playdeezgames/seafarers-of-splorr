package game

// Businesses (Phase 10; the user chose "buy, then collect", November 28, 2026; changed after the QA pass, November 29,
// 2026, to "output feeds the market"). About half the islands have a business for sale, making one of the goods that
// island trades. It costs BUSINESS_PRICE_MONTHS times a month's output at base value. Each month its output is sold
// into its own island's market, a unit at a time as the month goes, and the takings come straight to you: a flooded
// market pays less, and makes that good cheaper to buy there. Owning one raises the island's regard; it counts toward
// your score at its resale value, half its price, and you may sell it back for that. Which islands, and what they
// make, come from the world seed.

BUSINESS_CHANCE :: 50
BUSINESS_MONTH_VALUE :: 100 // a month's output at base value, roughly
BUSINESS_PRICE_MONTHS :: 25 // was 15: a business bought late no longer pays for itself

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
	regard(g, i, REGARD_BUSINESS)
	return true
}

sell_business :: proc(g: ^Game) -> int {
	i := g.docked
	if i == NO_ISLAND || !g.owned[i] {return 0}
	v := business_price(g, i) / 2
	g.owned[i] = false
	g.money = min(g.money + v, MONEY_MAX)
	return v
}

// What your businesses add to your score: their resale value, half their price.
business_worth :: proc(g: ^Game) -> int {
	v := 0
	for i in 0 ..< g.n_islands {if g.owned[i] {v += business_price(g, i) / 2}}
	return v
}
