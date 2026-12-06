# Launch the prior workbench

Opens a local Shiny app for setting up a Meridian model and checking
what its priors imply before any fitting. The app maps a panel data
frame to Meridian's inputs, edits the model options and the paid-media
priors, draws the adstock and Hill curves the priors allow, runs
prior-only checks
([`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
[`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md),
[`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)),
and compares named prior scenarios. It never runs MCMC.

## Usage

``` r
run_prior_workbench(
  data = NULL,
  config = NULL,
  learn = FALSE,
  funnel = NULL,
  launch.browser = interactive()
)
```

## Arguments

- data:

  A data frame in geo-time long form. Defaults to the simulated `sales`
  data (or
  [funnel_sales](https://roeh-marketing.github.io/meridianR/reference/funnel_sales.md)
  in full-funnel mode); the app can also load a CSV file.

- config:

  A
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  or
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
  or the path to one saved with
  [`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md),
  to continue from. Its column mapping and scenarios are loaded into the
  app. When `data` is `NULL`, the configuration's `"package:"` or
  `"file:"` data source is used if it can be found.

- learn:

  Start in learn mode?

- funnel:

  Start in full-funnel mode? Defaults to `TRUE` for a
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
  and otherwise to whether the data has a recognizable mediator column
  (such as `bgqv`).

- launch.browser:

  Whether to open the app in a browser. Defaults to
  [`interactive()`](https://rdrr.io/r/base/interactive.html).

## Value

A `meridian_config` (or a `meridian_funnel_config` in full-funnel mode),
or `NULL` if the app closed before the setup was valid.

## Details

When you press **Done** (or close the browser tab), the app returns a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
with the column mapping and the saved scenarios. Save it with
[`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md),
turn it into a script with
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md),
or build the model with
[`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md).
The Code tab shows and downloads the same script.

Learn mode adds explanations to every tab. With the simulated `sales`
data it also draws the values used to simulate the data, so you can see
whether a prior covers them. Only the adstock rate is directly
comparable: the simulation's Hill curve is defined on spend rather than
Meridian's media units.

The prior checks start Python and Meridian the first time they run,
which takes 10 to 30 seconds. Everything else in the app is pure R.

**Full-funnel mode.** Choose "Full funnel" on the Data tab (or pass
`funnel = TRUE`, or a
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md))
to set up Meridian's two-stage model: Stage 1 models a mediator such as
branded search from the upper-funnel channels, and Stage 2 models the
KPI from all channels with the mediator as linear organic media. The
Priors tab then has a stage switch, each stage keeps its own options and
priors, and Stage 2 adds a Mediator step for the mediator's carryover
and effect, with the compounded carryover of the indirect path. The
prior check runs both stages and, on Meridian 2.2 or later, splits each
channel's prior ROI into the part through the mediator and the rest.
Done returns a
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md).

## See also

[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md),
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md),
[`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md),
[`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md)

## Examples

``` r
if (FALSE) { # \dontrun{
cfg <- run_prior_workbench(learn = TRUE)
write_config(cfg, "mmm-config.yml")
writeLines(config_code(cfg), "mmm.R")

# Full funnel, on the simulated branded-search data
ff <- run_prior_workbench(funnel = TRUE, learn = TRUE)
} # }
```
