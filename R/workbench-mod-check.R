# Workbench prior-check module. `.wb_run_check()` is a pure function of plain
# R inputs (data and a meridian_config) returning plain R results, so it can be
# cached, tested, and later moved to a background worker unchanged.

.wb_caveat <- paste(
  "Prior sampling only; no MCMC. The interval represents uncertainty in the expected outcome",
  "across prior parameter draws and excludes observation-level likelihood noise, so observed",
  "points can fall outside it even when the priors are sensible. Judge its scale, level and trend."
)

# Build the scenario's model, sample its prior, and collect the checks.
.wb_run_check <- function(data, cfg, scenario = NULL) {
  scenario <- check_scenario_name(cfg, scenario)
  warnings <- character()
  res <- withCallingHandlers(
    {
      model <- config_model(cfg, data, scenario)
      sample_prior(model, n_draws = cfg$check$n_draws, seed = cfg$check$seed)
      list(
        priors = prior_table(model, compare = TRUE),
        metrics = prior_metrics(model, confidence_level = cfg$check$confidence_level),
        predictive = prior_predictive(model, aggregate_geos = TRUE),
        predictive_geo = if (!isTRUE(cfg$data$national)) prior_predictive(model, aggregate_geos = FALSE)
      )
    },
    warning = function(w) {
      warnings <<- c(warnings, cli::ansi_strip(conditionMessage(w)))
      invokeRestart("muffleWarning")
    }
  )
  res$warnings <- unique(warnings)
  res$scenario <- scenario
  res$check <- cfg$check
  res$meridian_version <- tryCatch(as.character(meridian_version()), error = function(e) NA_character_)
  res
}

.wb_check_ui <- function(id, check) {
  ns <- shiny::NS(id)
  shiny::tagList(
    .wb_learn_panel("check"),
    bslib::layout_columns(
      col_widths = c(3, 9),
      bslib::card(
        bslib::card_header("Prior check"),
        shiny::numericInput(ns("n_draws"), "Prior draws", value = check$n_draws, min = 50, max = 5000, step = 50),
        shiny::numericInput(ns("seed"), "Seed (blank for random)", value = check$seed %||% NA, step = 1),
        shiny::sliderInput(ns("confidence_level"), "Interval width", min = 0.5, max = 0.99,
                           value = check$confidence_level, step = 0.01),
        bslib::input_task_button(ns("run"), "Run prior check", label_busy = "Sampling priors\u2026"),
        shiny::uiOutput(ns("python_note")),
        shiny::div(class = "wb-caveat", .wb_caveat)
      ),
      shiny::div(
        shiny::uiOutput(ns("status")),
        shiny::uiOutput(ns("metrics")),
        bslib::navset_card_underline(
          id = ns("view"),
          bslib::nav_panel(
            "Expected KPI",
            shiny::checkboxInput(ns("by_geo"), "Show each geo", value = FALSE),
            shiny::plotOutput(ns("predictive"), height = 420)
          ),
          bslib::nav_panel("Effective priors", shiny::uiOutput(ns("priors"))),
          bslib::nav_panel("Meridian messages", shiny::uiOutput(ns("warnings")))
        )
      )
    )
  )
}

.wb_check_server <- function(id, data, mapping, source, issues, draft, learn, truth,
                             initial = list(n_draws = 500L, seed = NULL, confidence_level = 0.9)) {
  shiny::moduleServer(id, function(input, output, session) {
    cache <- new.env(parent = emptyenv())
    current <- shiny::reactiveVal(NULL)
    python_started <- shiny::reactiveVal(reticulate::py_available(initialize = FALSE))
    data_hash <- shiny::reactive(rlang::hash(data()))

    settings <- shiny::reactive({
      # Inputs fall back to the starting settings until the browser has sent
      # them (and in testServer()).
      n <- input$n_draws %||% initial$n_draws
      shiny::validate(shiny::need(is.numeric(n) && !is.na(n) && n >= 1, "Enter the number of prior draws."))
      seed <- if (is.null(input$seed)) initial$seed else input$seed
      list(
        n_draws = as.integer(n),
        seed = if (is.numeric(seed) && length(seed) == 1L && !is.na(seed)) as.integer(seed) else NULL,
        confidence_level = input$confidence_level %||% initial$confidence_level %||% 0.9
      )
    })

    key_for <- function(scenario) {
      m <- mapping()
      rlang::hash(list(data_hash(), m, .wb_canonical_scenario(scenario, m$channels$channel), settings()))
    }

    # Run (or reuse) the prior check for one scenario. Returns
    # list(result = , key = ) or list(error = ).
    run <- function(scenario) {
      if (length(issues())) return(list(error = "Fix the data mapping on the Data tab first."))
      key <- key_for(scenario)
      if (!is.null(cache[[key]])) return(cache[[key]])
      args <- .wb_config_args(mapping(), source(), list(check = scenario), "check", settings())
      cfg <- tryCatch(do.call(meridian_config, args), error = function(e) e)
      if (inherits(cfg, "error")) return(list(error = cli::ansi_strip(conditionMessage(cfg))))
      res <- tryCatch(.wb_run_check(data(), cfg, "check"), error = function(e) e)
      python_started(reticulate::py_available(initialize = FALSE))
      if (inherits(res, "error")) {
        msg <- cli::ansi_strip(conditionMessage(res))
        parent <- res$parent
        if (inherits(parent, "condition")) msg <- paste0(msg, " ", cli::ansi_strip(conditionMessage(parent)))
        return(list(error = msg))
      }
      out <- list(result = res, key = key)
      cache[[key]] <- out
      out
    }

    shiny::observeEvent(input$run, {
      d <- tryCatch(draft(), error = function(e) e)
      if (inherits(d, "error") || is.null(d)) {
        current(list(error = "The scenario has invalid settings; check the Model and Priors tabs."))
        return()
      }
      current(run(d))
    })

    stale <- shiny::reactive({
      cur <- current()
      if (is.null(cur$key)) return(FALSE)
      d <- tryCatch(draft(), error = function(e) NULL)
      is.null(d) || !identical(cur$key, tryCatch(key_for(d), error = function(e) NULL))
    })

    output$python_note <- shiny::renderUI({
      if (python_started()) return(NULL)
      shiny::p(class = "wb-hint mt-2", "The first check starts Python and Meridian, which takes 10 to 30 seconds.")
    })

    output$status <- shiny::renderUI({
      cur <- current()
      if (is.null(cur)) {
        return(shiny::div(class = "alert alert-secondary",
          "Run the prior check to see what the current scenario's priors imply for each channel and for the KPI."))
      }
      if (!is.null(cur$error)) return(shiny::div(class = "alert alert-danger", cur$error))
      r <- cur$result
      changed <- sum(r$priors$changed)
      shiny::div(
        class = if (stale()) "alert alert-warning" else "alert alert-success",
        if (stale()) "The settings changed since this check. Run it again to update. " else NULL,
        sprintf("%d prior draws, seed %s, Meridian %s.", r$check$n_draws, r$check$seed %||% "random", r$meridian_version),
        if (changed) sprintf(" Meridian changed %d configured prior%s; see Effective priors.", changed, if (changed > 1) "s" else "")
      )
    })

    output$metrics <- shiny::renderUI({
      r <- current()$result
      shiny::req(r)
      .wb_metric_boxes(r$metrics, mapping()$kpi, if (isTRUE(learn())) truth() else NULL)
    })

    output$predictive <- shiny::renderPlot({
      r <- current()$result
      shiny::req(r)
      d <- if (isTRUE(input$by_geo) && !is.null(r$predictive_geo)) r$predictive_geo else r$predictive
      plot_prior_predictive(d, confidence_level = r$check$confidence_level) + labs(title = NULL)
    }, res = 96)

    output$priors <- shiny::renderUI({
      r <- current()$result
      shiny::req(r)
      .wb_prior_table_ui(r$priors)
    })

    output$warnings <- shiny::renderUI({
      r <- current()$result
      shiny::req(r)
      if (!length(r$warnings)) return(shiny::p(class = "text-muted", "Meridian raised no warnings."))
      shiny::tags$ul(lapply(r$warnings, shiny::tags$li))
    })

    list(run = run, settings = settings, current = current)
  })
}

.wb_metric_boxes <- function(metrics, kpi, truth = NULL) {
  wide <- function(col) {
    v <- metrics[[col]]
    split_by <- split(seq_len(nrow(metrics)), metrics$channel)
    lapply(split_by, function(i) stats::setNames(v[i], metrics$metric[i]))
  }
  share <- wide("pct_of_contribution")
  roi <- wide("roi")
  channels <- unique(metrics$channel)
  boxes <- lapply(channels, function(ch) {
    s <- share[[ch]]
    r <- roi[[ch]]
    known <- if (!is.null(truth) && ch %in% truth$channel) truth$pct_of_contribution[truth$channel == ch]
    if (!is.null(truth) && identical(ch, "All Channels")) known <- sum(truth$pct_of_contribution)
    bslib::value_box(
      title = if (identical(ch, "All Channels")) "All paid media: share of KPI" else paste0(ch, ": share of KPI"),
      value = paste0(.wb_fmt(s[["median"]]), "%"),
      shiny::p(sprintf("90%%: %s%% to %s%%", .wb_fmt(s[["ci_lo"]]), .wb_fmt(s[["ci_hi"]]))),
      shiny::p(sprintf("ROI median %s %s per unit of spend", .wb_fmt(r[["median"]]), kpi)),
      if (!is.null(known)) shiny::p(class = "wb-truth", sprintf("Simulation: %s%%", .wb_fmt(known))),
      theme = if (identical(ch, "All Channels")) "primary" else "light"
    )
  })
  do.call(bslib::layout_column_wrap, c(list(width = "220px", fill = FALSE), boxes))
}

.wb_prior_table_ui <- function(tab) {
  show <- tab$changed | tab$parameter %in% c(.wb_prior_fields, "knot_values", "gamma_c")
  tab <- tab[show, ]
  fmt <- function(dist, params) {
    d <- dist_from_details(dist, params)
    if (is.null(d)) dist else .wb_format_dist(d)
  }
  rows <- lapply(seq_len(nrow(tab)), function(i) {
    eff <- fmt(tab$distribution[[i]], tab$parameters[[i]])
    shiny::tags$tr(
      class = if (tab$changed[[i]]) "table-warning" else NULL,
      shiny::tags$td(shiny::tags$code(tab$parameter[[i]])),
      shiny::tags$td(shiny::tags$code(eff)),
      shiny::tags$td(if (tab$changed[[i]]) shiny::span(class = "badge text-bg-warning", "Meridian changed this")),
      shiny::tags$td(class = "small", tab$note[[i]])
    )
  })
  shiny::tagList(
    shiny::p(class = "wb-hint", "The priors Meridian will sample for this model, after broadcasting and its own replacements."),
    shiny::tags$table(
      class = "table table-sm wb-table",
      shiny::tags$thead(shiny::tags$tr(lapply(c("Field", "Effective prior", "", "Note"), shiny::tags$th))),
      shiny::tags$tbody(rows)
    )
  )
}
