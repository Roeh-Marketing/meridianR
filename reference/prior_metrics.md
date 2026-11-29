# Prior-implied ROI and contribution by channel

Summarizes what the sampled priors imply for each paid channel's ROI and
share of the KPI, before any MCMC. It uses Meridian's own calculations
with prior draws only, so it works with every supported Meridian release
(`summary_metrics(include_posterior = FALSE)` needs Meridian 2.2 or
later).

## Usage

``` r
prior_metrics(model, confidence_level = 0.9, draws = FALSE)
```

## Arguments

- model:

  A `meridian_model` with prior draws, from
  [`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md).

- confidence_level:

  Width of the central interval.

- draws:

  Return one row per prior draw instead of a summary?

## Value

With `draws = FALSE`, a tibble with `channel`, `metric` (`mean`,
`median`, `ci_lo`, `ci_hi`), `distribution` (`"prior"`), `spend`,
`incremental_outcome`, `roi`, and `pct_of_contribution`. With
`draws = TRUE`, one row per chain, draw and channel with the same value
columns.

## Details

Definitions follow Meridian's
[`summary_metrics()`](https://roeh-marketing.github.io/meridianR/reference/summary_metrics.md):

- `incremental_outcome`: the KPI (or revenue, when `revenue_per_kpi` is
  available) attributed to the channel, summed over geos and time.

- `roi`: incremental outcome divided by the channel's total spend.

- `pct_of_contribution`: incremental outcome as a percentage of the mean
  prior expected outcome.

The `"All Channels"` row adds the paid channels together.

## See also

[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
[`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md),
[`summary_metrics()`](https://roeh-marketing.github.io/meridianR/reference/summary_metrics.md)

## Examples

``` r
if (FALSE) { # \dontrun{
sample_prior(mmm, n_draws = 500, seed = 2025)
prior_metrics(mmm)
} # }
```
