# Configurations and reproducible scripts

A model setup is more than one
[`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md):
there is the column mapping, the channel order, several candidate prior
scenarios, and the settings for prior checks and fitting. A
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
records all of that as plain R data. You can print it for review, save
it as YAML or JSON, reopen it in the [prior
workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md),
and turn it into a script that uses only exported meridianR functions.
Building one needs no Python.

## Build a configuration

``` r

library(meridianR)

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

cfg   # readable summary for review
```

The pieces:

- **`channels`** has one row per paid media channel. Its row order is
  the channel order Meridian uses. Set `media` to `NA` to use spend as
  exposure.
- **`scenarios`** is a named list of
  [`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)s.
  Each holds model options (`spec`), priors and free-text `notes`. Use
  the notes to record where the numbers came from.
- **`selected`** names the scenario you intend to use.
- **`check`** and **`fit`** hold the settings for prior checks
  (`n_draws`, `seed`, `confidence_level`) and fitting (`n_chains`,
  `n_adapt`, `n_burnin`, `n_keep`, `seed`).

### Scenarios

`config_scenario(spec = )` accepts `max_lag`, `adstock_decay_spec`,
`hill_before_adstock`, `media_prior_type`, `rf_prior_type`, `knots`,
`media_effects_dist`, `unique_sigma_for_each_geo`, `baseline_geo` and
`enable_aks`. Leave an option out to keep Meridian’s default.

Name per-channel prior values by channel, as above. The configuration
checks that the names match the channels, and the generated code puts
the values in channel order, so a reordering can’t swap them.

When a belief arrives in words (“TV’s share is probably 10 to 15%”),
turn it into a prior, check its interval, and add it as a new scenario
with a note:

``` r

qbeta(c(0.05, 0.5, 0.95), 12, 80)
#> [1] 0.07788594 0.12775396 0.19214397   # about 8% to 19%, median 13%

cfg$scenarios$tv_10_to_15 <- config_scenario(
  spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
  priors = list(
    contribution_m = prior_beta(c(TV = 12, Search = 2), c(TV = 80, Search = 30))
  ),
  notes = "Marketing team: TV drives 10 to 15% of conversions (Q3 planning review)"
)
```

[`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md)
gives the same check as a tidy data frame, and
[`plot_prior_density()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_density.md)
draws it.

## Save and reload

``` r

write_config(cfg, "mmm-config.yml")   # or .json
cfg <- read_config("mmm-config.yml")
```

The file is plain text, so it belongs in version control next to the
analysis: a diff shows exactly which prior changed and why.

## Generate the script

``` r

code <- config_code(cfg)                                # all scenarios
config_code(cfg, scenarios = "informed_contribution")   # just one
config_code(cfg, sections = c("data", "prior_check"))   # stop before fitting
config_code(cfg, data_expr = "read.csv('data/panel.csv')")
writeLines(code, "mmm.R")
```

The script:

1.  binds Python and loads the data,
2.  builds the input with
    [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md),
3.  writes one
    [`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md)
    per scenario (a `variants` list when there are several),
4.  runs prior checks: `prior_table(compare = TRUE)`,
    [`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
    [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md)
    and
    [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md),
    with a comment explaining that the interval represents uncertainty
    in the expected outcome across prior parameter draws and excludes
    observation-level likelihood noise,
5.  fits each scenario and compares them.

Generating the code, rather than writing the calls by hand, keeps the
column mapping, channel order and prior values exact.

To skip the script and get the selected scenario’s model directly
(unsampled):

``` r

mmm <- config_model(cfg, sales)
mmm <- config_model(cfg, sales, scenario = "default_priors")
```

## Configuration fields and the calls they become

| Config field | Generated code |
|----|----|
| `data$source` `package:sales` / `file:<path>` / `object:<expr>` | `data <- meridianR::sales` / `read.csv("<path>")` / `data <- <expr>` |
| `data$kpi`, `time`, `geo`, `population`, `controls`, `revenue_per_kpi`, `kpi_type`, `national` | Same-named arguments of [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md) |
| `channels$channel`, `media`, `spend` | `media_channels`, `media`, `media_spend` |
| `organic_media` | `organic_media`; its priors are the `*_om` fields |
| `scenarios$<name>$spec$<option>` | `model_spec(<option> = ...)` |
| `scenarios$<name>$priors$<field>` | `model_spec(prior = prior_distribution(<field> = prior_*(...)))` |
| `check$n_draws`, `check$seed` | `sample_prior(mmm, n_draws = , seed = )`; also `fit(prior_draws = )` |
| `check$confidence_level` | `confidence_level` in [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md) and [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md) |
| `fit$n_chains`, `n_adapt`, `n_burnin`, `n_keep`, `seed` | [`fit()`](https://generics.r-lib.org/reference/fit.html) arguments; the seed falls back to `check$seed` |

## A workflow from configuration to fitted model

1.  Build the configuration in the [prior
    workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md)
    or in code, and print it. Confirm the channel mapping and the
    selected scenario.
2.  Save it with
    [`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
    and commit it.
3.  Generate the script with
    [`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md).
    Add `data_expr` if the data come from somewhere other than
    `data_source`, such as a file you uploaded to the workbench.
4.  Run the prior-check section first and read the results (see [Prior
    checks before
    fitting](https://roeh-marketing.github.io/meridianR/articles/prior-checks.md)),
    then the fitting section.
5.  To keep reviewing interactively, reopen it with
    `run_prior_workbench(config = "mmm-config.yml")`.

## Full-funnel configurations

[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
is the two-stage counterpart: a mediator column (such as branded
search), the paid channels, the Stage 1 channels that drive the
mediator, controls for each stage, and
[`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md)s
that hold one
[`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
per stage.
[`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md)
returns both models,
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
writes a script that checks and fits both stages and ends with the ROI
split, and
[`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
/
[`read_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
save and load it. See [Full-funnel
models](https://roeh-marketing.github.io/meridianR/articles/full-funnel.md).

## What configurations don’t cover yet

Configurations cover paid and organic media, controls and
`revenue_per_kpi`, and scenarios accept `saturation_spec`,
`organic_media_prior_type` and `population_scaled_controls` besides the
options above. For reach and frequency or non-media treatments, write
the
[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md)
call by hand (see [Mapping your
data](https://roeh-marketing.github.io/meridianR/articles/data-input.md))
and use the generated script as a starting point. Configuration files
are schema version 2; version 1 files still read.
