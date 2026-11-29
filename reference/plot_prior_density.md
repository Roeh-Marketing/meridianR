# Plot prior densities

Draws the density of each prior (one panel per field and channel), with
Meridian's default for that field shown as a dashed reference line.
Deterministic priors appear as vertical lines. No Python is needed.

## Usage

``` r
plot_prior_density(priors, show_default = TRUE, truth = NULL, channels = NULL)
```

## Arguments

- priors:

  A `meridian_dist`, a named list of them (names are prior fields such
  as `"alpha_m"`), or the result of
  [`prior_table()`](https://roeh-marketing.github.io/meridianR/reference/prior_table.md).

- show_default:

  Overlay Meridian's default prior for each named field?

- truth:

  Optional data frame with `parameter` and `value` columns (and
  optionally `channel`) marking known values.

- channels:

  Optional channel labels for per-channel priors.

## Value

A ggplot object.

## See also

[`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md),
[`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md),
[`plot_prior_posterior()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_posterior.md)

## Examples

``` r
plot_prior_density(list(
  alpha_m = prior_beta(c(3, 2), c(3, 4)),
  ec_m = prior_truncated_normal(1, 0.5, 0.1, 5)
), channels = c("TV", "Search"))
```
