package game

// Businesses (Phase 10; the user chose "buy, then collect", November 28, 2026). About half the islands have a business
// for sale, making one of the goods that island trades. It costs BUSINESS_PRICE_MONTHS times a month's output at base
// value, fills a stockpile (at most BUSINESS_HOLD_MONTHS of output) and you collect it into the hold when you dock.
// Owning one raises the island's regard, and it counts toward your score at half its price. You may sell it back for
// half. Which islands, and what they make, come from the world seed.

BUSINESS_CHANCE :: 50
BUSINESS_MONTH_VALUE :: 100 // a month's output at base value, roughly
BUSINESS_PRICE_MONTHS :: 15
BUSINESS_HOLD_MONTHS :: 3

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

business_hold :: proc(g: ^Game, i: int) -> int {return BUSINESS_HOLD_MONTHS * business_output(g.business_good[i])}

// Each owned business adds its month's output over a month, up to its stockpile's limit. Called from tick.
run_businesses :: proc(g: ^Game) {
	for i in 0 ..< g.n_islands {
		if !g.owned[i] {continue}
		// Spread a month's output evenly: a unit whenever turn × output ÷ month ticks over.
		out := business_output(g.business_good[i])
		made := g.turn * out / MONTH_TURNS - (g.turn - 1) * out / MONTH_TURNS
		g.stockpile[i] = min(g.stockpile[i] + made, business_hold(g, i))
	}
}

buy_business :: proc(g: ^Game) -> bool {
	i := g.docked
	if i == NO_ISLAND || !g.has_business[i] || g.owned[i] || business_price(g, i) > g.money {return false}
	g.money -= business_price(g, i)
	g.owned[i] = true
	g.stockpile[i] = 0
	regard(g, i, REGARD_BUSINESS)
	return true
}

sell_business :: proc(g: ^Game) -> int {
	i := g.docked
	if i == NO_ISLAND || !g.owned[i] {return 0}
	v := business_price(g, i) / 2
	g.owned[i] = false
	g.stockpile[i] = 0
	g.money = min(g.money + v, MONEY_MAX)
	return v
}

// Collect the docked island's stockpile into the hold, as much as fits. Returns how many.
collect :: proc(g: ^Game) -> int {
	i := g.docked
	if i == NO_ISLAND || !g.owned[i] || g.stockpile[i] == 0 {return 0}
	n := stow(g, g.business_good[i], g.stockpile[i])
	g.stockpile[i] -= n
	return n
}

// What your businesses add to your score: half their price.
business_worth :: proc(g: ^Game) -> int {
	v := 0
	for i in 0 ..< g.n_islands {if g.owned[i] {v += business_price(g, i) / 2}}
	return v
}
