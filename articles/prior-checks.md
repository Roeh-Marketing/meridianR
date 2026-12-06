# Prior checks before fitting

With typical marketing data, priors on media effects, carryover and
saturation shape the results, sometimes more than the data do. MCMC
takes minutes; sampling only the prior takes seconds. So before fitting,
sample the prior and look at what it implies at three levels: the
outcome, each channel, and each parameter.

The prior shapes themselves, and the adstock and Hill curves they allow,
need no Python at all
([`plot_prior_density()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_density.md),
[`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md),
[`plot_implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md));
[`vignette("choosing-priors")`](https://roeh-marketing.github.io/meridianR/articles/choosing-priors.md)
covers those. This article starts where Meridian is needed.

## Set up

``` r

reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)

input <- as_meridian_input(
  sales,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = c("tv_impressions", "search_clicks"),
  media_spend    = c("tv_spend", "search_spend"),
  media_channels = c("TV", "Search"),
  controls       = "price_index"
)

spec <- model_spec(
  max_lag          = 8,
  knots            = 10,
  media_prior_type = "contribution",
  prior            = prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
)

mmm <- meridian_model(input, spec)
sample_prior(mmm, n_draws = 500, seed = 2025)
```

[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
adds prior draws to the model in place and returns it invisibly. No
posterior sampling has happened yet.

## The priors Meridian will actually use

Start by confirming what will be sampled. Meridian broadcasts each prior
to channels, geos and knots, and replaces some defaults, so the
effective prior can differ from what you wrote.

``` r

prior_table(mmm, compare = TRUE)
prior_table(mmm, fields = c("contribution_m", "alpha_m", "ec_m"))
```

With `compare = TRUE`, rows Meridian changed are flagged. The common
case is a non-revenue KPI with the default ROI prior: Meridian replaces
`roi_m` with a prior on total media contribution, because the default is
written for revenue.

## 1. Outcome level

``` r

prior_outcome <- prior_predictive(mmm)              # chain, draw, time, expected, actual
plot_prior_predictive(mmm)                          # summed over geos, over time
plot_prior_predictive(mmm, aggregate_geos = FALSE)  # one panel per geo
plot_prior_predictive(mmm, aggregate_times = TRUE)  # one total per series
plot_prior_predictive(mmm, confidence_level = 0.8)
```

[`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md)
evaluates Meridian’s expected KPI under each prior draw and puts it
beside the observed KPI (`actual`).
[`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)
draws the central interval and median of the expected KPI against the
observed series.

### What the interval means

The interval represents uncertainty in the expected outcome across prior
parameter draws and excludes observation-level likelihood noise.

- It is the spread of Meridian’s *expected* KPI (the mean of the
  likelihood), not of simulated observations. Residual noise (`sigma`)
  is not added.
- So observed points can fall outside the band even when the priors are
  sensible. Judge the band’s scale, level and trend, not whether it
  covers every observation.
- It is not a forecast interval and not a posterior predictive check.

In plain language, for a report or a stakeholder: *the shaded band shows
the range of expected KPI that the priors allow (90% of prior draws). It
leaves out week-to-week observation noise, so individual weeks can sit
outside it.*

### Warning signs

- A band orders of magnitude away from the observed KPI.
- A median far above or below the observed series.
- A trend the data never show.

Any of these points to the effect-size priors, the baseline (`knots`),
or the control priors.

## 2. Channel level: share of KPI and ROI

``` r

pm <- prior_metrics(mmm)
pm[pm$metric %in% c("mean", "ci_lo", "ci_hi"),
   c("channel", "metric", "roi", "pct_of_contribution")]

prior_metrics(mmm, draws = TRUE)   # one row per prior draw
```

- [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md)
  matches the definitions of Meridian’s
  [`summary_metrics()`](https://roeh-marketing.github.io/meridianR/reference/summary_metrics.md)
  and works with every supported Meridian release. Prefer it to
  `summary_metrics(include_posterior = FALSE)`, which needs Meridian 2.2
  or later.
- `pct_of_contribution` is relative to the mean prior expected outcome.
  The `"All Channels"` row adds the paid channels together.
- For a non-revenue KPI without `revenue_per_kpi`, `roi` is in KPI units
  per unit of spend (conversions per dollar here), so small values are
  expected.

Compare the intervals with what the business believes. If the prior says
media drives 1% or 90% of the KPI and nobody believes that, change it
now, before fitting. For `sales`, the simulated truth is about 11.6% for
TV and 5.8% for Search.

## 3. Parameter level

``` r

model_draws(mmm, "alpha_m", group = "prior")
model_draws(mmm, "ec_m", group = "prior")
```

[`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md)
returns one row per chain, draw and channel, ready for ggplot2. After
fitting, the same call with `group = "posterior"`, or
[`plot_prior_posterior()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_posterior.md),
shows how far the data moved each prior (see [Fitting, diagnostics and
comparing
scenarios](https://roeh-marketing.github.io/meridianR/articles/fit-and-compare.md)).

## Comparing specifications without MCMC

Because prior sampling is fast, you can check several candidate
specifications side by side. Build a new model for each, since sampling
changes a model in place.

``` r

prior_check <- function(input, spec, n_draws = 500, seed = 2025) {
  mmm <- meridian_model(input, spec)
  sample_prior(mmm, n_draws = n_draws, seed = seed)
  list(model = mmm, metrics = prior_metrics(mmm), plot = plot_prior_predictive(mmm))
}

checks <- lapply(
  list(
    default = model_spec(max_lag = 8, knots = 10),
    informed_contribution = model_spec(
      max_lag = 8, knots = 10,
      media_prior_type = "contribution",
      prior = prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
    ),
    misleading_contribution = model_spec(
      max_lag = 8, knots = 10,
      media_prior_type = "contribution",
      prior = prior_distribution(contribution_m = prior_beta(2, 200))
    )
  ),
  prior_check, input = input
)

checks$informed_contribution$plot
checks$misleading_contribution$metrics
```

The “misleading” scenario says media drives about 1% of conversions,
tightly. Its prior check shows that immediately; a fitted model would
show it only after minutes of sampling, and only if you thought to look.

## Next steps

- The [prior
  workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md)
  runs these checks from its Prior check and Compare tabs.
- To record scenarios like these for review and generate this code, use
  a configuration: see [Configurations and reproducible
  scripts](https://roeh-marketing.github.io/meridianR/articles/configurations.md).
- When the checks look right, move on to [fitting and
  diagnostics](https://roeh-marketing.github.io/meridianR/articles/fit-and-compare.md).
