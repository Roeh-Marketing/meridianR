# Configurations and reproducible code

A `meridian_config()` records a model setup as plain R data: the column mapping,
one or more prior scenarios, and prior-check and fit settings. It can be printed
for review, saved as JSON or YAML, and turned into a script that only uses
exported meridianR functions. Building one needs no Python.

## Build, review, save

```r
cfg <- meridian_config(
  kpi = "conversions", time = "week", geo = "region", population = "population",
  channels = data.frame(
    channel = c("TV", "Search"),
    media   = c("tv_impressions", "search_clicks"),
    spend   = c("tv_spend", "search_spend")
  ),
  controls = "price_index",
  data_source = "package:sales",
  scenarios = list(
    default_priors = config_scenario(spec = list(max_lag = 8, knots = 10)),
    informed_contribution = config_scenario(
      spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
      priors = list(
        contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
      ),
      notes = "TV drives about 13% of conversions, Search about 6%"
    )
  ),
  selected = "informed_contribution",
  check = list(n_draws = 500, seed = 2025)
)
cfg                                  # readable summary for review
write_config(cfg, "mmm-config.yml")  # or .json; plain text for version control
cfg <- read_config("mmm-config.yml")
```

- `channels` has one row per paid media channel. Its row order is the channel
  order Meridian uses. `media` may be `NA` to use spend as exposure.
- Name per-channel prior values by channel. The configuration checks that the
  names match the channels, and the code puts the values in channel order.
- `config_scenario(spec = )` accepts `max_lag`, `adstock_decay_spec`,
  `hill_before_adstock`, `media_prior_type`, `rf_prior_type`, `knots`,
  `media_effects_dist`, `unique_sigma_for_each_geo`, `baseline_geo`,
  `enable_aks`, `saturation_spec` (`"hill"`, `"none"` or per channel),
  `organic_media_prior_type` and `population_scaled_controls`. Leave an option
  out to keep Meridian's default.
- Configurations cover paid media, organic media (`organic_media =`, named by
  column; their priors are the `*_om` fields), controls and `revenue_per_kpi`.
  For reach and frequency or non-media treatments, write the
  `as_meridian_input()` call by hand.
- Files are schema version 2; version 1 files still read.

## Full-funnel configurations

`funnel_config()` records a two-stage setup: the mediator column, the paid
channels, the Stage 1 channels (`mediator_channels`), controls for each stage,
and `funnel_scenario()`s holding one `config_scenario()` per stage. The
mediator is organic media with a linear effect in Stage 2, set automatically.
`check` and `fit` are shared, because the analysis pairs the stages' draws.

```r
ff_cfg <- funnel_config(
  kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
  channels = data.frame(channel = c("Video", "Search"), spend = c("video_spend", "search_spend")),
  mediator_channels = "Video",
  scenarios = list(base = funnel_scenario(
    kpi = config_scenario(priors = list(contribution_om = prior_beta(3, 7)))
  ))
)
write_config(ff_cfg, "full-funnel.yml")   # read_config() returns a funnel_config again
config_code(ff_cfg)                       # both stages, checks, fits, full_funnel_roi()
config_model(ff_cfg, funnel_sales)        # list(mediator = , kpi = )
```

Per-channel Stage 1 priors are named by the Stage 1 channels only. Errors say
which stage is invalid. See `full-funnel.md` for the priors that matter and how
to explain the results.

## Generate the script

```r
code <- config_code(cfg)                        # all scenarios
config_code(cfg, scenarios = "informed_contribution")
config_code(cfg, sections = c("data", "prior_check"))
config_code(cfg, data_expr = "read.csv('data/panel.csv')")
writeLines(code, "mmm.R")

mmm <- config_model(cfg, sales)                 # the selected scenario's unsampled model
```

The script binds Python, loads the data, builds the input, and writes one
`model_spec()` per scenario (a `variants` list when there are several). It then
runs prior checks (`prior_table(compare = TRUE)`, `sample_prior()`,
`prior_metrics()`, `plot_prior_predictive()` with the noise caveat as a
comment) and fitting and comparison code.

## Configuration fields and the calls they become

| Config field | Generated code |
|---|---|
| `data$source` `package:sales` / `file:<path>` / `object:<expr>` | `data <- meridianR::sales` / `read.csv("<path>")` / `data <- <expr>` |
| `data$kpi`, `time`, `geo`, `population`, `controls`, `revenue_per_kpi`, `kpi_type`, `national` | Same-named arguments of `as_meridian_input()` |
| `channels$channel`, `media`, `spend` | `media_channels`, `media`, `media_spend` |
| `scenarios$<name>$spec$<option>` | `model_spec(<option> = ...)` |
| `scenarios$<name>$priors$<field>` | `model_spec(prior = prior_distribution(<field> = prior_*(...)))` |
| `check$n_draws`, `check$seed` | `sample_prior(mmm, n_draws = , seed = )`; also `fit(prior_draws = )` |
| `check$confidence_level` | `prior_metrics()` and `plot_prior_predictive()` `confidence_level` |
| `fit$n_chains`, `n_adapt`, `n_burnin`, `n_keep`, `seed` | `fit()` arguments; the seed falls back to `check$seed` |

## Working from a configuration file

Given a YAML or JSON configuration from a user, or the `meridian_config` that
`run_prior_workbench()` returns:

1. Read it with `read_config()` and print it. Confirm the channel mapping and the
   selected scenario with the user.
2. Call `config_code()` rather than writing the calls by hand, so the mapping,
   channel order and prior values stay exact. Add `data_expr` if the data comes
   from somewhere other than `data_source`.
3. Run the prior-check section first and explain the results (see
   `prior-checks.md`), then the fitting section.
4. To keep reviewing interactively, reopen it with
   `run_prior_workbench(config = "mmm-config.yml")`.
5. When the user states beliefs in words ("TV drives 10 to 15%"), turn them into
   `prior_*()` values, show the interval (`qbeta()`, `prior_density()`), and add
   a scenario with `notes` saying where the numbers came from.
