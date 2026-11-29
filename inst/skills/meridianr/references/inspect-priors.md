# Inspecting priors

## Configured vs. effective priors

```r
prior <- prior_distribution(alpha_m = prior_beta(1, 3))
prior_table(prior)                                   # what you configured

mmm <- meridian_model(input, model_spec(prior = prior, max_lag = 8, knots = 10))
prior_table(mmm, fields = c("roi_m", "alpha_m", "ec_m", "sigma"))   # what Meridian will sample
```

- `prior_table()` returns one row per field: `parameter`, `distribution`, and
  `parameters` (a named list-column, so per-channel vectors stay intact).
- On a `meridian_prior` it shows the configuration. On a `meridian_model` it
  shows `prior_broadcast`, the priors after Meridian expands them to one per
  channel, geo or knot and applies data-dependent rules.
- Always inspect the model's table before trusting "the defaults". It can differ
  from the configuration in the ways below.
- `prior_table(mmm, compare = TRUE)` adds the configured prior
  (`configured_distribution`, `configured_parameters`), a `changed` flag, and a
  `note` explaining the change.

## Non-revenue KPIs: the ROI prior is replaced

Meridian replaces `roi_m` and `roi_rf` when all of these hold:

- `kpi_type` is `"non_revenue"` and there is no `revenue_per_kpi`;
- every paid channel uses `media_prior_type = "roi"` (and `rf_prior_type`, if
  there are R&F channels);
- the ROI priors are Meridian's defaults.

It then warns that you should consider setting custom (ROI) priors, and uses a
LogNormal derived from a total media contribution prior with mean 0.4 and sd 0.2:

- `roi_mean = 0.4 * sum(kpi) / sum(spend)`
- `roi_sd = 0.2 * sum(kpi) / sqrt(sum(spend_per_channel^2))`
- `sigma = sqrt(log(roi_sd^2 / roi_mean^2 + 1))`, `mu = log(roi_mean) - sigma^2 / 2`

For the bundled `sales` data this gives LogNormal(-3.77, 0.59), a median of about
0.023 conversions per dollar, instead of LogNormal(0.2, 0.9). Preview it without
building a model:

```r
roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")])
```

To avoid the rule, set `roi_m` explicitly (the function above is a reasonable
starting point) or use a contribution prior.

## National models

For a national model Meridian fixes the geo-level priors
(`tau_g_excl_baseline`, `eta_*`, `xi_*`) at zero and warns.
`prior_table(mmm, compare = TRUE)` marks them as changed.

## Configurations Meridian rejects

For a non-revenue KPI without `revenue_per_kpi`, Meridian raises an error:

- if only some paid channels use the default ROI prior, for example `roi_m` is
  left at its default while `rf_prior_type` is not `"roi"`. Set `roi_m`
  explicitly.
- if `media_prior_type = "mroi"` and `mroi_m` is left at its default. Set
  `mroi_m`.

## Baseline knots

With `knots = NULL`, a geo model gets one knot per time period (104 for `sales`).
Check what the model uses:

```r
reticulate::py_to_r(mmm$knot_info$n_knots)
```

## Prior draws

After `sample_prior()`, `model_draws()` returns tidy draws for any variable, with
`chain`, `draw`, coordinate columns such as `media_channel`, and `value`:

```r
sample_prior(mmm, n_draws = 500, seed = 2025)
alpha_prior <- model_draws(mmm, "alpha_m", group = "prior")
```

`plot_prior_posterior()` needs both prior and posterior draws, so use it after
fitting (see `fit-and-compare.md`).
