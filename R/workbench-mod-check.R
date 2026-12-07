# Workbench prior-check module. `.wb_run_check()` is a pure function of plain
# R inputs (data and a meridian_config) returning plain R results, so it can be
# cached, tested, and later moved to a background worker unchanged.

.wb_caveat <- paste(
  "Prior sampling only; no MCMC. The interval represents uncertainty in the expected outcome",
  "across prior parameter draws and excludes observation-level likelihood noise, so observed",
  "points can fall outside it even when the priors are sensible. Judge its scale, level and trend."
)

# Build the scenario's model, sample its prior, and collect the checks. For a
# full-funnel configuration both stages are checked, and on Meridian 2.2 or
# later the prior ROI of each channel is split into its indirect part
# (through the mediator) and the rest.
.wb_run_check <- function(data, cfg, scenario = NULL) {
  scenario <- check_scenario_name(cfg, scenario)
  warnings <- character()
  stage_checks <- function(model) {
    sample_prior(model, n_draws = cfg$check$n_draws, seed = cfg$check$seed)
    list(
      priors = prior_table(model, compare = TRUE),
      metrics = prior_metrics(model, confidence_level = cfg$check$confidence_level),
      predictive = prior_predictive(model, aggregate_geos = TRUE),
      predictive_geo = if (!isTRUE(cfg$data$national)) prior_predictive(model, aggregate_geos = FALSE)
    )
  }
  res <- withCallingHandlers(
    {
      if (inherits(cfg, "meridian_funnel_config")) {
        models <- config_model(cfg, data, scenario)
        out <- list(funnel = TRUE, stages = lapply(models, stage_checks))
        out$decomposition <- tryCatch(
          full_funnel_roi(full_funnel_analyzer(models$kpi, stats::setNames(list(models$mediator), cfg$mediator)),
                          confidence_level = cfg$check$confidence_level, use_posterior = FALSE),
          error = function(e) {
            msg <- cli::ansi_strip(conditionMessage(e))
            if (inherits(e$parent, "condition")) msg <- paste(msg, cli::ansi_strip(conditionMessage(e$parent)))
            structure(msg, class = "wb_error")
          }
        )
        out
      } else {
        stage_checks(config_model(cfg, data, scenario))
      }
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
  res$python <- tryCatch(reticulate::py_config()$python, error = function(e) NULL)
  res
}

# One stage's checks from a result (the result itself for a single stage).
.wb_stage_result <- function(res, stage = "kpi") {
  if (!isTRUE(res$funnel)) return(res)
  out <- res$stages[[stage]]
  out$check <- res$check
  out$meridian_version <- res$meridian_version
  out$python <- res$python
  out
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
        shiny::conditionalPanel(
          "output.funnel_mode",
          shiny::radioButtons(ns("stage"), NULL, inline = TRUE, selected = "kpi",
                              choiceNames = c("Stage 2 \u00b7 KPI model", "Stage 1 \u00b7 Mediator model"),
                              choiceValues = c("kpi", "mediator"))
        ),
        shiny::uiOutput(ns("decomposition")),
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

.wb_check_server <- function(id, data, mapping, source, issues, draft, learn,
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
      canonical <- if (inherits(scenario, "meridian_funnel_scenario")) {
        list(.wb_canonical_scenario(scenario$mediator, m$mediator_channels %||% character()),
             .wb_canonical_scenario(scenario$kpi, m$channels$channel))
      } else {
        .wb_canonical_scenario(scenario, m$channels$channel)
      }
      rlang::hash(list(data_hash(), m, canonical, settings()))
    }

    # Run (or reuse) the prior check for one scenario. Returns
    # list(result = , key = ) or list(error = ).
    run <- function(scenario) {
      if (length(issues())) return(list(error = "Fix the data mapping on the Data tab first."))
      key <- key_for(scenario)
      if (!is.null(cache[[key]])) return(cache[[key]])
      args <- .wb_config_args(mapping(), source(), list(check = scenario), "check", settings())
      cfg <- tryCatch(do.call(.wb_build_config, args), error = function(e) e)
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
        current(list(error = "The scenario has invalid settings; check the Priors tab."))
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
      shiny::p(class = "wb-hint mt-2",
        "The first check starts Python and Meridian, which takes 10 to 30 seconds. Python: ",
        shiny::tags$code(meridian_python_label()), ".")
    })

    stage <- shiny::reactive(if (isTRUE(mapping()$funnel)) input$stage %||% "kpi" else "kpi")
    shown <- shiny::reactive({
      r <- current()$result
      shiny::req(r)
      .wb_stage_result(r, stage())
    })
    truth <- shiny::reactive({
      if (!isTRUE(learn())) return(NULL)
      .wb_truth(.wb_stage_mapping(mapping(), stage()), source())
    })
    stage_kpi <- shiny::reactive(.wb_stage_mapping(mapping(), stage())$kpi)

    output$decomposition <- shiny::renderUI({
      r <- current()$result
      shiny::req(r, isTRUE(r$funnel))
      .wb_decomposition_ui(r$decomposition, r$check$confidence_level,
                           if (isTRUE(learn())) .wb_truth(mapping(), source()) else NULL, source())
    })

    output$status <- shiny::renderUI({
      cur <- current()
      if (is.null(cur)) {
        return(shiny::div(class = "alert alert-secondary",
          "Run the prior check to see what the current scenario's priors imply for each channel and for the KPI."))
      }
      if (!is.null(cur$error)) return(shiny::div(class = "alert alert-danger", cur$error))
      r <- cur$result
      changed <- if (isTRUE(r$funnel)) sum(vapply(r$stages, function(x) sum(x$priors$changed), numeric(1))) else sum(r$priors$changed)
      shiny::div(
        class = if (stale()) "alert alert-warning" else "alert alert-success",
        if (stale()) "The settings changed since this check. Run it again to update. " else NULL,
        sprintf("%d prior draws, seed %s, Meridian %s.", r$check$n_draws, r$check$seed %||% "random", r$meridian_version),
        if (!is.null(r$python)) shiny::span(" Python: ", shiny::tags$code(r$python), "."),
        if (changed) sprintf(" Meridian changed %d configured prior%s; see Effective priors.", changed, if (changed > 1) "s" else "")
      )
    })

    output$metrics <- shiny::renderUI({
      r <- shown()
      .wb_metric_boxes(r$metrics, stage_kpi(), truth())
    })

    output$predictive <- shiny::renderPlot({
      r <- shown()
      d <- if (isTRUE(input$by_geo) && !is.null(r$predictive_geo)) r$predictive_geo else r$predictive
      plot_prior_predictive(d, confidence_level = r$check$confidence_level) + labs(title = NULL)
    }, res = 96)

    output$priors <- shiny::renderUI({
      .wb_prior_table_ui(shown()$priors)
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
    if (length(known) && anyNA(known)) known <- NULL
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

# The prior ROI split of a full-funnel check: indirect (through the mediator),
# remaining and total, per channel.
.wb_decomposition_ui <- function(dec, level, truth = NULL, source = NULL) {
  if (inherits(dec, "wb_error")) {
    return(shiny::div(class = "alert alert-warning",
      "The prior ROI split needs Meridian's full-funnel analysis (Meridian 2.2 or later); each stage's checks are below. ",
      shiny::tags$small(unclass(dec))))
  }
  if (is.null(dec) || !nrow(dec)) return(NULL)
  known <- if (identical(source, "package:funnel_sales") && !is.null(truth)) attr(get("funnel_sales", envir = asNamespace("meridianR")), "truth")$effects
  rows <- lapply(unique(dec$channel), function(ch) {
    d <- dec[dec$channel == ch, ]
    cell <- function(k) {
      x <- d[d$effect == k, ]
      shiny::tags$td(sprintf("%s (%s to %s)", .wb_fmt(x$mean), .wb_fmt(x$ci_lo), .wb_fmt(x$ci_hi)))
    }
    tr <- if (!is.null(known) && ch %in% known$channel) known[known$channel == ch, ]
    shiny::tags$tr(
      shiny::tags$td(shiny::strong(ch)), cell("indirect"), cell("remaining"), cell("total"),
      if (!is.null(known)) shiny::tags$td(class = "wb-truth", if (!is.null(tr)) sprintf("%s / %s / %s",
        .wb_fmt(tr$roi_indirect), .wb_fmt(tr$roi_direct), .wb_fmt(tr$roi_total)))
    )
  })
  bslib::card(
    bslib::card_header("Prior ROI split through the mediator"),
    shiny::p(class = "wb-hint", sprintf(
      "Mean and %d%% interval of prior ROI per channel: indirect is the part that runs through the mediator (Stage 1 effect on the mediator times Stage 2's effect of the mediator), remaining is Stage 2's own estimate. No MCMC.",
      round(100 * level))),
    shiny::tags$table(
      class = "table table-sm wb-table",
      shiny::tags$thead(shiny::tags$tr(lapply(c("Channel", "Indirect", "Remaining", "Total",
                                                if (!is.null(known)) "Simulation"), shiny::tags$th))),
      shiny::tags$tbody(rows)
    )
  )
}
