# The prior workbench and reproducible code

## What `run_prior_workbench()` does

```r
run_prior_workbench()              # starts with the simulated sales data
run_prior_workbench(data = my_df)  # or any long-format data frame
```

- A local Shiny app (install `shiny` first). It never runs MCMC.
- The user maps columns (KPI, time, geo, population, media, spend, controls) or
  uploads a CSV.
- It sets a Beta contribution prior per channel (`prior_beta()` a and b values in
  media-column order), `max_lag`, the number of prior draws and a seed.
- "Run prior check" builds the model, calls `sample_prior()`, and shows the
  outcome-level check (`plot_prior_predictive()`), the expanded priors
  (`prior_table()` on the model) and generated R code.
- The note in the app is the same caveat as in `prior-checks.md`: the outcome
  interval excludes observation-level likelihood noise.

## The generated code

It looks like this and assumes a data frame called `data`:

```r
input <- as_meridian_input(data, kpi = "conversions", time = "week", geo = "region",
  population = "population", media = c("tv_impressions", "search_clicks"),
  media_spend = c("tv_spend", "search_spend"), media_channels = c("TV", "Search"),
  controls = c("price_index"))
prior <- prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
spec <- model_spec(media_prior_type = "contribution", prior = prior, max_lag = 8)
mmm <- meridian_model(input, spec)
sample_prior(mmm, n_draws = 500, seed = 2025)
plot_prior_predictive(mmm)
```

## Turning a reviewed configuration into a project script

The user has reviewed a configuration in the app, or describes one in words. If
the choices fit a `meridian_config()` (paid media, controls, priors, model
options), build one and call `config_code()`; see `config-to-code.md`.
Otherwise write a script by hand that:

1. Starts with `reticulate::use_virtualenv("r-meridian", required = TRUE)` and
   `library(meridianR)`.
2. Defines `data` explicitly: `data <- sales`, or read the user's file with a path
   they confirm.
3. Keeps the reviewed choices exactly: column mapping, channel order, prior
   values, `max_lag`, seed. Per-channel prior vectors follow `media_channels`.
4. Inspects the effective priors with `prior_table(mmm)` and repeats the prior
   check before fitting.
5. Adds fitting and diagnostics from `fit-and-compare.md`, and records
   `meridian_version()` for reproducibility.

```r
reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)

data <- sales
meridian_version()

input <- as_meridian_input(
  data,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = c("tv_impressions", "search_clicks"),
  media_spend    = c("tv_spend", "search_spend"),
  media_channels = c("TV", "Search"),
  controls       = "price_index"
)
prior <- prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
spec <- model_spec(media_prior_type = "contribution", prior = prior, max_lag = 8, knots = 10)

mmm <- meridian_model(input, spec)
prior_table(mmm, fields = c("contribution_m", "alpha_m", "ec_m"))
sample_prior(mmm, n_draws = 500, seed = 2025)
plot_prior_predictive(mmm)

fit(mmm, n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 1000, seed = 2025)
rhat_summary(mmm)
summary(mmm)
save_model(mmm, "mmm.binpb")
```

- The app leaves `knots` at Meridian's default (one per time period for geo
  models). Suggest setting it (for example `knots = 10`) and say why.
- From beliefs stated in words ("TV drives 10 to 15%, Search about 5%"), build a
  contribution prior and show its interval with `qbeta()` so the user can confirm
  it (see `priors.md`).
