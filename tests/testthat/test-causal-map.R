# Causal maps: building DAGs for a model and checking its controls. Pure R.

skip_if_not_installed("dagitty")

funnel_assumptions <- function(...) {
  mmm_dag(
    kpi = "conversions", channels = c("Video", "Search", "Social"), latent = "brand_news",
    bgqv ~ Video + brand_news + generic_gqv + time, Search ~ brand_news + generic_gqv, generic_gqv ~ time,
    ...
  )
}

test_that("mmm_dag() builds the edges every MMM implies plus the assumptions", {
  cfg <- meridian_config(
    kpi = "conversions", time = "week", geo = "region",
    channels = data.frame(channel = c("TV", "Search"), spend = c("tv_spend", "search_spend")),
    controls = "price_index"
  )
  dag <- mmm_dag(cfg, TV ~ time, Search ~ time)
  expect_s3_class(dag, "dagitty")
  expect_setequal(names(dag), c("conversions", "TV", "Search", "price_index", "time"))
  e <- as.data.frame(dagitty::edges(dag))
  has <- function(from, to) any(e$v == from & e$w == to)
  expect_true(has("TV", "conversions") && has("price_index", "conversions") && has("time", "conversions"))
  expect_true(has("time", "TV") && has("time", "Search"))
  expect_equal(attr(dag, "meridian_roles")$controls, "price_index")

  no_time <- mmm_dag(cfg, time = FALSE)
  expect_false("time" %in% names(no_time))

  lat <- mmm_dag(kpi = "y", channels = "TV", TV ~ season, y ~ season, latent = "season")
  expect_equal(dagitty::latents(lat), "season")

  expect_message(renamed <- mmm_dag(kpi = "conversions", channels = c("Paid search", "TV")), "Paid.search")
  expect_true("Paid.search" %in% names(renamed))

  expect_error(mmm_dag(kpi = "y", channels = "TV", y ~ TV, TV ~ y), "cycle")
  expect_error(mmm_dag(kpi = "y", channels = "TV", ~ TV), "two-sided")
  expect_error(mmm_dag(channels = "TV"), "kpi")
})

test_that("the time baseline handles seasonal confounding", {
  ok <- check_controls(mmm_dag(kpi = "conversions", channels = c("TV", "Search"), controls = "price_index",
                               TV ~ time, Search ~ time))
  expect_named(ok, c("stage", "channel", "outcome", "effect", "valid", "bad_controls", "missing", "note"))
  expect_true(all(ok$valid))
  expect_equal(ok$stage, c("single", "single"))

  # An observed seasonal index the model leaves out is a missing control.
  seasonal <- mmm_dag(kpi = "conversions", channels = c("TV", "Search"), controls = "season_index",
                      TV ~ season_index, Search ~ season_index, time = FALSE)
  expect_true(all(check_controls(seasonal)$valid))
  missing <- check_controls(seasonal, controls = character())
  expect_false(any(missing$valid))
  expect_equal(missing$missing, c("season_index", "season_index"))
})

test_that("post-treatment variables are bad controls", {
  res <- check_controls(mmm_dag(kpi = "conversions", channels = "TV", controls = "site_visits", site_visits ~ TV))
  expect_false(res$valid)
  expect_equal(res$bad_controls, "site_visits")
  expect_match(res$note, "runs through")
})

test_that("a single-stage model cannot serve both Video and Search", {
  with_bgqv <- check_controls(funnel_assumptions(controls = c("generic_gqv", "bgqv")))
  expect_equal(with_bgqv$valid, c(FALSE, TRUE, TRUE))
  expect_equal(with_bgqv$bad_controls[with_bgqv$channel == "Video"], "bgqv")

  without <- check_controls(funnel_assumptions(controls = c("generic_gqv", "bgqv")), controls = "generic_gqv")
  expect_equal(without$valid, c(TRUE, FALSE, TRUE))
  expect_equal(without$missing[without$channel == "Search"], "bgqv")
})

test_that("a full-funnel configuration is checked stage by stage", {
  cfg <- funnel_config(
    kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
    channels = data.frame(channel = c("Video", "Search", "Social"),
                          spend = c("video_spend", "search_spend", "social_spend")),
    mediator_channels = "Video", controls = "generic_gqv"
  )
  dag <- mmm_dag(cfg, bgqv ~ brand_news, Search ~ brand_news + generic_gqv, generic_gqv ~ time,
                 latent = "brand_news")
  res <- check_controls(dag)
  expect_equal(res$stage, c("mediator", "kpi", "kpi", "kpi"))
  expect_equal(res$effect, c("total", "direct", "total", "total"))
  expect_true(all(res$valid))

  # Here generic search only sharpens Stage 1. If Video's budget also follows
  # category interest, it confounds Video and the mediator, and Stage 1 needs it.
  confounded <- mmm_dag(cfg, bgqv ~ brand_news, Search ~ brand_news + generic_gqv, generic_gqv ~ time,
                        Video ~ generic_gqv, latent = "brand_news")
  expect_true(all(check_controls(confounded)$valid))
  cfg_no_ctrl <- cfg
  cfg_no_ctrl$data$mediator_controls <- NULL
  res2 <- check_controls(confounded, cfg = cfg_no_ctrl)
  expect_false(res2$valid[res2$stage == "mediator"])
  expect_equal(res2$missing[res2$stage == "mediator"], "generic_gqv")
  expect_true(check_controls(dag, cfg = cfg_no_ctrl)$valid[1])

  expect_error(check_controls(dagitty::dagitty("dag { a -> b }")), "mmm_dag")
})
