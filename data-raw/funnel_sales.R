# Generates the `funnel_sales` example dataset: a simulated geo-level weekly
# panel for full-funnel (two-stage) modelling, where branded search volume
# (bGQV) mediates Video's effect on conversions and confounds Search.
# Run with: source("data-raw/funnel_sales.R")
#
# Six regions, 104 weeks. Three paid channels:
#   Video   upper funnel: mostly works by building brand search
#   Search  lower funnel: direct response. Search spend follows brand interest,
#           which is what makes brand search a confounder for it.
#   Social  mid funnel:   direct response
# plus
#   generic_gqv  category search interest (a control: it drives brand search
#                and conversions)
#   bgqv         branded search volume, the brand-equity mediator. Besides
#                Video, it moves with brand "news" (PR, word of mouth) that no
#                channel causes; that independent variation is what lets
#                Stage 2 learn how much a branded search is worth.
#
# The true direct, indirect and total effects come from noiseless
# counterfactuals and are stored in attr(funnel_sales, "truth").

SEED <- 2025
REVENUE_PER_CONVERSION <- 40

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
bgqv_share <- 1 - expected_bgqv_off() / base

funnel_sales <- funnel
for (col in c("conversions", "bgqv", "generic_gqv", "video_impressions", "search_clicks", "social_impressions")) {
  funnel_sales[[col]] <- round(funnel_sales[[col]])
}
for (col in c("video_spend", "search_spend", "social_spend")) {
  funnel_sales[[col]] <- round(funnel_sales[[col]], 2)
}
funnel_sales <- funnel_sales[order(funnel_sales$geo, funnel_sales$week), ]
rownames(funnel_sales) <- NULL

truth$channel <- factor(truth$channel, levels = c("Video", "Search", "Social"))
attr(funnel_sales, "truth") <- list(
  effects = truth,
  params = truth_params,
  bgqv_share = bgqv_share,
  revenue_per_conversion = REVENUE_PER_CONVERSION
)

usethis::use_data(funnel_sales, overwrite = TRUE)
