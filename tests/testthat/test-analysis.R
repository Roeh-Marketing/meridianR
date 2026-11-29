test_that("analysis accessors return tidy tibbles", {
  skip_if_no_meridian()
  mmm <- fitted_toy_model()

  sm <- summary_metrics(mmm)
  expect_s3_class(sm, "tbl_df")
  expect_true(all(c("channel", "metric", "distribution", "roi") %in% names(sm)))

  expect_s3_class(response_curves(mmm), "tbl_df")
  expect_s3_class(hill_curves(mmm), "tbl_df")
  expect_s3_class(adstock_decay(mmm), "tbl_df")
  expect_true(all(c("param", "max_rhat") %in% names(rhat_summary(mmm))))
  expect_true(all(c("time", "expected", "actual") %in% names(expected_vs_actual(mmm))))
})

test_that("analyzer() is reusable and accessors accept it", {
  skip_if_no_meridian()
  a <- analyzer(fitted_toy_model())
  expect_s3_class(a, "meridian_analyzer")
  expect_s3_class(summary_metrics(a), "tbl_df")
})

test_that("prior predictive outcomes work before posterior fitting", {
  skip_if_no_meridian()
  input <- as_meridian_input(
    toy_df(n_geos = 2, n_weeks = 12),
    kpi = "kpi", geo = "geo", population = "population",
    media_spend = "tv_spend", media = "tv_impr", media_channels = "TV",
    controls = "price"
  )
  mmm <- meridian_model(input, model_spec(max_lag = 2))
  sample_prior(mmm, n_draws = 8, seed = 1)

  prior <- prior_predictive(mmm)
  expect_s3_class(prior, "tbl_df")
  expect_true(all(c("chain", "draw", "time", "expected", "actual") %in% names(prior)))
  expect_equal(length(unique(prior$time)), 12L)
  expect_true(all(is.finite(prior$expected)))
  expect_true(all(is.finite(prior$actual)))

  by_geo <- prior_predictive(mmm, aggregate_geos = FALSE)
  expect_true("geo" %in% names(by_geo))
  expect_equal(length(unique(by_geo$geo)), 2L)
  expect_s3_class(plot_prior_predictive(mmm), "ggplot")
})

test_that("plot_* functions return ggplot objects", {
  skip_if_no_meridian()
  mmm <- fitted_toy_model()
  expect_s3_class(plot_model_fit(mmm), "ggplot")
  expect_s3_class(plot_roi(mmm), "ggplot")
  expect_s3_class(plot_contribution(mmm), "ggplot")
  expect_s3_class(plot_response_curves(mmm), "ggplot")
  expect_s3_class(plot_hill_curves(mmm), "ggplot")
  expect_s3_class(plot_adstock_decay(mmm), "ggplot")
  expect_s3_class(plot_rhat(mmm), "ggplot")
  expect_s3_class(
    plot_prior_posterior(
      mmm, "alpha_m",
      truth = data.frame(parameter = "alpha_m", media_channel = "TV", value = 0.55)
    ),
    "ggplot"
  )
  expect_s3_class(plot_prior_posterior(mmm, "slope_m"), "ggplot")
  expect_s3_class(plot_prior_posterior(mmm, c("alpha_m", "tau_g")), "ggplot")
})

test_that("autoplot dispatches by type and validates it", {
  skip_if_no_meridian()
  mmm <- fitted_toy_model()
  expect_s3_class(autoplot(mmm, type = "roi"), "ggplot")
  expect_error(autoplot(mmm, type = "nope"))
})
