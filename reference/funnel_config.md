# Full-funnel model configurations

A `meridian_funnel_config` records a two-stage full-funnel setup,
following Meridian's full-funnel approach:

## Usage

``` r
funnel_config(
  kpi,
  mediator,
  channels,
  mediator_channels = NULL,
  time = "time",
  geo = "geo",
  population = "population",
  controls = NULL,
  mediator_controls = controls,
  revenue_per_kpi = NULL,
  kpi_type = c("non_revenue", "revenue"),
  national = FALSE,
  data_source = NULL,
  scenarios = list(baseline = funnel_scenario()),
  selected = NULL,
  check = list(),
  fit = list()
)
```

## Arguments

- kpi, time, geo, population:

  Column names, as in
  [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md).

- mediator:

  The mediator column, such as branded search volume. It is the KPI of
  Stage 1 and organic media in Stage 2.

- channels:

  A data frame of paid channels for Stage 2, as in
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md).

- mediator_channels:

  Labels of the channels whose effect on the mediator Stage 1 models
  (usually the upper-funnel channels). Defaults to all channels.

- controls:

  Controls for Stage 2.

- mediator_controls:

  Controls for Stage 1: confounders of the upper-funnel media and the
  mediator. Defaults to `controls`.

- revenue_per_kpi, kpi_type, national, data_source:

  As in
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md).
  They apply to Stage 2; the mediator is always a non-revenue KPI.

- scenarios:

  A named list of
  [`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md)
  objects.

- selected:

  The name of the scenario under review. Defaults to the first.

- check, fit:

  Prior-check and fit settings, as in
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md),
  shared by both stages: the full-funnel analysis pairs draw `d` of
  Stage 1 with draw `d` of Stage 2, so both need the same chains and
  draws.

## Value

A `meridian_funnel_config` object.

## Details

- **Stage 1, the mediator model:** the mediator (for example branded
  search volume) is the KPI, and the treatments are the upper-funnel
  channels in `mediator_channels`.

- **Stage 2, the KPI model:** the KPI with all paid `channels`, and the
  mediator as organic media with a linear effect (`saturation_spec`
  `"none"`, set automatically).

After fitting both stages with the same numbers of chains and draws,
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
splits each channel's effect into the part that runs through the
mediator (indirect) and the rest. Full-funnel analysis needs Meridian
2.2 or later.

Like
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md),
it is plain R data:
[`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
saves it,
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
turns it into a script, and
[`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md)
builds both models, returned as `list(mediator = , kpi = )`.

## See also

[`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md),
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md),
[funnel_sales](https://roeh-marketing.github.io/meridianR/reference/funnel_sales.md)

Other full-funnel modelling:
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md),
[`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md),
[`implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)

## Examples

``` r
cfg <- funnel_config(
  kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
  channels = data.frame(
    channel = c("Video", "Search", "Social"),
    media = c("video_impressions", "search_clicks", "social_impressions"),
    spend = c("video_spend", "search_spend", "social_spend")
  ),
  mediator_channels = "Video",
  controls = "generic_gqv",
  revenue_per_kpi = "revenue_per_conversion",
  data_source = "package:funnel_sales",
  scenarios = list(brand_search_30pct = funnel_scenario(
    mediator = config_scenario(spec = list(max_lag = 8, knots = 8)),
    kpi = config_scenario(
      spec = list(max_lag = 8, knots = 8, population_scaled_controls = "generic_gqv"),
      priors = list(contribution_om = prior_beta(3, 7))
    )
  )),
  check = list(seed = 2025)
)
cfg
#> <meridian_funnel_config> 1 scenario (selected: brand_search_30pct)
#> Data: package:funnel_sales
#> Time: week  Geo: geo  Population: population
#> Stage 1 (mediator model): bgqv ~ Video  controls: generic_gqv
#> Stage 2 (KPI model):      conversions (non_revenue) ~ Video, Search, Social + bgqv (organic, linear)  controls: generic_gqv
#> Revenue per KPI: revenue_per_conversion
#> Channels:
#>   Video   media: video_impressions   spend: video_spend  [stages 1 & 2]
#>   Search  media: search_clicks       spend: search_spend  [stage 2]
#>   Social  media: social_impressions  spend: social_spend  [stage 2]
#> Scenarios:
#> * brand_search_30pct
#>     Stage 1 (mediator) spec: max_lag = 8, knots = 8
#>     Stage 1 (mediator) prior: Meridian defaults
#>     Stage 2 (KPI)      spec: max_lag = 8, knots = 8, population_scaled_controls = "generic_gqv"
#>     Stage 2 (KPI)      prior: contribution_om = prior_beta(3, 7)
config_code(cfg)
#> # Generated by meridianR::config_code() from a reviewed full-funnel configuration.
#> # Scenario: brand_search_30pct.
#> # Stage 1 models bgqv (the mediator); Stage 2 models conversions with bgqv as linear organic media.
#> # Full-funnel analysis needs Meridian 2.2 or later.
#> 
#> reticulate::use_virtualenv("r-meridian", required = TRUE)
#> library(meridianR)
#> meridian_version()  # record the Meridian release used
#> 
#> data <- meridianR::funnel_sales
#> 
#> # Stage 1: upper-funnel media -> mediator.
#> input_mediator <- as_meridian_input(
#>   data,
#>   kpi = "bgqv",
#>   time = "week",
#>   geo = "geo",
#>   population = "population",
#>   media = "video_impressions",
#>   media_spend = "video_spend",
#>   media_channels = "Video",
#>   controls = "generic_gqv"
#> )
#> 
#> # Stage 2: all media + mediator -> KPI.
#> input_kpi <- as_meridian_input(
#>   data,
#>   kpi = "conversions",
#>   time = "week",
#>   geo = "geo",
#>   population = "population",
#>   media = c("video_impressions", "search_clicks", "social_impressions"),
#>   media_spend = c("video_spend", "search_spend", "social_spend"),
#>   media_channels = c("Video", "Search", "Social"),
#>   controls = "generic_gqv",
#>   organic_media = "bgqv",
#>   revenue_per_kpi = "revenue_per_conversion"
#> )
#> 
#> # Stage 2 per-channel prior values follow the channel order: Video, Search, Social.
#> spec_mediator <- model_spec(max_lag = 8, knots = 8)
#> 
#> spec_kpi <- model_spec(
#>   max_lag = 8,
#>   knots = 8,
#>   population_scaled_controls = list("generic_gqv"),
#>   saturation_spec = list(bgqv = "none"),
#>   prior = prior_distribution(contribution_om = prior_beta(3, 7))
#> )
#> 
#> # ---- Prior check (no MCMC) ----
#> mmm_mediator <- meridian_model(input_mediator, spec_mediator)
#> mmm_kpi <- meridian_model(input_kpi, spec_kpi)
#> prior_table(mmm_mediator, compare = TRUE)
#> prior_table(mmm_kpi, compare = TRUE)
#> sample_prior(mmm_mediator, n_draws = 500, seed = 2025)
#> sample_prior(mmm_kpi, n_draws = 500, seed = 2025)
#> # Stage 1: how much of the mediator the upper-funnel channels explain a priori.
#> prior_metrics(mmm_mediator)
#> # Stage 2: prior ROI and share of the KPI, including the mediator.
#> prior_metrics(mmm_kpi)
#> # The interval represents uncertainty in the expected outcome across prior
#> # parameter draws and excludes observation-level likelihood noise.
#> plot_prior_predictive(mmm_kpi)
#> 
#> # ---- Fit both stages (MCMC) ----
#> # Both stages use the same chains and draws: the full-funnel analysis pairs
#> # draw d of Stage 1 with draw d of Stage 2.
#> fit(
#>   mmm_mediator,
#>   prior_draws = 500,
#>   n_chains = 4,
#>   n_adapt = 1000,
#>   n_burnin = 500,
#>   n_keep = 1000,
#>   seed = 2025
#> )
#> fit(
#>   mmm_kpi,
#>   prior_draws = 500,
#>   n_chains = 4,
#>   n_adapt = 1000,
#>   n_burnin = 500,
#>   n_keep = 1000,
#>   seed = 2025
#> )
#> # Check Stage 1 converged before trusting anything downstream.
#> rhat_summary(mmm_mediator)
#> rhat_summary(mmm_kpi)
#> 
#> # ---- Full-funnel ROI: indirect (through the mediator), remaining and total ----
#> ff <- full_funnel_analyzer(mmm_kpi, mediator_models = list(bgqv = mmm_mediator))
#> full_funnel_roi(ff)
#> full_funnel_incremental(ff, "indirect", use_kpi = TRUE)
```
