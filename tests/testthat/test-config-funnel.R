# Full-funnel configurations, organic media in single-stage configurations,
# and compounded carryover. Python-free except where noted.

funnel_channels <- function() {
  data.frame(
    channel = c("Video", "Search", "Social"),
    media = c("video_impressions", "search_clicks", "social_impressions"),
    spend = c("video_spend", "search_spend", "social_spend")
  )
}

funnel_cfg <- function(...) {
  funnel_config(
    kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
    channels = funnel_channels(), mediator_channels = "Video",
    controls = "generic_gqv", revenue_per_kpi = "revenue_per_conversion",
    data_source = "package:funnel_sales",
    scenarios = list(
      defaults = funnel_scenario(),
      brand_30pct = funnel_scenario(
        mediator = config_scenario(spec = list(max_lag = 8, knots = 8), priors = list(alpha_m = prior_beta(2, 2))),
        kpi = config_scenario(
          spec = list(max_lag = 8, knots = 8, population_scaled_controls = "generic_gqv"),
          priors = list(
            contribution_om = prior_beta(3, 7),
            roi_m = prior_lognormal(c(Video = 0.2, Search = 0.5, Social = 0.3), 0.9)
          )
        ),
        notes = "Brand search drives about 30% of conversions"
      )
    ),
    selected = "brand_30pct",
    check = list(seed = 2025),
    ...
  )
}

test_that("funnel_sales carries its simulation truth", {
  expect_identical(dim(funnel_sales), c(624L, 13L))
  truth <- attr(funnel_sales, "truth")
  expect_named(truth, c("effects", "params", "bgqv_share", "revenue_per_conversion"))
  expect_equal(truth$effects$roi_total, truth$effects$roi_direct + truth$effects$roi_indirect)
  expect_gt(truth$effects$roi_indirect[truth$effects$channel == "Video"], 0)
  expect_true(all(truth$effects$roi_indirect[truth$effects$channel != "Video"] == 0))
})

test_that("meridian_config() supports organic media and the funnel spec options", {
  cfg <- meridian_config(
    kpi = "conversions", time = "week", geo = "geo", channels = funnel_channels(),
    controls = "generic_gqv", organic_media = "bgqv",
    scenarios = list(s = config_scenario(
      spec = list(saturation_spec = list(bgqv = "none"), organic_media_prior_type = "contribution",
                  population_scaled_controls = "generic_gqv"),
      priors = list(contribution_om = prior_beta(c(bgqv = 3), c(bgqv = 7)))
    ))
  )
  expect_identical(cfg$organic_media, "bgqv")
  expect_output(print(cfg), "Organic media: bgqv")
  args <- config_input_args(cfg)
  expect_identical(args$organic_media, "bgqv")
  spec <- scenario_spec_args(cfg, "s")
  expect_identical(spec$population_scaled_controls, list("generic_gqv"))

  expect_error(config_scenario(spec = list(saturation_spec = "linear")), "hill")
  expect_error(config_scenario(spec = list(organic_media_prior_type = "roi")), "contribution")
  expect_error(
    meridian_config(kpi = "k", channels = data.frame(channel = "A", spend = "a"),
                    scenarios = list(x = config_scenario(priors = list(alpha_om = prior_beta(1, 2))))),
    "needs organic media"
  )
  expect_error(
    meridian_config(kpi = "k", channels = data.frame(channel = "A", spend = "a"), organic_media = "o",
                    scenarios = list(x = config_scenario(priors = list(alpha_om = prior_beta(c(1, 2), 2))))),
    "organic media columns"
  )
  expect_error(
    meridian_config(kpi = "k", channels = data.frame(channel = "A", spend = "a"), organic_media = "o",
                    scenarios = list(x = config_scenario(spec = list(population_scaled_controls = "z")))),
    "not among the controls"
  )
  expect_error(
    meridian_config(kpi = "k", channels = data.frame(channel = "A", spend = "a"), organic_media = "a"),
    "both paid and organic"
  )
})

test_that("funnel_config() builds both stages", {
  cfg <- funnel_cfg()
  expect_s3_class(cfg, "meridian_funnel_config")
  expect_identical(cfg$check$n_draws, 500L)
  expect_output(print(cfg), "Stage 1 \\(mediator model\\): bgqv ~ Video")
  expect_output(print(cfg), "bgqv \\(organic, linear\\)")
  expect_output(print(cfg$scenarios$brand_30pct), "Stage 2 \\(KPI\\)")

  med <- funnel_stage_config(cfg, "mediator")
  expect_identical(med$data$kpi, "bgqv")
  expect_identical(med$channels$channel, "Video")
  expect_null(med$data$revenue_per_kpi)
  expect_null(med$organic_media)

  kpi <- funnel_stage_config(cfg, "kpi")
  expect_identical(kpi$organic_media, "bgqv")
  expect_identical(kpi$channels$channel, c("Video", "Search", "Social"))
  expect_identical(kpi$scenarios$defaults$spec$saturation_spec, list(bgqv = "none"))

  all_none <- funnel_kpi_spec(list(saturation_spec = "none"), "bgqv", c("A", "B"))
  expect_identical(all_none$saturation_spec, list(A = "none", B = "none", bgqv = "none"))
  per_channel <- funnel_kpi_spec(list(saturation_spec = list(A = "hill")), "bgqv", "A")
  expect_identical(per_channel$saturation_spec, list(A = "hill", bgqv = "none"))
})

test_that("funnel_config() validates its inputs", {
  ch <- funnel_channels()
  expect_error(funnel_config(kpi = "conversions", mediator = "conversions", channels = ch), "different")
  expect_error(funnel_config(kpi = "conversions", mediator = "bgqv", channels = ch, controls = "bgqv"), "control")
  expect_error(funnel_config(kpi = "conversions", mediator = "bgqv", channels = ch, mediator_channels = "TV"),
               "not in")
  expect_error(
    funnel_config(kpi = "conversions", mediator = "bgqv", channels = ch,
                  scenarios = list(a = funnel_scenario(kpi = config_scenario(spec = list(saturation_spec = list(bgqv = "hill")))))),
    "linear"
  )
  expect_error(
    funnel_config(kpi = "conversions", mediator = "bgqv", channels = ch, mediator_channels = "Video",
                  scenarios = list(a = funnel_scenario(mediator = config_scenario(priors = list(roi_m = prior_lognormal(c(0.2, 0.3), 0.9)))))),
    "Stage 1"
  )
  expect_error(funnel_config(kpi = "conversions", mediator = "bgqv", channels = ch, scenarios = list(a = config_scenario())),
               "funnel_scenario")
  expect_error(funnel_scenario(mediator = list()), "config_scenario")
})

test_that("funnel configurations round-trip through JSON and YAML", {
  cfg <- funnel_cfg(fit = list(n_keep = 500))
  json <- withr::local_tempfile(fileext = ".json")
  write_config(cfg, json)
  expect_equal(read_config(json), cfg)
  expect_true(any(grepl('"type": "funnel"', readLines(json), fixed = TRUE)))

  testthat::skip_if_not_installed("yaml")
  yml <- withr::local_tempfile(fileext = ".yml")
  write_config(cfg, yml)
  expect_equal(read_config(yml), cfg)
})

test_that("schema version 1 files still read", {
  json <- withr::local_tempfile(fileext = ".json")
  writeLines('{"schema_version": 1, "data": {"kpi": "conversions", "time": "week", "geo": "region",
    "population": "population", "kpi_type": "non_revenue"},
    "channels": [{"channel": "TV", "spend": "tv_spend"}],
    "scenarios": {"base": {"spec": {"max_lag": 8}, "priors": {}}}, "selected": "base"}', json)
  cfg <- read_config(json)
  expect_s3_class(cfg, "meridian_config")
  expect_null(cfg$organic_media)
  expect_identical(cfg$scenarios$base$spec$max_lag, 8L)
})

test_that("config_code() writes a parseable two-stage script", {
  cfg <- funnel_cfg()
  exports <- getNamespaceExports("meridianR")
  allowed <- c(exports, "reticulate::use_virtualenv", "meridianR::funnel_sales")
  for (scenarios in list(NULL, "brand_30pct")) {
    code <- config_code(cfg, scenarios = scenarios)
    expect_no_error(parse(text = code))
    other <- setdiff(called_functions(code), allowed)
    is_base <- vapply(other, function(f) exists(f, envir = baseenv(), mode = "function"), logical(1))
    expect_identical(other[!is_base], character(), info = paste(other[!is_base], collapse = ", "))
  }
  one <- paste(config_code(cfg, scenarios = "brand_30pct"), collapse = "\n")
  expect_match(one, "input_mediator <- as_meridian_input(", fixed = TRUE)
  expect_match(one, 'organic_media = "bgqv"', fixed = TRUE)
  expect_match(one, 'saturation_spec = list(bgqv = "none")', fixed = TRUE)
  expect_match(one, "full_funnel_analyzer(mmm_kpi, mediator_models = list(bgqv = mmm_mediator))", fixed = TRUE)
  expect_match(one, "roi_m = prior_lognormal(c(0.2, 0.5, 0.3), 0.9)", fixed = TRUE)
  expect_match(one, "excludes observation-level likelihood noise", fixed = TRUE)
  expect_false(grepl("revenue_per_kpi", sub("# Stage 2.*$", "", one)))
  expect_snapshot(print(config_code(cfg)))
})

test_that("implied_funnel_adstock() convolves the two stages' carryover", {
  d <- implied_funnel_adstock(0.6, 0.3, max_lag = 8, max_lag_om = 4, channels = "Video")
  expect_identical(levels(d$path), c("media -> mediator", "mediator -> KPI", "compounded"))
  comp <- d[d$path == "compounded", ]
  expect_identical(nrow(comp), 13L)
  w1 <- adstock_weights(0.6, 8, normalize = TRUE)
  w2 <- adstock_weights(0.3, 4, normalize = TRUE)
  expect_equal(comp$median, unname(stats::convolve(w1, rev(w2), type = "open")))
  expect_equal(sum(comp$median), 1)

  per_channel <- implied_funnel_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("Video", "Display"),
                                        n_draws = 200, seed = 1)
  expect_setequal(unique(per_channel$channel), c("Video", "Display"))
  expect_true(all(per_channel$lower <= per_channel$median & per_channel$median <= per_channel$upper))
  expect_error(implied_funnel_adstock(0.5, c(0.2, 0.3)), "single")
  expect_s3_class(plot_implied_funnel_adstock(prior_beta(2, 2), 0.3, n_draws = 100, seed = 1), "ggplot")
})

test_that("config_model() builds both stages of a funnel configuration", {
  skip_if_no_meridian()
  # Stage 1 is a non-revenue KPI, so Meridian notes its ROI prior default.
  models <- suppressWarnings(config_model(funnel_cfg(), funnel_sales))
  expect_named(models, c("mediator", "kpi"))
  expect_s3_class(models$mediator, "meridian_model")
  expect_s3_class(models$kpi, "meridian_model")
})
