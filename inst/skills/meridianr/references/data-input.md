# Data input

## Shape

Long format: one row per geo and time period (one row per time period for a
national model). Columns for the KPI, population, media execution and spend, and
optional controls.

## `as_meridian_input()`

```r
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
input  # print to check channels, geos, and time range
```

- `media`, `media_spend` and `media_channels` are matched **by position**. The
  i-th media column is the execution metric for the i-th spend column. Build them
  from one table, as above, so a reordering cannot silently swap channels.
- The channel order here is the order Meridian uses everywhere else, including
  per-channel prior vectors.
- Omit `media` for a spend-based model; spend is then used as the exposure metric.
- `media_channels` defaults to the spend column names. Pass readable labels.
- Time columns can be dates; they are converted to ISO-8601 strings.

## KPI type and ROI units

- `kpi_type = "non_revenue"` (default) or `"revenue"`.
- `revenue_per_kpi = "<column>"` converts a non-revenue KPI to revenue, so ROI is
  in currency per currency.
- A non-revenue KPI **without** `revenue_per_kpi` measures ROI in KPI units per
  currency unit (for example, conversions per dollar: small numbers). Meridian
  then also replaces the default ROI prior; see `inspect-priors.md`. A
  contribution prior is often easier to set for such a KPI; see `priors.md`.

## Choose controls with a causal map

Don't add every available column as a control. A control that **confounds** a
channel (drives both its spend and the KPI) belongs in the model. A
**mediator** (caused by the channel, such as site visits) or a **collider**
biases the channel's effect. When the user asks which controls to include,
write the assumptions as a DAG and check them (needs the dagitty package):

```r
dag <- mmm_dag(
  kpi = "conversions", channels = c("TV", "Search"), controls = "price_index",
  TV ~ time, Search ~ time        # spend follows the season
)
check_controls(dag)               # valid / bad_controls / missing per channel
check_controls(dag, controls = c("price_index", "site_visits"))  # what-if
dagitty::adjustmentSets(dag, exposure = "TV", outcome = "conversions")
```

- A Meridian model conditions on every other channel, the controls, organic
  media and the time baseline (`time`, absorbed by the knots), so
  `check_controls()` checks that whole set per channel.
- Pass a `meridian_config()` or `funnel_config()` as the first argument to take
  the roles from it, and add only the assumptions as formulas. Mark unobserved
  causes with `latent =`.
- Ask the user for the arrows; don't invent them. Present the DAG as an
  assumption, and test its implications with `dagitty::localTests()` on
  per-capita data, noting that weekly autocorrelation makes the p-values rough.
- A variable that is a mediator for one channel and a confounder for another
  (branded search) can't be handled by one regression: see `full-funnel.md`.

## Other channel types

| Argument(s) | Meaning |
|---|---|
| `reach`, `frequency`, `rf_spend`, `rf_channels` | Paid reach-and-frequency channels |
| `organic_media` | Unpaid media (no spend) |
| `non_media_treatments` | Treatments such as promotions or price |
| `national = TRUE` | Single-geo data; a geo column and constant population are added when absent |

## Lower-level builders

- `input_data_builder()` with the `with_kpi()`, `with_population()`,
  `with_controls()`, `with_media()`, `with_reach()`, `with_organic_media()`,
  `with_non_media_treatments()` and `with_revenue_per_kpi()` verbs, then
  `build_input_data()`. Use it when components come from different data frames.
- `csv_loader()` or `data_frame_loader()` with `coord_to_columns()`, then
  `load_input_data()`, are faithful bindings to Meridian's own loaders.
