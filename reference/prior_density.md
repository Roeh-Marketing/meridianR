# Prior densities

Evaluates the density of one or more priors on a grid, using R's own
distribution functions, so no Python is needed. Per-channel priors give
one curve per channel. Deterministic priors are point masses: they have
one row with `point_mass = TRUE` and `density = NA`.

## Usage

``` r
prior_density(prior, x = NULL, n = 400L, channels = NULL)
```

## Arguments

- prior:

  A `meridian_dist`, a named list of them (names are prior fields such
  as `"alpha_m"`), or the result of
  [`prior_table()`](https://roeh-marketing.github.io/meridianR/reference/prior_table.md).

- x:

  Optional numeric grid used for every curve. By default each curve gets
  a grid covering most of its mass.

- n:

  Number of grid points for the default grid.

- channels:

  Optional channel labels for per-channel priors.

## Value

A tibble with `parameter`, `channel`, `distribution`, `x`, `density`,
and `point_mass`.

## See also

[`plot_prior_density()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_density.md),
[`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)

## Examples

``` r
d <- prior_density(prior_beta(c(3, 2), c(20, 30)), channels = c("TV", "Search"))
head(d)
#> # A tibble: 6 × 6
#>   parameter channel distribution       x density point_mass
#>   <chr>     <chr>   <chr>          <dbl>   <dbl> <lgl>     
#> 1 prior     TV      Beta         0       0       FALSE     
#> 2 prior     TV      Beta         0.00104 0.00490 FALSE     
#> 3 prior     TV      Beta         0.00208 0.0192  FALSE     
#> 4 prior     TV      Beta         0.00312 0.0424  FALSE     
#> 5 prior     TV      Beta         0.00416 0.0739  FALSE     
#> 6 prior     TV      Beta         0.00520 0.113   FALSE     
prior_density(list(alpha_m = prior_beta(1, 3), ec_m = prior_truncated_normal(0.8, 0.8, 0.1, 10)))
#> # A tibble: 800 × 6
#>    parameter channel distribution       x density point_mass
#>    <chr>     <chr>   <chr>          <dbl>   <dbl> <lgl>     
#>  1 alpha_m   all     Beta         0          3    FALSE     
#>  2 alpha_m   all     Beta         0.00226    2.99 FALSE     
#>  3 alpha_m   all     Beta         0.00451    2.97 FALSE     
#>  4 alpha_m   all     Beta         0.00677    2.96 FALSE     
#>  5 alpha_m   all     Beta         0.00902    2.95 FALSE     
#>  6 alpha_m   all     Beta         0.0113     2.93 FALSE     
#>  7 alpha_m   all     Beta         0.0135     2.92 FALSE     
#>  8 alpha_m   all     Beta         0.0158     2.91 FALSE     
#>  9 alpha_m   all     Beta         0.0180     2.89 FALSE     
#> 10 alpha_m   all     Beta         0.0203     2.88 FALSE     
#> # ℹ 790 more rows
```
