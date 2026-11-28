test_that("priors and model_spec construct", {
  skip_if_no_meridian()
  p <- prior_distribution(roi_m = prior_lognormal(0.2, 0.9))
  expect_s3_class(p, "meridian_prior")

  spec <- model_spec(prior = p, max_lag = 4, media_effects_dist = "log_normal")
  expect_s3_class(spec, "meridian_model_spec")

  tbl <- prior_table(p, fields = "roi_m")
  expect_s3_class(tbl, "tbl_df")
  expect_equal(tbl$parameter, "roi_m")
  expect_length(tbl$distribution, 1)
  expect_true(length(tbl$parameters[[1]]) > 0)
  expect_gt(nrow(prior_table(prior_distribution())), 0)

  vector_prior <- prior_distribution(
    alpha_m = prior_beta(c(2, 3), c(4, 5))
  )
  vector_row <- prior_table(vector_prior, fields = "alpha_m")
  expect_equal(
    unlist(vector_row$parameters[[1]]$concentration1),
    c(2, 3)
  )
})

test_that("model_spec forwards prior types and adstock options", {
  skip_if_no_meridian()
  spec <- model_spec(
    prior = prior_distribution(contribution_m = prior_beta(c(2, 1), c(15, 20))),
    media_prior_type = "contribution",
    adstock_decay_spec = "binomial",
    max_lag = 6
  )
  expect_equal(reticulate::py_to_r(spec$effective_media_prior_type), "contribution")
  expect_equal(reticulate::py_to_r(spec$max_lag), 6L)
  expect_match(paste(cli::cli_fmt(print(spec)), collapse = "\n"), "media_prior_type: contribution")
})

test_that("meridian_model builds and samples the prior", {
  skip_if_no_meridian()
  df <- toy_df()
  input <- as_meridian_input(
    df,
    kpi = "kpi", geo = "geo", population = "population",
    media_spend = "tv_spend", media = "tv_impr", media_channels = "TV",
    controls = "price"
  )
  mmm <- meridian_model(input, model_spec(max_lag = 4))
  expect_s3_class(mmm, "meridian_model")
  effective_priors <- prior_table(mmm, fields = c("roi_m", "alpha_m"))
  expect_equal(effective_priors$parameter, c("roi_m", "alpha_m"))
  expect_false("posterior" %in% model_groups(mmm))

  sample_prior(mmm, 20)
  expect_true("prior" %in% model_groups(mmm))

  draws <- model_draws(mmm, "alpha_m", group = "prior")
  expect_s3_class(draws, "tbl_df")
  expect_true(all(c("chain", "draw", "value", "parameter", "group") %in%
    names(draws)))
  expect_true(any(grepl("channel", names(draws))))
  expect_equal(unique(draws$parameter), "alpha_m")
  expect_equal(unique(draws$group), "prior")
})

test_that("save_model / load_model round-trip in both formats", {
  skip_if_no_meridian()
  mmm <- fitted_toy_model()
  dir <- withr::local_tempdir()

  pkl <- suppressWarnings(save_model(mmm, file.path(dir, "m.pkl")))
  expect_true(file.exists(pkl))
  expect_s3_class(suppressWarnings(load_model(pkl)), "meridian_model")

  skip_if_not(schema_serde_available(), "Meridian schema extra not installed")
  bin <- save_model(mmm, file.path(dir, "m.binpb"))
  expect_true(file.size(bin) > 0)
  m2 <- load_model(bin)
  expect_s3_class(m2, "meridian_model")
  expect_true("posterior" %in% model_groups(m2))

  auto <- save_model(mmm, file.path(dir, "m"))
  expect_equal(basename(auto), "m.binpb")
})
