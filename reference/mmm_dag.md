# Causal maps for choosing MMM controls

A causal map (a directed acyclic graph, or DAG) writes down which
variables cause which. It answers a question every marketing mix model
raises: which variables should the model condition on? Confounders,
which drive both a channel and the KPI, belong in the model. Mediators
(on the path from a channel to the KPI) and colliders (caused by both)
do not, because conditioning on them biases the channel's effect.

## Usage

``` r
mmm_dag(
  cfg = NULL,
  ...,
  kpi = NULL,
  channels = NULL,
  controls = NULL,
  organic = NULL,
  mediator = NULL,
  mediator_channels = NULL,
  mediator_controls = NULL,
  latent = NULL,
  time = TRUE
)

check_controls(dag, cfg = NULL, controls = NULL)
```

## Arguments

- cfg:

  Optional
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  or
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
  supplying the KPI, channels, controls, organic media and, for a full
  funnel, the mediator and Stage 1 channels and controls.

- ...:

  Two-sided formulas with your causal assumptions, in the style of
  [`ggdag::dagify()`](https://r-causal.github.io/ggdag/reference/dagify.html):
  `Search ~ brand_interest + generic_gqv` adds the edges
  `brand_interest -> Search` and `generic_gqv -> Search`. Use node
  names: channel labels, column names, `time`, or names for unobserved
  causes.

- kpi, channels, controls, organic:

  Node names used when `cfg` is not given (or to override it): the KPI,
  paid channels, controls and organic media.

- mediator, mediator_channels, mediator_controls:

  For a full funnel: the mediator, the channels that drive it, and Stage
  1's controls.

- latent:

  Names of unobserved nodes, such as `"brand_interest"`.

- time:

  Add a `time` node for trend and seasonality, which Meridian's baseline
  absorbs and every model conditions on? Add edges such as `TV ~ time`
  when spend follows the season.

- dag:

  A causal map from `mmm_dag()`.

## Value

`mmm_dag()` returns a `dagitty` object carrying the model's roles.
`check_controls()` returns a tibble with one row per stage and channel:
`stage` (`"single"`, `"mediator"` or `"kpi"`), `channel`, `outcome`,
`effect` (`"total"` or `"direct"`), `valid`, `bad_controls` (conditioned
variables that bias the effect: mediators, colliders, or descendants of
the outcome), `missing` (what the smallest valid adjustment set adds),
and a plain-language `note`.

## Details

`mmm_dag()` builds the DAG for a model: the edges every MMM implies
(each channel and control affects the KPI, time trend and seasonality
affect the KPI) plus the assumptions only you know, given as formulas.
It returns a [dagitty](https://rdrr.io/pkg/dagitty/man/dagitty.html)
object, so
[`dagitty::adjustmentSets()`](https://rdrr.io/pkg/dagitty/man/adjustmentSets.html),
[`dagitty::localTests()`](https://rdrr.io/pkg/dagitty/man/localTests.html)
and
[`ggdag::ggdag()`](https://r-causal.github.io/ggdag/reference/ggdag.html)
work on it directly.

`check_controls()` then asks, channel by channel, whether the regressors
the model actually includes identify that channel's effect. A Meridian
model is one regression, so for each channel it conditions on every
other channel, the controls, organic media and the time baseline (knots
and geo intercepts). For a
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
each stage is checked: Stage 1 for the upper-funnel channels' total
effect on the mediator, Stage 2 for the other channels' total effect and
the Stage 1 channels' direct effect on the KPI (the "remaining" part of
the full-funnel split).

A DAG is an assumption, not a finding. Its testable implications can be
checked against data with
[`dagitty::localTests()`](https://rdrr.io/pkg/dagitty/man/localTests.html).

## See also

[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md);
[`dagitty::adjustmentSets()`](https://rdrr.io/pkg/dagitty/man/adjustmentSets.html)
and
[`ggdag::ggdag()`](https://r-causal.github.io/ggdag/reference/ggdag.html)
for exploring the map.

## Examples

``` r
# sales: TV and Search spend follow the season, and price only affects the KPI.
dag <- mmm_dag(
  kpi = "conversions", channels = c("TV", "Search"), controls = "price_index",
  TV ~ time, Search ~ time
)
check_controls(dag)
#> # A tibble: 2 × 8
#>   stage  channel outcome     effect valid bad_controls missing note 
#>   <chr>  <chr>   <chr>       <chr>  <lgl> <chr>        <chr>   <chr>
#> 1 single TV      conversions total  TRUE  ""           ""      ok   
#> 2 single Search  conversions total  TRUE  ""           ""      ok   

# Without the time baseline the season confounds both channels.
check_controls(mmm_dag(kpi = "conversions", channels = c("TV", "Search"),
                       TV ~ season, Search ~ season, conversions ~ season,
                       latent = "season", time = FALSE))
#> # A tibble: 2 × 8
#>   stage  channel outcome     effect valid bad_controls missing note             
#>   <chr>  <chr>   <chr>       <chr>  <lgl> <chr>        <chr>   <chr>            
#> 1 single TV      conversions total  FALSE ""           ""      no adjustment wi…
#> 2 single Search  conversions total  FALSE ""           ""      no adjustment wi…

# A post-treatment variable is a bad control.
check_controls(mmm_dag(kpi = "conversions", channels = "TV", controls = "site_visits",
                       site_visits ~ TV))
#> # A tibble: 1 × 8
#>   stage  channel outcome     effect valid bad_controls missing note             
#>   <chr>  <chr>   <chr>       <chr>  <lgl> <chr>        <chr>   <chr>            
#> 1 single TV      conversions total  FALSE site_visits  ""      conditions on si…
```
