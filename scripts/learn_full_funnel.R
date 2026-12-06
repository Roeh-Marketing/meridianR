# =============================================================================
#  Full-funnel MMM with meridianR: a guided, run-it-yourself tour
# =============================================================================
#
#  Meridian's full-funnel approach
#  (https://developers.google.com/meridian/docs/advanced-modeling/full-funnel)
#  handles a brand-health metric such as branded search volume (bGQV) that is
#  BOTH
#    * a mediator for upper-funnel media: Video builds brand interest, people
#      search for the brand, then they convert; and
#    * a confounder for lower-funnel media: brand interest drives conversions
#      and also drives (and is measured alongside) search activity.
#
#  A single-stage model gets this wrong whichever way you go:
#    * leave bGQV out  -> lower-funnel channels absorb the brand effect;
#    * put bGQV in as a control -> Video's effect THROUGH brand search is
#      "controlled away", so Video is under-credited.
#
#  The full-funnel answer is two models:
#    Stage 1: brand media -> bGQV            (bGQV is the KPI)
#    Stage 2: all media + bGQV -> KPI        (bGQV is organic media, linear)
#  and then combining them: Video's indirect effect is
#    (extra bGQV Video caused, from Stage 1) x (conversions per unit of bGQV,
#    from Stage 2).
#
#  What you will see:
#    1. Simulated data (funnel_sales) where the true direct and indirect
#       effects are known, and its causal map: why no single set of controls
#       works for every channel
#    2. Why single-stage models are biased here
#    3. Stage 1: brand media -> branded search
#    4. Stage 2: all media + branded search -> conversions
#    5. Combining the stages: indirect, direct and total effects and ROI
#    6. Compounded carryover through the funnel
#    7. Caveats
#
#  Requires Meridian 2.2 or later (tested with 2.2.1). Step 5 uses
#  full_funnel_analyzer() and full_funnel_roi(), which wrap the
#  `AnalyzerFullFunnel` class from Meridian's full-funnel notebook. meridianR
#  bundles that class unchanged (system.file("python", package = "meridianR")).
#
#  Runtime: four model fits of roughly 1 to 3 minutes each on a laptop CPU.
#  Set QUICK <- TRUE for a fast (noisier) run.
# =============================================================================


# ---- 0. Setup ---------------------------------------------------------------

reticulate::use_virtualenv("r-meridian", required = TRUE)

library(meridianR)
library(ggplot2)

meridian_version() # needs 2.x for this script

SEED <- 2025
QUICK <- identical(Sys.getenv("LEARN_QUICK"), "1")
MCMC <- if (QUICK) {
  list(n_chains = 2, n_adapt = 300, n_burnin = 300, n_keep = 250)
} else {
  list(n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 500)
}
PRIOR_DRAWS <- 300

fit_model <- function(input, spec) {
  mmm <- meridian_model(input, spec)
  fit(mmm, prior_draws = PRIOR_DRAWS,
      n_chains = MCMC$n_chains, n_adapt = MCMC$n_adapt,
      n_burnin = MCMC$n_burnin, n_keep = MCMC$n_keep, seed = SEED)
  mmm
}


# ---- 1. Simulated full-funnel data with a known truth ------------------------
#
# Six regions, 104 weeks. Three paid channels:
#   Video   upper funnel: mostly works by building brand search
#   Search  lower funnel: direct response. Search spend follows brand interest
#           (more people search for the brand, more brand-term ads are
#           bought), which is what makes brand search a confounder for it.
#   Social  mid funnel:   direct response
# plus
#   generic_gqv  category search interest (a control: it drives brand search
#                and conversions, so it must be controlled for)
#   bgqv         branded search volume, the brand-equity mediator. Besides
#                Video, it moves with brand "news" (PR, word of mouth) that no
#                channel causes; that independent variation is what lets
#                Stage 2 learn how much a branded search is worth.
#
# The simulation lives in data-raw/funnel_sales.R and ships as `funnel_sales`.
# The true effects, from noiseless counterfactuals, are attached to it.

funnel <- funnel_sales
str(funnel)

truth <- attr(funnel_sales, "truth")$effects
truth
# Video's effect is mostly indirect: it makes people search for the brand.

# How much of all conversions branded search drives (used as a reference below):
bgqv_share <- attr(funnel_sales, "truth")$bgqv_share

ggplot(stats::aggregate(cbind(bgqv, conversions) ~ week, funnel, sum),
       aes(week, bgqv)) +
  geom_line(colour = "#4C72B0") +
  labs(title = "Branded search volume (all regions)",
       subtitle = "Rises during Video flights, with carryover", x = NULL, y = "bGQV")


# ---- 1b. The causal map ----------------------------------------------------------
#
# Write the assumptions down as a DAG (needs dagitty and ggdag:
# install.packages(c("dagitty", "ggdag"))). For funnel_sales they are true by
# construction:
#   * Video drives brand search (bgqv) and, a little, conversions directly;
#   * bgqv drives conversions;
#   * brand "news" (unobserved) drives bgqv AND Search spend, because brand-term
#     bids follow brand interest;
#   * generic category search drives bgqv, Search spend and conversions;
#   * time (trend, season) drives generic search and conversions.

dag <- mmm_dag(
  kpi = "conversions", channels = c("Video", "Search", "Social"), controls = "generic_gqv",
  mediator = "bgqv", mediator_channels = "Video", mediator_controls = "generic_gqv",
  bgqv ~ brand_news, Search ~ brand_news + generic_gqv, generic_gqv ~ time,
  latent = "brand_news"
)
ggdag::ggdag(dag, text = FALSE, use_labels = "name") + ggdag::theme_dag()

# A DAG is an assumption, but it has testable consequences: pairs of variables
# it says are independent (given others). Test them on per-capita data. Weekly
# data are autocorrelated, so treat the p-values as rough.
per_capita <- with(funnel, data.frame(
  Video = video_spend / population, Search = search_spend / population,
  Social = social_spend / population, bgqv = bgqv / population,
  generic_gqv = generic_gqv / population, conversions = conversions / population,
  time = as.numeric(week)
))
dagitty::localTests(dag, per_capita, type = "cis")   # nothing rejected

# The usual single-stage view treats brand search as just another control,
# with no arrow from Video. The data reject that map: it says Video and bgqv
# are independent, and they are clearly not (p-value around 1e-18).
as_control <- mmm_dag(
  kpi = "conversions", channels = c("Video", "Search", "Social"), controls = c("generic_gqv", "bgqv"),
  bgqv ~ brand_news + generic_gqv + time, Search ~ brand_news + generic_gqv, generic_gqv ~ time,
  latent = "brand_news"
)
dagitty::localTests(as_control, per_capita, type = "cis")
# Tests can only reject a map. Weak arrows (Search spend following category
# interest, here) are often too faint to detect; keep them if you believe them.

# Now the key question: which controls does each channel's effect need?
dagitty::adjustmentSets(dag, exposure = "Video", outcome = "conversions")
dagitty::adjustmentSets(dag, exposure = "Search", outcome = "conversions")
# Video's TOTAL effect must NOT adjust for bgqv: it is the path Video works
# through (a mediator). Search's effect MUST adjust for bgqv: brand interest
# drives both Search spend and conversions (a confounder), and because bgqv is
# also caused by Video, Video must be in the model too.
#
# A single-stage MMM is one regression, so it can't do both. check_controls()
# shows it for the two single-stage models fitted in section 2:
single <- mmm_dag(
  kpi = "conversions", channels = c("Video", "Search", "Social"), controls = c("generic_gqv", "bgqv"),
  bgqv ~ Video + brand_news + generic_gqv + time, Search ~ brand_news + generic_gqv,
  generic_gqv ~ time, latent = "brand_news"
)
check_controls(single, controls = "generic_gqv")            # model A: Search biased
check_controls(single, controls = c("generic_gqv", "bgqv"))  # model B: Video biased

# The full funnel splits the question in two. Stage 1 asks for Video's total
# effect on bgqv; Stage 2 conditions on bgqv and asks for the other channels'
# total effects and Video's DIRECT effect. Every one is identified:
check_controls(dag)


# ---- 2. Why a single-stage model is biased here -------------------------------
#
# Two tempting single-stage models:
#   A) ignore brand search entirely
#   B) include brand search as a control
# Section 1b's causal map predicts the failure of each: A leaves Search
# confounded by brand interest, B blocks the path Video works through. Fit
# both and compare Video's ROI with the truth.

common_input <- function(data, kpi, ..., media = c("video_impressions", "search_clicks", "social_impressions"),
                         spend_cols = c("video_spend", "search_spend", "social_spend"),
                         channels = c("Video", "Search", "Social")) {
  as_meridian_input(
    data, kpi = kpi, time = "week", geo = "geo", population = "population",
    media = media, media_spend = spend_cols, media_channels = channels, ...
  )
}

input_a <- common_input(funnel, "conversions", controls = "generic_gqv",
                        revenue_per_kpi = "revenue_per_conversion")
input_b <- common_input(funnel, "conversions", controls = c("generic_gqv", "bgqv"),
                        revenue_per_kpi = "revenue_per_conversion")
spec_single <- model_spec(max_lag = 8, knots = 8)

mmm_a <- fit_model(input_a, spec_single)
mmm_b <- fit_model(input_b, spec_single)

roi_table <- function(model, label) {
  s <- summary_metrics(model, include_prior = FALSE)
  s <- s[s$channel != "All Channels" & s$metric %in% c("mean", "ci_lo", "ci_hi"),
         c("channel", "metric", "roi")]
  s <- reshape(as.data.frame(s), idvar = "channel", timevar = "metric", direction = "wide")
  s$model <- label
  s
}
single_stage <- rbind(roi_table(mmm_a, "A: no brand search"),
                      roi_table(mmm_b, "B: brand search as control"))
single_stage
truth[c("channel", "roi_total", "roi_direct")]
# Typical result:
#   A over-credits Search badly: Search spend rises with brand interest, so
#     Search soaks up conversions that brand search drives.
#   B (brand search as a control) shrinks that bias but has no way to say
#     how much of Video's effect runs through brand search: that path is
#     "controlled away", and what is left of Video is a mix of its direct
#     effect and lagged brand effects.
# Neither separates direct from indirect effects.


# ---- 3. Stage 1: brand media -> branded search ---------------------------------
#
# The KPI is bGQV (non-revenue). The treatments are the brand channels whose
# effect on brand interest we want (here only Video). Controls are confounders
# of brand media and brand interest (generic category interest).

input_s1 <- common_input(funnel, "bgqv", controls = "generic_gqv",
                         media = "video_impressions", spend_cols = "video_spend",
                         channels = "Video")
spec_s1 <- model_spec(max_lag = 8, knots = 8)

# Prior check before fitting (no MCMC): what does the prior say about how much
# branded search Video drives? ROI here is "branded searches per dollar", so
# Meridian replaces its default ROI prior (see `prior_table(compare = TRUE)`).
mmm_s1 <- meridian_model(input_s1, spec_s1)
prior_table(mmm_s1, fields = c("roi_m", "alpha_m", "ec_m"), compare = TRUE)

mmm_s1 <- fit_model(input_s1, spec_s1)
rhat_summary(mmm_s1)   # check Stage 1 converged before using it
summary_metrics(mmm_s1, include_prior = FALSE)[, c("channel", "metric", "incremental_outcome", "pct_of_contribution")]
plot_response_curves(mmm_s1)


# ---- 4. Stage 2: all media + branded search -> conversions ----------------------
#
# bGQV enters as ORGANIC media (a treatment, not a control), so its own effect
# on conversions is estimated. Two settings matter:
#   * saturation_spec: no Hill curve for bGQV, so its effect is linear. That is
#     what makes "conversions per branded search" a single number to chain
#     with Stage 1 (and what Meridian's full-funnel analyzer requires).
#   * population_scaled_controls: generic search volume scales with population,
#     like the KPI.

#   * a prior for bGQV's share of conversions. Organic media use a
#     contribution prior, and Meridian's default, contribution_om =
#     Beta(1, 99), says brand search drives about 1% of conversions. Brand
#     search is usually a major driver, and with that default Stage 2 credits
#     almost nothing to it, so Video's indirect effect vanishes. Here we use a
#     wide prior centred on 30% (a real project would base it on brand studies
#     or past models, not on the simulation).

bgqv_share   # the simulation's value, for reference
contribution_bgqv <- prior_beta(3, 7)
plot_prior_density(list(contribution_om = contribution_bgqv))
qbeta(c(0.05, 0.5, 0.95), 3, 7) # 90% interval: about 9% to 56%

input_s2 <- common_input(funnel, "conversions", controls = "generic_gqv",
                         organic_media = "bgqv", revenue_per_kpi = "revenue_per_conversion")
spec_s2 <- model_spec(
  max_lag = 8, knots = 8,
  saturation_spec = list(bgqv = "none"),
  population_scaled_controls = list("generic_gqv"),
  prior = prior_distribution(contribution_om = contribution_bgqv)
)
mmm_s2 <- fit_model(input_s2, spec_s2)
rhat_summary(mmm_s2)
summary_metrics(mmm_s2, include_prior = FALSE)[, c("channel", "metric", "roi", "incremental_outcome")]

# A check worth making: a brand channel's carryover should look similar in
# both stages. If Stage 2 gives Video much longer carryover than Stage 1 did,
# Video's DIRECT effect is soaking up lagged brand effects, and its direct
# ROI (and so its total) is overstated. You will likely see that here.
rbind(
  stage1 = summary(model_draws(mmm_s1, "alpha_m", "posterior")$value),
  stage2 = summary(subset(model_draws(mmm_s2, "alpha_m", "posterior"), media_channel == "Video")$value)
)


# ---- 5. Combining the stages ------------------------------------------------------
#
# Meridian's AnalyzerFullFunnel combines the two fitted models. For every
# posterior draw (draw d of Stage 1 paired with draw d of Stage 2, so both
# stages need the same numbers of chains and draws) it
#   1. takes the extra branded search each channel caused, per region and
#      week, from Stage 1;
#   2. rescales it the way Stage 2 scales bGQV;
#   3. carries it over with Stage 2's adstock for bGQV;
#   4. multiplies by Stage 2's coefficient for bGQV in that region.
# That is the INDIRECT effect. Stage 2's own estimate for the channel is the
# REMAINING (direct) effect, and TOTAL = indirect + remaining.

ff <- full_funnel_analyzer(mmm_s2, mediator_models = list(bgqv = mmm_s1))

roi_decomposition <- full_funnel_roi(ff, confidence_level = 0.9)
roi_decomposition

# The same parts as incremental conversions, and the draws behind them:
full_funnel_incremental(ff, "indirect", use_kpi = TRUE)
indirect_draws <- full_funnel_incremental(ff, "indirect", use_kpi = TRUE, draws = TRUE)

truth_long <- rbind(
  data.frame(channel = truth$channel, effect = "remaining", value = truth$roi_direct),
  data.frame(channel = truth$channel, effect = "indirect", value = truth$roi_indirect),
  data.frame(channel = truth$channel, effect = "total", value = truth$roi_total)
)
ggplot(roi_decomposition, aes(effect, mean)) +
  geom_pointrange(aes(ymin = ci_lo, ymax = ci_hi), colour = "#4C72B0") +
  geom_point(data = truth_long, aes(effect, value), shape = 4, size = 3, colour = "grey20") +
  facet_wrap(~ channel, scales = "free_y") +
  labs(title = "Full-funnel ROI: indirect (through brand search), remaining (direct) and total",
       subtitle = "Posterior mean and 90% interval; x = simulation truth",
       x = NULL, y = "ROI (revenue per $)")

# Compare with the single-stage models:
compare <- rbind(
  data.frame(model = "A: no brand search",
             single_stage[single_stage$model == "A: no brand search", c("channel", "roi.mean")]),
  data.frame(model = "B: brand search as control",
             single_stage[single_stage$model == "B: brand search as control", c("channel", "roi.mean")]),
  data.frame(model = "Full funnel (total)",
             channel = roi_decomposition$channel[roi_decomposition$effect == "total"],
             roi.mean = roi_decomposition$mean[roi_decomposition$effect == "total"]),
  data.frame(model = "Truth", channel = truth$channel, roi.mean = truth$roi_total)
)
ggplot(compare, aes(roi.mean, channel, colour = model)) +
  geom_point(size = 3, position = position_dodge(width = 0.5)) +
  labs(title = "Total ROI by modelling approach", x = "ROI (revenue per $)", y = NULL, colour = NULL)


# ---- 6. Compounded carryover through the funnel -----------------------------------
#
# Video's indirect effect carries over twice: Video -> bGQV (Stage 1 adstock),
# then bGQV -> conversions (Stage 2 adstock on bGQV). The combined decay is the
# convolution of the two, so it can last up to max_lag1 + max_lag2 periods.

alpha_s1 <- model_draws(mmm_s1, "alpha_m", "posterior")
alpha_s2 <- model_draws(mmm_s2, "alpha_om", "posterior")
w1 <- adstock_weights(stats::median(alpha_s1$value), max_lag = 8, normalize = TRUE)
w2 <- adstock_weights(stats::median(alpha_s2$value), max_lag = 8, normalize = TRUE)
compound <- stats::convolve(w1, rev(w2), type = "open")
decay <- rbind(
  data.frame(path = "Video -> brand search (Stage 1)", lag = seq_along(w1) - 1, weight = unname(w1)),
  data.frame(path = "Brand search -> conversions (Stage 2)", lag = seq_along(w2) - 1, weight = unname(w2)),
  data.frame(path = "Video -> conversions via brand search", lag = seq_along(compound) - 1, weight = compound)
)
ggplot(decay, aes(lag, weight, colour = path)) +
  geom_line() + geom_point(size = 1) +
  labs(title = "Compounded adstock through the funnel (posterior medians)",
       x = "Weeks after exposure", y = "Weight (sums to 1)", colour = NULL) +
  theme(legend.position = "bottom", legend.direction = "vertical")


# ---- 7. Caveats ------------------------------------------------------------------
#
# * What this simulation shows: the full funnel recovers the mechanism (the
#   value of a branded search, and Video's indirect effect) and removes model
#   A's over-credit of Search. Video's DIRECT effect is still overstated in
#   Stage 2 (see the carryover check in section 4), so its total ROI is too
#   high. A tighter prior on brand channels' direct ROI, informed by
#   experiments, is the usual remedy. Fewer baseline knots (8 rather than 24)
#   also mattered here: a very flexible baseline competes with media for the
#   same weekly variation.
# * Two models need two sets of assumptions: confounders of brand media and
#   brand interest (Stage 1) AND of media, brand interest and the KPI
#   (Stage 2) must be measured. Unobserved confounding hurts more than in a
#   single-stage model.
# * Use the full funnel when the brand -> brand-interest path is substantial.
#   If Stage 1 finds little effect, a single-stage model may be more reliable.
# * Check convergence of Stage 1 before trusting anything downstream.
# * The indirect calculation above assumes bGQV is linear in Stage 2
#   (saturation "none"). Meridian's own analyzer requires the same.
# * For budget optimization with indirect effects, see Meridian's full-funnel
#   notebook: https://github.com/google/meridian/blob/main/demo/Meridian_Full_Funnel.ipynb
