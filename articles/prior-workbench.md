# The prior workbench

![The prior workbench: set carryover, saturation and effect-size priors
step by step, save them as scenarios, and compare up to five side by
side before fitting.](../reference/figures/workbench-tour.gif)

The prior workbench: set carryover, saturation and effect-size priors
step by step, save them as scenarios, and compare up to five side by
side before fitting.

[`run_prior_workbench()`](https://roeh-marketing.github.io/meridianR/reference/run_prior_workbench.md)
opens a local Shiny app for setting up a Meridian model and seeing what
its priors imply **before** any fitting. It maps your data, walks you
through the priors one decision at a time, draws the curves they allow,
runs prior-only checks, and compares named scenarios. It never runs
MCMC. When you are done it hands back a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md),
so everything you set can be saved, reviewed and turned into a script.

The workbench needs the `shiny` and `bslib` packages.

## Launching it

``` r

library(meridianR)

cfg <- run_prior_workbench()                           # the simulated sales data
cfg <- run_prior_workbench(learn = TRUE)               # with explanations on every tab
cfg <- run_prior_workbench(data = my_panel)            # any long-format data frame
cfg <- run_prior_workbench(config = "mmm-config.yml")  # continue a saved setup
```

**Learn mode** adds a short explanation to each tab, and you can switch
it on or off at any time from the top right. With `sales`, it also marks
the values used to simulate the data, so you can see whether a prior
covers them. Because `sales` is simulated, the true effects are known:
TV drives about 11.6% of conversions and Search about 5.8%.

Everything in the app is pure R except the prior checks, which start
Python and Meridian the first time they run (10 to 30 seconds).

## Data

The Data tab maps your columns to Meridian’s inputs: KPI, time, geo,
population, controls and KPI type. Paid media go in a **channel table**,
one row per channel with its label, execution column (impressions,
clicks) and spend column. You can also upload a CSV. The tab reports
mapping problems as you go, such as a non-numeric spend column, a column
used for two roles, or a geo and week that appear more than once.

The KPI type decides what ROI means. For a non-revenue KPI such as
conversions, ROI is KPI units per unit of spend (about 0.02 conversions
per dollar for `sales`), and Meridian replaces its default ROI prior.
See [Mapping your
data](https://roeh-marketing.github.io/meridianR/articles/data-input.md)
for the same mapping in code.

## Priors: five guided steps

The Priors tab is a guided flow. It sets the **shape** of the media
response before its **size**, because Meridian turns an ROI or
contribution prior into a media coefficient *through* the carryover and
saturation curves.

Each prior card can be shared across channels or set per channel, and
shows its density against Meridian’s default. Only options that differ
from Meridian’s defaults are recorded in the scenario.

### 1. Carryover

Media keeps working after the week it runs. Adstock spreads each week’s
effect over the following weeks, up to the **maximum lag**.

- Choose `max_lag` and the decay type: **geometric** (`alpha^lag`, peaks
  at once and fades exponentially) or **binomial** (reaches zero at the
  end of the window), globally or per channel.
- Set the prior on `alpha_m`. The panel draws the decay curves that
  prior allows, the same picture as
  [`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md).
  Meridian’s default Uniform(0, 1) allows anything from no carryover to
  very long carryover; Beta(1, 3) favours short carryover and Beta(3, 1)
  long.
- A wide band means the data must decide the shape; a narrow band means
  the prior decides.

In learn mode, dashed lines show the simulation’s decay curves (`alpha`
0.55 for TV, 0.30 for Search). They are comparable only under geometric
decay.

### 2. Saturation

More media brings less extra effect per unit. Meridian’s Hill curve
describes this in media units, where 1 is the channel’s median weekly
level.

- Choose whether Hill saturation is applied before adstock
  (`hill_before_adstock`).
- `ec_m` is where a channel reaches half its maximum effect. The
  default, TruncatedNormal(0.8, 0.8) on 0.1 to 10, puts it near typical
  media levels.
- `slope_m` is fixed at 1 by default, so the curves are concave. A prior
  such as LogNormal(0.7, 0.4) allows S-shaped curves, which can make
  fitting harder.
- The panel draws the curves those priors allow, as in
  [`plot_implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md),
  with a rug of the observed media levels. If most observations sit
  where the curves are flat, the data can say little about saturation
  and the prior matters more.

### 3. Effect size

With the shape set, this step sets how big each channel’s effect is.

- Choose the prior type with `media_prior_type`. Only one effect-size
  prior is active for paid media: ROI (`roi_m`, Meridian’s default),
  marginal ROI (`mroi_m`), contribution (`contribution_m`, a share of
  the KPI) or the raw coefficient (`beta_m`).
- The panel notes what Meridian will do with your choice, such as
  replacing the default ROI prior for a non-revenue KPI, or raising an
  error for the default mROI prior.
- A contribution prior is often the easiest to reason about: “TV drives
  10 to 15% of conversions” becomes a Beta prior with mean a / (a + b).

In learn mode, dotted lines mark the simulated shares (11.6% for TV,
5.8% for Search).

### 4. Baseline & noise

These settings shape everything that isn’t paid media. They are
optional.

- **Knots** shape the time-varying baseline. Meridian’s default for geo
  models is one knot per period (104 for `sales`), which is very
  flexible and slow to converge. Try 10 for a smoother baseline, or turn
  on automatic knot selection (`enable_aks`).
- `media_effects_dist` chooses how media effects vary between geos.
- `eta_m` is how much a channel’s effect varies between geos, and
  `sigma` is the residual noise. Both are on Meridian’s internal scaled
  KPI; the defaults are usually fine.
- `unique_sigma_for_each_geo` gives each geo its own noise, which helps
  when geos differ a lot in size or volatility.

### 5. Review & save

The last step shows the scenario exactly as it will appear in the
configuration. Add notes (record where the numbers came from), then save
it under a new name or update the selected scenario.

## Saving scenarios

A **scenario** is one candidate set of model options and priors. Save
one, change something, and save again under a new name to compare them.
The sidebar lists the saved scenarios. Some to try with `sales`:

- **Short carryover:** `alpha_m` Beta(1, 3).
- **Informed contribution:** prior type contribution, with
  `contribution_m` Beta(3, 20) for TV and Beta(2, 30) for Search.
- **Misleading contribution:** `contribution_m` Beta(2, 200), “media
  drives about 1% of conversions”: tight and wrong.

## Prior check

The Prior check tab samples only the prior for the selected scenario and
shows what it implies, in seconds and without MCMC:

- **Share of KPI and ROI** by channel, from Meridian’s own calculations
  on prior draws
  ([`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md)).
  If the prior says media could drive 80% of the KPI, or almost none, it
  probably needs work.
- **Expected KPI** against the observed KPI
  ([`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)).
  The interval represents uncertainty in the expected outcome across
  prior parameter draws and excludes observation-level likelihood noise,
  so points outside it are not a failure by themselves. Look at its
  scale, level and trend.
- **Effective priors** (`prior_table(compare = TRUE)`): what Meridian
  will actually sample after broadcasting each prior to channels, geos
  and knots. Rows marked “Meridian changed this” differ from what you
  configured.

[Prior checks before
fitting](https://roeh-marketing.github.io/meridianR/articles/prior-checks.md)
explains each of these and how to run them in code.

## Compare

Pick up to five saved scenarios. Each keeps its own colour across the
views:

- **Priors** overlays each scenario’s prior for every field, so you can
  see where they disagree.
- **Carryover** and **Saturation** show the curves those priors allow.
  Two priors can look different but imply similar curves, or the other
  way round.
- **Prior check** runs the prior sampling for each scenario and compares
  prior ROI and share of KPI.
- A table lists the priors each scenario uses.

After fitting, the usual lesson is that fit statistics barely change
across priors while ROI and contribution can move a lot. Fit alone
cannot tell you which prior is right, which is why these comparisons are
worth making first.

## Code

The Code tab shows the script
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
generates from the current configuration, the configuration itself, and
the fit settings the script will use. You can download the script (`.R`)
or the configuration (`.yml`, `.json`). The script uses only exported
meridianR functions, so you can read, edit and rerun it without the app.

## Working with the returned configuration

Press **Done** (or close the browser tab) and the app returns a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
with the column mapping and the saved scenarios. It returns `NULL` if
the setup was never valid.

``` r

cfg <- run_prior_workbench(learn = TRUE)

cfg                                     # readable summary for review
write_config(cfg, "mmm-config.yml")     # plain text, for version control
writeLines(config_code(cfg), "mmm.R")   # the same script as the Code tab
mmm <- config_model(cfg, sales)         # the selected scenario's unsampled model

# Pick up where you left off
cfg <- run_prior_workbench(config = cfg)
cfg <- run_prior_workbench(config = "mmm-config.yml")
```

A few things to check before running the script:

- The app leaves `knots` at Meridian’s default unless you changed it.
  For geo models that is one knot per period, so consider setting a
  value such as 10.
- If you uploaded a CSV, the script can’t know where that file lives.
  Edit the data line, or pass `data_expr`:
  `config_code(cfg, data_expr = "read.csv('data/panel.csv')")`.
- The app maps paid media, controls and `revenue_per_kpi` (and, in
  full-funnel mode, the mediator). For reach and frequency or non-media
  treatments, write the
  [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md)
  call by hand (see [Mapping your
  data](https://roeh-marketing.github.io/meridianR/articles/data-input.md)).

[Configurations and reproducible
scripts](https://roeh-marketing.github.io/meridianR/articles/configurations.md)
covers editing a configuration in code, adding scenarios with
[`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md),
and what the generated script contains.

## Full-funnel mode

Some media work partly *through* a brand-health metric such as branded
search volume: Video builds brand interest, people search for the brand,
then they convert. Meridian models this in two stages (see [Full-funnel
models](https://roeh-marketing.github.io/meridianR/articles/full-funnel.md)),
and the workbench can set up both.

``` r

ff <- run_prior_workbench(funnel = TRUE, learn = TRUE)   # simulated funnel_sales data
ff <- run_prior_workbench(data = my_panel, funnel = TRUE)
ff <- run_prior_workbench(config = "full-funnel.yml")    # a saved funnel_config()
```

You can also choose **Full funnel** on the Data tab; data with a column
such as `bgqv` starts in this mode.

- **Data** adds the mediator column, the **Stage 1 channels** (the
  upper-funnel channels that drive the mediator) and the Stage 1
  controls.
- **Priors** gets a stage switch above the steps. Stage 1 is the
  mediator model, Stage 2 the KPI model, and each keeps its own options
  and priors. Stage 2 adds a **3b Mediator** step for the mediator’s
  carryover (`alpha_om`) and effect (`contribution_om`, or `beta_om`),
  next to the compounded carryover of the indirect path. The mediator’s
  linear effect is set for you.
- **Prior check** runs both stages and, on Meridian 2.2 or later, splits
  each channel’s prior ROI into the part that runs through the mediator
  (indirect) and the rest (remaining). With learn mode and
  `funnel_sales`, the simulation’s values sit alongside.
- **Compare** shows either stage, plus a **Compounded carryover** view.
- **Done** returns a
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md).
  Switching between single-stage and full funnel starts a fresh scenario
  list, because the two kinds of scenario hold different things.

Watch the mediator’s effect prior. Meridian’s default `contribution_om`,
Beta(1, 99), says the mediator drives about 1% of the KPI; with it, the
indirect effect all but disappears. The learn panel on the Mediator step
explains how to set a realistic one.
