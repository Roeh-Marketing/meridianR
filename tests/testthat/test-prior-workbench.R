test_that("workbench helpers produce usable channel labels and priors", {
  expect_equal(
    meridianR:::.channel_labels(c("tv_impressions", "search_clicks")),
    c("TV", "Search")
  )
  expect_equal(meridianR:::.parse_prior_values("3, 2"), c(3, 2))
  expect_error(meridianR:::.parse_prior_values("3, nope"), "comma-separated numbers")
})

test_that("workbench exports valid reproducible R setup code", {
  code <- meridianR:::.workbench_code(
    "conversions", "week", "region", "population",
    c("tv_impressions", "search_clicks"), c("tv_spend", "search_spend"),
    "price_index", c(3, 2), c(20, 30), 8, 500, 2025
  )

  expect_true(grepl('kpi = "conversions"', code, fixed = TRUE))
  expect_true(grepl('media_channels = c("TV", "Search")', code, fixed = TRUE))
  expect_true(grepl("prior_beta(c(3, 2), c(20, 30))", code, fixed = TRUE))
  expect_true(grepl("plot_prior_predictive(mmm)", code, fixed = TRUE))
})
