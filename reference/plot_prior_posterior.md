# Plot prior and posterior draws for model parameters

Draws are sampled by Meridian and returned in a density plot, faceted by
parameter and any Meridian coordinates (for example, media channel). Use
`truth` to add known values from a simulation or experiment.

## Usage

``` r
plot_prior_posterior(model, parameters, truth = NULL, adjust = 1)
```

## Arguments

- model:

  A `meridian_model` with prior and posterior draws.

- parameters:

  Character vector of variables to plot.

- truth:

  Optional data frame with `parameter` and numeric `value` columns. Add
  coordinate columns, such as `media_channel`, to provide different
  reference values for different coordinates. If omitted,
  parameter-level values are repeated across their coordinates.

- adjust:

  Bandwidth adjustment passed to
  [`ggplot2::geom_density()`](https://ggplot2.tidyverse.org/reference/geom_density.html).

## Value

A ggplot object.

## See also

[`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md),
[`prior_table()`](https://roeh-marketing.github.io/meridianR/reference/prior_table.md)

## Examples

``` r
if (FALSE) { # \dontrun{
plot_prior_posterior(mmm, c("alpha_m", "ec_m"))
} # }
```
