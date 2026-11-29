# The prior workbench

## What `run_prior_workbench()` does

```r
cfg <- run_prior_workbench()                         # simulated sales data
cfg <- run_prior_workbench(data = my_df)             # any long-format data frame
cfg <- run_prior_workbench(learn = TRUE)             # with explanations
cfg <- run_prior_workbench(config = "mmm-config.yml") # continue a saved setup
```

- A local Shiny app (it needs `shiny` and `bslib`). It never runs MCMC.
- **Data:** the user maps the columns and fills a channel table, one row per
  channel (label, media column, spend column). They can also upload a CSV. The
  tab reports mapping problems.
- **Model:** `media_prior_type`, `max_lag`, adstock decay (global or per
  channel), `hill_before_adstock`, `knots` and advanced options. Only options
  that differ from Meridian's defaults are recorded.
- **Priors:** one card per field (the active effect-size field, `alpha_m`,
  `ec_m`, `slope_m`, and optionally `eta_m` and `sigma`). Each card is shared or
  per channel, with live densities against Meridian's defaults. It notes what
  Meridian will do, such as replacing the default ROI prior for a non-revenue
  KPI, or raising an error for the default mROI prior.
- **Curves:** `plot_implied_adstock()` and `plot_implied_hill()` for the current
  priors, with the observed media levels.
- **Prior check:** `sample_prior()`, `prior_metrics()` (share of KPI and ROI by
  channel), `plot_prior_predictive()`, and `prior_table(compare = TRUE)`. The
  first check starts Python. The noise caveat from `prior-checks.md` is always
  shown.
- **Scenarios:** save, switch and delete named scenarios, and compare their prior
  share of KPI and ROI.
- **Code:** the `config_code()` script, the configuration, downloads (`.R`,
  `.yml`, `.json`), and the fit settings for the script.
- **Done** (or closing the browser) returns a `meridian_config()` of the saved
  scenarios.
- **Learn mode** explains each tab. With `sales` it marks the simulation values.
  Only the adstock rate is directly comparable, and only under geometric decay.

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
  scenario to the configuration with `config_scenario()`, so the app and the
  script stay in step. Show the new prior's interval (`prior_density()` or
  `qbeta()`) and record where the numbers came from in `notes`.
- For reach and frequency, organic media or non-media treatments, which
  configurations don't cover yet, write the `as_meridian_input()` call by hand.
