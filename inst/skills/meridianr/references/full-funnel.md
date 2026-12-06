# Full-funnel (two-stage) models

## When to use one

Use a full-funnel model when a brand-health metric, usually branded search
volume (bGQV), is both:

- a **mediator** for upper-funnel media: Video builds brand interest, people
  search for the brand, then they convert; and
- a **confounder** for lower-funnel media: brand interest drives conversions
  and also drives brand-term search spend.

A single-stage model is biased either way. Leaving the mediator out lets Search
absorb the brand effect. Adding it as a control "controls away" Video's effect
through brand search. If the user's question is "how much of Video works
through brand search?" or "is Search over-credited?", suggest a full funnel.
If Stage 1 finds little effect of the upper-funnel channels on the mediator, a
single-stage model may be more reliable.

`mmm_dag()` and `check_controls()` show the conflict formally: with the mediator
as a control, the upper-funnel channel's total effect is flagged (the mediator
is a bad control); without it, the lower-funnel channel is flagged (the
mediator is a missing confounder). With a `funnel_config()`, each stage's
controls check out. See `data-input.md`.

Meridian's approach fits two models:

| Stage | KPI | Treatments | Controls |
|---|---|---|---|
| 1, mediator model | the mediator (non-revenue) | upper-funnel channels (`mediator_channels`) | confounders of those channels and the mediator |
| 2, KPI model | the real KPI | all paid channels, plus the mediator as **organic media** with `saturation_spec` `"none"` | confounders of media, mediator and KPI |

After fitting both, `full_funnel_analyzer()` (Meridian's `AnalyzerFullFunnel`,
bundled unchanged) computes, per geo, time and draw, each channel's extra
mediator volume from Stage 1, rescales it as Stage 2 scales the mediator,
carries it over with Stage 2's `alpha_om`, and multiplies by Stage 2's mediator
coefficient. That is the **indirect** effect. Stage 2's own estimate is the
**remaining** effect, and **total** = indirect + remaining.

## Requirements

- Meridian 2.2 or later for `full_funnel_analyzer()`. Check
  `meridian_version()`.
- Both stages fitted with the **same chains and draws** (and the same
  `prior_draws`): the analyzer pairs draw `d` of Stage 1 with draw `d` of
  Stage 2. `funnel_config()` shares the `check` and `fit` settings for this.
- The mediator linear in Stage 2 (`saturation_spec` `"none"`), so "KPI per unit
  of mediator" is one number. `funnel_config()` sets it.
- Every Stage 1 channel also in Stage 2, and the `mediator_models` list named by
  the Stage 2 organic channel, which is the mediator's column name.

## Set it up with a configuration

Prefer `funnel_config()`: it validates both stages, keeps their settings
paired, and writes the whole script.

```r
cfg <- funnel_config(
  kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
  channels = data.frame(
    channel = c("Video", "Search", "Social"),
    media   = c("video_impressions", "search_clicks", "social_impressions"),
    spend   = c("video_spend", "search_spend", "social_spend")
  ),
  mediator_channels = "Video",
  controls = "generic_gqv",            # Stage 2; Stage 1 defaults to the same
  revenue_per_kpi = "revenue_per_conversion",
  data_source = "package:funnel_sales",
  scenarios = list(brand_search_30pct = funnel_scenario(
    mediator = config_scenario(spec = list(max_lag = 8, knots = 8)),
    kpi = config_scenario(
      spec = list(max_lag = 8, knots = 8, population_scaled_controls = "generic_gqv"),
      priors = list(contribution_om = prior_beta(3, 7))
    ),
    notes = "Brand search drives about 30% of conversions (brand study)"
  )),
  check = list(n_draws = 500, seed = 2025),
  fit = list(n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 500)
)
cfg
writeLines(config_code(cfg), "full-funnel.R")   # two-stage script ending in the ROI split
models <- config_model(cfg, funnel_sales)       # list(mediator = , kpi = ), unsampled
```

`funnel_sales` is simulated: Video works mostly through `bgqv`, and the true
direct and indirect effects are in `attr(funnel_sales, "truth")$effects`.

## Priors that matter

- **`contribution_om`, the mediator's share of the KPI (Stage 2).** Meridian's
  default, Beta(1, 99), says the mediator drives about 1% of the KPI. Brand
  search is usually a major driver; with that default Stage 2 credits it with
  almost nothing and the indirect effect vanishes. Set a wide prior centred on a
  realistic share, such as Beta(3, 7) (90% interval about 9% to 56%), and record
  its source in `notes`. With `organic_media_prior_type = "coefficient"` the
  field is `beta_om` instead.
- **`alpha_om`, the mediator's carryover (Stage 2).** An upper-funnel channel's
  indirect effect carries over twice, so its compounded decay can last up to
  Stage 1's `max_lag` plus Stage 2's. Show it before fitting:

```r
plot_implied_funnel_adstock(
  alpha_m = prior_beta(2, 2),   # Stage 1 alpha_m for the upper-funnel channel
  alpha_om = prior_uniform(0, 1), # Stage 2 alpha_om, Meridian's default
  max_lag = 8, max_lag_om = 8, channels = "Video", seed = 1
)
```

- **Stage 1 ROI.** The Stage 1 KPI is the mediator, so ROI there is mediator
  units per unit of spend, and Meridian replaces its default ROI prior as for
  any non-revenue KPI (see `inspect-priors.md`).
- Fewer baseline knots (8 rather than one per week) help: a very flexible
  baseline competes with media for the same weekly variation.

## Check, fit, decompose

```r
sample_prior(models$mediator, n_draws = 500, seed = 2025)
sample_prior(models$kpi, n_draws = 500, seed = 2025)
prior_metrics(models$mediator)   # prior share of the mediator from upper-funnel media
prior_metrics(models$kpi)

# What the priors imply for the split, before any MCMC:
ff_prior <- full_funnel_analyzer(models$kpi, mediator_models = list(bgqv = models$mediator))
full_funnel_roi(ff_prior, use_posterior = FALSE)

fit(models$mediator, prior_draws = 500, n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 500, seed = 2025)
fit(models$kpi, prior_draws = 500, n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 500, seed = 2025)
rhat_summary(models$mediator)    # Stage 1 must converge before anything downstream
rhat_summary(models$kpi)

ff <- full_funnel_analyzer(models$kpi, mediator_models = list(bgqv = models$mediator))
full_funnel_roi(ff)                                   # indirect, remaining, total ROI per channel
full_funnel_incremental(ff, "indirect", use_kpi = TRUE)
draws <- full_funnel_incremental(ff, "indirect", use_kpi = TRUE, draws = TRUE)
```

A diagnostic worth running: a brand channel's carryover should look similar in
both stages. If Stage 2 gives Video much longer carryover than Stage 1, its
direct (remaining) effect is soaking up lagged brand effects and its total ROI
is overstated:

```r
rbind(
  stage1 = summary(model_draws(models$mediator, "alpha_m", "posterior")$value),
  stage2 = summary(subset(model_draws(models$kpi, "alpha_m", "posterior"), media_channel == "Video")$value)
)
```

## Explaining the results

- **Indirect:** the part of a channel's effect that runs through the mediator
  (Stage 1's extra mediator volume times what a unit of mediator is worth in
  Stage 2). Only Stage 1 channels have one.
- **Remaining:** Stage 2's own estimate for the channel, its effect not through
  this mediator. Don't call it "the true direct effect": it absorbs anything
  the mediator doesn't capture, including lagged brand effects.
- **Total:** indirect + remaining. Compare it with a single-stage model to show
  what the full funnel changes (typically less credit to Search, more to
  upper-funnel channels).
- Report intervals, not just means; the indirect part multiplies two uncertain
  quantities.
- Two models need two sets of assumptions. Unobserved confounding of the
  mediator hurts more than in a single-stage model; say so.

## Interactive setup

`run_prior_workbench(funnel = TRUE)` sets up both stages in the app; see
`workbench.md`. It returns a `funnel_config()`, so the steps above apply
unchanged.
