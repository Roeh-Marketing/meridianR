# Causal maps for choosing controls

A marketing mix model is a regression, and in a regression more controls
are not always better. Some variables remove bias when you include them;
others *add* bias. A **causal map**, a directed acyclic graph (DAG) of
what causes what, tells you which is which. meridianR builds the map for
your model with
[`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
and checks the controls you chose with
[`check_controls()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md).
Both use the [dagitty](https://www.dagitty.net) package, and
[ggdag](https://r-causal.github.io/ggdag/) draws the map.

``` r

install.packages(c("dagitty", "ggdag"))
library(meridianR)
```

## Three kinds of variable

For one channel’s effect on the KPI:

- A **confounder** causes both the channel and the KPI: the season
  drives TV spend and sales; brand interest drives brand-term search
  bids and conversions. Leaving it out credits the channel with its
  effect. **Include it.**
- A **mediator** sits on the path from the channel to the KPI: website
  visits caused by TV, or branded searches caused by Video. Controlling
  for it removes the part of the effect that runs through it. **Leave it
  out** (unless you want the direct effect only).
- A **collider** is caused by both the channel and the KPI, or by causes
  of each. Controlling for it opens a spurious path. **Leave it out.**

A variable that affects only the KPI, such as price, is none of these.
It is safe to include and often sharpens the estimates.

## What a Meridian model conditions on

A Meridian model is one regression. For each channel it conditions on
every other channel, the controls you pass to
[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md),
organic media, and the **time baseline**: the spline over time (`knots`)
and the geo intercepts. So the question for each channel is whether that
whole set blocks its back-door paths without blocking any part of its
effect.

## A causal map for `sales`

In the simulated `sales` data, TV and Search spend both follow the
season, the season drives conversions, and price affects only
conversions.
[`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
adds the edges every MMM implies (each channel and control affects the
KPI; with `time = TRUE`, a `time` node for trend and seasonality affects
the KPI). You add the rest as formulas, in the style of
[`ggdag::dagify()`](https://r-causal.github.io/ggdag/reference/dagify.html):

``` r

dag <- mmm_dag(
  kpi = "conversions", channels = c("TV", "Search"), controls = "price_index",
  TV ~ time, Search ~ time
)
ggdag::ggdag(dag, text = FALSE, use_labels = "name") + ggdag::theme_dag()
```

[`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
returns an ordinary dagitty object, so every dagitty function works on
it. Ask which variables TV’s effect needs:

``` r

dagitty::adjustmentSets(dag, exposure = "TV", outcome = "conversions")
#> { time }
```

The season must be accounted for, and in Meridian the baseline does
that. This is one reason knots matter: with too few, the baseline can’t
follow the season, and the season stays partly confounded.

[`check_controls()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
runs the check for every channel against what the model actually
includes:

``` r

check_controls(dag)
#>   stage  channel outcome     effect valid bad_controls missing note
#> 1 single TV      conversions total  TRUE  ""           ""      ok
#> 2 single Search  conversions total  TRUE  ""           ""      ok
```

You can also pass a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
as the first argument, and
[`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
takes the KPI, channels, controls and organic media from it.

## Bad controls

Suppose you have website visits and think they explain conversions well.
They do, because TV and Search drive them:

``` r

check_controls(mmm_dag(
  kpi = "conversions", channels = c("TV", "Search"),
  controls = c("price_index", "site_visits"),
  TV ~ time, Search ~ time, site_visits ~ TV + Search
))
#>   channel valid bad_controls note
#>   TV      FALSE site_visits  conditions on site_visits, which the effect runs through ...
#>   Search  FALSE site_visits  ...
```

To ask “what if I add or drop a control?” without rebuilding the map,
pass `controls =` to
[`check_controls()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md).
When a confounder is missing, the `missing` column names what a valid
adjustment set would add. When the only open path runs through an
unobserved (`latent`) variable, the note says no adjustment can identify
the effect. Then you need a different design, such as an experiment or a
better proxy for the unobserved cause.

## Testing the map

A DAG is an assumption, but it has testable consequences: pairs of
variables it says are independent, given others.
[`dagitty::localTests()`](https://rdrr.io/pkg/dagitty/man/localTests.html)
checks them against data. Use the variables on a common scale, for
example per capita:

``` r

per_capita <- with(sales, data.frame(
  TV = tv_spend / population, Search = search_spend / population,
  price_index = price_index, conversions = conversions / population,
  time = as.numeric(week)
))
dagitty::localTests(dag, per_capita, type = "cis")
```

Weekly data are autocorrelated, and a numeric `time` captures trend but
not season, so treat the p-values as rough. Tests can only reject a map.
A small p-value says an independence the map claims is contradicted by
the data. A large one doesn’t prove an arrow is absent.

## When no single set of controls works

Sometimes the map shows that one variable must be included for one
channel and excluded for another. Branded search is the classic case: it
is a mediator for Video and a confounder for Search. No single
regression gets both right, which is why Meridian has a two-stage
full-funnel model. [Full-funnel
models](https://roeh-marketing.github.io/meridianR/articles/full-funnel.md)
walks through that map and shows that each stage’s controls are valid.
