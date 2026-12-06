# Full-funnel analysis wraps Meridian's AnalyzerFullFunnel, bundled unchanged
# in inst/python. These tests fit two tiny models, so they need Python and
# Meridian 2.2 or later.

skip_if_no_full_funnel <- function() {
  skip_if_no_meridian()
  testthat::skip_if(
    numeric_version(as.character(meridian_version())) < numeric_version("2.2.0"),
    "Full-funnel analysis needs Meridian 2.2 or later"
  )
}

test_that("the bundled AnalyzerFullFunnel is Meridian's notebook code, unchanged", {
  path <- system.file("python", "meridian_full_funnel.py", package = "meridianR")
  expect_true(nzchar(path))
  src <- paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(src, "Licensed under the Apache License", fixed = TRUE)
  expect_match(src, "class AnalyzerFullFunnel(analyzer.Analyzer):", fixed = TRUE)
  expect_match(src, "def compute_roi_decomposition(", fixed = TRUE)
  expect_match(src, "Copyright The Meridian Authors", fixed = TRUE)
  licence <- system.file("python", "LICENSE-APACHE-2.0", package = "meridianR")
  expect_true(nzchar(licence))
  expect_match(readLines(licence, n = 3)[2], "Apache License")
})

.ff_cache <- new.env(parent = emptyenv())
two_stage_toy <- function() {
  if (is.null(.ff_cache$models)) {
    df <- toy_df(n_geos = 2, n_weeks = 30)
    set.seed(2)
    df$brand_search <- 500 + 0.05 * df$tv_impr + stats::runif(nrow(df), 0, 50)
    df$kpi <- df$kpi + 0.3 * df$brand_search
    df$search_spend <- stats::runif(nrow(df), 100, 600)
    df$search_clicks <- df$search_spend * 2
    stage1 <- meridian_model(
      as_meridian_input(df, kpi = "brand_search", geo = "geo", population = "population",
                        media = "tv_impr", media_spend = "tv_spend", media_channels = "TV",
                        controls = "price"),
      model_spec(max_lag = 2)
    )
    stage2 <- meridian_model(
      as_meridian_input(df, kpi = "kpi", geo = "geo", population = "population",
                        media = c("tv_impr", "search_clicks"), media_spend = c("tv_spend", "search_spend"),
                        media_channels = c("TV", "Search"), controls = "price",
                        organic_media = "brand_search"),
      model_spec(max_lag = 2, saturation_spec = list(brand_search = "none"))
    )
    for (m in list(stage1, stage2)) {
      fit(m, prior_draws = 20, n_chains = 1, n_adapt = 30, n_burnin = 30, n_keep = 30, seed = 1)
    }
    .ff_cache$models <- list(stage1 = stage1, stage2 = stage2)
  }
  .ff_cache$models
}

test_that("full_funnel_roi() decomposes ROI into indirect and remaining parts", {
  skip_if_no_full_funnel()
  m <- two_stage_toy()
  ff <- full_funnel_analyzer(m$stage2, list(brand_search = m$stage1))
  expect_s3_class(ff, "meridian_full_funnel_analyzer")
  expect_s3_class(ff, "meridian_analyzer")

  roi <- full_funnel_roi(ff)
  expect_named(roi, c("channel", "effect", "mean", "ci_lo", "ci_hi"))
  expect_equal(unique(roi$channel), c("TV", "Search"))
  wide <- stats::setNames(roi$mean, paste(roi$channel, roi$effect))
  expect_equal(unname(wide["TV total"]), unname(wide["TV indirect"] + wide["TV remaining"]), tolerance = 1e-6)
  # Search has no Stage 1 model, so it has no indirect effect.
  expect_equal(unname(wide["Search indirect"]), 0)
  expect_true(all(is.finite(roi$mean)))
})

test_that("full_funnel_incremental() matches the ROI decomposition", {
  skip_if_no_full_funnel()
  m <- two_stage_toy()
  ff <- full_funnel_analyzer(m$stage2, list(brand_search = m$stage1))
  d <- full_funnel_incremental(ff, "indirect", draws = TRUE)
  expect_named(d, c("chain", "draw", "channel", "incremental_outcome"))
  expect_equal(nrow(d), 30L * 2L)
  s <- full_funnel_incremental(ff, "total")
  expect_equal(s$metric, rep(c("mean", "median", "ci_lo", "ci_hi"), 2))

  spend <- c(TV = sum(toy_df(n_geos = 2, n_weeks = 30)$tv_spend))
  roi <- full_funnel_roi(ff)
  tv_indirect <- mean(d$incremental_outcome[d$channel == "TV"]) / spend[["TV"]]
  expect_equal(roi$mean[roi$channel == "TV" & roi$effect == "indirect"], tv_indirect, tolerance = 1e-4)
})

test_that("the decomposition also works on prior draws", {
  skip_if_no_full_funnel()
  m <- two_stage_toy()
  ff <- full_funnel_analyzer(m$stage2, list(brand_search = m$stage1))
  roi <- full_funnel_roi(ff, use_posterior = FALSE)
  expect_named(roi, c("channel", "effect", "mean", "ci_lo", "ci_hi"))
  wide <- stats::setNames(roi$mean, paste(roi$channel, roi$effect))
  expect_equal(unname(wide["TV total"]), unname(wide["TV indirect"] + wide["TV remaining"]), tolerance = 1e-6)
  expect_equal(unname(wide["Search indirect"]), 0)

  d <- full_funnel_incremental(ff, "indirect", draws = TRUE, use_posterior = FALSE)
  expect_equal(nrow(d), 20L * 2L) # prior_draws = 20
  spend <- sum(toy_df(n_geos = 2, n_weeks = 30)$tv_spend)
  expect_equal(unname(wide["TV indirect"]), mean(d$incremental_outcome[d$channel == "TV"]) / spend, tolerance = 1e-4)
  expect_error(full_funnel_roi(ff, use_posterior = "no"), "TRUE or FALSE")
})

test_that("full_funnel_analyzer() reports Meridian's validation errors", {
  skip_if_no_full_funnel()
  m <- two_stage_toy()
  expect_error(full_funnel_analyzer(m$stage2, list(not_a_channel = m$stage1)), "full-funnel analyzer")
  expect_error(full_funnel_analyzer(m$stage2, list(m$stage1)), "named list")
  expect_error(full_funnel_roi(analyzer(m$stage2)), "full_funnel_analyzer")
})
