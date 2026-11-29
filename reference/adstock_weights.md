# Adstock decay weights

Meridian's adstock weights at lags `0, 1, ..., W - 1`, where the window
is `W = min(max_lag + 1, n_times)`:

## Usage

``` r
adstock_weights(
  alpha,
  max_lag = 8L,
  decay = c("geometric", "binomial"),
  normalize = FALSE,
  n_times = Inf
)
```

## Arguments

- alpha:

  Decay rate(s) between 0 and 1.

- max_lag:

  Maximum lag, in time periods.

- decay:

  `"geometric"` or `"binomial"`.

- normalize:

  Scale the weights to sum to 1?

- n_times:

  Number of time periods in the data; caps the window.

## Value

For a single `alpha`, a numeric vector with one weight per lag. For
several, a matrix with one row per `alpha` and one column per lag.

## Details

- geometric: `alpha^l`

- binomial: `(1 - l / W)^(1 / alpha - 1)`

Higher `alpha` means longer carryover in both, but the same `alpha`
means different things under the two decay types. Binomial weights reach
zero at the end of the window, so `max_lag` bounds the carryover.

Inside the model Meridian normalizes the weights to sum to 1
(`normalize = TRUE`). Its adstock decay chart,
[`plot_adstock_decay()`](https://roeh-marketing.github.io/meridianR/reference/plot_adstock_decay.md),
shows them relative to lag 0 (`normalize = FALSE`, the default here).

## See also

[`implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md),
[`hill_saturation()`](https://roeh-marketing.github.io/meridianR/reference/hill_saturation.md)

## Examples

``` r
adstock_weights(0.5)
#>      lag_0      lag_1      lag_2      lag_3      lag_4      lag_5      lag_6 
#> 1.00000000 0.50000000 0.25000000 0.12500000 0.06250000 0.03125000 0.01562500 
#>      lag_7      lag_8 
#> 0.00781250 0.00390625 
adstock_weights(c(0.3, 0.7), max_lag = 4, decay = "binomial")
#>      lag_0     lag_1     lag_2    lag_3      lag_4
#> [1,]     1 0.5941234 0.3036358 0.117889 0.02339214
#> [2,]     1 0.9087975 0.8033818 0.675234 0.50169691
```
