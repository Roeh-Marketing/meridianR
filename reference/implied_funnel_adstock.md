# Compounded carryover through a full funnel

In a full-funnel model an upper-funnel channel's indirect effect carries
over twice: from the channel to the mediator (Stage 1 adstock,
`alpha_m`) and from the mediator to the KPI (Stage 2 adstock of the
organic mediator, `alpha_om`). The combined decay is the convolution of
the two, so it can last up to `max_lag + max_lag_om` periods. These
functions draw both decay rates from their priors (or take fixed values)
and summarize the weights of each path and of the compounded path. No
Python is needed.

## Usage

``` r
implied_funnel_adstock(
  alpha_m,
  alpha_om = prior_uniform(0, 1),
  max_lag = 8L,
  max_lag_om = max_lag,
  decay = "geometric",
  decay_om = "geometric",
  level = 0.9,
  n_draws = 2000L,
  channels = NULL,
  seed = NULL
)

plot_implied_funnel_adstock(
  alpha_m,
  alpha_om = prior_uniform(0, 1),
  max_lag = 8L,
  max_lag_om = max_lag,
  decay = "geometric",
  decay_om = "geometric",
  level = 0.9,
  n_draws = 2000L,
  channels = NULL,
  seed = NULL
)
```

## Arguments

- alpha_m:

  Stage 1 adstock prior (`alpha_m` of the mediator model), or fixed
  values; per-channel priors give one set of curves per channel.

- alpha_om:

  Stage 2 adstock prior for the mediator (`alpha_om` of the KPI model),
  or a fixed value. Meridian's default is Uniform(0, 1).

- max_lag, max_lag_om:

  Maximum lag in Stage 1 and Stage 2.

- decay, decay_om:

  Decay type in each stage, `"geometric"` or `"binomial"`.

- level:

  Width of the central interval.

- n_draws:

  Number of prior draws.

- channels:

  Optional channel labels for per-channel priors.

- seed:

  Optional random seed; the global random state is restored afterwards.

## Value

`implied_funnel_adstock()` returns a tibble with `channel`, `path`
(`"media -> mediator"`, `"mediator -> KPI"`, `"compounded"`), `lag`, and
`mean`, `median`, `lower`, `upper`. `plot_implied_funnel_adstock()`
returns a ggplot object.

## Details

Weights are normalized to sum to 1, so the curves show *when* the effect
arrives rather than how large it is.

## See also

[`implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md),
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)

Other full-funnel modelling:
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md),
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
[`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md)

## Examples

``` r
implied_funnel_adstock(prior_beta(2, 2), prior_uniform(0, 1), channels = "Video", seed = 1)
#> # A tibble: 35 × 7
#>    channel path                lag   mean  median        lower  upper
#>    <chr>   <fct>             <int>  <dbl>   <dbl>        <dbl>  <dbl>
#>  1 all     media -> mediator     0 0.513  0.514   0.179        0.869 
#>  2 all     media -> mediator     1 0.206  0.222   0.114        0.250 
#>  3 all     media -> mediator     2 0.105  0.121   0.0149       0.153 
#>  4 all     media -> mediator     3 0.0616 0.0594  0.00196      0.119 
#>  5 all     media -> mediator     4 0.0398 0.0289  0.000256     0.105 
#>  6 all     media -> mediator     5 0.0276 0.0141  0.0000336    0.0916
#>  7 all     media -> mediator     6 0.0201 0.00687 0.00000440   0.0801
#>  8 all     media -> mediator     7 0.0153 0.00335 0.000000577  0.0701
#>  9 all     media -> mediator     8 0.0120 0.00163 0.0000000756 0.0613
#> 10 all     mediator -> KPI       0 0.500  0.480   0.134        0.943 
#> # ℹ 25 more rows
plot_implied_funnel_adstock(prior_beta(2, 2), 0.3, channels = "Video", seed = 1)
```
