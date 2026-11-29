# Prior-implied adstock and Hill curves

Draws the adstock decay rate (`alpha`) or the Hill parameters (`ec`,
`slope`) from their priors in R and summarizes the curves they imply:
the median and a central interval at each lag or media level. This shows
what a prior means for carryover and saturation before any model is
fitted. No Python is needed.

## Usage

``` r
implied_adstock(
  alpha,
  max_lag = 8L,
  decay = "geometric",
  normalize = FALSE,
  level = 0.9,
  n_draws = 2000L,
  channels = NULL,
  seed = NULL
)

implied_hill(
  ec,
  slope = prior_deterministic(1),
  media_units = seq(0, 4, length.out = 101),
  level = 0.9,
  n_draws = 2000L,
  channels = NULL,
  seed = NULL
)
```

## Arguments

- alpha:

  A `meridian_dist` for the adstock decay rate (for example the
  `alpha_m` prior), or fixed numeric values.

- max_lag:

  Maximum lag, in time periods.

- decay:

  Decay type, `"geometric"` or `"binomial"`; one value, or one per
  channel.

- normalize:

  Passed to
  [`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md).

- level:

  Width of the central interval.

- n_draws:

  Number of prior draws.

- channels:

  Optional channel labels for per-channel priors.

- seed:

  Optional random seed; the global random state is restored afterwards.

- ec, slope:

  `meridian_dist` priors (or fixed values) for the Hill half-saturation
  point and slope. Meridian's default paid-media slope is fixed at 1.

- media_units:

  Media levels at which to evaluate the Hill curve, in channel-median
  units.

## Value

A tibble with `channel`, `lag` (adstock; plus `decay`) or `media_units`
(Hill), and `mean`, `median`, `lower`, `upper`.

## Details

Per-channel priors give one curve per channel. Numeric values are
treated as fixed parameters, which is useful for drawing known or
assumed curves.

## See also

[`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md),
[`plot_implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md),
[`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md),
[`hill_saturation()`](https://roeh-marketing.github.io/meridianR/reference/hill_saturation.md)

## Examples

``` r
implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"), seed = 1)
#> # A tibble: 18 × 7
#>    channel decay       lag    mean   median         lower  upper
#>    <chr>   <chr>     <int>   <dbl>    <dbl>         <dbl>  <dbl>
#>  1 TV      geometric     0 1       1        1             1     
#>  2 TV      geometric     1 0.498   0.490    0.185         0.819 
#>  3 TV      geometric     2 0.285   0.240    0.0342        0.671 
#>  4 TV      geometric     3 0.179   0.117    0.00632       0.550 
#>  5 TV      geometric     4 0.121   0.0574   0.00117       0.450 
#>  6 TV      geometric     5 0.0852  0.0281   0.000216      0.369 
#>  7 TV      geometric     6 0.0626  0.0138   0.0000399     0.302 
#>  8 TV      geometric     7 0.0474  0.00674  0.00000737    0.248 
#>  9 TV      geometric     8 0.0368  0.00330  0.00000136    0.203 
#> 10 Search  geometric     0 1       1        1             1     
#> 11 Search  geometric     1 0.337   0.319    0.0794        0.663 
#> 12 Search  geometric     2 0.146   0.102    0.00631       0.439 
#> 13 Search  geometric     3 0.0734  0.0324   0.000501      0.291 
#> 14 Search  geometric     4 0.0410  0.0103   0.0000398     0.193 
#> 15 Search  geometric     5 0.0247  0.00329  0.00000316    0.128 
#> 16 Search  geometric     6 0.0158  0.00105  0.000000251   0.0847
#> 17 Search  geometric     7 0.0105  0.000334 0.0000000199  0.0562
#> 18 Search  geometric     8 0.00730 0.000106 0.00000000158 0.0372
implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), seed = 1)
#> # A tibble: 101 × 6
#>    channel media_units   mean median  lower upper
#>    <chr>         <dbl>  <dbl>  <dbl>  <dbl> <dbl>
#>  1 all            0    0      0      0      0    
#>  2 all            0.04 0.0562 0.0399 0.0177 0.161
#>  3 all            0.08 0.103  0.0767 0.0347 0.278
#>  4 all            0.12 0.143  0.111  0.0512 0.366
#>  5 all            0.16 0.179  0.142  0.0671 0.435
#>  6 all            0.2  0.210  0.172  0.0825 0.490
#>  7 all            0.24 0.239  0.199  0.0974 0.536
#>  8 all            0.28 0.265  0.225  0.112  0.574
#>  9 all            0.32 0.289  0.249  0.126  0.606
#> 10 all            0.36 0.311  0.272  0.139  0.634
#> # ℹ 91 more rows
```
