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
#    1. Simulated data where the true direct and indirect effects are known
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
REVENUE_PER_CONVERSION <- 40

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
# All the simulation's moving parts are in `simulate()`. Calling it with a
# channel switched off gives the counterfactual needed for the true effects.

geometric_adstock <- function(x, alpha) {
  as.numeric(stats::filter(x, alpha, method = "recursive"))
}
hill <- function(x, ec, slope) x^slope / (x^slope + ec^slope)

truth_params <- list(
  video  = list(alpha = 0.60, ec = 1.0, slope = 1.2), # Video -> bGQV
  search = list(alpha = 0.20, ec = 0.8, slope = 1.0), # Search -> conversions
  social = list(alpha = 0.40, ec = 0.9, slope = 1.0), # Social -> conversions
  bgqv_alpha = 0.30,          # carryover of brand search into conversions
  video_to_bgqv = 1500,       # max bGQV per million people from Video
  bgqv_to_conv = 0.06,        # conversions per branded search (linear)
  video_direct = 15,          # max direct conversions per million from Video
  search_direct = 140,
  social_direct = 70
)

set.seed(SEED)
geos <- data.frame(geo = paste0("Region", 1:6), population = c(8, 5, 4, 3, 2.5, 1.5) * 1e6)
weeks <- seq(as.Date("2022-01-03"), by = 7, length.out = 104)
n_t <- length(weeks)
season <- sin(2 * pi * seq_len(n_t) / 52)

panel <- do.call(rbind, lapply(seq_len(nrow(geos)), function(g) {
  s <- geos$population[g] / 1e6 # millions of people
  flights <- rep(c(1, 1, 1, 1, 0, 0, 0, 0), length.out = n_t) # Video bursts
  generic_pc <- 5000 * (1 + 0.25 * season) * exp(rnorm(n_t, 0, 0.05))
  data.frame(
    geo = geos$geo[g], week = weeks, population = geos$population[g],
    video_spend  = s * 9000 * flights * exp(rnorm(n_t, 0, 0.3)),
    social_spend = s * 2500 * exp(rnorm(n_t, 0, 0.35)),
    generic_gqv  = s * generic_pc,
    brand_news   = as.numeric(stats::arima.sim(list(ar = 0.7), n_t, sd = 0.5)),
    noise_bgqv   = rnorm(n_t, 0, 0.03),
    noise_conv   = rnorm(n_t, 0, 0.03),
    noise_search = rnorm(n_t, 0, 0.15)
  )
}))
panel$search_spend <- NA_real_ # set below, from brand interest

# Expected bGQV and conversions, optionally with a channel's effect removed:
#   off_video_bgqv   Video does not build brand search (removes the indirect path)
#   off_video_direct Video has no direct effect on conversions
#   off_search, off_social
simulate <- function(d, off = character(), noise = TRUE) {
  p <- truth_params
  out <- d
  out$bgqv <- NA_real_
  out$conversions <- NA_real_
  for (g in unique(d$geo)) {
    i <- which(d$geo == g)
    s <- d$population[i][1] / 1e6
    # Media effects in per-capita, median-scaled units, as Meridian sees them.
    x <- function(col, alpha) {
      a <- geometric_adstock(d[[col]][i] / s, alpha)
      a / stats::median(a[a > 0])
    }
    h_video  <- hill(x("video_spend", p$video$alpha), p$video$ec, p$video$slope)
    h_search <- hill(x("search_spend", p$search$alpha), p$search$ec, p$search$slope)
    h_social <- hill(x("social_spend", p$social$alpha), p$social$ec, p$social$slope)
    generic_pc <- d$generic_gqv[i] / s

    bgqv_pc <- 1500 + 0.25 * generic_pc + 600 * d$brand_news[i] +
      (if ("video_bgqv" %in% off) 0 else p$video_to_bgqv * h_video)
    if (noise) bgqv_pc <- bgqv_pc * exp(d$noise_bgqv[i])
    out$bgqv[i] <- s * bgqv_pc
    if (anyNA(d$search_spend[i])) next # first pass: brand search only

    conv_pc <- 250 + 30 * seq_along(i) / length(i) + 40 * season + 0.03 * generic_pc +
      p$bgqv_to_conv * geometric_adstock(bgqv_pc, p$bgqv_alpha) * (1 - p$bgqv_alpha) +
      (if ("video_direct" %in% off) 0 else p$video_direct * h_video) +
      (if ("search" %in% off) 0 else p$search_direct * h_search) +
      (if ("social" %in% off) 0 else p$social_direct * h_social)
    if (noise) conv_pc <- conv_pc * exp(d$noise_conv[i])

    out$conversions[i] <- s * conv_pc
  }
  out
}

# Search spend follows observed brand interest; then simulate conversions.
# Part of the search budget follows brand interest from news and category
# demand (not Video's bursts, which brand-term bids rarely react to); the rest
# moves with budget decisions. Without that independent part, Search and
# brand search would be inseparable.
search_budget <- ave(panel$population, panel$geo, FUN = function(p) {
  p[1] / 1e6 * 1500 * exp(as.numeric(stats::arima.sim(list(ar = 0.5), length(p), sd = 0.35)))
})
organic_interest <- simulate(panel, off = "video_bgqv")$bgqv
panel$search_spend <- (0.4 * organic_interest + search_budget) * exp(panel$noise_search)
panel$video_impressions  <- panel$video_spend * 120 * exp(rnorm(nrow(panel), 0, 0.1))
panel$search_clicks      <- panel$search_spend * 1.5 * exp(rnorm(nrow(panel), 0, 0.1))
panel$social_impressions <- panel$social_spend * 200 * exp(rnorm(nrow(panel), 0, 0.1))
funnel <- simulate(panel)
funnel$revenue_per_conversion <- REVENUE_PER_CONVERSION
funnel <- funnel[c("geo", "week", "population", "conversions", "revenue_per_conversion",
                   "bgqv", "generic_gqv", "video_impressions", "video_spend",
                   "search_clicks", "search_spend", "social_impressions", "social_spend")]
str(funnel)

# The truth, from counterfactuals without noise: incremental conversions over
# the whole period, split into direct and indirect (through brand search).
expected <- function(off = character()) sum(simulate(panel, off, noise = FALSE)$conversions)
expected_bgqv_off <- function() {
  old <- truth_params$bgqv_to_conv
  truth_params$bgqv_to_conv <<- 0
  on.exit(truth_params$bgqv_to_conv <<- old)
  expected()
}
base <- expected()
spend <- colSums(funnel[c("video_spend", "search_spend", "social_spend")])
truth <- data.frame(
  channel  = c("Video", "Search", "Social"),
  direct   = c(base - expected("video_direct"), base - expected("search"), base - expected("social")),
  indirect = c(base - expected("video_bgqv"), 0, 0)
)
truth$total <- truth$direct + truth$indirect
truth$roi_total <- truth$total * REVENUE_PER_CONVERSION / spend
truth$roi_direct <- truth$direct * REVENUE_PER_CONVERSION / spend
truth$roi_indirect <- truth$indirect * REVENUE_PER_CONVERSION / spend
truth
# Video's effect is mostly indirect: it makes people search for the brand.

# How much of all conversions branded search drives (used as a reference below):
bgqv_share <- 1 - expected_bgqv_off() / base

ggplot(stats::aggregate(cbind(bgqv, conversions) ~ week, funnel, sum),
       aes(week, bgqv)) +
  geom_line(colour = "#4C72B0") +
  labs(title = "Branded search volume (all regions)",
       subtitle = "Rises during Video flights, with carryover", x = NULL, y = "bGQV")


# ---- 2. Why a single-stage model is biased here -------------------------------
#
# Two tempting single-stage models:
#   A) ignore brand search entirely
#   B) include brand search as a control
# Fit both and compare Video's ROI with the truth.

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
