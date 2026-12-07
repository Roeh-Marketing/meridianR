# Full-funnel models

Some media work partly *through* a brand-health metric. Video builds
brand interest, people search for the brand, then they convert.
Meridian’s [full-funnel
approach](https://developers.google.com/meridian/docs/advanced-modeling/full-funnel)
models this with two connected models and splits each channel’s effect
into the part that runs through the brand metric and the rest. This
article walks through it with meridianR on simulated data where the true
effects are known.

Full-funnel analysis needs **Meridian 2.2 or later**.

## Why one model is not enough

A metric such as branded search volume (bGQV) plays two roles at once:

- it is a **mediator** for upper-funnel media: part of Video’s effect on
  conversions runs through extra brand searches;
- it is a **confounder** for lower-funnel media: brand interest drives
  conversions *and* brand-term search spend.

A single-stage model gets this wrong whichever way you go. Leave brand
search out and Search soaks up the brand effect, because Search spend
rises with brand interest. Put it in as a control and Video’s effect
*through* brand search is “controlled away”, so Video is under-credited.
Neither model separates direct from indirect effects.

## What the causal map says

A causal map makes the argument precise (see [Causal maps for choosing
controls](https://roeh-marketing.github.io/meridianR/articles/causal-maps.md)).
Write down the assumptions; for `funnel_sales` they hold by
construction:

``` r

dag <- mmm_dag(
  kpi = "conversions", channels = c("Video", "Search", "Social"), controls = "generic_gqv",
  mediator = "bgqv", mediator_channels = "Video", mediator_controls = "generic_gqv",
  bgqv ~ brand_news, Search ~ brand_news + generic_gqv, generic_gqv ~ time,
  latent = "brand_news"   # brand "news" (PR, word of mouth) is unobserved
)
ggdag::ggdag(dag, text = FALSE, use_labels = "name") + ggdag::theme_dag()

dagitty::adjustmentSets(dag, exposure = "Video", outcome = "conversions")
#> {}
dagitty::adjustmentSets(dag, exposure = "Search", outcome = "conversions")
#> { Video, bgqv, generic_gqv, time }
```

Video’s total effect needs no adjustment for `bgqv`, and must not have
one: `bgqv` is the path Video works through. Search’s effect needs
`bgqv`, because brand interest drives both Search spend and conversions.
It also needs Video, because `bgqv` is caused by Video too. A
single-stage model is one regression, so it can’t satisfy both, and
[`check_controls()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
shows the two tempting versions each fail for one channel:

``` r

single <- mmm_dag(
  kpi = "conversions", channels = c("Video", "Search", "Social"), controls = c("generic_gqv", "bgqv"),
  bgqv ~ Video + brand_news + generic_gqv + time, Search ~ brand_news + generic_gqv,
  generic_gqv ~ time, latent = "brand_news"
)
check_controls(single, controls = "generic_gqv")            # Search: add bgqv
check_controls(single, controls = c("generic_gqv", "bgqv"))  # Video: bgqv is a bad control
```

The two-stage model splits the question. Stage 1 estimates Video’s total
effect on `bgqv`. Stage 2 conditions on `bgqv` and estimates the other
channels’ total effects and Video’s *direct* effect. Every one of those
is identified by its stage’s controls:

``` r

check_controls(dag)
#>   stage    channel outcome     effect valid
#> 1 mediator Video   bgqv        total  TRUE
#> 2 kpi      Video   conversions direct TRUE
#> 3 kpi      Search  conversions total  TRUE
#> 4 kpi      Social  conversions total  TRUE
```

[`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
also accepts a
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
directly: `mmm_dag(cfg, bgqv ~ brand_news, ...)`.

## Two stages

|  | Stage 1: mediator model | Stage 2: KPI model |
|----|----|----|
| KPI | the mediator (bGQV), non-revenue | the real KPI (conversions) |
| Treatments | upper-funnel channels (Video) | all paid channels, plus the mediator as **organic media** with a linear effect |
| Controls | confounders of the upper-funnel media and the mediator | confounders of media, mediator and KPI |

After fitting both, Meridian’s `AnalyzerFullFunnel` combines them. For
every geo, week and posterior draw it takes the extra brand searches
each channel caused (Stage 1), rescales them as Stage 2 scales bGQV,
carries them over with Stage 2’s adstock for bGQV, and multiplies by
Stage 2’s coefficient for bGQV. That is the **indirect** effect. Stage
2’s own estimate for the channel is the **remaining** effect, and
**total** = indirect + remaining. meridianR bundles the analyzer
unchanged from Meridian’s full-funnel notebook and wraps it as
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md).

Two requirements follow from how the stages are combined:

- Both stages must be fitted with the **same chains and draws**: draw
  *d* of Stage 1 is paired with draw *d* of Stage 2.
- The mediator’s effect in Stage 2 must be **linear** (`saturation_spec`
  `"none"`), so “conversions per brand search” is one number to chain
  with Stage 1.

[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
takes care of both.

## The data

`funnel_sales` is a simulated weekly panel: six regions, two years,
three paid channels (Video, Search, Social), branded search volume
(`bgqv`) as the mediator, and generic category search (`generic_gqv`) as
a control. Brand search also moves with brand “news” that no channel
causes, which is what lets Stage 2 learn how much a brand search is
worth.

``` r

library(meridianR)

head(funnel_sales)
attr(funnel_sales, "truth")$effects
```

The true effects, from noiseless counterfactuals: Video’s total ROI is
0.42, of which 0.36 runs through brand search and only 0.06 is direct.
Search’s ROI is 1.15 and Social’s 0.56, all direct. Brand search drives
about 27% of conversions.

## Set up both stages

A
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
records both stages, keeps their settings paired, and generates the
whole script.

``` r

cfg <- funnel_config(
  kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
  channels = data.frame(
    channel = c("Video", "Search", "Social"),
    media   = c("video_impressions", "search_clicks", "social_impressions"),
    spend   = c("video_spend", "search_spend", "social_spend")
  ),
  mediator_channels = "Video",           # the channels that drive the mediator
  controls = "generic_gqv",              # Stage 2; Stage 1 uses the same by default
  revenue_per_kpi = "revenue_per_conversion",
  data_source = "package:funnel_sales",
  scenarios = list(brand_search_30pct = funnel_scenario(
    mediator = config_scenario(spec = list(max_lag = 8, knots = 8)),
    kpi = config_scenario(
      spec = list(max_lag = 8, knots = 8, population_scaled_controls = "generic_gqv"),
      priors = list(contribution_om = prior_beta(3, 7))
    ),
    notes = "Brand search drives about 30% of conversions"
  )),
  check = list(n_draws = 500, seed = 2025),
  fit = list(n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 500)
)
cfg

write_config(cfg, "full-funnel.yml")
writeLines(config_code(cfg), "full-funnel.R")   # the script for the steps below
```

To set it up interactively instead, use the workbench’s full-funnel
mode: `run_prior_workbench(funnel = TRUE)` (see [The prior
workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md)).

## The priors that matter

### How much of the KPI the mediator drives

Organic media use a contribution prior, and Meridian’s default for it,
`contribution_om` = Beta(1, 99), says brand search drives about 1% of
conversions. Brand search is usually a major driver. With that default,
Stage 2 credits it with almost nothing and Video’s indirect effect
vanishes.

Set a wide prior centred on a realistic share instead. Beta(3, 7) has a
mean of 30% and a 90% interval of about 9% to 56%. Base the numbers on
brand studies or past models, and record where they came from in the
scenario’s `notes`.

``` r

plot_prior_density(list(contribution_om = prior_beta(3, 7)))
qbeta(c(0.05, 0.5, 0.95), 3, 7)
```

### Carryover through the funnel

Video’s indirect effect carries over twice: from Video to brand search
(Stage 1 `alpha_m`) and from brand search to conversions (Stage 2
`alpha_om`). The combined decay is the convolution of the two, so it can
last up to both stages’ `max_lag` added together. See what the priors
imply before fitting:

``` r

plot_implied_funnel_adstock(
  alpha_m  = prior_uniform(0, 1),   # Stage 1, Meridian's default
  alpha_om = prior_uniform(0, 1),   # Stage 2, Meridian's default
  max_lag = 8, max_lag_om = 8, channels = "Video", seed = 1
)
```

### Stage 1 ROI and the baseline

Stage 1’s KPI is brand searches, so ROI there is searches per dollar.
Meridian replaces its default ROI prior, written for revenue, as it does
for any non-revenue KPI; `prior_table(compare = TRUE)` shows the
replacement. Fewer baseline knots (8 rather than one per week) also help
here: a very flexible baseline competes with media for the same weekly
variation.

## Check the priors, then fit

``` r

models <- config_model(cfg, funnel_sales)   # list(mediator = , kpi = ), unsampled

sample_prior(models$mediator, n_draws = 500, seed = 2025)
sample_prior(models$kpi, n_draws = 500, seed = 2025)
prior_metrics(models$mediator)   # how much of brand search Video explains a priori
prior_metrics(models$kpi)        # prior ROI and share of conversions

# The split the priors imply, before any MCMC:
ff_prior <- full_funnel_analyzer(models$kpi, mediator_models = list(bgqv = models$mediator))
full_funnel_roi(ff_prior, use_posterior = FALSE)
```

If the prior split already looks implausible, for example an indirect
ROI that can’t be told from zero, revisit `contribution_om` before
spending minutes on MCMC.

``` r

for (m in models) {
  fit(m, prior_draws = 500, n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 500, seed = 2025)
}
rhat_summary(models$mediator)   # Stage 1 must converge before anything downstream
rhat_summary(models$kpi)
```

## Combine the stages

``` r

ff <- full_funnel_analyzer(models$kpi, mediator_models = list(bgqv = models$mediator))

roi <- full_funnel_roi(ff, confidence_level = 0.9)
roi

full_funnel_incremental(ff, "indirect", use_kpi = TRUE)   # extra conversions through brand search
indirect_draws <- full_funnel_incremental(ff, "indirect", use_kpi = TRUE, draws = TRUE)
```

Compare the result with the truth:

``` r

library(ggplot2)

truth <- attr(funnel_sales, "truth")$effects
truth_long <- rbind(
  data.frame(channel = truth$channel, effect = "indirect", value = truth$roi_indirect),
  data.frame(channel = truth$channel, effect = "remaining", value = truth$roi_direct),
  data.frame(channel = truth$channel, effect = "total", value = truth$roi_total)
)
ggplot(roi, aes(effect, mean)) +
  geom_pointrange(aes(ymin = ci_lo, ymax = ci_hi)) +
  geom_point(data = truth_long, aes(effect, value), shape = 4, size = 3) +
  facet_wrap(~channel, scales = "free_y") +
  labs(x = NULL, y = "ROI (revenue per $)",
       title = "Full-funnel ROI: posterior mean and 90% interval; x = simulation truth")
```

On this data the full funnel recovers the mechanism: Video’s indirect
ROI lands near its true 0.36, and Search is no longer credited with the
brand effect a model without brand search gives it.

## A diagnostic: carryover in both stages

A brand channel’s carryover should look similar in both stages. If Stage
2 gives Video much longer carryover than Stage 1 did, Video’s remaining
(direct) effect is soaking up lagged brand effects, and its remaining
and total ROI are overstated.

``` r

rbind(
  stage1 = summary(model_draws(models$mediator, "alpha_m", "posterior")$value),
  stage2 = summary(subset(model_draws(models$kpi, "alpha_m", "posterior"), media_channel == "Video")$value)
)
```

You will likely see this on `funnel_sales`, whose true direct effect for
Video is small. A tighter prior on brand channels’ direct ROI in Stage
2, informed by experiments, is the usual remedy.

## Explaining the results

- **Indirect** is the part of a channel’s effect that runs through the
  mediator. Only Stage 1 channels have one.
- **Remaining** is Stage 2’s own estimate for the channel. Don’t call it
  “the true direct effect”: it absorbs anything the mediator doesn’t
  capture, including lagged brand effects.
- **Total** is the sum. Compare it with a single-stage model to show
  what the full funnel changes.
- Report intervals, not just means. The indirect part multiplies two
  uncertain quantities.

## Caveats

- Two models need two sets of assumptions. The confounders of brand
  media and brand interest (Stage 1) *and* of media, brand interest and
  the KPI (Stage 2) must be measured. Unobserved confounding hurts more
  than in a single-stage model.
- Use the full funnel when the brand-to-brand-interest path is
  substantial. If Stage 1 finds little effect, a single-stage model may
  be more reliable.
- Check Stage 1’s convergence before trusting anything downstream.
- For budget optimization with indirect effects, see Meridian’s
  [full-funnel
  notebook](https://developers.google.com/meridian/notebook/meridian-full-funnel).

The source repository’s `scripts/learn_full_funnel.R` runs this end to
end, including the single-stage models for comparison.
