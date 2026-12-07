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
#' takes 10 to 30 seconds. Everything else in the app is pure R. They use the
#' environment from [install_meridian()] unless you pass `python` or configure
#' another one (see [use_meridian_env()]); the Prior check tab shows which
#' Python is in use.
#'
#' **Full-funnel mode.** Choose "Full funnel" on the Data tab (or pass
#' `funnel = TRUE`, or a [funnel_config()]) to set up Meridian's two-stage
#' model: Stage 1 models a mediator such as branded search from the
#' upper-funnel channels, and Stage 2 models the KPI from all channels with the
#' mediator as linear organic media. The Priors tab then has a stage switch,
#' each stage keeps its own options and priors, and Stage 2 adds a Mediator
#' step for the mediator's carryover and effect, with the compounded carryover
#' of the indirect path. The prior check runs both stages and, on Meridian 2.2
#' or later, splits each channel's prior ROI into the part through the mediator
#' and the rest. Done returns a [funnel_config()].
#'
#' @param data A data frame in geo-time long form. Defaults to the simulated
#'   `sales` data (or [funnel_sales] in full-funnel mode); the app can also load
#'   a CSV file.
#' @param config A [meridian_config()] or [funnel_config()], or the path to one
#'   saved with [write_config()], to continue from. Its column mapping and
#'   scenarios are loaded into the app. When `data` is `NULL`, the
#'   configuration's `"package:"` or `"file:"` data source is used if it can be
#'   found.
#' @param learn Start in learn mode?
#' @param python Optional Python environment with Meridian for the prior
#'   checks: a virtualenv name, a venv or uv project folder, or a Python
#'   executable, as in [use_meridian_env()]. Bound before the app starts; it
#'   must be the Python already running if Python has started in this session.
#'   To set it once for every session, use `options(meridianR.python = )` or
#'   `MERIDIANR_PYTHON` instead.
#' @param funnel Start in full-funnel mode? Defaults to `TRUE` for a
#'   [funnel_config()] and otherwise to whether the data has a recognizable
#'   mediator column (such as `bgqv`).
#' @param launch.browser Whether to open the app in a browser. Defaults to
#'   `interactive()`.
#'
#' @return A `meridian_config` (or a `meridian_funnel_config` in full-funnel
#'   mode), or `NULL` if the app closed before the setup was valid.
#' @seealso [meridian_config()], [funnel_config()], [config_code()],
#'   [prior_metrics()], [plot_implied_adstock()]
#' @export
#'
#' @examples
#' \dontrun{
#' cfg <- run_prior_workbench(learn = TRUE)
#' write_config(cfg, "mmm-config.yml")
#' writeLines(config_code(cfg), "mmm.R")
#'
#' # Full funnel, on the simulated branded-search data
#' ff <- run_prior_workbench(funnel = TRUE, learn = TRUE)
#'
#' # Meridian installed in a uv environment
#' cfg <- run_prior_workbench(python = "~/project/.venv")
#' }
run_prior_workbench <- function(data = NULL, config = NULL, learn = FALSE, funnel = NULL,
                                python = NULL, launch.browser = interactive()) {
  rlang::check_installed(c("shiny", "bslib"), version = c("1.8.1", "0.9.0"),
                         reason = "to run the prior workbench.")
  if (is.character(config)) config <- read_config(config)
  if (!is.null(config) && !inherits(config, c("meridian_config", "meridian_funnel_config"))) {
    cli::cli_abort("{.arg config} must be a {.cls meridian_config}, a {.cls meridian_funnel_config}, or the path to a saved configuration.")
  }
  if (!is_flag(learn)) cli::cli_abort("{.arg learn} must be TRUE or FALSE.")
  if (!is.null(funnel) && !is_flag(funnel)) cli::cli_abort("{.arg funnel} must be TRUE, FALSE, or NULL.")
  if (isTRUE(funnel) && !is.null(config) && !inherits(config, "meridian_funnel_config")) {
    cli::cli_abort("{.arg config} is a single-stage configuration; leave {.arg funnel} unset or use a {.fn funnel_config}.")
  }
  # Bind the requested environment before the app (and Python) starts, so a
  # mismatch fails here rather than inside the app.
  if (!is.null(python)) use_meridian_env(python)

  data_expr <- substitute(data)
  source <- NULL
  if (is.null(data)) {
    found <- .wb_config_data(config, funnel = isTRUE(funnel))
    data <- found$data
    source <- found$source
  } else {
    if (!is.data.frame(data)) cli::cli_abort("{.arg data} must be a data frame.")
    expr <- deparse1(data_expr)
    source <- if (is.symbol(data_expr) || is.call(data_expr)) paste0("object:", expr) else "object:data"
  }
  app <- .workbench_app(data, source = source, config = config, learn = learn, funnel = funnel)
  shiny::runApp(app, launch.browser = launch.browser)
}

# The data a configuration points to, or the bundled sales (or funnel_sales)
# data.
.wb_config_data <- function(config, funnel = FALSE) {
  src <- if (!is.null(config)) config$data$source
  if (is.null(src)) {
    src <- if (funnel || inherits(config, "meridian_funnel_config")) "package:funnel_sales" else "package:sales"
  }
  if (src %in% c("package:sales", "package:funnel_sales")) {
    name <- sub("^package:", "", src)
    return(list(data = get(name, envir = asNamespace("meridianR")), source = src))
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
                           funnel = NULL, on_done = NULL, grace = 3) {
  on_done <- on_done %||% function(cfg) shiny::stopApp(cfg)
  life <- new.env(parent = emptyenv())
  life$initial <- .wb_initial_state(data, source, config, funnel = funnel)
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
.wb_initial_state <- function(data, source, config, funnel = NULL) {
  mapping <- .wb_guess_mapping(data)
  if (!is.null(funnel)) mapping <- .wb_set_funnel(mapping, funnel)
  scenarios <- list(baseline = .wb_blank_scenario(mapping$funnel))
  selected <- "baseline"
  check <- list(n_draws = 500L, seed = 2025L, confidence_level = 0.9)
  fit <- list(n_chains = 4L, n_adapt = 1000L, n_burnin = 500L, n_keep = 1000L, seed = NULL)
  if (!is.null(config)) {
    from_cfg <- .wb_mapping_from_config(config)
    used <- c(from_cfg$kpi, from_cfg$time, from_cfg$channels$spend, stats::na.omit(from_cfg$channels$media),
              from_cfg$mediator)
    if (all(used %in% names(data))) mapping <- from_cfg
    if (isTRUE(mapping$funnel) == inherits(config, "meridian_funnel_config")) {
      scenarios <- config$scenarios
      selected <- config$selected
    }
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
  funnel <- inherits(config, "meridian_funnel_config")
  list(
    kpi = d$kpi, kpi_type = d$kpi_type, revenue_per_kpi = d$revenue_per_kpi,
    time = d$time, geo = d$geo, population = d$population,
    national = isTRUE(d$national), controls = d$controls %||% character(),
    channels = config$channels,
    funnel = funnel,
    mediator = if (funnel) config$mediator,
    mediator_channels = if (funnel) config$mediator_channels,
    mediator_controls = if (funnel) d$mediator_controls %||% character()
  )
}

.wb_blank_scenario <- function(funnel) if (isTRUE(funnel)) funnel_scenario() else config_scenario()

# Switch a mapping between single-stage and full-funnel, guessing the mediator
# and the Stage 1 channels when needed.
.wb_set_funnel <- function(mapping, funnel) {
  mapping$funnel <- isTRUE(funnel)
  if (mapping$funnel) {
    mapping$mediator_channels <- mapping$mediator_channels %||% .wb_guess_upper_funnel(mapping$channels$channel)
    mapping$mediator_controls <- mapping$mediator_controls %||% mapping$controls
  }
  mapping
}

# The part of the mapping one stage of a full-funnel model sees. Stage 1
# ("mediator") models the mediator from the Stage 1 channels as a non-revenue
# KPI; Stage 2 ("kpi") adds the mediator as organic media. A single-stage
# mapping is returned unchanged.
.wb_stage_mapping <- function(mapping, stage = "kpi") {
  if (!isTRUE(mapping$funnel)) {
    mapping$organic <- NULL
    return(mapping)
  }
  if (identical(stage, "mediator")) {
    ch <- mapping$channels
    mapping$channels <- ch[ch$channel %in% mapping$mediator_channels, , drop = FALSE]
    mapping$kpi <- mapping$mediator
    mapping$kpi_type <- "non_revenue"
    mapping$revenue_per_kpi <- NULL
    mapping$controls <- mapping$mediator_controls %||% character()
    mapping$organic <- NULL
  } else {
    mapping$organic <- mapping$mediator
  }
  mapping$stage <- stage
  mapping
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
  bslib::page_navbar(
    title = shiny::HTML('meridian<span class="wb-accent">R</span> prior workbench'),
    window_title = "meridianR prior workbench",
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
    bslib::nav_panel("Priors", .wb_stage_switch_ui(initial), .wb_guided_ui(initial)),
    bslib::nav_panel("Prior check", .wb_check_ui("check", initial$check)),
    bslib::nav_panel("Compare", .wb_compare_ui("scenarios")),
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
    funnel <- shiny::reactive(isTRUE(data_mod$mapping()$funnel))

    # The guided Priors tab edits one stage at a time. Each stage keeps its own
    # draft; switching stage stores the live one and loads the other.
    first <- initial$scenarios[[initial$selected]]
    funnel_start <- inherits(first, "meridian_funnel_scenario")
    stage <- shiny::reactiveVal(if (funnel_start) "mediator" else "kpi")
    stored <- shiny::reactiveValues(
      mediator = if (funnel_start) first$mediator else config_scenario(),
      kpi = if (funnel_start) first$kpi else config_scenario()
    )
    live <- if (funnel_start) first$mediator else first

    stage_mapping <- shiny::reactive(.wb_stage_mapping(data_mod$mapping(), stage()))
    channels <- shiny::reactive(stage_mapping()$channels$channel %||% character())
    mediator <- shiny::reactive(stage_mapping()$organic)
    truth <- shiny::reactive(.wb_truth(stage_mapping(), data_mod$source()))

    model_mod <- .wb_model_server("model", channels, initial = live$spec)
    priors_mod <- .wb_priors_server(
      "priors", channels,
      prior_type = shiny::reactive(model_mod$spec()$media_prior_type %||% "roi"),
      data = data_mod$data, mapping = stage_mapping,
      learn = learn, truth = truth, initial = live$priors,
      mediator = mediator,
      organic_type = shiny::reactive(model_mod$spec()$organic_media_prior_type %||% "contribution")
    )
    .wb_curves_server(
      "curves", channels, priors = priors_mod$all, model = model_mod,
      data = data_mod$data, mapping = stage_mapping, learn = learn, truth = truth
    )

    # The live stage as a scenario: organic options only apply when the stage
    # has the mediator as organic media.
    stage_core <- shiny::reactive({
      spec <- model_mod$spec()
      if (is.null(mediator())) spec$organic_media_prior_type <- NULL
      config_scenario(spec = spec, priors = priors_mod$priors())
    })
    draft_core <- shiny::reactive({
      if (!funnel()) return(stage_core())
      parts <- list(mediator = stored$mediator, kpi = stored$kpi)
      parts[[stage()]] <- stage_core()
      funnel_scenario(mediator = parts$mediator, kpi = parts$kpi)
    })
    load_stage <- function(s) {
      model_mod$load(s$spec)
      priors_mod$load(s$priors)
    }
    load_scenario <- function(s) {
      if (inherits(s, "meridian_funnel_scenario")) {
        stored$mediator <- s$mediator
        stored$kpi <- s$kpi
        load_stage(s[[shiny::isolate(stage())]])
      } else {
        load_stage(s)
      }
    }
    switch_stage <- function(to) {
      from <- shiny::isolate(stage())
      if (identical(to, from)) return(invisible())
      cur <- tryCatch(shiny::isolate(stage_core()), error = function(e) e)
      if (inherits(cur, "error")) {
        shiny::showNotification(paste("Fix this stage's settings before switching:", cli::ansi_strip(conditionMessage(cur))),
                                type = "error")
        shiny::updateRadioButtons(session, "stage", selected = from)
        return(invisible())
      }
      stored[[from]] <- cur
      stage(to)
      load_stage(shiny::isolate(stored[[to]]))
    }
    shiny::observeEvent(input$stage, switch_stage(input$stage))

    same_scenario <- function(a, b) .wb_same_any(a, b, data_mod$mapping())

    check_mod <- .wb_check_server(
      "check",
      data = data_mod$data, mapping = data_mod$mapping, source = data_mod$source,
      issues = data_mod$issues, draft = shiny::reactive(scen_mod$draft()),
      learn = learn, initial = initial$check
    )
    scen_mod <- .wb_scenarios_server(
      "scenarios", initial,
      draft_core = draft_core, same = same_scenario, load_scenario = load_scenario,
      run_check = check_mod$run, learn = learn,
      data = data_mod$data, mapping = data_mod$mapping, source = data_mod$source
    )
    .wb_guided_server(input, session, funnel_stage2 = shiny::reactive(funnel() && identical(stage(), "kpi")))

    # Switching between single-stage and full-funnel starts a fresh scenario
    # list: the two kinds of scenario hold different things.
    # funnel() re-evaluates whenever any part of the mapping changes, so act
    # only when its value does.
    mode <- shiny::reactiveVal(funnel_start)
    shiny::observe({
      is_funnel <- funnel()
      if (identical(is_funnel, shiny::isolate(mode()))) return()
      shiny::isolate({
        mode(is_funnel)
        stored$mediator <- config_scenario()
        stored$kpi <- config_scenario()
        to <- if (is_funnel) "mediator" else "kpi"
        stage(to)
        shiny::updateRadioButtons(session, "stage", selected = to)
        scen_mod$reset(.wb_blank_scenario(is_funnel))
        shiny::showNotification(
          if (is_funnel) "Full-funnel model: scenarios now hold settings for both stages." else "Single-stage model: scenarios reset.",
          type = "message"
        )
      })
    })

    output$funnel_mode <- shiny::reactive(funnel())
    shiny::outputOptions(output, "funnel_mode", suspendWhenHidden = FALSE)
    output$stage_caption <- shiny::renderUI({
      m <- data_mod$mapping()
      shiny::req(isTRUE(m$funnel))
      txt <- if (identical(stage(), "mediator")) {
        sprintf("Stage 1 models %s from %s. Set the carryover and effect of these channels on the mediator.",
                m$mediator %||% "the mediator", paste(m$mediator_channels, collapse = ", "))
      } else {
        sprintf("Stage 2 models %s from all channels plus %s (linear). Its Mediator step sets the mediator's carryover and effect.",
                m$kpi, m$mediator %||% "the mediator")
      }
      shiny::p(class = "wb-hint mb-0", txt)
    })
    output$funnel_adstock <- shiny::renderPlot({
      m <- data_mod$mapping()
      shiny::req(isTRUE(m$funnel), length(m$mediator_channels))
      s1 <- if (identical(stage(), "mediator")) stage_core() else stored$mediator
      s2 <- if (identical(stage(), "kpi")) stage_core() else stored$kpi
      .wb_plot_funnel_adstock(s1, s2, m)
    }, res = 96)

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
  funnel <- if (isTRUE(mapping$funnel)) {
    list(mediator = mapping$mediator, mediator_channels = mapping$mediator_channels,
         mediator_controls = if (length(mapping$mediator_controls)) mapping$mediator_controls else NULL)
  }
  c(list(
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
  ), funnel)
}

# meridian_config() or, with a mediator, funnel_config().
.wb_build_config <- function(..., mediator = NULL, mediator_channels = NULL, mediator_controls = NULL) {
  if (is.null(mediator)) return(meridian_config(...))
  funnel_config(..., mediator = mediator, mediator_channels = mediator_channels,
                mediator_controls = mediator_controls)
}

# Equivalent scenarios of either kind, ignoring options at their defaults.
.wb_same_any <- function(a, b, mapping) {
  if (inherits(a, "meridian_funnel_scenario") != inherits(b, "meridian_funnel_scenario")) return(FALSE)
  if (!inherits(a, "meridian_funnel_scenario")) return(.wb_same_scenario(a, b, mapping$channels$channel))
  identical(a$notes, b$notes) &&
    .wb_same_scenario(a$mediator, b$mediator, mapping$mediator_channels %||% character()) &&
    .wb_same_scenario(a$kpi, b$kpi, mapping$channels$channel)
}

# ---- Column guessing ------------------------------------------------------------

.wb_numeric_columns <- function(data) {
  names(data)[vapply(data, is.numeric, logical(1))]
}

.guess_column <- function(columns, role) {
  patterns <- switch(role,
    mediator = c("bgqv", "brand.?search", "branded", "brand.?query", "query.?volume"),
    kpi = c("kpi", "conversion", "sales", "revenue"),
    time = c("time", "week", "date", "period", "month"),
    geo = c("geo", "region", "market", "dma", "state"),
    population = "population"
  )
  hit <- which(vapply(tolower(columns), function(x) any(vapply(patterns, grepl, logical(1), x = x)), logical(1)))
  if (length(hit)) columns[hit[1]] else if (identical(role, "mediator")) NULL else columns[1]
}

# Channels likely to work through brand interest (upper funnel); the first
# channel when none match.
.wb_guess_upper_funnel <- function(channels) {
  hit <- .guess_columns(channels, c("video", "tv", "television", "display", "youtube", "ctv", "olv", "brand", "awareness"))
  if (length(hit)) hit else utils::head(channels, 1L)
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
  mediator <- .guess_column(setdiff(num, used), "mediator")
  rpk <- .guess_columns(setdiff(num, used), c("revenue_per", "value_per", "revenue_per_kpi"))
  rpk <- if (length(rpk)) rpk[[1]] else NULL
  kpi <- .guess_column(setdiff(num, c(used, mediator, rpk)), "kpi")
  controls <- setdiff(.guess_columns(num, c("control", "price", "promo", "index", "generic")), c(used, kpi, mediator, rpk))
  list(
    kpi = kpi,
    kpi_type = if (grepl("revenue|sales", kpi, ignore.case = TRUE)) "revenue" else "non_revenue",
    revenue_per_kpi = rpk,
    time = .guess_column(cols, "time"),
    geo = .guess_column(cols, "geo"),
    population = .guess_column(cols, "population"),
    national = !any(grepl("geo|region|market|dma|state", cols, ignore.case = TRUE)),
    controls = controls,
    channels = channels,
    funnel = !is.null(mediator),
    mediator = mediator,
    mediator_channels = if (!is.null(mediator)) .wb_guess_upper_funnel(channels$channel),
    mediator_controls = if (!is.null(mediator)) controls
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
  if (identical(source, "package:funnel_sales")) return(.wb_funnel_truth(mapping))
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

# Values used to simulate `funnel_sales` (data-raw/funnel_sales.R), for the
# stage the mapping describes. The mediator's carryover and share of the KPI
# ride along as an attribute for the Mediator step.
.wb_funnel_truth <- function(mapping) {
  if (is.null(mapping) || !isTRUE(mapping$funnel)) return(NULL)
  tr <- attr(get("funnel_sales", envir = asNamespace("meridianR")), "truth")
  p <- tr$params
  sim <- data.frame(
    spend = c("video_spend", "search_spend", "social_spend"),
    alpha = c(p$video$alpha, p$search$alpha, p$social$alpha),
    ec = c(p$video$ec, p$search$ec, p$social$ec),
    slope = c(p$video$slope, p$search$slope, p$social$slope),
    stringsAsFactors = FALSE
  )
  total <- sum(get("funnel_sales", envir = asNamespace("meridianR"))$conversions)
  direct <- tr$effects$direct[match(c("Video", "Search", "Social"), tr$effects$channel)]
  stage <- mapping$stage %||% "kpi"
  sim$pct_of_contribution <- if (identical(stage, "kpi") && identical(mapping$kpi, "conversions")) {
    100 * direct / total
  } else {
    NA_real_
  }
  if (identical(stage, "mediator") && !identical(mapping$kpi, "bgqv")) return(NULL)
  ch <- mapping$channels
  i <- match(sim$spend, ch$spend)
  keep <- !is.na(i)
  if (!any(keep)) return(NULL)
  out <- sim[keep, ]
  out$channel <- ch$channel[i[keep]]
  out <- out[c("channel", "alpha", "ec", "slope", "pct_of_contribution")]
  if (identical(stage, "kpi") && identical(mapping$organic, "bgqv")) {
    attr(out, "mediator") <- list(alpha = p$bgqv_alpha, share = tr$bgqv_share)
  }
  out
}
