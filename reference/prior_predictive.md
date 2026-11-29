# Calculate the outcome-level prior distribution

Evaluates Meridian's expected KPI under each sampled prior draw. This is
useful for checking whether the configured priors imply plausible
outcomes before fitting. It reports the distribution of expected
outcomes; it does not add observation-level likelihood noise.

## Usage

``` r
prior_predictive(model, aggregate_geos = TRUE, aggregate_times = FALSE)
```

## Arguments

- model:

  A `meridian_model` with prior draws already sampled.

- aggregate_geos:

  Sum expected KPI over geographies? Defaults to `TRUE`.

- aggregate_times:

  Sum expected KPI over time? Defaults to `FALSE`.

## Value

A tibble with `chain`, `draw`, optional `geo` and `time`, and the
expected and observed `actual` KPI values.

## See also

[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
[`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)
