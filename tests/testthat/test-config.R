# Model configurations: construction, validation, file round trips, and code
# generation. Python-free except where noted.

sales_config <- function(...) {
  meridian_config(
    kpi = "conversions", time = "week", geo = "region", population = "population",
    channels = data.frame(
      channel = c("TV", "Search"),
      media = c("tv_impressions", "search_clicks"),
      spend = c("tv_spend", "search_spend")
    ),
    controls = "price_index",
    data_source = "package:sales",
    scenarios = list(
      default_priors = config_scenario(spec = list(max_lag = 8, knots = 10)),
      informed = config_scenario(
        spec = list(
          max_lag = 8, knots = 10, media_prior_type = "contribution",
          adstock_decay_spec = list(TV = "binomial", Search = "geometric")
        ),
        priors = list(
          contribution_m = prior_beta(c(Search = 2, TV = 3), c(Search = 30, TV = 20)),
          alpha_m = prior_beta(1, 3)
        ),
        notes = "TV about 13%, Search about 6%"
      )
    ),
    selected = "informed",
    check = list(seed = 2025),
    ...
  )
}

# Function names called by generated code.
called_functions <- function(code) {
  pd <- utils::getParseData(parse(text = code, keep.source = TRUE))
  calls <- pd[pd$token == "SYMBOL_FUNCTION_CALL", ]
  pkgs <- pd[pd$token == "SYMBOL_PACKAGE", c("parent", "text")]
  calls$pkg <- pkgs$text[match(calls$parent, pkgs$parent)]
  unique(paste0(ifelse(is.na(calls$pkg), "", paste0(calls$pkg, "::")), calls$text))
}

test_that("meridian_config() builds and prints a configuration", {
  cfg <- sales_config()
  expect_s3_class(cfg, "meridian_config")
  expect_identical(cfg$selected, "informed")
  expect_identical(cfg$check$n_draws, 500L)
  expect_identical(cfg$check$seed, 2025L)
  expect_identical(cfg$fit$n_chains, 4L)
  expect_identical(cfg$scenarios$informed$spec$max_lag, 8L)
  expect_output(print(cfg), "\\* informed")
  expect_output(print(cfg), "contribution_m = prior_beta\\(c\\(Search = 2, TV = 3\\)")
  expect_output(print(cfg$scenarios$default_priors), "max_lag = 8")
})

test_that("configurations are validated", {
  ch <- data.frame(channel = c("TV", "Search"), spend = c("tv_spend", "search_spend"))
  expect_error(config_scenario(spec = list(lag = 8)), "Unsupported")
  expect_error(config_scenario(spec = list(media_prior_type = "share")), "one of")
  expect_error(config_scenario(spec = list(max_lag = 2.5)), "whole number")
  expect_error(config_scenario(priors = list(roi = prior_lognormal(0, 1))), "Unknown prior field")
  expect_error(config_scenario(priors = list(roi_m = 1)), "constructor")
  expect_error(
    meridian_config("kpi", ch, scenarios = list(a = config_scenario(priors = list(alpha_m = prior_beta(c(1, 2, 3), c(1, 2, 3)))))),
    "3 values for 2 channels"
  )
  expect_error(
    meridian_config("kpi", ch, scenarios = list(a = config_scenario(priors = list(alpha_m = prior_beta(c(TV = 1, Radio = 2), 3))))),
    "named for"
  )
  expect_error(meridian_config("kpi", ch, selected = "missing"), "must name one")
  expect_error(meridian_config("kpi", data.frame(channel = c("TV", "TV"), spend = c("a", "b"))), "unique")
  expect_error(meridian_config("kpi", ch, check = list(draws = 10)), "Unknown")
})

test_that("configurations round-trip through JSON and YAML", {
  cfg <- sales_config(fit = list(n_keep = 2000))
  json <- withr::local_tempfile(fileext = ".json")
  write_config(cfg, json)
  expect_equal(read_config(json), cfg)
  expect_true(any(grepl('"TV": 3', readLines(json), fixed = TRUE)))

  testthat::skip_if_not_installed("yaml")
  yml <- withr::local_tempfile(fileext = ".yml")
  write_config(cfg, yml)
  expect_equal(read_config(yml), cfg)

  computed <- sales_config()
  computed$scenarios$informed$priors$roi_m <- roi_prior_from_contribution(
    sales$conversions, sales[c("tv_spend", "search_spend")]
  )
  write_config(computed, json)
  expect_equal(read_config(json), computed, tolerance = 1e-12)

  expect_error(write_config(cfg, withr::local_tempfile(fileext = ".txt")), "json")
})

test_that("config_code() writes parseable code that uses exported functions", {
  cfg <- sales_config()
  exports <- getNamespaceExports("meridianR")
  allowed <- c(exports, "reticulate::use_virtualenv", "meridianR::sales")
  for (scenarios in list(NULL, "informed")) {
    code <- config_code(cfg, scenarios = scenarios)
    expect_s3_class(code, "meridian_code")
    expect_no_error(parse(text = code))
    fns <- called_functions(code)
    other <- setdiff(fns, allowed)
    is_base <- vapply(other, function(f) exists(f, envir = baseenv(), mode = "function"), logical(1))
    expect_identical(other[!is_base], character(), info = paste(other[!is_base], collapse = ", "))
  }

  one <- paste(config_code(cfg, scenarios = "informed"), collapse = "\n")
  expect_match(one, "contribution_m = prior_beta(c(3, 2), c(20, 30))", fixed = TRUE)
  expect_match(one, "channel order: TV, Search", fixed = TRUE)
  expect_match(one, "excludes observation-level likelihood noise", fixed = TRUE)
  expect_match(one, "seed = 2025", fixed = TRUE)
  expect_match(one, "data <- meridianR::sales", fixed = TRUE)

  only_data <- config_code(cfg, sections = "data", data_expr = quote(my_data))
  expect_true(any(only_data == "data <- my_data"))
  expect_false(any(grepl("model_spec", only_data)))

  csv <- sales_config()
  csv$data$source <- "file:panel.csv"
  expect_true(any(grepl('read.csv("panel.csv"', config_code(csv, sections = "data"), fixed = TRUE)))
  expect_output(print(config_code(cfg, sections = "data")), "as_meridian_input")
})

test_that("config_code() output is stable", {
  expect_snapshot(print(config_code(sales_config())))
})
