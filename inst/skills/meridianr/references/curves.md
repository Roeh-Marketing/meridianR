# Adstock and Hill curves

The adstock (`alpha_*`) and Hill (`ec_*`, `slope_*`) priors are easiest to judge
as the curves they imply. Everything here is pure R: no Python, no model.
Meridian's own `adstock_decay()` and `hill_curves()` need a fitted posterior, so
use these functions before fitting.

## Formulas

```r
adstock_weights(0.5, max_lag = 8)                      # geometric: alpha^l
adstock_weights(0.5, max_lag = 8, decay = "binomial")  # (1 - l / W)^(1 / alpha - 1)
adstock_weights(0.5, normalize = TRUE)                 # weights sum to 1, as inside the model
hill_saturation(c(0.5, 1, 2), ec = 0.8, slope = 1)     # x^slope / (x^slope + ec^slope)
```

- The window is `W = min(max_lag + 1, n_times)`; lags run from 0 to `W - 1`.
- Inside the model the weights are normalized to sum to 1. Meridian's decay chart
  shows them relative to lag 0, which is the default here.
- Higher `alpha` means longer carryover for both decay types, but the same value
  means different things: geometric decays exponentially, while binomial reaches
  zero at the end of the window, so `max_lag` bounds it. Don't compare `alpha`
  values across decay types.
- Hill media units: 1 is the channel's median population-scaled media level. `ec`
  is where the channel reaches half its maximum effect. `slope` above 1 gives an
  S-shape; Meridian fixes `slope_m` at 1 by default, so paid-media curves are
  concave.

## Prior-implied curves

```r
implied_adstock(prior_beta(c(TV = 3, Search = 2), c(TV = 3, Search = 4)), max_lag = 8, seed = 1)
plot_implied_adstock(prior_uniform(0, 1), max_lag = 8, seed = 1)   # Meridian's default alpha_m
plot_implied_adstock(
  prior_beta(c(TV = 3, Search = 2), c(TV = 3, Search = 4)),
  decay = c("binomial", "geometric"),
  truth = c(TV = 0.55, Search = 0.30),
  seed = 1
)

plot_implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), seed = 1)   # default ec_m, slope 1
plot_implied_hill(
  ec = prior_truncated_normal(1, 0.5, 0.1, 5),
  slope = prior_lognormal(0.7, 0.4),
  seed = 1
)
```

- The functions draw parameters from the prior in R and show the median curve
  and a central interval (90% by default). `seed` makes them reproducible and
  leaves the session's random state alone.
- A per-channel prior gives one panel per channel. `decay` can be one value or
  one per channel.
- Numeric values instead of a prior give a fixed curve, for example a known or
  assumed `alpha`.
- `truth` adds dashed reference curves: a named `alpha` vector by channel for
  adstock, or a data frame with `channel`, `ec` and `slope` for Hill.
  `plot_implied_hill(observed = )` adds a rug of observed media levels.

## Reading them

- Default `alpha_m ~ Uniform(0, 1)` allows anything from no carryover to very
  long carryover. If the business knows a channel's effect fades within a couple
  of weeks, a prior such as `prior_beta(1, 3)` says so.
- Default `ec_m` puts half-saturation near the median media level, with a wide
  range. If spend has been far above typical levels, check whether the implied
  curve lets the channel saturate there.
