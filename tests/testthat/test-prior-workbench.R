# The prior workbench: pure helpers, each module with shiny::testServer(), the
# whole app with a stubbed `on_done`, and (with Python) the prior check.

skip_if_no_shiny <- function() {
  testthat::skip_if_not_installed("shiny", "1.8.1")
  testthat::skip_if_not_installed("bslib", "0.9.0")
}

sales_initial <- function() meridianR:::.wb_initial_state(sales, "package:sales", NULL)
funnel_initial <- function() meridianR:::.wb_initial_state(funnel_sales, "package:funnel_sales", NULL)

# ---- Pure helpers ------------------------------------------------------------------

test_that("channels are paired by column stem, not selection order", {
  cols <- c("search_spend", "tv_impressions", "search_clicks", "tv_spend", "radio_cost")
  ch <- meridianR:::.guess_channels(cols)
  expect_equal(ch$channel, c("Search", "TV", "Radio"))
  expect_equal(ch$media, c("search_clicks", "tv_impressions", NA))
  expect_equal(ch$spend, c("search_spend", "tv_spend", "radio_cost"))
  expect_equal(meridianR:::.channel_labels(c("tv_impressions", "search_clicks")), c("TV", "Search"))
})

test_that("the initial mapping for sales is complete and valid", {
  m <- sales_initial()$mapping
  expect_equal(m$kpi, "conversions")
  expect_equal(m$kpi_type, "non_revenue")
  expect_equal(c(m$time, m$geo, m$population), c("week", "region", "population"))
  expect_false(m$national)
  expect_equal(m$controls, "price_index")
  expect_equal(m$channels$channel, c("TV", "Search"))
  expect_length(meridianR:::.wb_mapping_issues(sales, m), 0)
})

test_that("mapping problems are reported in plain language", {
  m <- sales_initial()$mapping
  issues <- function(...) {
    changed <- m
    args <- list(...)
    for (nm in names(args)) changed[nm] <- list(args[[nm]])
    meridianR:::.wb_mapping_issues(sales, changed)
  }
  expect_match(issues(kpi = "region"), "numeric KPI", all = FALSE)
  expect_match(issues(controls = "tv_spend"), "more than one role", all = FALSE)
  expect_match(issues(national = TRUE), "one row per time period", all = FALSE)
  dup <- m$channels
  dup$channel[2] <- "TV"
  expect_match(issues(channels = dup), "unique", all = FALSE)
  none <- m$channels[0, ]
  expect_match(issues(channels = none), "at least one", all = FALSE)
  bad_time <- sales
  bad_time$week <- "soon"
  expect_match(meridianR:::.wb_mapping_issues(bad_time, m), "dates", all = FALSE)
})

test_that("knots parse from text", {
  expect_null(meridianR:::.wb_parse_knots(""))
  expect_identical(meridianR:::.wb_parse_knots("10"), 10L)
  expect_identical(meridianR:::.wb_parse_knots("5, 20, 40"), c(5L, 20L, 40L))
  expect_error(meridianR:::.wb_parse_knots("ten"), "whole")
})

test_that("observed media units have a median of 1 per channel", {
  u <- meridianR:::.wb_media_units(sales, sales_initial()$mapping)
  med <- tapply(u$media_units, u$channel, function(x) stats::median(x[x > 0]))
  expect_equal(as.vector(med), c(1, 1))
})

test_that("equivalent scenarios compare equal", {
  ch <- c("TV", "Search")
  named <- config_scenario(priors = list(contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))))
  unnamed <- config_scenario(priors = list(contribution_m = prior_beta(c(3, 2), c(20, 30))))
  reordered <- config_scenario(priors = list(contribution_m = prior_beta(c(Search = 2, TV = 3), c(Search = 30, TV = 20))))
  expect_true(meridianR:::.wb_same_scenario(named, unnamed, ch))
  expect_true(meridianR:::.wb_same_scenario(named, reordered, ch))
  defaults <- config_scenario(spec = list(max_lag = 8, adstock_decay_spec = "geometric"),
                              priors = list(alpha_m = prior_uniform(0, 1)))
  expect_true(meridianR:::.wb_same_scenario(defaults, config_scenario(), ch))
  expect_false(meridianR:::.wb_same_scenario(named, config_scenario(), ch))
  per_channel_geometric <- config_scenario(spec = list(adstock_decay_spec = list(TV = "geometric", Search = "geometric")))
  expect_true(meridianR:::.wb_same_scenario(per_channel_geometric, config_scenario(), ch))
})

test_that("prior notes explain Meridian's replacements and errors", {
  m <- sales_initial()$mapping
  rewrite <- roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")])
  notes <- meridianR:::.wb_prior_notes("roi", m, list(), rewrite)
  expect_match(notes[[1]]$text, "replaces its default ROI prior")
  mroi <- meridianR:::.wb_prior_notes("mroi", m, list(), NULL)
  expect_equal(mroi[[1]]$type, "danger")
  mixed <- meridianR:::.wb_prior_notes("roi", m, list(roi_m = prior_lognormal(c(0.2, -3), c(0.9, 0.5))), NULL)
  expect_match(mixed[[1]]$text, "Some channels")
  contrib <- meridianR:::.wb_prior_notes("contribution", m,
    list(contribution_m = prior_beta(c(3, 2), c(20, 30))), NULL)
  expect_match(contrib[[1]]$text, "19.3%")
  revenue <- m
  revenue$kpi_type <- "revenue"
  expect_length(meridianR:::.wb_prior_notes("mroi", revenue, list(), NULL), 0)
})

test_that("learn-mode truth is only shown for the sales data", {
  m <- sales_initial()$mapping
  tr <- meridianR:::.wb_truth(m, "package:sales")
  expect_equal(tr$channel, c("TV", "Search"))
  expect_equal(tr$alpha, c(0.55, 0.30))
  expect_null(meridianR:::.wb_truth(m, "file:sales.csv"))
  relabelled <- m
  relabelled$channels$channel <- c("Television", "Paid search")
  expect_equal(meridianR:::.wb_truth(relabelled, "package:sales")$channel, c("Television", "Paid search"))
  d <- meridianR:::.wb_truth_density(tr, list(alpha_m = prior_beta(c(TV = 1, Search = 2), c(TV = 3, Search = 3)),
                                              contribution_m = prior_beta(1, 99)))
  expect_equal(d$channel, c("TV", "Search", "all", "all"))
  expect_equal(d$value[3:4], tr$pct_of_contribution / 100)
})

test_that("a configuration's mapping and scenarios seed the app", {
  cfg <- meridian_config(
    kpi = "conversions", time = "week", geo = "region", population = "population",
    channels = data.frame(channel = c("Search", "TV"), media = c(NA, "tv_impressions"),
                          spend = c("search_spend", "tv_spend")),
    scenarios = list(a = config_scenario(), b = config_scenario(spec = list(max_lag = 4))),
    selected = "b", check = list(seed = 7)
  )
  init <- meridianR:::.wb_initial_state(sales, "package:sales", cfg)
  expect_equal(init$mapping$channels$channel, c("Search", "TV"))
  expect_equal(init$selected, "b")
  expect_equal(init$check$seed, 7L)
  # A configuration for other columns falls back to the guessed mapping.
  other <- cfg
  other$data$kpi <- "revenue"
  expect_equal(meridianR:::.wb_initial_state(sales, "package:sales", other)$mapping$kpi, "conversions")
})

# ---- UI ------------------------------------------------------------------------------

test_that("the UI builds with and without learn mode", {
  skip_if_no_shiny()
  # bslib 0.9.0 looks for a _brand.yml in the working directory while
  # rendering, even for unbranded themes; render away from the repository's.
  withr::local_dir(withr::local_tempdir())
  init <- sales_initial()
  html <- as.character(meridianR:::.wb_ui(init, learn = TRUE))
  expect_match(html, "Learn mode", fixed = TRUE)
  expect_match(html, "excludes observation-level likelihood noise", fixed = TRUE)
  for (tab in c("Data", "Priors", "Prior check", "Compare", "Code", unname(meridianR:::.wb_steps))) {
    expect_match(html, paste0(">", gsub("&", "&amp;", tab, fixed = TRUE), "<"), fixed = TRUE)
  }
  expect_true(file.exists(system.file("app", "www", "workbench.css", package = "meridianR")))
  learn <- list.files(system.file("app", "learn", package = "meridianR"))
  expect_setequal(learn, paste0(c("data", "funnel", names(meridianR:::.wb_steps), "check", "compare", "code"), ".md"))
  expect_match(html, "wb-accent", fixed = TRUE)
})

# ---- Modules -------------------------------------------------------------------------

test_that("the data module keeps one row per channel", {
  skip_if_no_shiny()
  init <- sales_initial()
  shiny::testServer(meridianR:::.wb_data_server, args = list(initial = init), {
    expect_equal(mapping()$channels$channel, c("TV", "Search"))
    session$setInputs(ch_label_1 = "Television", ch_media_2 = "")
    ch <- mapping()$channels
    expect_equal(ch$channel, c("Television", "Search"))
    expect_true(is.na(ch$media[[2]]))
    session$setInputs(add_channel = 1)
    expect_equal(nrow(mapping()$channels), 3L)
    expect_match(issues(), "Media and spend|more than one role|own spend", all = FALSE)
    session$setInputs(remove_channel = 3)
    expect_equal(mapping()$channels$channel, c("Television", "Search"))
    expect_length(issues(), 0)
  })
})

test_that("the model module returns only options that differ from the defaults", {
  skip_if_no_shiny()
  shiny::testServer(meridianR:::.wb_model_server,
                    args = list(channels = shiny::reactive(c("TV", "Search")), initial = list()), {
    expect_equal(spec(), list())
    session$setInputs(max_lag = 4, knots = "10", media_prior_type = "contribution", decay = "geometric")
    expect_equal(spec(), list(max_lag = 4L, media_prior_type = "contribution", knots = 10L))
    session$setInputs(decay = "per_channel", decay_1 = "binomial")
    expect_equal(spec()$adstock_decay_spec, list(TV = "binomial", Search = "geometric"))
    session$setInputs(knots = "a few")
    expect_error(spec(), "Knots")
  })
})

test_that("prior editors return pure-R priors named by channel", {
  skip_if_no_shiny()
  shiny::testServer(meridianR:::.wb_prior_editor_server,
                    args = list(field = "contribution_m", channels = shiny::reactive(c("TV", "Search"))), {
    expect_null(dist())
    expect_equal(effective(), prior_beta(1, 99))
    session$setInputs(custom = TRUE, family = "Beta", per_channel = FALSE,
                      p_concentration1 = 2, p_concentration0 = 50)
    expect_equal(dist(), prior_beta(2, 50))
    session$setInputs(per_channel = TRUE, p_concentration1_1 = 3, p_concentration1_2 = 2,
                      p_concentration0_1 = 20, p_concentration0_2 = 30)
    expect_equal(dist(), prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30)))
    session$setInputs(p_concentration0_2 = -1)
    expect_null(dist())
    expect_match(error(), "positive|greater")
  })
})

test_that("a loaded prior replaces the editor's state", {
  skip_if_no_shiny()
  shiny::testServer(meridianR:::.wb_prior_editor_server,
                    args = list(field = "alpha_m", channels = shiny::reactive(c("TV", "Search"))), {
    expect_null(dist())
    session$returned$load(prior_beta(c(1, 3), c(3, 1)))
    expect_equal(dist(), prior_beta(c(TV = 1, Search = 3), c(TV = 3, Search = 1)))
    session$returned$load(NULL)
    expect_null(dist())
  })
})

# ---- The whole app -----------------------------------------------------------------

test_that("the app saves scenarios and returns the configuration on Done", {
  skip_if_no_shiny()
  got <- NULL
  app <- meridianR:::.workbench_app(sales, on_done = function(cfg) got <<- cfg, grace = 0)
  shiny::testServer(app, {
    session$setInputs(`data-controls` = "price_index", `model-media_prior_type` = "contribution",
                      `model-knots` = "10")
    session$setInputs(`priors-contribution_m-custom` = TRUE, `priors-contribution_m-family` = "Beta",
                      `priors-contribution_m-per_channel` = TRUE,
                      `priors-contribution_m-p_concentration1_1` = 3, `priors-contribution_m-p_concentration1_2` = 2,
                      `priors-contribution_m-p_concentration0_1` = 20, `priors-contribution_m-p_concentration0_2` = 30)
    expect_true(scen_mod$dirty())
    session$setInputs(`scenarios-save_name` = "informed", `scenarios-save_new` = 1)
    expect_equal(names(scen_mod$scenarios()), c("baseline", "informed"))
    expect_equal(scen_mod$selected(), "informed")
    expect_false(scen_mod$dirty())

    cfg <- code_mod$config()
    expect_equal(cfg$scenarios$informed$priors$contribution_m,
                 prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30)))
    expect_equal(cfg$data$controls, "price_index")
    expect_equal(output$`code-code`, paste(config_code(cfg), collapse = "\n"))

    # The Mediator step's density only exists in Stage 2 of a full funnel.
    for (out in c(paste0("priors-density_", setdiff(names(meridianR:::.wb_step_fields), "mediator")),
                  "curves-adstock", "curves-hill", "data-kpi_plot", "scenarios-draft_summary")) {
      expect_no_error(output[[out]])
    }

    session$setInputs(`scenarios-delete` = 1)
    expect_equal(names(scen_mod$scenarios()), "baseline")
    session$setInputs(done = 1)
  })
  expect_s3_class(got, "meridian_config")
  expect_equal(names(got$scenarios), "baseline")
})

test_that("closing the browser returns the last valid configuration", {
  skip_if_no_shiny()
  got <- "unset"
  app <- meridianR:::.workbench_app(sales, on_done = function(cfg) got <<- cfg, grace = 0)
  shiny::testServer(app, {
    session$setInputs(`model-max_lag` = 4)
    session$setInputs(`scenarios-save_update` = 1)
  })
  expect_s3_class(got, "meridian_config")
  expect_equal(got$scenarios$baseline$spec$max_lag, 4L)
})

test_that("saving from the last step adds, rejects duplicates and updates", {
  skip_if_no_shiny()
  app <- meridianR:::.workbench_app(sales, on_done = function(cfg) NULL, grace = 0)
  shiny::testServer(app, {
    session$setInputs(`scenarios-save_name` = "baseline", `scenarios-save_new` = 1)
    expect_equal(names(scen_mod$scenarios()), "baseline") # duplicate name rejected
    session$setInputs(`model-max_lag` = 4)
    session$setInputs(`scenarios-save_name` = "short", `scenarios-save_new` = 1)
    expect_equal(names(scen_mod$scenarios()), c("baseline", "short"))
    expect_equal(scen_mod$selected(), "short")
    expect_equal(scen_mod$scenarios()$short$spec$max_lag, 4L)
    session$setInputs(`model-max_lag` = 6, `scenarios-save_update` = 1)
    expect_equal(scen_mod$scenarios()$short$spec$max_lag, 6L)
    expect_equal(scen_mod$scenarios()$baseline$spec, list())
  })
  expect_equal(meridianR:::.wb_free_scenario_name(c("baseline", "scenario_2")), "scenario_3")
})

test_that("Next and Back move between the guided steps", {
  skip_if_no_shiny()
  # nav_select() talks to the browser; here the observers must run without
  # error. The browser walkthrough checks that the steps really change.
  expect_no_error(shiny::testServer(function(input, output, session) meridianR:::.wb_guided_server(input, session), {
    session$setInputs(step_next_carryover = 1)
    session$setInputs(step_back_effect = 1)
    session$setInputs(step_next_baseline = 1)
  }))
})

test_that("comparison colours stay with each scenario", {
  saved <- c("a", "b", "c", "d", "e", "f")
  cols <- meridianR:::.wb_scenario_colors(saved)
  expect_equal(unname(meridianR:::.wb_selection_colors(saved, c("c", "a"))), unname(cols[c("c", "a")]))
  expect_equal(unname(meridianR:::.wb_selection_colors(saved, "c")), unname(cols["c"]))
  pick <- meridianR:::.wb_selection_colors(saved, c("a", "f")) # f would repeat a's colour
  expect_false(anyDuplicated(pick) > 0)
  expect_length(meridianR:::.wb_compare_palette, 5L)
})

test_that("effective priors use the scenario, Meridian's ROI replacement or the default", {
  m <- sales_initial()$mapping
  roi <- meridianR:::.wb_effective_priors(config_scenario(), m, sales)
  expect_equal(names(roi), c("roi_m", "alpha_m", "ec_m", "slope_m"))
  expect_equal(roi$roi_m, roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")]))
  contrib <- meridianR:::.wb_effective_priors(config_scenario(
    spec = list(media_prior_type = "contribution"),
    priors = list(contribution_m = prior_beta(c(3, 2), c(20, 30)), sigma = prior_halfnormal(2))
  ), m, sales)
  expect_equal(names(contrib), c("contribution_m", "alpha_m", "ec_m", "slope_m", "sigma"))
  expect_equal(contrib$contribution_m, prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30)))
})

test_that("comparison data splits by channel only when a scenario needs it", {
  m <- sales_initial()$mapping
  sc <- list(
    base = config_scenario(),
    short = config_scenario(spec = list(max_lag = 4), priors = list(alpha_m = prior_beta(c(1, 2), c(3, 3))))
  )
  d <- meridianR:::.wb_compare_density_data(sc, m, sales)
  expect_setequal(levels(d$scenario), c("base", "short"))
  alpha <- d[d$parameter == "alpha_m", ]
  expect_setequal(unique(alpha$channel), c("TV", "Search")) # short is per channel
  expect_true(all(d$channel[d$parameter == "ec_m"] == "all"))

  a <- meridianR:::.wb_compare_curves_data(sc, m, sales, "adstock")
  expect_equal(max(a$lag[a$scenario == "base"]), 8L)
  expect_equal(max(a$lag[a$scenario == "short"]), 4L)
  h <- meridianR:::.wb_compare_curves_data(sc, m, sales, "hill")
  expect_setequal(levels(h$channel), c("TV", "Search"))

  cols <- meridianR:::.wb_selection_colors(names(sc), names(sc))
  tr <- meridianR:::.wb_truth(m, "package:sales")
  expect_s3_class(meridianR:::.wb_compare_plot_density(d, cols, truth = tr), "ggplot")
  expect_s3_class(meridianR:::.wb_compare_plot_curves(a, cols, "adstock", truth = tr), "ggplot")
  expect_s3_class(meridianR:::.wb_compare_plot_curves(h, cols, "hill", truth = tr,
                                                      observed = meridianR:::.wb_media_units(sales, m)), "ggplot")
  tab <- meridianR:::.wb_compare_table(sc, m, sales)
  expect_equal(tab$Source[tab$Scenario == "short" & tab$Field == "alpha_m"], "set in scenario")
  expect_equal(tab$Source[tab$Scenario == "base" & tab$Field == "alpha_m"], "Meridian")
})

# ---- The prior check (needs Python) -------------------------------------------------

test_that(".wb_run_check() returns plain R results", {
  skip_if_no_meridian()
  cfg <- meridian_config(
    kpi = "kpi", time = "time", geo = "geo", population = "population",
    channels = data.frame(channel = "TV", media = "tv_impr", spend = "tv_spend"),
    controls = "price", data_source = "object:toy",
    scenarios = list(base = config_scenario(spec = list(max_lag = 2))),
    check = list(n_draws = 20, seed = 1)
  )
  res <- meridianR:::.wb_run_check(toy_df(n_geos = 2, n_weeks = 12), cfg)
  expect_s3_class(res$metrics, "tbl_df")
  expect_setequal(unique(res$metrics$channel), c("TV", "All Channels"))
  expect_true(all(c("parameter", "changed", "note") %in% names(res$priors)))
  expect_true(all(c("expected", "actual") %in% names(res$predictive)))
  expect_true("geo" %in% names(res$predictive_geo))
  expect_type(res$warnings, "character")
  expect_s3_class(plot_prior_predictive(res$predictive), "ggplot")
  expect_false(any(vapply(res, inherits, logical(1), "python.builtin.object")))
})

# ---- Full-funnel mode ---------------------------------------------------------------

test_that("funnel data is recognised and mapped to two stages", {
  m <- funnel_initial()$mapping
  expect_true(m$funnel)
  expect_equal(m$mediator, "bgqv")
  expect_equal(m$mediator_channels, "Video")
  expect_equal(m$controls, "generic_gqv")
  expect_equal(m$mediator_controls, "generic_gqv")
  expect_equal(m$revenue_per_kpi, "revenue_per_conversion")
  expect_identical(meridianR:::.wb_mapping_issues(funnel_sales, m), character())
  expect_false(isTRUE(sales_initial()$mapping$funnel))
  expect_null(sales_initial()$mapping$mediator)

  s1 <- meridianR:::.wb_stage_mapping(m, "mediator")
  expect_equal(s1$kpi, "bgqv")
  expect_equal(s1$channels$channel, "Video")
  expect_null(s1$revenue_per_kpi)
  expect_null(s1$organic)
  s2 <- meridianR:::.wb_stage_mapping(m, "kpi")
  expect_equal(s2$kpi, "conversions")
  expect_equal(s2$organic, "bgqv")
  expect_equal(nrow(s2$channels), 3L)
  expect_null(meridianR:::.wb_stage_mapping(sales_initial()$mapping, "mediator")$organic)

  bad <- m
  bad$mediator <- NULL
  bad$mediator_channels <- character()
  issues <- meridianR:::.wb_mapping_issues(funnel_sales, bad)
  expect_true(any(grepl("mediator column", issues)))
  expect_true(any(grepl("Stage 1 channel", issues)))
  bad <- m
  bad$mediator <- "video_spend"
  expect_true(any(grepl("more than one role", meridianR:::.wb_mapping_issues(funnel_sales, bad))))

  forced <- meridianR:::.wb_initial_state(sales, "package:sales", NULL, funnel = TRUE)$mapping
  expect_true(forced$funnel)
  expect_equal(forced$mediator_channels, "TV")
  expect_s3_class(meridianR:::.wb_initial_state(funnel_sales, "package:funnel_sales", NULL)$scenarios$baseline,
                  "meridian_funnel_scenario")
})

test_that("a funnel configuration seeds the app in funnel mode", {
  cfg <- funnel_config(
    kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
    channels = data.frame(channel = c("Video", "Search"), spend = c("video_spend", "search_spend")),
    mediator_channels = "Video", data_source = "package:funnel_sales",
    scenarios = list(a = funnel_scenario(kpi = config_scenario(priors = list(contribution_om = prior_beta(3, 7)))))
  )
  init <- meridianR:::.wb_initial_state(funnel_sales, "package:funnel_sales", cfg)
  expect_true(init$mapping$funnel)
  expect_equal(init$mapping$channels$channel, c("Video", "Search"))
  expect_equal(names(init$scenarios), "a")
  expect_equal(meridianR:::.wb_config_data(cfg)$source, "package:funnel_sales")
  expect_equal(meridianR:::.wb_config_data(NULL, funnel = TRUE)$source, "package:funnel_sales")
  skip_if_no_shiny()
  expect_error(run_prior_workbench(config = meridian_config(kpi = "conversions", time = "week", geo = "region",
                                                            channels = data.frame(channel = "TV", spend = "tv_spend")),
                                   funnel = TRUE, launch.browser = FALSE), "single-stage")
})

test_that("the Mediator step is shown only in Stage 2", {
  expect_false("mediator" %in% meridianR:::.wb_visible_steps(FALSE))
  expect_equal(meridianR:::.wb_visible_steps(TRUE)[3:5], c("effect", "mediator", "baseline"))
  skip_if_no_shiny()
  withr::local_dir(withr::local_tempdir())
  html <- as.character(meridianR:::.wb_ui(funnel_initial(), learn = TRUE))
  expect_match(html, "Stage 1 \u00b7 Mediator model", fixed = TRUE)
  expect_match(html, "3b Mediator", fixed = TRUE)
  expect_match(html, "priors-alpha_om-custom", fixed = TRUE)
})

test_that("funnel truth follows the stage", {
  m <- funnel_initial()$mapping
  t1 <- meridianR:::.wb_truth(meridianR:::.wb_stage_mapping(m, "mediator"), "package:funnel_sales")
  expect_equal(t1$channel, "Video")
  expect_equal(t1$alpha, 0.6)
  expect_true(is.na(t1$pct_of_contribution))
  t2 <- meridianR:::.wb_truth(meridianR:::.wb_stage_mapping(m, "kpi"), "package:funnel_sales")
  expect_equal(t2$channel, c("Video", "Search", "Social"))
  expect_equal(attr(t2, "mediator")$alpha, 0.3)
  expect_null(meridianR:::.wb_truth(meridianR:::.wb_stage_mapping(m, "kpi"), "package:sales"))
  d <- meridianR:::.wb_truth_density(t2, list(contribution_om = prior_beta(3, 7), alpha_om = prior_beta(2, 2)))
  expect_setequal(d$parameter, c("contribution_om", "alpha_om"))
})

test_that("funnel comparison helpers use each stage's priors", {
  m <- funnel_initial()$mapping
  s <- funnel_scenario(
    mediator = config_scenario(spec = list(max_lag = 4), priors = list(alpha_m = prior_beta(1, 3))),
    kpi = config_scenario(spec = list(max_lag = 6), priors = list(contribution_om = prior_beta(3, 7)))
  )
  e2 <- meridianR:::.wb_effective_priors(s$kpi, meridianR:::.wb_stage_mapping(m, "kpi"), funnel_sales)
  expect_true(all(c("alpha_om", "contribution_om") %in% names(e2)))
  expect_equal(e2$contribution_om, prior_beta(3, 7))
  e1 <- meridianR:::.wb_effective_priors(s$mediator, meridianR:::.wb_stage_mapping(m, "mediator"), funnel_sales)
  expect_false("alpha_om" %in% names(e1))
  coef <- s$kpi
  coef$spec$organic_media_prior_type <- "coefficient"
  expect_true("beta_om" %in% names(meridianR:::.wb_effective_priors(coef, meridianR:::.wb_stage_mapping(m, "kpi"), funnel_sales)))

  d <- meridianR:::.wb_compare_funnel_data(list(a = s, b = funnel_scenario()), m, funnel_sales)
  expect_equal(levels(d$scenario), c("a", "b"))
  expect_equal(max(d$lag[d$scenario == "a"]), 4L + 6L)
  expect_equal(max(d$lag[d$scenario == "b"]), 8L + 8L)
  expect_s3_class(meridianR:::.wb_compare_plot_curves(d, meridianR:::.wb_scenario_colors(c("a", "b")), "compounded"), "ggplot")
  expect_s3_class(meridianR:::.wb_plot_funnel_adstock(s$mediator, s$kpi, m), "ggplot")

  expect_true(meridianR:::.wb_same_any(s, s, m))
  expect_false(meridianR:::.wb_same_any(s, funnel_scenario(), m))
  expect_false(meridianR:::.wb_same_any(s, s$kpi, m))
})

test_that("the app edits both stages and returns a funnel configuration", {
  skip_if_no_shiny()
  got <- NULL
  app <- meridianR:::.workbench_app(funnel_sales, source = "package:funnel_sales",
                                    on_done = function(cfg) got <<- cfg, grace = 0)
  shiny::testServer(app, {
    expect_true(funnel())
    expect_equal(stage(), "mediator")
    expect_equal(channels(), "Video")
    session$setInputs(`data-controls` = "generic_gqv", `data-mediator_controls` = "generic_gqv",
                      `model-max_lag` = 4)
    session$setInputs(stage = "kpi")
    expect_equal(stage(), "kpi")
    expect_equal(channels(), c("Video", "Search", "Social"))
    expect_equal(stored$mediator$spec$max_lag, 4L)
    session$setInputs(`model-max_lag` = 6, `priors-contribution_om-custom` = TRUE,
                      `priors-contribution_om-family` = "Beta",
                      `priors-contribution_om-p_concentration1` = 3, `priors-contribution_om-p_concentration0` = 7)
    d <- scen_mod$draft()
    expect_s3_class(d, "meridian_funnel_scenario")
    expect_equal(d$mediator$spec$max_lag, 4L)
    expect_equal(d$kpi$spec$max_lag, 6L)
    expect_equal(d$kpi$priors$contribution_om, prior_beta(3, 7))
    expect_null(d$mediator$priors$contribution_om)
    expect_no_error(output$funnel_adstock)
    expect_no_error(output$`priors-density_mediator`)

    session$setInputs(`scenarios-save_name` = "brand30", `scenarios-save_new` = 1)
    expect_equal(names(scen_mod$scenarios()), c("baseline", "brand30"))
    expect_false(scen_mod$dirty())
    cfg <- code_mod$config()
    expect_s3_class(cfg, "meridian_funnel_config")
    expect_equal(cfg$mediator_channels, "Video")
    expect_equal(output$`code-code`, paste(config_code(cfg), collapse = "\n"))
    for (out in c("scenarios-compare_density", "scenarios-compare_funnel", "scenarios-compare_table")) {
      expect_no_error(output[[out]])
    }
    session$setInputs(done = 1)
  })
  expect_s3_class(got, "meridian_funnel_config")
  expect_equal(got$scenarios$brand30$kpi$priors$contribution_om, prior_beta(3, 7))
  expect_equal(got$data$controls, "generic_gqv")
})

test_that("switching the model type starts a fresh scenario list", {
  skip_if_no_shiny()
  app <- meridianR:::.workbench_app(funnel_sales, source = "package:funnel_sales", on_done = function(cfg) NULL, grace = 0)
  shiny::testServer(app, {
    session$setInputs(`model-max_lag` = 4)
    session$setInputs(`scenarios-save_name` = "short", `scenarios-save_new` = 1)
    # Other Data-tab edits keep the scenarios; only the model type resets them.
    session$setInputs(`data-controls` = "generic_gqv", `data-funnel` = "funnel")
    expect_equal(names(scen_mod$scenarios()), c("baseline", "short"))
    session$setInputs(`data-funnel` = "single")
    expect_false(funnel())
    expect_equal(names(scen_mod$scenarios()), "baseline")
    expect_s3_class(scen_mod$scenarios()$baseline, "meridian_config_scenario")
    expect_s3_class(code_mod$config(), "meridian_config")
    session$setInputs(`data-funnel` = "funnel")
    expect_s3_class(scen_mod$scenarios()$baseline, "meridian_funnel_scenario")
    expect_equal(stage(), "mediator")
  })
})

test_that(".wb_run_check() checks both stages and splits prior ROI", {
  skip_if_no_meridian()
  testthat::skip_if(numeric_version(as.character(meridian_version())) < numeric_version("2.2.0"),
                    "Full-funnel analysis needs Meridian 2.2 or later")
  cfg <- funnel_config(
    kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
    channels = data.frame(channel = c("Video", "Search"), spend = c("video_spend", "search_spend")),
    mediator_channels = "Video", revenue_per_kpi = "revenue_per_conversion",
    scenarios = list(a = funnel_scenario(
      mediator = config_scenario(spec = list(max_lag = 2, knots = 4)),
      kpi = config_scenario(spec = list(max_lag = 2, knots = 4), priors = list(contribution_om = prior_beta(3, 7)))
    )),
    check = list(n_draws = 20, seed = 1)
  )
  res <- meridianR:::.wb_run_check(funnel_sales, cfg)
  expect_true(res$funnel)
  expect_named(res$stages, c("mediator", "kpi"))
  expect_setequal(unique(res$stages$mediator$metrics$channel), c("Video", "All Channels"))
  expect_s3_class(res$decomposition, "tbl_df")
  expect_equal(res$decomposition$mean[res$decomposition$channel == "Search" & res$decomposition$effect == "indirect"], 0)
  one <- meridianR:::.wb_stage_result(res, "mediator")
  expect_identical(one$metrics, res$stages$mediator$metrics)
  expect_equal(one$check$n_draws, 20L)
  expect_false(any(vapply(res, inherits, logical(1), "python.builtin.object")))
})
