# Plot prior-implied adstock and Hill curves

Shows the median curve and central interval implied by the adstock or
Hill priors, from
[`implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md)
or
[`implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md).
Known or assumed curves can be added with `truth`. No Python is needed.

## Usage

``` r
plot_implied_adstock(
  alpha,
  max_lag = 8L,
  decay = "geometric",
  normalize = FALSE,
  level = 0.9,
  n_draws = 2000L,
  channels = NULL,
  seed = NULL,
  truth = NULL
)

plot_implied_hill(
  ec,
  slope = prior_deterministic(1),
  media_units = seq(0, 4, length.out = 101),
  level = 0.9,
  n_draws = 2000L,
  channels = NULL,
  seed = NULL,
  truth = NULL,
  observed = NULL
)
```

## Arguments

- alpha:

  A `meridian_dist` for the adstock decay rate (for example the
  `alpha_m` prior), or fixed numeric values.

- max_lag:

  Maximum lag, in time periods.

- decay:

  Decay type, `"geometric"` or `"binomial"`; one value, or one per
  channel.

- normalize:

  Passed to
  [`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md).

- level:

  Width of the central interval.

- n_draws:

  Number of prior draws.

- channels:

  Optional channel labels for per-channel priors.

- seed:

  Optional random seed; the global random state is restored afterwards.

- truth:

  Optional known values drawn as dashed curves. For adstock, a named
  numeric vector of `alpha` by channel, or a data frame with `channel`
  and `alpha`. For Hill, a data frame with `channel`, `ec`, and `slope`.

- ec, slope:

  `meridian_dist` priors (or fixed values) for the Hill half-saturation
  point and slope. Meridian's default paid-media slope is fixed at 1.

- media_units:

  Media levels at which to evaluate the Hill curve, in channel-median
  units.

- observed:

  Optional data frame with `channel` and `media_units`, for example the
  observed media levels, drawn as a rug.

## Value

A ggplot object.

## Examples

``` r
plot_implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"),
                     truth = c(TV = 0.55, Search = 0.30), seed = 1)

plot_implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), seed = 1)
```
