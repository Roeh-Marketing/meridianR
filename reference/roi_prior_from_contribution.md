# ROI prior implied by a total media contribution prior

For a non-revenue KPI without `revenue_per_kpi`, when every paid channel
uses Meridian's default ROI prior, Meridian replaces `roi_m` with a
LogNormal derived from a prior on the share of the KPI driven by all
paid media (mean `p_mean`, standard deviation `p_sd`). This function
reproduces that calculation in R so you can see the effective prior
without building a model. It is also a reasonable way to set an ROI
prior yourself.

## Usage

``` r
roi_prior_from_contribution(kpi, spend, p_mean = 0.4, p_sd = 0.2, name = NULL)
```

## Arguments

- kpi:

  Numeric KPI values (all geos and times); they are summed.

- spend:

  Total spend per paid channel, or a data frame or matrix of spend
  columns (one per channel), which are summed by column.

- p_mean, p_sd:

  Mean and standard deviation of the share of the KPI driven by all paid
  media. Meridian uses 0.4 and 0.2.

- name:

  Optional distribution name.

## Value

A `meridian_dist` from
[`prior_lognormal()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md).

## Details

With `K = sum(kpi)` and per-channel total spend `s`:
`mean = p_mean * K / sum(s)`, `sd = p_sd * K / sqrt(sum(s^2))`,
`sigma = sqrt(log(sd^2 / mean^2 + 1))`, `mu = log(mean) - sigma^2 / 2`.

## See also

[`prior_table()`](https://roeh-marketing.github.io/meridianR/reference/prior_table.md)
with `compare = TRUE` to see the replacement in a model.

## Examples

``` r
roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")])
#> <meridian_dist> prior_lognormal(-3.76718576409319, 0.593850521192304)
```
