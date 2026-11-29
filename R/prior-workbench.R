#' Launch the prior workbench
#'
#' Opens a local Shiny app for setting up a Meridian model and checking what its
#' priors imply before any fitting. The app maps a panel data frame to
#' Meridian's inputs, edits the model options and the paid-media priors, draws
#' the adstock and Hill curves the priors allow, runs prior-only checks
#' ([sample_prior()], [prior_metrics()], [plot_prior_predictive()]), and
#' compares named prior scenarios. It never runs MCMC.
#'
#' When you press **Done** (or close the browser tab), the app returns a
#' [meridian_config()] with the column mapping and the saved scenarios. Save it
#' with [write_config()], turn it into a script with [config_code()], or build
#' the model with [config_model()]. The Code tab shows and downloads the same
#' script.
#'
#' Learn mode adds explanations to every tab. With the simulated `sales` data
#' it also draws the values used to simulate the data, so you can see whether a
#' prior covers them. Only the adstock rate is directly comparable: the
#' simulation's Hill curve is defined on spend rather than Meridian's media
#' units.
#'
#' The prior checks start Python and Meridian the first time they run, which
#' takes 10 to 30 seconds. Everything else in the app is pure R.
#'
#' @param data A data frame in geo-time long form. Defaults to the simulated
#'   `sales` data; the app can also load a CSV file.
#' @param config A [meridian_config()], or the path to one saved with
#'   [write_config()], to continue from. Its column mapping and scenarios are
#'   loaded into the app. When `data` is `NULL`, the configuration's
#'   `"package:"` or `"file:"` data source is used if it can be found.
#' @param learn Start in learn mode?
#' @param launch.browser Whether to open the app in a browser. Defaults to
#'   `interactive()`.
#'
#' @return A `meridian_config`, or `NULL` if the app closed before the setup
#'   was valid.
#' @seealso [meridian_config()], [config_code()], [prior_metrics()],
#'   [plot_implied_adstock()]
#' @export
#'
#' @examples
#' \dontrun{
#' cfg <- run_prior_workbench(learn = TRUE)
#' write_config(cfg, "mmm-config.yml")
#' writeLines(config_code(cfg), "mmm.R")
#' }
run_prior_workbench <- function(data = NULL, config = NULL, learn = FALSE,
                                launch.browser = interactive()) {
  rlang::check_installed(c("shiny", "bslib"), version = c("1.8.1", "0.9.0"),
                         reason = "to run the prior workbench.")
  if (is.character(config)) config <- read_config(config)
  if (!is.null(config) && !inherits(config, "meridian_config")) {
    cli::cli_abort("{.arg config} must be a {.cls meridian_config} or the path to a saved configuration.")
  }
  if (!is_flag(learn)) cli::cli_abort("{.arg learn} must be TRUE or FALSE.")

  data_expr <- substitute(data)
  source <- NULL
  if (is.null(data)) {
    found <- .wb_config_data(config)
    data <- found$data
    source <- found$source
  } else {
    if (!is.data.frame(data)) cli::cli_abort("{.arg data} must be a data frame.")
    expr <- deparse1(data_expr)
    source <- if (is.symbol(data_expr) || is.call(data_expr)) paste0("object:", expr) else "object:data"
  }
  app <- .workbench_app(data, source = source, config = config, learn = learn)
  shiny::runApp(app, launch.browser = launch.browser)
}

# The data a configuration points to, or the bundled sales data.
.wb_config_data <- function(config) {
  sales <- get("sales", envir = asNamespace("meridianR"))
  src <- if (!is.null(config)) config$data$source
  if (is.null(src) || identical(src, "package:sales")) {
    return(list(data = sales, source = "package:sales"))
  }
  kind <- sub(":.*$", "", src)
  value <- sub("^[^:]*:", "", src)
  if (identical(kind, "file") && file.exists(value)) {
    return(list(data = utils::read.csv(value, check.names = FALSE), source = src))
  }
  cli::cli_abort(c(
    "Can't find the data for this configuration ({.val {src}}).",
    "i" = "Pass it with {.arg data}."
  ))
}

# Build the app. `on_done` receives the final configuration (or NULL); tests
# replace it to capture the result instead of stopping the app. When the last
# browser session ends without Done, the app waits `grace` seconds for a
# reconnect (a page reload) before finishing; a reloaded page starts from the
# configuration the previous session left.
.workbench_app <- function(data, source = "package:sales", config = NULL, learn = FALSE,
                           on_done = NULL, grace = 3) {
  on_done <- on_done %||% function(cfg) shiny::stopApp(cfg)
  life <- new.env(parent = emptyenv())
  life$initial <- .wb_initial_state(data, source, config)
  life$learn <- learn
  life$sessions <- 0L
  life$done <- FALSE
  finish <- function(cfg) {
    if (life$done) return(invisible())
    life$done <- TRUE
    on_done(cfg)
  }
  shiny::shinyApp(
    ui = function(req) .wb_ui(life$initial, life$learn),
    server = .wb_server(life, finish, grace)
  )
}

# Starting values for every module: the data, its column mapping, the
# scenarios and the settings, from `config` when given.
.wb_initial_state <- function(data, source, config) {
  mapping <- .wb_guess_mapping(data)
  scenarios <- list(baseline = config_scenario())
  selected <- "baseline"
  check <- list(n_draws = 500L, seed = 2025L, confidence_level = 0.9)
  fit <- list(n_chains = 4L, n_adapt = 1000L, n_burnin = 500L, n_keep = 1000L, seed = NULL)
  if (!is.null(config)) {
    from_cfg <- .wb_mapping_from_config(config)
    used <- c(from_cfg$kpi, from_cfg$time, from_cfg$channels$spend, stats::na.omit(from_cfg$channels$media))
    if (all(used %in% names(data))) mapping <- from_cfg
    scenarios <- config$scenarios
    selected <- config$selected
    check <- utils::modifyList(check, compact(config$check))
    fit <- config$fit
  }
  list(
    data = data, source = source, mapping = mapping, scenarios = scenarios,
    selected = selected, check = check, fit = fit
  )
}

.wb_mapping_from_config <- function(config) {
  d <- config$data
  list(
    kpi = d$kpi, kpi_type = d$kpi_type, revenue_per_kpi = d$revenue_per_kpi,
    time = d$time, geo = d$geo, population = d$population,
    national = isTRUE(d$national), controls = d$controls %||% character(),
    channels = config$channels
  )
}

# ---- UI -------------------------------------------------------------------------

.wb_theme <- function() {
  # bslib 0.9.0 still looks for a _brand.yml in the working directory (and its
  # parents) when brand = FALSE, so a project's brand file would restyle the
  # app. Build the theme from a neutral directory instead.
  old <- setwd(tempdir())
  on.exit(setwd(old), add = TRUE)
  bslib::bs_theme(
    version = 5,
    brand = FALSE,
    bg = "#FBF6EC", fg = "#2C2C2A",
    primary = "#15233F", secondary = "#3A4A6B", success = "#3B6D11",
    info = "#3A4A6B", warning = "#E5B94E", danger = "#A32D2D",
    base_font = "system-ui, -apple-system, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif",
    heading_font = "Georgia, 'Times New Roman', serif",
    code_font = "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace",
    "navbar-bg" = "#15233F",
    "border-radius" = "0.5rem",
    "card-border-color" = "#E8D8B8"
  )
}

.wb_asset <- function(...) system.file("app", ..., package = "meridianR")

.wb_ui <- function(initial, learn = FALSE) {
  scenario <- initial$scenarios[[initial$selected]]
  bslib::page_navbar(
    title = "meridianR prior workbench",
    id = "tab",
    theme = .wb_theme(),
    fillable = FALSE,
    sidebar = bslib::sidebar(
      width = 290,
      .wb_scenarios_sidebar_ui("scenarios", initial),
      shiny::hr(),
      shiny::actionButton("done", "Done", class = "btn-primary w-100"),
      shiny::p(class = "wb-hint", "Returns the configuration to R and closes the app.")
    ),
    header = shiny::tagList(
      shiny::includeCSS(.wb_asset("www", "workbench.css")),
      shiny::includeScript(.wb_asset("www", "workbench.js")),
      shiny::useBusyIndicators()
    ),
    bslib::nav_panel("Data", .wb_data_ui("data", initial)),
    bslib::nav_panel("Model", .wb_model_ui("model", scenario$spec)),
    bslib::nav_panel("Priors", .wb_priors_ui("priors", scenario, initial$mapping$channels$channel)),
    bslib::nav_panel("Curves", .wb_curves_ui("curves")),
    bslib::nav_panel("Prior check", .wb_check_ui("check", initial$check)),
    bslib::nav_panel("Scenarios", .wb_scenarios_page_ui("scenarios")),
    bslib::nav_panel("Code", .wb_code_ui("code", initial$fit)),
    bslib::nav_spacer(),
    bslib::nav_item(bslib::input_switch("learn", "Learn mode", value = learn))
  )
}

# A learn-mode explanation, shown only while learn mode is on.
.wb_learn_panel <- function(topic) {
  path <- .wb_asset("learn", paste0(topic, ".md"))
  text <- if (nzchar(path)) paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = "\n") else ""
  shiny::conditionalPanel(
    "input.learn",
    bslib::card(class = "wb-learn", bslib::card_body(shiny::markdown(text)))
  )
}

# ---- Server -----------------------------------------------------------------------

.wb_server <- function(life, finish, grace = 3) {
  function(input, output, session) {
    initial <- life$initial
    life$sessions <- life$sessions + 1L
    learn <- shiny::reactive(isTRUE(input$learn %||% life$learn))

    data_mod <- .wb_data_server("data", initial)
    channels <- shiny::reactive(data_mod$mapping()$channels$channel %||% character())
    truth <- shiny::reactive(.wb_truth(data_mod$mapping(), data_mod$source()))

    scenario <- initial$scenarios[[initial$selected]]
    model_mod <- .wb_model_server("model", channels, initial = scenario$spec)
    priors_mod <- .wb_priors_server(
      "priors", channels,
      prior_type = shiny::reactive(model_mod$spec()$media_prior_type %||% "roi"),
      data = data_mod$data, mapping = data_mod$mapping,
      learn = learn, truth = truth, initial = scenario$priors
    )
    .wb_curves_server(
      "curves", channels, priors = priors_mod$all, model = model_mod,
      data = data_mod$data, mapping = data_mod$mapping, learn = learn, truth = truth
    )

    check_mod <- .wb_check_server(
      "check",
      data = data_mod$data, mapping = data_mod$mapping, source = data_mod$source,
      issues = data_mod$issues, draft = shiny::reactive(scen_mod$draft()),
      learn = learn, truth = truth, initial = initial$check
    )
    scen_mod <- .wb_scenarios_server(
      "scenarios", initial,
      spec = model_mod$spec, priors = priors_mod$priors, channels = channels,
      load_spec = model_mod$load, load_priors = priors_mod$load,
      run_check = check_mod$run, learn = learn, truth = truth
    )

    config_args <- shiny::reactive({
      shiny::validate(shiny::need(!length(data_mod$issues()), "Fix the data mapping on the Data tab first."))
      .wb_config_args(
        data_mod$mapping(), data_mod$source(), scen_mod$scenarios(),
        scen_mod$selected(), check_mod$settings()
      )
    })
    code_mod <- .wb_code_server("code", config_args, dirty = scen_mod$dirty, initial = initial$fit)

    done <- function(save) {
      if (save) scen_mod$save()
      cfg <- tryCatch(code_mod$config(), error = function(e) e)
      if (inherits(cfg, "error")) {
        shiny::showNotification(paste("Can't finish yet:", cli::ansi_strip(conditionMessage(cfg))), type = "error")
        return(invisible())
      }
      shiny::removeModal()
      finish(cfg)
    }
    shiny::observeEvent(input$done, {
      if (isTRUE(scen_mod$dirty())) {
        shiny::showModal(shiny::modalDialog(
          title = "Unsaved changes",
          paste0("Save your changes to scenario '", scen_mod$selected(), "' before finishing?"),
          footer = shiny::tagList(
            shiny::modalButton("Cancel"),
            shiny::actionButton("done_discard", "Finish without saving"),
            shiny::actionButton("done_save", "Save and finish", class = "btn-primary")
          )
        ))
      } else {
        done(save = FALSE)
      }
    })
    shiny::observeEvent(input$done_save, done(save = TRUE))
    shiny::observeEvent(input$done_discard, done(save = FALSE))

    session$onSessionEnded(function() {
      life$sessions <- life$sessions - 1L
      if (life$done) return()
      cfg <- tryCatch(shiny::isolate(code_mod$config()), error = function(e) NULL)
      if (!is.null(cfg)) {
        life$initial <- .wb_initial_state(shiny::isolate(data_mod$data()), shiny::isolate(data_mod$source()), cfg)
        life$learn <- shiny::isolate(learn())
      }
      end <- function() if (life$sessions <= 0L) finish(cfg)
      if (grace > 0) later::later(end, grace) else end()
    })
  }
}

# Arguments for meridian_config() from the app state (fit settings are added
# by the code module).
.wb_config_args <- function(mapping, source, scenarios, selected, check) {
  list(
    kpi = mapping$kpi, channels = mapping$channels,
    time = mapping$time,
    geo = if (isTRUE(mapping$national)) "geo" else mapping$geo,
    population = if (isTRUE(mapping$national)) "population" else mapping$population,
    controls = if (length(mapping$controls)) mapping$controls else NULL,
    revenue_per_kpi = mapping$revenue_per_kpi,
    kpi_type = mapping$kpi_type,
    national = isTRUE(mapping$national),
    data_source = source,
    scenarios = scenarios, selected = selected, check = check
  )
}

# ---- Column guessing ------------------------------------------------------------

.wb_numeric_columns <- function(data) {
  names(data)[vapply(data, is.numeric, logical(1))]
}

.guess_column <- function(columns, role) {
  patterns <- switch(role,
    kpi = c("kpi", "conversion", "sales", "revenue"),
    time = c("time", "week", "date", "period", "month"),
    geo = c("geo", "region", "market", "dma", "state"),
    population = "population"
  )
  hit <- which(vapply(tolower(columns), function(x) any(vapply(patterns, grepl, logical(1), x = x)), logical(1)))
  if (length(hit)) columns[hit[1]] else columns[1]
}

.guess_columns <- function(columns, patterns) {
  hit <- vapply(tolower(columns), function(x) any(vapply(patterns, grepl, logical(1), x = x)), logical(1))
  columns[hit]
}

.channel_labels <- function(columns) {
  labels <- gsub("_(impressions?|clicks?|reach|views?|media|grps?|spend|cost)$", "", columns, ignore.case = TRUE)
  labels <- tools::toTitleCase(gsub("_", " ", labels))
  sub("^Tv\\b", "TV", labels)
}

# Pair each spend column with the execution metric that shares its stem
# (tv_spend with tv_impressions), so channels never depend on selection order.
.guess_channels <- function(columns) {
  spend <- columns[grepl("(spend|cost)$", columns, ignore.case = TRUE)]
  media_pattern <- "(impressions?|clicks?|reach|views?|grps?|media)$"
  rows <- lapply(spend, function(s) {
    stem <- sub("_?(spend|cost)$", "", s, ignore.case = TRUE)
    candidates <- columns[startsWith(tolower(columns), tolower(stem)) &
                            grepl(media_pattern, columns, ignore.case = TRUE)]
    data.frame(
      channel = .channel_labels(s),
      media = if (length(candidates)) candidates[[1]] else NA_character_,
      spend = s,
      stringsAsFactors = FALSE
    )
  })
  if (!length(rows)) {
    return(data.frame(channel = character(), media = character(), spend = character()))
  }
  do.call(rbind, rows)
}

.wb_guess_mapping <- function(data) {
  cols <- names(data)
  num <- .wb_numeric_columns(data)
  channels <- .guess_channels(num)
  used <- c(channels$spend, stats::na.omit(channels$media))
  kpi <- .guess_column(setdiff(num, used), "kpi")
  list(
    kpi = kpi,
    kpi_type = if (grepl("revenue|sales", kpi, ignore.case = TRUE)) "revenue" else "non_revenue",
    revenue_per_kpi = NULL,
    time = .guess_column(cols, "time"),
    geo = .guess_column(cols, "geo"),
    population = .guess_column(cols, "population"),
    national = !any(grepl("geo|region|market|dma|state", cols, ignore.case = TRUE)),
    controls = setdiff(.guess_columns(num, c("control", "price", "promo", "index")), c(used, kpi)),
    channels = channels
  )
}

# ---- Learn mode: the simulation truth for `sales` ---------------------------------

# Values used to simulate `sales` (data-raw/sales.R), keyed by spend column.
# The simulation's Hill curve is defined on adstocked spend, so ec and slope
# are only approximate on Meridian's media-unit scale.
.sales_truth <- data.frame(
  spend = c("tv_spend", "search_spend"),
  alpha = c(0.55, 0.30),
  ec = c(0.80, 0.60),
  slope = c(1.30, 1.10),
  pct_of_contribution = c(0.14, 0.07) / 1.21 * 100,
  stringsAsFactors = FALSE
)

.wb_truth <- function(mapping, source) {
  if (!identical(source, "package:sales") || is.null(mapping) ||
      !identical(mapping$kpi, "conversions")) {
    return(NULL)
  }
  ch <- mapping$channels
  i <- match(.sales_truth$spend, ch$spend)
  if (anyNA(i)) return(NULL)
  out <- .sales_truth
  out$channel <- ch$channel[i]
  out[c("channel", "alpha", "ec", "slope", "pct_of_contribution")]
}
