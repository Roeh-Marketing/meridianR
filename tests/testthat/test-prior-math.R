# Pure-R prior helpers: none of these tests need Python.

trapezoid <- function(x, y) sum(diff(x) * (utils::head(y, -1) + utils::tail(y, -1)) / 2)

test_that("constructors return pure-R priors and validate parameters", {
  b <- prior_beta(c(TV = 3, Search = 2), c(20, 30))
  expect_s3_class(b, "meridian_dist")
  expect_identical(b$family, "Beta")
  expect_identical(format(b), "prior_beta(c(TV = 3, Search = 2), c(20, 30))")
  expect_output(print(b), "Channels: TV, Search")
  expect_identical(format(prior_lognormal(0.2, 0.9)), "prior_lognormal(0.2, 0.9)")

  expect_error(prior_normal(0, -1), "greater than zero")
  expect_error(prior_uniform(1, 0), "less than")
  expect_error(prior_beta(c(1, 2, 3), c(1, 2)), "common length")
  expect_error(prior_lognormal("a", 1), "finite numbers")
  expect_error(prior_halfnormal(NA), "finite numbers")
})

test_that("format() gives code that rebuilds the prior", {
  priors <- list(
    prior_lognormal(0.2, 0.9), prior_normal(0, 5), prior_halfnormal(5),
    prior_truncated_normal(0.8, 0.8, 0.1, 10), prior_uniform(0, 1),
    prior_beta(c(3, 2), c(20, 30)), prior_deterministic(1, name = "slope")
  )
  for (p in priors) {
    expect_identical(eval(parse(text = format(p))), p)
  }
})

test_that("prior_fields() lists Meridian's 36 fields with default priors", {
  f <- prior_fields()
  expect_s3_class(f, "tbl_df")
  expect_identical(nrow(f), 36L)
  expect_false(anyDuplicated(f$field) > 0)
  expect_true(all(vapply(f$default, inherits, logical(1), "meridian_dist")))
  expect_true(all(f$support %in% c("positive", "unit", "signed_unit", "real")))
  expect_identical(format(f$default[[match("roi_m", f$field)]]), "prior_lognormal(0.2, 0.9)")
  expect_identical(format(f$default[[match("ec_rf", f$field)]]), "LogNormal(0.7, 0.4) shifted by 0.1")
})

test_that("prior_density() integrates to one for every default prior", {
  f <- prior_fields()
  for (i in seq_len(nrow(f))) {
    d <- prior_density(f$default[[i]])
    if (all(d$point_mass)) {
      expect_identical(nrow(d), 1L)
      next
    }
    expect_equal(trapezoid(d$x, d$density), 1, tolerance = 0.02, info = f$field[[i]])
  }
})

test_that("prior_density() handles channels, lists, grids and prior_table() rows", {
  d <- prior_density(prior_beta(c(3, 2), c(20, 30)), channels = c("TV", "Search"))
  expect_setequal(unique(d$channel), c("TV", "Search"))
  for (ch in c("TV", "Search")) {
    expect_equal(trapezoid(d$x[d$channel == ch], d$density[d$channel == ch]), 1, tolerance = 0.01)
  }

  tn <- prior_density(prior_truncated_normal(0.8, 0.8, 0.1, 10), x = c(0, 0.05, 0.5, 11))
  expect_identical(tn$density[c(1, 2, 4)], c(0, 0, 0))
  expect_equal(tn$density[3], dnorm(0.5, 0.8, 0.8) / (pnorm(10, 0.8, 0.8) - pnorm(0.1, 0.8, 0.8)))

  both <- prior_density(list(alpha_m = prior_beta(1, 3), slope_m = prior_deterministic(1)))
  expect_setequal(unique(both$parameter), c("alpha_m", "slope_m"))
  expect_true(all(both$point_mass[both$parameter == "slope_m"]))

  table_rows <- tibble::tibble(
    parameter = c("roi_m", "ec_rf"),
    distribution = c("LogNormal", "LogNormal + Shift"),
    parameters = list(list(loc = c(-3.7, -3.7), scale = c(0.6, 0.6)),
                      list(loc = 0.7, scale = 0.4, shift = 0.1))
  )
  from_table <- prior_density(table_rows)
  expect_setequal(unique(from_table$parameter), c("roi_m", "ec_rf"))
  expect_true(min(from_table$x[from_table$parameter == "ec_rf"]) >= 0.1)

  expect_error(prior_density(list(prior_beta(1, 1))), "must be named")
  expect_error(prior_density("roi_m"), "meridian_dist")
})

test_that("adstock_weights() follows Meridian's formulas", {
  expect_equal(unname(adstock_weights(0.5, max_lag = 3)), 0.5^(0:3))
  w <- unname(adstock_weights(0.4, max_lag = 4, decay = "binomial"))
  expect_equal(w, (1 - (0:4) / 5)^(1 / 0.4 - 1))
  expect_equal(sum(adstock_weights(0.7, normalize = TRUE)), 1)

  m <- adstock_weights(c(0, 1), max_lag = 3, decay = "binomial")
  expect_identical(dim(m), c(2L, 4L))
  expect_equal(unname(m[1, ]), c(1, 0, 0, 0))
  expect_equal(unname(m[2, ]), c(1, 1, 1, 1))
  expect_equal(unname(adstock_weights(0, max_lag = 2)), c(1, 0, 0))
  expect_length(adstock_weights(0.5, max_lag = 8, n_times = 4), 4)

  expect_error(adstock_weights(1.2), "between 0 and 1")
  expect_error(adstock_weights(0.5, max_lag = -1), "non-negative")
})

test_that("hill_saturation() is half its maximum at ec", {
  expect_equal(hill_saturation(0.8, ec = 0.8, slope = 1.3), 0.5)
  expect_equal(hill_saturation(c(0, 2), ec = 1, slope = 1), c(0, 2 / 3))
  expect_error(hill_saturation(1, ec = 0), "greater than zero")
})

test_that("roi_prior_from_contribution() reproduces Meridian's rewrite on sales", {
  r <- roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")])
  expect_s3_class(r, "meridian_dist")
  expect_equal(unname(r$params$loc), -3.767186, tolerance = 1e-6)
  expect_equal(unname(r$params$scale), 0.5938505, tolerance = 1e-6)
  totals <- colSums(sales[c("tv_spend", "search_spend")])
  expect_equal(roi_prior_from_contribution(sales$conversions, totals), r)
  expect_error(roi_prior_from_contribution(sales$conversions, c(0, 0)), "positive sum")
})

test_that("implied curves summarize prior draws reproducibly", {
  a <- implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"), seed = 1)
  expect_s3_class(a, "tbl_df")
  expect_setequal(unique(a$channel), c("TV", "Search"))
  expect_identical(nrow(a), 18L)
  expect_true(all(a$lower <= a$median & a$median <= a$upper))
  expect_identical(a, implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"), seed = 1))

  fixed <- implied_adstock(0.5, max_lag = 4, n_draws = 10)
  expect_equal(fixed$median, unname(adstock_weights(0.5, max_lag = 4)))
  expect_equal(fixed$lower, fixed$upper)

  per_channel_decay <- implied_adstock(prior_beta(c(3, 2), c(3, 4)), decay = c("geometric", "binomial"), seed = 1)
  expect_identical(unique(per_channel_decay$decay), c("geometric", "binomial"))
  expect_error(implied_adstock(prior_beta(1, 1), decay = "weird"), "geometric")

  h <- implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), media_units = c(0, 1, 2), seed = 1)
  expect_identical(h$median[1], 0)
  expect_true(all(diff(h$median) > 0))
  fixed_hill <- implied_hill(0.8, slope = 1.3, media_units = 0.8, n_draws = 5)
  expect_equal(fixed_hill$median, 0.5)
  expect_error(implied_hill(prior_beta(c(1, 2), c(1, 2)), slope = prior_lognormal(c(0, 0, 0), 1)), "same number")
})

test_that("implied curves leave the global random state alone", {
  set.seed(42)
  expected <- runif(1)
  set.seed(42)
  invisible(implied_hill(prior_lognormal(0, 1), seed = 99))
  expect_identical(runif(1), expected)
})

test_that("prior plots build without Python", {
  p1 <- plot_prior_density(
    list(alpha_m = prior_beta(c(3, 2), c(3, 4)), slope_m = prior_deterministic(1)),
    channels = c("TV", "Search"),
    truth = data.frame(parameter = "alpha_m", value = 0.5)
  )
  p2 <- plot_implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"),
                             truth = c(TV = 0.55, Search = 0.30), seed = 1)
  p3 <- plot_implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10),
                          truth = data.frame(channel = "all", ec = 0.8, slope = 1.3),
                          observed = data.frame(channel = "all", media_units = c(0.5, 1, 2)), seed = 1)
  for (p in list(p1, p2, p3)) {
    expect_s3_class(p, "ggplot")
    expect_no_error(ggplot2::ggplot_build(p))
  }
  expect_error(plot_implied_hill(prior_lognormal(0, 1), truth = c(1, 2)), "channel")
})

test_that("known curves stay separate lines when a shared prior has one panel", {
  dashed_groups <- function(p) {
    b <- ggplot2::ggplot_build(p)
    i <- which(vapply(b$plot$layers, function(l) identical(l$aes_params$linetype, "dashed"), logical(1)))
    length(unique(b$data[[i]]$group))
  }
  adstock <- plot_implied_adstock(prior_uniform(0, 1), max_lag = 8,
                                  truth = c(TV = 0.55, Search = 0.30), seed = 1)
  expect_equal(dashed_groups(adstock), 2L)
  hill <- plot_implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), seed = 1,
                            truth = data.frame(channel = c("TV", "Search"), ec = c(0.8, 0.6), slope = c(1.3, 1.1)))
  expect_equal(dashed_groups(hill), 2L)
})
