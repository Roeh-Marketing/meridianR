---
name: meridianr
description: Build, configure and check Google Meridian marketing mix models (MMM) from R with the meridianR package. Use when writing or reviewing R code that calls meridianR or Meridian through reticulate, including mapping a geo-by-time data frame with as_meridian_input(), choosing priors with prior_distribution() and the prior_*() constructors, setting model_spec() options (adstock, Hill saturation, media_prior_type, knots), inspecting configured or effective priors with prior_table(), running prior-only checks with sample_prior(), prior_predictive() and plot_prior_predictive() before any MCMC, explaining what a prior predictive interval does and does not include, fitting models and comparing prior scenarios, or turning a configuration reviewed in run_prior_workbench() (which returns a meridian_config) into a reproducible R script. Also full-funnel (two-stage) models with a mediator such as branded search, using funnel_config() and the indirect/remaining ROI split from full_funnel_analyzer().
license: MIT
compatibility: Requires the meridianR R package with Python 3.11-3.13 and Google Meridian 1.7.1-2.2.1 (install_meridian() provisions both). Examples use the simulated sales data bundled with meridianR.
metadata:
  package: meridianR
---

# meridianR

meridianR wraps Google's Meridian (a Python library for Bayesian marketing mix
modeling) through reticulate. Data, priors, and model settings are written in
R; Meridian runs the model in Python.

## Rules

1. **Bind Python first.** In a fresh session, run
   `reticulate::use_virtualenv("r-meridian", required = TRUE)` before anything
   touches Python, or `use_meridian_env("path/to/.venv")` when Meridian lives in
   another environment (such as a uv `.venv`). reticulate binds one interpreter
   per session; if the wrong one started, restart R instead of retrying.
2. **Use exported functions.** Never call `meridianR:::` internals. If no wrapper
   exists, use the `meridian` module handle (for example `meridian$constants`),
   the package's documented escape hatch.
3. **Sampling changes the model in place.** `sample_prior()`,
   `sample_posterior()` and `fit()` add draws to the model object and return it
   invisibly. Build a new `meridian_model()` for each scenario.
4. **Check priors before fitting.** Prior shapes and the adstock and Hill
   curves they imply need no Python (`plot_prior_density()`,
   `plot_implied_adstock()`, `plot_implied_hill()`). Outcome and channel checks
   need only `sample_prior()`, which takes seconds; MCMC takes minutes. Priors
   often drive ROI and contribution more than the data do.
5. **Describe the outcome interval correctly.** When you show
   `plot_prior_predictive()` or `prior_predictive()` results, say: "The interval
   represents uncertainty in the expected outcome across prior parameter draws
   and excludes observation-level likelihood noise." Do not call it a forecast
   interval or a posterior predictive check.
6. **Mind the units.** ROI, mROI and contribution priors are in business units.
   Most other priors are on Meridian's internal scaled-KPI scale, and Hill `ec`
   is in channel-median media units.
7. **Mind the version.** Supported Meridian releases are 1.7.1 to 2.2.1. Check
   `meridian_version()` when behavior differs from these notes.
8. **Full funnel needs paired stages.** `full_funnel_analyzer()` needs
   Meridian 2.2 or later and both stages fitted with the same chains and draws.
   Set the mediator's `contribution_om` prior explicitly: Meridian's default
   says it drives about 1% of the KPI.

## Topics

| Task | Read |
|---|---|
| Install Meridian, bind Python, choose a backend, versions, warnings | [references/setup.md](references/setup.md) |
| Map a data frame into Meridian input data, and choose controls with a causal map | [references/data-input.md](references/data-input.md) |
| Choose priors and model options (adstock, Hill, knots, prior types) | [references/priors.md](references/priors.md) |
| See which priors the model will actually use, and why they can differ | [references/inspect-priors.md](references/inspect-priors.md) |
| Picture adstock and Hill priors as curves, without Python | [references/curves.md](references/curves.md) |
| Run prior-only checks and explain the outcome interval | [references/prior-checks.md](references/prior-checks.md) |
| Fit, diagnose, and compare prior scenarios | [references/fit-and-compare.md](references/fit-and-compare.md) |
| Record scenarios as a configuration and turn it into a script | [references/config-to-code.md](references/config-to-code.md) |
| Use the workbench app, or work from the configuration it returns | [references/workbench.md](references/workbench.md) |
| Model a mediator such as branded search in two stages and split ROI into indirect and remaining parts | [references/full-funnel.md](references/full-funnel.md) |

## Minimal workflow

```r
reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)

input <- as_meridian_input(
  sales,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = c("tv_impressions", "search_clicks"),
  media_spend    = c("tv_spend", "search_spend"),
  media_channels = c("TV", "Search"),
  controls       = "price_index"
)

spec <- model_spec(
  max_lag          = 8,
  knots            = 10,
  media_prior_type = "contribution",
  prior            = prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
)

mmm <- meridian_model(input, spec)
prior_table(mmm, compare = TRUE)   # effective priors, and what Meridian changed

# Prior-only check: seconds, no MCMC.
sample_prior(mmm, n_draws = 500, seed = 2025)
prior_metrics(mmm)                 # prior ROI and % contribution by channel
plot_prior_predictive(mmm)

# Fit once the priors look sensible.
fit(mmm, n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 1000, seed = 2025)
rhat_summary(mmm)
plot_roi(mmm)
```
