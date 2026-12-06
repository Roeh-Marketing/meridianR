# Model configurations

A `meridian_config` records everything needed to rebuild a model setup:
how the data columns map to Meridian's inputs, one or more prior
scenarios, and prior-check and fit settings. It is plain R data, so it
can be reviewed, saved with
[`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md),
shared, and turned into a reproducible script with
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md).
[`run_prior_workbench()`](https://roeh-marketing.github.io/meridianR/reference/run_prior_workbench.md)
returns one.

## Usage

``` r
meridian_config(
  kpi,
  channels,
  time = "time",
  geo = "geo",
  population = "population",
  controls = NULL,
  organic_media = NULL,
  revenue_per_kpi = NULL,
  kpi_type = c("non_revenue", "revenue"),
  national = FALSE,
  data_source = NULL,
  scenarios = list(baseline = config_scenario()),
  selected = NULL,
  check = list(),
  fit = list()
)
```

## Arguments

- kpi, time, geo, population:

  Column names, as in
  [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md).

- channels:

  A data frame with one row per paid media channel and columns `channel`
  (label), `spend` (spend column), and optionally `media` (the execution
  metric column, such as impressions; `NA` uses spend). Row order is the
  channel order Meridian uses.

- controls, revenue_per_kpi, kpi_type, national:

  As in
  [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md).

- organic_media:

  Optional character vector of organic-media columns (for example
  branded search volume). Meridian names organic channels by their
  column.

- data_source:

  Optional note on where the data came from, used by
  [`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md):
  `"package:sales"`, `"file:<path>"`, or `"object:<R expression>"`.

- scenarios:

  A named list of
  [`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
  objects.

- selected:

  The name of the scenario currently under review. Defaults to the
  first.

- check:

  Prior-check settings: `n_draws` (500), `seed` (`NULL`), and
  `confidence_level` (0.9).

- fit:

  MCMC settings for the generated fitting code: `n_chains` (4),
  `n_adapt` (1000), `n_burnin` (500), `n_keep` (1000), and `seed`
  (`NULL`).

## Value

A `meridian_config` object.

## Details

This version covers paid media channels (with optional execution
metrics), organic media, controls, and `revenue_per_kpi`. Use
[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md)
directly for reach and frequency or non-media treatments. For a
two-stage full-funnel setup, see
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md).

## See also

[`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md),
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md),
[`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md),
[`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)

## Examples

``` r
cfg <- meridian_config(
  kpi = "conversions", time = "week", geo = "region", population = "population",
  channels = data.frame(
    channel = c("TV", "Search"),
    media = c("tv_impressions", "search_clicks"),
    spend = c("tv_spend", "search_spend")
  ),
  controls = "price_index",
  data_source = "package:sales",
  scenarios = list(
    default_priors = config_scenario(spec = list(max_lag = 8, knots = 10)),
    informed_contribution = config_scenario(
      spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
      priors = list(contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30)))
    )
  ),
  check = list(seed = 2025)
)
cfg
#> <meridian_config> 2 scenarios (selected: default_priors)
#> Data: package:sales
#> KPI: conversions (non_revenue)
#> Time: week  Geo: region  Population: population
#> Controls: price_index
#> Channels:
#>   TV      media: tv_impressions  spend: tv_spend
#>   Search  media: search_clicks   spend: search_spend
#> Scenarios:
#> * default_priors
#>     spec: max_lag = 8, knots = 10
#>     prior: Meridian defaults
#>   informed_contribution
#>     spec: max_lag = 8, media_prior_type = "contribution", knots = 10
#>     prior: contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
```
