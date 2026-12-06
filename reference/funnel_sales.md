# Simulated weekly data for full-funnel modelling

A simulated geo-level panel for demonstrating full-funnel (two-stage)
models: weekly conversions, branded search volume and three paid
channels across six regions over two years. Branded search volume
(`bgqv`) is both a mediator for Video (Video builds brand interest,
people search for the brand, then convert) and a confounder for Search
(Search spend follows brand interest). Single-stage models misattribute
these effects; see
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
and
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md).
It is **not** real data.

## Usage

``` r
funnel_sales
```

## Format

A data frame with 624 rows (6 regions x 104 weeks) and 13 columns:

- geo:

  Geo identifier, "Region1" to "Region6".

- week:

  Week start date (a `Date`).

- population:

  Region population, constant over time.

- conversions:

  Weekly KPI (conversions).

- revenue_per_conversion:

  Revenue per conversion (constant 40).

- bgqv:

  Branded search volume: the mediator.

- generic_gqv:

  Generic (category) search volume: a control.

- video_impressions,video_spend:

  Video impressions and spend (upper funnel).

- search_clicks,search_spend:

  Search clicks and spend (lower funnel).

- social_impressions,social_spend:

  Social impressions and spend.

## Source

Simulated; see `data-raw/funnel_sales.R`.

## Details

The true effects, computed from noiseless counterfactuals, are attached
as `attr(funnel_sales, "truth")`, a list with

- effects:

  A data frame of incremental conversions per channel split into
  `direct` and `indirect` (through branded search), their `total`, and
  the matching ROIs (`roi_total`, `roi_direct`, `roi_indirect`).

- params:

  The simulation's adstock, Hill and effect-size parameters.

- bgqv_share:

  The share of conversions driven by branded search.

- revenue_per_conversion:

  Revenue per conversion used for ROI (40).

## Examples

``` r
head(funnel_sales)
#>       geo       week population conversions revenue_per_conversion  bgqv
#> 1 Region1 2022-01-03      8e+06        4681                     40 19838
#> 2 Region1 2022-01-10      8e+06        5402                     40 22288
#> 3 Region1 2022-01-17      8e+06        5974                     40 26002
#> 4 Region1 2022-01-24      8e+06        6175                     40 27714
#> 5 Region1 2022-01-31      8e+06        6203                     40 30170
#> 6 Region1 2022-02-07      8e+06        6489                     40 31077
#>   generic_gqv video_impressions video_spend search_clicks search_spend
#> 1       42504           6230365    48351.39         14160      9696.82
#> 2       42469           9286274    70368.84         17949     12361.45
#> 3       45262           6540046    49315.03         27713     21819.57
#> 4       47580          11678829   112941.34         24861     17966.80
#> 5       46536                 0        0.00         42188     27502.29
#> 6       46253                 0        0.00         32386     21380.60
#>   social_impressions social_spend
#> 1            2435495     13176.86
#> 2            5611087     26911.07
#> 3            6255019     29991.35
#> 4            3870365     19302.98
#> 5            5351034     30076.81
#> 6            3023148     15622.47
attr(funnel_sales, "truth")$effects
#>   channel    direct indirect     total roi_total roi_direct roi_indirect
#> 1   Video  17377.51 104085.4 121462.87 0.4197009 0.06004595    0.3596549
#> 2  Search 194174.17      0.0 194174.17 1.1513703 1.15137029    0.0000000
#> 3  Social  91936.89      0.0  91936.89 0.5621952 0.56219518    0.0000000
```
