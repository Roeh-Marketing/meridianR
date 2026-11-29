# Priors and model options

## Building priors

`prior_distribution()` takes named priors. Fields you omit keep Meridian's
default. Constructors:

| Constructor | Parameters |
|---|---|
| `prior_lognormal()` | `loc`, `scale` (log scale) |
| `prior_normal()` | `loc`, `scale` |
| `prior_halfnormal()` | `scale` |
| `prior_truncated_normal()` | `loc`, `scale`, `low`, `high` |
| `prior_uniform()` | `low`, `high` |
| `prior_beta()` | `concentration1` (a), `concentration0` (b); mean a / (a + b) |
| `prior_deterministic()` | `loc` (a fixed value) |

- A scalar parameter applies to every channel. A vector gives one prior per
  channel, **in channel order** (the order of `media_channels`). Naming the
  values, as in `prior_beta(c(TV = 3, Search = 2), 20)`, documents the mapping;
  Meridian still receives them in the order given.
- The constructors return pure-R `meridian_dist` objects, so they print, plot
  and save without Python. `prior_distribution()` converts them for Meridian;
  `as_tfd()` does that conversion on its own.
- `prior_fields()` lists every field below with its role, support and default,
  without Python.

```r
prior_distribution(alpha_m = prior_beta(1, 3))              # short carryover, all channels
prior_distribution(alpha_m = prior_beta(c(3, 2), c(3, 4)))  # TV Beta(3, 3), Search Beta(2, 4)
prior_distribution(
  ec_m    = prior_truncated_normal(loc = 1, scale = 0.5, low = 0.1, high = 5),
  slope_m = prior_lognormal(0.7, 0.4)                       # allow S-shaped Hill curves
)
```

## Field names

Suffixes: `_m` paid media, `_rf` paid reach and frequency, `_om` organic media,
`_orf` organic reach and frequency, `_c` controls, `_n` non-media treatments.

| Field(s) | Meaning | Meridian default |
|---|---|---|
| `roi_m`, `roi_rf` | ROI | LogNormal(0.2, 0.9) |
| `mroi_m`, `mroi_rf` | Marginal ROI | LogNormal(0, 0.5) |
| `contribution_m`, `_rf`, `_om`, `_orf` | Share of KPI driven by the channel | Beta(1, 99) |
| `contribution_n` | Share of KPI from a non-media treatment | TruncatedNormal(0, 0.1, -1, 1) |
| `beta_m`, `_rf`, `_om`, `_orf` | Raw media coefficient | HalfNormal(5) |
| `alpha_m`, `_rf`, `_om`, `_orf` | Adstock decay rate, 0 to 1 | Uniform(0, 1) |
| `ec_m`, `ec_om` | Hill half-saturation point | TruncatedNormal(0.8, 0.8, 0.1, 10) |
| `ec_rf`, `ec_orf` | Hill half-saturation point | LogNormal(0.7, 0.4) shifted by 0.1 |
| `slope_m`, `slope_om` | Hill slope | Deterministic(1) |
| `slope_rf`, `slope_orf` | Hill slope | LogNormal(0.7, 0.4) |
| `eta_m`, `_rf`, `_om`, `_orf` | Geo-to-geo variation of the media effect | HalfNormal(1) |
| `gamma_c`, `gamma_n` | Control and treatment effects | Normal(0, 5) |
| `xi_c`, `xi_n` | Their geo-to-geo variation | HalfNormal(5) |
| `knot_values` | Time-varying baseline | Normal(0, 5) |
| `tau_g_excl_baseline` | Geo intercepts relative to the baseline geo | Normal(0, 5) |
| `sigma` | Residual noise | HalfNormal(5) |

## Only one effect-size prior is active per channel type

`model_spec(media_prior_type = )` chooses it (`rf_prior_type` does the same for
`_rf` fields):

| `media_prior_type` | Active field |
|---|---|
| `"roi"` (default) | `roi_m` |
| `"mroi"` | `mroi_m` |
| `"contribution"` | `contribution_m` |
| `"coefficient"` | `beta_m` |

Setting `contribution_m` without `media_prior_type = "contribution"` has no
effect.

## Units

- `roi_*` and `mroi_*`: outcome per unit of spend (see `data-input.md` for
  non-revenue KPIs).
- `contribution_*`: share of the KPI, 0 to 1. The default Beta(1, 99) has a mean
  of 1%, which is low for most channels, so set it when you use this prior type.
- `alpha_*`: 0 to 1; higher means longer carryover.
- `ec_*`: media units, where 1 is the channel's median population-scaled media
  level.
- `sigma`, `knot_values`, `gamma_*`, `tau_g_excl_baseline`: Meridian's internal
  scaled-KPI scale, which is why their defaults look generic.

Translate beliefs into a prior and check it in plain R before using it.
"TV drives roughly 10 to 15% of conversions" could be:

```r
3 / (3 + 20)                       # mean 0.13
qbeta(c(0.05, 0.95), 3, 20)        # 90% interval
contribution <- prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
prior_density(contribution)        # tidy densities
plot_prior_density(list(contribution_m = contribution))   # with Meridian's default dashed
prior_distribution(contribution_m = contribution)
```

## Model options (`model_spec()`)

| Argument | Meaning |
|---|---|
| `max_lag` | Weeks (periods) of carryover considered; default 8 |
| `adstock_decay_spec` | `"geometric"` (default), `"binomial"`, or a named list per channel, e.g. `list(TV = "binomial", Search = "geometric")` |
| `hill_before_adstock` | Apply saturation before carryover; default `FALSE` |
| `knots` | Baseline spline knots. Default: one per time period for geo models (flexible but slow to converge), 1 for national models. 5 to 20 is common for weekly data |
| `media_effects_dist` | `"log_normal"` (default) or `"normal"` |
| `unique_sigma_for_each_geo` | Separate residual noise per geo |
| `baseline_geo`, `holdout_id` | Baseline geo; held-out observations |
| `...` | Passed to Meridian's `ModelSpec`, e.g. `enable_aks = TRUE` |

## Adstock and Hill shapes

See `curves.md` for the formulas and for plotting what `alpha_m`, `ec_m` and
`slope_m` priors imply.
