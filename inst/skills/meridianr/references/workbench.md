# The prior workbench

## What `run_prior_workbench()` does

```r
cfg <- run_prior_workbench()                         # simulated sales data
cfg <- run_prior_workbench(data = my_df)             # any long-format data frame
cfg <- run_prior_workbench(learn = TRUE)             # with explanations
cfg <- run_prior_workbench(config = "mmm-config.yml") # continue a saved setup
ff  <- run_prior_workbench(funnel = TRUE)            # full funnel, on funnel_sales
```

- A local Shiny app (it needs `shiny` and `bslib`). It never runs MCMC.
- **Data:** the user maps the columns and fills a channel table, one row per
  channel (label, media column, spend column). They can also upload a CSV. The
  tab reports mapping problems.
- **Priors** is a guided five-step flow. It sets the shape of the response before its size, because Meridian turns an ROI or contribution prior into a media coefficient through the adstock and Hill curves:
  1. **Carryover:** `max_lag`, decay type (global or per channel) and `alpha_m`, next to `plot_implied_adstock()`.
  2. **Saturation:** `hill_before_adstock`, `ec_m` and `slope_m`, next to `plot_implied_hill()` with the observed media levels.
  3. **Effect size:** `media_prior_type` and its prior (`roi_m`, `mroi_m`, `contribution_m` or `beta_m`), with notes on what Meridian will do, such as replacing the default ROI prior for a non-revenue KPI or raising an error for the default mROI prior.
  4. **Baseline & noise:** `knots`, `enable_aks`, `media_effects_dist`, `unique_sigma_for_each_geo`, `eta_m` and `sigma`.
  5. **Review & save:** the scenario as it will appear in the configuration, notes, and saving under a new name or updating the selected scenario.

  Each prior card is shared or per channel, with densities against Meridian's defaults. Only options that differ from Meridian's defaults are recorded.
- **Prior check:** `sample_prior()`, `prior_metrics()` (share of KPI and ROI by
  channel), `plot_prior_predictive()`, and `prior_table(compare = TRUE)`. The
  first check starts Python. The noise caveat from `prior-checks.md` is always
  shown.
- **Compare:** pick up to five saved scenarios and overlay their prior densities,
  carryover and saturation curves, prior check (share of KPI and ROI), and a
  table of the priors in use. Colours stay with each scenario.
- **Code:** the `config_code()` script, the configuration, downloads (`.R`,
  `.yml`, `.json`), and the fit settings for the script.
- **Done** (or closing the browser) returns a `meridian_config()` of the saved
  scenarios.
- **Learn mode** explains each tab. With `sales` it marks the simulation values.
  Only the adstock rate is directly comparable, and only under geometric decay.

## Full-funnel mode

Started with `funnel = TRUE`, a `funnel_config()`, or "Full funnel" on the Data
tab (data with a column such as `bgqv` starts in it). See `full-funnel.md` for
the model itself.

- **Data:** also the mediator column, the Stage 1 channels (the upper-funnel
  channels that drive the mediator) and the Stage 1 controls.
- **Priors:** a stage switch above the steps. Stage 1 edits the mediator model,
  Stage 2 the KPI model; each keeps its own options and priors. Stage 2 adds a
  **3b Mediator** step: `organic_media_prior_type`, `alpha_om` and
  `contribution_om` (or `beta_om`), next to `plot_implied_funnel_adstock()`.
  The mediator's linear effect is set automatically.
- **Prior check:** both stages, each with its own metrics, outcome check and
  effective priors, plus the prior ROI split into indirect, remaining and total
  (`full_funnel_roi(use_posterior = FALSE)`, Meridian 2.2 or later).
- **Compare:** a stage switch for the Priors, Carryover, Saturation, Prior check
  and Table views, and a **Compounded carryover** view.
- **Done** returns a `funnel_config()` whose scenarios are `funnel_scenario()`s.
  Switching the model type in the app starts a fresh scenario list.
- **Learn mode** with `funnel_sales` marks the simulation values for each stage
  and the mediator (`alpha_om` 0.3, a 27% share of conversions).

## Turning the result into a project script

The returned configuration is the reviewed setup. Don't retype it:

```r
cfg
write_config(cfg, "mmm-config.yml")    # plain text, for version control
writeLines(config_code(cfg), "mmm.R")  # the same script as the Code tab
```

Then follow `config-to-code.md`. Confirm the channel mapping and the selected
scenario with the user, run the prior-check section, and explain it (see
`prior-checks.md`) before fitting. Edit `data_source` (or pass `data_expr` to
`config_code()`) when the data came from an uploaded file: the script can't
know where that file lives.

- The app leaves `knots` at Meridian's default unless the user changed it. For
  geo models that is one knot per period, so suggest a value such as 10 and say
  why.
- When the user describes changes in words ("make TV's share 10 to 15%"), add a
  scenario to the configuration with `config_scenario()` (or, for a full
  funnel, `funnel_scenario()` with one per stage), so the app and the script
  stay in step. Show the new prior's interval (`prior_density()` or `qbeta()`)
  and record where the numbers came from in `notes`.
- For a full-funnel configuration the script fits both stages with the same
  chains and draws and ends with `full_funnel_roi()`. Run Stage 1's
  `rhat_summary()` before trusting the split.
- For reach and frequency or non-media treatments, which configurations don't
  cover yet, write the `as_meridian_input()` call by hand.
