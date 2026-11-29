# Plot the outcome-level prior predictive check

Shows the prior interval for Meridian's expected KPI alongside the
observed KPI. The interval represents uncertainty in the expected
outcome across prior parameter draws and excludes observation-level
likelihood noise.

## Usage

``` r
plot_prior_predictive(
  model,
  confidence_level = 0.9,
  aggregate_geos = TRUE,
  aggregate_times = FALSE
)
```

## Arguments

- model:

  A `meridian_model` with prior draws already sampled, or the tibble
  returned by
  [`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md)
  (which can be computed once and plotted without Python).

- confidence_level:

  Width of the central prior interval.

- aggregate_geos, aggregate_times:

  Passed to
  [`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md)
  when `model` is a model; ignored for a tibble.

## Value

A ggplot object.

## See also

[`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md),
[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
