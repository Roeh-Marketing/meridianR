# Mapping your data

Every Meridian model starts from an `InputData` object. meridianR builds
one from an ordinary R data frame with
[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md).
This article covers the shape Meridian expects, how to map paid media
without swapping channels, what the KPI type does to ROI, and how to add
reach and frequency, organic media and non-media treatments.

``` r

reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)
```

## The shape Meridian expects

Meridian reads **long-format** data: one row per geo and time period, or
one row per time period for a national model. The columns hold the KPI,
the population of each geo, the media execution and spend for each
channel, and any controls.

The bundled `sales` data is already in this shape: 4 regions by 104
weeks, with weekly conversions, TV and Search spend and execution, and a
price index.

``` r

str(sales)
#> 'data.frame': 416 obs. of 9 variables:
#>  $ region        : chr  "East" "East" "East" "East" ...
#>  $ week          : Date, format: "2021-01-04" "2021-01-11" ...
#>  $ conversions   : num  824 852 861 894 901 918 926 950 954 977 ...
#>  $ population    : num  3100000 3100000 3100000 3100000 3100000 ...
#>  $ tv_spend      : num  22320 14542 10460 6455 4588 ...
#>  $ tv_impressions: num  1613372 801613 711977 483879 280234 ...
#>  $ search_spend  : num  5027 5347 5442 6917 5732 ...
#>  $ search_clicks : num  66323 66987 74106 89758 83423 ...
#>  $ price_index   : num  107.7 96 102.6 94.4 98.3 ...
```

If your data are wide (one column per geo, say), reshape them first, for
example with
[`tidyr::pivot_longer()`](https://tidyr.tidyverse.org/reference/pivot_longer.html).
Time columns can be `Date`s; they are converted to ISO-8601 strings for
Meridian.

## Paid media in one call

``` r

channels <- data.frame(
  channel = c("TV", "Search"),
  media   = c("tv_impressions", "search_clicks"),
  spend   = c("tv_spend", "search_spend")
)

input <- as_meridian_input(
  sales,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = channels$media,
  media_spend    = channels$spend,
  media_channels = channels$channel,
  controls       = "price_index"
)
input
```

Print the result and check the channels, geos and time range before
going further.

A few things to know about the paid-media arguments:

- **They are matched by position.** The i-th `media` column is the
  execution metric for the i-th `media_spend` column, labelled by the
  i-th `media_channels` entry. Building all three from one table, as
  above, means a reordering cannot silently swap TV’s impressions with
  Search’s spend.
- **Channel order matters later.** The order here is the order Meridian
  uses everywhere else, including per-channel prior vectors such as
  `prior_beta(c(3, 2), c(20, 30))`, where 3 and 20 belong to TV.
- **Execution vs. spend.** Hill saturation works on the execution metric
  (impressions, clicks); ROI divides by spend. If you only have spend,
  omit `media` and spend is used as the exposure metric too.
- **Labels.** `media_channels` defaults to the spend column names.
  Readable labels make every later table and plot easier to read.

## KPI type and what ROI means

`kpi_type` is `"non_revenue"` (the default) or `"revenue"`, and it
decides the units of ROI:

- For a **revenue** KPI, ROI is revenue per unit of spend.
- For a **non-revenue** KPI such as conversions, ROI is KPI units per
  unit of spend: about 0.02 conversions per dollar for `sales`. These
  are small numbers.
- `revenue_per_kpi = "<column>"` converts a non-revenue KPI to revenue,
  so ROI is in currency per currency again.

``` r

sales$value_per_conversion <- 45   # illustrative: average revenue per conversion

input_revenue <- as_meridian_input(
  sales,
  kpi             = "conversions",
  time            = "week",
  geo             = "region",
  population      = "population",
  media           = channels$media,
  media_spend     = channels$spend,
  media_channels  = channels$channel,
  controls        = "price_index",
  revenue_per_kpi = "value_per_conversion"
)
```

Meridian’s default ROI prior is written for revenue. For a non-revenue
KPI without `revenue_per_kpi` it replaces that prior with a prior on
each channel’s total media contribution. A contribution prior (“TV
drives 10 to 15% of conversions”) is often the easiest to set for such a
KPI; see
[`vignette("choosing-priors")`](https://roeh-marketing.github.io/meridianR/articles/choosing-priors.md)
and [Prior checks before
fitting](https://roeh-marketing.github.io/meridianR/articles/prior-checks.md)
for how to see which prior Meridian actually uses.

## Other channel types

`sales` only has paid media with spend. Meridian supports three more
kinds of input, each added with its own arguments. The examples below
add illustrative columns to `sales` so the calls are complete.

| Argument(s) | Meaning |
|----|----|
| `reach`, `frequency`, `rf_spend`, `rf_channels` | Paid reach-and-frequency channels |
| `organic_media` | Unpaid media (no spend) |
| `non_media_treatments` | Treatments such as promotions or price |
| `national = TRUE` | Single-geo data |

### Reach and frequency

For channels where you know reach and average frequency (often video or
social), give each as a column, with the channel’s spend. As with paid
media, the vectors are matched by position.

``` r

panel <- sales
panel$video_reach     <- 1e5      # people reached that week
panel$video_frequency <- 2.4      # average exposures per person reached
panel$video_spend     <- 8000

input_rf <- as_meridian_input(
  panel,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = channels$media,
  media_spend    = channels$spend,
  media_channels = channels$channel,
  reach          = "video_reach",
  frequency      = "video_frequency",
  rf_spend       = "video_spend",
  rf_channels    = "Video",
  controls       = "price_index"
)
```

R&F channels get their own priors (for example `roi_rf` and `alpha_rf`)
and their own prior type, `model_spec(rf_prior_type = )`.
[`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)
lists them.

### Organic media

Organic media are channels with execution but no spend, such as email
sends or social posts. They have carryover and saturation like paid
media but no ROI.

``` r

panel$newsletter_sends <- 2e4

input_organic <- as_meridian_input(
  panel,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = channels$media,
  media_spend    = channels$spend,
  media_channels = channels$channel,
  organic_media  = "newsletter_sends",
  controls       = "price_index"
)
```

### Non-media treatments

Non-media treatments are things you control, such as promotions or price
changes, whose effect you want to estimate (unlike controls, which you
only want to adjust for).

``` r

panel$promo <- as.integer(format(panel$week, "%m") %in% c("11", "12"))

input_treatment <- as_meridian_input(
  panel,
  kpi                  = "conversions",
  time                 = "week",
  geo                  = "region",
  population           = "population",
  media                = channels$media,
  media_spend          = channels$spend,
  media_channels       = channels$channel,
  non_media_treatments = "promo",
  controls             = "price_index"
)
```

### National data

For a single-geo model, pass `national = TRUE`. If the data have no geo
column or no population column, a constant one is added.

``` r

national <- aggregate(
  cbind(conversions, tv_spend, tv_impressions, search_spend, search_clicks) ~ week,
  data = sales, FUN = sum
)

input_national <- as_meridian_input(
  national,
  kpi            = "conversions",
  time           = "week",
  media          = channels$media,
  media_spend    = channels$spend,
  media_channels = channels$channel,
  national       = TRUE
)
```

## Lower-level builders

[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md)
covers most cases. Two lower-level routes are available when it doesn’t:

- **The fluent builder**,
  [`input_data_builder()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  with the
  [`with_kpi()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md),
  [`with_population()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md),
  [`with_controls()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md),
  [`with_media()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md),
  [`with_reach()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md),
  [`with_organic_media()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md),
  [`with_non_media_treatments()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  and
  [`with_revenue_per_kpi()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  verbs, finished with
  [`build_input_data()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md).
  Use it when components come from different data frames.

  ``` r

  input <- input_data_builder("non_revenue", geo = "region", time = "week") |>
    with_kpi(sales, kpi_col = "conversions") |>
    with_population(sales) |>
    with_controls(sales, control_cols = "price_index") |>
    with_media(sales,
      media_cols       = c("tv_impressions", "search_clicks"),
      media_spend_cols = c("tv_spend", "search_spend"),
      media_channels   = c("TV", "Search")) |>
    build_input_data()
  ```

- **Meridian’s own loaders**,
  [`csv_loader()`](https://roeh-marketing.github.io/meridianR/reference/csv_loader.md)
  or
  [`data_frame_loader()`](https://roeh-marketing.github.io/meridianR/reference/csv_loader.md)
  with
  [`coord_to_columns()`](https://roeh-marketing.github.io/meridianR/reference/coord_to_columns.md),
  then
  [`load_input_data()`](https://roeh-marketing.github.io/meridianR/reference/load_input_data.md).
  These are faithful bindings to Meridian’s Python loaders.

## Next steps

- The [prior
  workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md)
  maps the same columns in a point-and-click Data tab.
- [Configurations and reproducible
  scripts](https://roeh-marketing.github.io/meridianR/articles/configurations.md)
  records the mapping in a
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  so the script can be regenerated.
- [Prior checks before
  fitting](https://roeh-marketing.github.io/meridianR/articles/prior-checks.md)
  is the next step once the input is built.
