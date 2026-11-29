# Checks that the pure-R prior helpers agree with Meridian, and the
# Python-backed prior tools. These need the Meridian Python package.

toy_input <- function(n_weeks = 12) {
  as_meridian_input(
    toy_df(n_geos = 2, n_weeks = n_weeks),
    kpi = "kpi", geo = "geo", population = "population",
    media_spend = "tv_spend", media = "tv_impr", media_channels = "TV",
    controls = "price"
  )
}

dist_as_details <- function(d) {
  list(
    distribution = if (identical(d$family, "ShiftedLogNormal")) "LogNormal + Shift" else d$family,
    parameters = lapply(d$params, unname)
  )
}

test_that("as_tfd() builds Meridian distributions from pure-R priors", {
  skip_if_no_meridian()
  b <- as_tfd(prior_beta(c(3, 2), c(20, 30)))
  expect_true(inherits(b, "python.builtin.object"))
  expect_identical(as_tfd(b), b)
  expect_true(inherits(reticulate::r_to_py(prior_lognormal(0, 1)), "python.builtin.object"))
  shifted <- as_tfd(prior_fields()$default[[match("ec_rf", prior_fields()$field)]])
  expect_match(reticulate::py_str(reticulate::py_get_attr(shifted, "__class__")), "TransformedDistribution")
  expect_error(as_tfd("beta"), "constructor")
})

test_that("prior_fields() defaults match Meridian's PriorDistribution", {
  skip_if_no_meridian()
  f <- prior_fields()
  meridian_defaults <- prior_table(prior_distribution())
  expect_setequal(meridian_defaults$parameter, f$field)
  for (i in seq_len(nrow(f))) {
    row <- meridian_defaults[meridian_defaults$parameter == f$field[[i]], ]
    ours <- dist_as_details(f$default[[i]])
    expect_true(
      meridianR:::same_prior(ours$distribution, ours$parameters, row$distribution, row$parameters[[1]]),
      info = f$field[[i]]
    )
  }
})

test_that("adstock_weights() matches Meridian's decay weights", {
  skip_if_no_meridian()
  ah <- reticulate::import("meridian.model.adstock_hill")
  np <- reticulate::import("numpy", convert = FALSE)
  alphas <- c(0.05, 0.3, 0.55, 0.9, 1)
  for (decay in c("geometric", "binomial")) {
    for (normalize in c(TRUE, FALSE)) {
      py <- reticulate::py_to_r(np$asarray(ah$compute_decay_weights(
        alpha = np$asarray(alphas, dtype = "float64"),
        l_range = np$arange(8L, -1L, -1L, dtype = "float64"),
        window_size = 9L, decay_functions = decay, normalize = normalize
      )))
      ours <- adstock_weights(alphas, max_lag = 8, decay = decay, normalize = normalize)
      expect_equal(unname(ours), unname(py[, ncol(py):1]), tolerance = 1e-6, info = decay)
    }
  }
})

test_that("prior_table(compare = TRUE) shows Meridian's ROI replacement", {
  skip_if_no_meridian()
  df <- toy_df(n_geos = 2, n_weeks = 12)
  mmm <- suppressWarnings(meridian_model(toy_input(), model_spec(max_lag = 2)))
  cmp <- prior_table(mmm, compare = TRUE)
  expect_true(all(c("configured_distribution", "configured_parameters", "changed", "note") %in% names(cmp)))
  # Meridian replaces both ROI priors when the rule applies, even without R&F channels.
  expect_setequal(cmp$parameter[cmp$changed], c("roi_m", "roi_rf"))
  expect_match(cmp$note[cmp$parameter == "roi_m"], "total media contribution")

  ours <- roi_prior_from_contribution(df$kpi, df["tv_spend"])
  effective <- cmp$parameters[[match("roi_m", cmp$parameter)]]
  expect_equal(unlist(effective$loc)[1], unname(ours$params$loc), tolerance = 1e-5)
  expect_equal(unlist(effective$scale)[1], unname(ours$params$scale), tolerance = 1e-5)

  contribution <- suppressWarnings(meridian_model(toy_input(), model_spec(
    max_lag = 2, media_prior_type = "contribution",
    prior = prior_distribution(contribution_m = prior_beta(3, 20))
  )))
  expect_false(any(prior_table(contribution, compare = TRUE)$changed))
  expect_error(prior_table(prior_distribution(), compare = TRUE), "meridian_model")
})

test_that("prior_metrics() summarizes prior ROI and contribution", {
  skip_if_no_meridian()
  mmm <- suppressWarnings(meridian_model(toy_input(), model_spec(max_lag = 2)))
  expect_error(prior_metrics(mmm), "sample_prior")
  suppressWarnings(sample_prior(mmm, n_draws = 20, seed = 1))

  pm <- suppressWarnings(prior_metrics(mmm))
  expect_s3_class(pm, "tbl_df")
  expect_setequal(unique(pm$channel), c("TV", "All Channels"))
  expect_setequal(unique(pm$metric), c("mean", "median", "ci_lo", "ci_hi"))
  expect_true(all(is.finite(pm$roi)) && all(is.finite(pm$pct_of_contribution)))
  draws <- suppressWarnings(prior_metrics(mmm, draws = TRUE))
  expect_identical(nrow(draws), 40L)

  if (numeric_version(meridian_version()) >= "2.2.0") {
    sm <- suppressWarnings(summary_metrics(mmm, include_posterior = FALSE))
    sm <- sm[sm$distribution == "prior" & sm$metric %in% pm$metric, ]
    joined <- merge(pm, sm, by = c("channel", "metric"), suffixes = c("", ".meridian"))
    expect_identical(nrow(joined), nrow(pm))
    expect_equal(joined$roi, joined$roi.meridian, tolerance = 1e-6)
    expect_equal(joined$pct_of_contribution, joined$pct_of_contribution.meridian, tolerance = 1e-6)
  }
})

test_that("config_model() and generated code run against Meridian", {
  skip_if_no_meridian()
  toy <- toy_df(n_geos = 2, n_weeks = 12)
  cfg <- meridian_config(
    kpi = "kpi", channels = data.frame(channel = "TV", media = "tv_impr", spend = "tv_spend"),
    controls = "price", data_source = "object:toy",
    scenarios = list(
      default_priors = config_scenario(spec = list(max_lag = 2)),
      contribution = config_scenario(
        spec = list(max_lag = 2, media_prior_type = "contribution"),
        priors = list(contribution_m = prior_beta(3, 20))
      )
    ),
    check = list(n_draws = 10, seed = 1)
  )
  mmm <- suppressWarnings(config_model(cfg, toy, "contribution"))
  expect_s3_class(mmm, "meridian_model")
  expect_identical(prior_table(mmm, "contribution_m")$distribution, "Beta")

  code <- unclass(config_code(cfg, sections = c("data", "prior_check")))
  code <- setdiff(code, c("reticulate::use_virtualenv(\"r-meridian\", required = TRUE)", "library(meridianR)"))
  env <- new.env(parent = asNamespace("meridianR"))
  env$toy <- toy
  suppressWarnings(eval(parse(text = code), envir = env))
  expect_setequal(unique(env$prior_summary$variant), c("default_priors", "contribution"))
})
