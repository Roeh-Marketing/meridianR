# Full-funnel analysis of a two-stage Meridian model

Meridian's [full-funnel
approach](https://developers.google.com/meridian/docs/advanced-modeling/full-funnel)
handles a brand-health metric (such as branded search volume) that
upper- funnel media drive and that in turn drives the KPI. It uses two
models:

## Usage

``` r
full_funnel_analyzer(model, mediator_models)

full_funnel_roi(analyzer, confidence_level = 0.9, use_posterior = TRUE)

full_funnel_incremental(
  analyzer,
  effect_type = c("total", "indirect", "remaining"),
  use_kpi = FALSE,
  confidence_level = 0.9,
  draws = FALSE,
  use_posterior = TRUE
)
```

## Arguments

- model:

  The fitted Stage 2 `meridian_model`.

- mediator_models:

  A named list of fitted Stage 1 `meridian_model`s. Each name must be
  the Stage 2 organic-media channel for that mediator.

- analyzer:

  A `meridian_full_funnel_analyzer`.

- confidence_level:

  Width of the credible intervals.

- use_posterior:

  Use posterior draws (the default) or prior draws? With `FALSE`, both
  stages need only
  [`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
  with the same number of draws, so the decomposition shows what the
  priors imply before any MCMC.

- effect_type:

  `"total"`, `"indirect"` (through the mediators), or `"remaining"`
  (Stage 2's own effect).

- use_kpi:

  Report KPI units instead of revenue?

- draws:

  Return one row per draw instead of a summary?

## Value

`full_funnel_analyzer()` returns a `meridian_full_funnel_analyzer` (also
a
[`analyzer()`](https://roeh-marketing.github.io/meridianR/reference/analyzer.md)).

`full_funnel_roi()` returns a tibble with one row per paid channel and
effect (`"indirect"`, `"remaining"`, `"total"`) and the columns `mean`,
`ci_lo`, and `ci_hi`. It is Meridian's `compute_roi_decomposition()` in
long form: ROI is incremental outcome (revenue when `revenue_per_kpi` is
available, otherwise KPI) divided by total spend, per draw. For prior
draws the same ratio is computed in R from the analyzer's prior
incremental outcome.

`full_funnel_incremental()` returns a tibble of incremental outcome for
each paid channel, summed over geos and time: `channel`, `metric`
(`mean`, `median`, `ci_lo`, `ci_hi`) and `incremental_outcome`, or with
`draws = TRUE` one row per `chain`, `draw` and `channel`.

## Details

- a **Stage 1** (mediator) model per mediator, with the mediator as its
  KPI and the brand media as treatments;

- a **Stage 2** model of the KPI with all paid media, where each
  mediator is an `organic_media` channel with `saturation_spec` `"none"`
  for it.

`full_funnel_analyzer()` combines them with Meridian's
`AnalyzerFullFunnel` (defined in Meridian's full-funnel notebook and
bundled unchanged with meridianR). For every posterior draw it takes
Stage 1's incremental mediator volume per geo, week and channel,
rescales it to Stage 2, applies Stage 2's adstock for the mediator and
multiplies by Stage 2's geo-level mediator coefficient: the **indirect**
effect. The **remaining** effect is Stage 2's own incremental outcome;
**total** is their sum. Draws are paired by chain and draw index, so
both stages must have the same numbers of chains and draws.

The analyzer is an `Analyzer` subclass, so it can also be passed to
analysis functions that take an
[`analyzer()`](https://roeh-marketing.github.io/meridianR/reference/analyzer.md),
where Meridian's methods use its total (indirect plus remaining)
incremental outcome.

## See also

[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
to set up and script both stages,
[`analyzer()`](https://roeh-marketing.github.io/meridianR/reference/analyzer.md),
[`summary_metrics()`](https://roeh-marketing.github.io/meridianR/reference/summary_metrics.md);
`scripts/learn_full_funnel.R` in the source repository for a worked
example on
[funnel_sales](https://roeh-marketing.github.io/meridianR/reference/funnel_sales.md).

Other full-funnel modelling:
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
[`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md),
[`implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)

## Examples

``` r
if (FALSE) { # \dontrun{
ff <- full_funnel_analyzer(mmm_stage2, list(bgqv = mmm_stage1))
full_funnel_roi(ff)
} # }
```
