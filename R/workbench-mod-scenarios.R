# Workbench scenarios module: the scenario bar in the sidebar (select, save,
# save as, delete, notes) and the comparison page. The Model and Priors tabs
# edit a draft of the selected scenario; saving writes the draft back.

.wb_scenarios_sidebar_ui <- function(id, initial) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::selectInput(ns("scenario"), "Scenario", choices = names(initial$scenarios), selected = initial$selected),
    shiny::uiOutput(ns("dirty")),
    shiny::div(
      class = "wb-button-row",
      shiny::actionButton(ns("save"), "Save", class = "btn-sm btn-primary"),
      shiny::actionButton(ns("save_as"), "Save as\u2026", class = "btn-sm btn-outline-primary"),
      shiny::actionButton(ns("delete"), "Delete", class = "btn-sm btn-outline-danger")
    ),
    shiny::textAreaInput(ns("notes"), "Notes", value = initial$scenarios[[initial$selected]]$notes %||% "",
                         rows = 3, placeholder = "Where the numbers came from")
  )
}

.wb_scenarios_page_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    .wb_learn_panel("scenarios"),
    bslib::layout_columns(
      col_widths = c(5, 7),
      bslib::card(bslib::card_header("Saved scenarios"), shiny::uiOutput(ns("list"))),
      bslib::card(
        full_screen = TRUE,
        bslib::card_header("Compare what the priors imply"),
        shiny::p(class = "wb-hint",
          "Runs the prior check for every saved scenario, reusing results when nothing changed.",
          "The app never fits; fit the scenarios with the script on the Code tab."),
        shiny::div(bslib::input_task_button(ns("compare"), "Check all scenarios", label_busy = "Sampling priors\u2026")),
        shiny::uiOutput(ns("compare_status")),
        shiny::radioButtons(ns("metric"), NULL, inline = TRUE,
                            choices = c("Share of KPI (%)" = "pct_of_contribution", "ROI" = "roi")),
        shiny::plotOutput(ns("compare_plot"), height = 440)
      )
    )
  )
}

# A scenario in a form where equivalent scenarios compare equal: options at
# Meridian's defaults and priors equal to the field default dropped,
# per-channel values named and ordered by channel.
.wb_canonical_scenario <- function(s, channels, notes = TRUE) {
  spec <- s$spec
  for (nm in names(spec)) {
    v <- spec[[nm]]
    if (identical(nm, "adstock_decay_spec") && is.list(v)) {
      v <- unlist(v)
      v <- if (all(v == "geometric")) "geometric" else as.list(v[intersect(channels, names(v))])
      spec[[nm]] <- v
    }
    def <- .wb_spec_defaults[[nm]]
    if (!is.null(def) && isTRUE(all.equal(spec[[nm]], def, check.attributes = FALSE))) spec[[nm]] <- NULL
  }
  k <- length(channels)
  priors <- lapply(s$priors, function(d) {
    d$name <- NULL
    d$params <- lapply(d$params, function(v) {
      if (length(v) > 1L) {
        if (!is.null(names(v)) && all(channels %in% names(v))) v <- v[channels]
        if (length(v) == k) names(v) <- channels
        if (length(unique(unname(v))) == 1L) v <- unname(v[1])
      } else {
        v <- unname(v)
      }
      stats::setNames(as.double(v), names(v))
    })
    d
  })
  priors <- priors[!vapply(names(priors), function(f) {
    def <- default_prior(f)
    !is.null(def) && isTRUE(all.equal(unclass(def)[c("family", "params")], unclass(priors[[f]])[c("family", "params")]))
  }, logical(1))]
  out <- list(
    spec = if (length(spec)) spec[sort(names(spec))] else list(),
    priors = if (length(priors)) priors[sort(names(priors))] else list()
  )
  if (notes) out$notes <- s$notes
  out
}

.wb_same_scenario <- function(a, b, channels) {
  isTRUE(all.equal(.wb_canonical_scenario(a, channels), .wb_canonical_scenario(b, channels)))
}

.wb_scenarios_server <- function(id, initial, spec, priors, channels, load_spec, load_priors,
                                 run_check, learn, truth) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    scenarios <- shiny::reactiveVal(initial$scenarios)
    selected <- shiny::reactiveVal(initial$selected)
    pending <- shiny::reactiveVal(NULL)
    compared <- shiny::reactiveVal(NULL)

    draft <- shiny::reactive({
      notes <- trimws(input$notes %||% "")
      config_scenario(spec = spec(), priors = priors(), notes = if (nzchar(notes)) notes else NULL)
    })
    dirty <- shiny::reactive({
      d <- tryCatch(draft(), error = function(e) NULL)
      saved <- scenarios()[[selected()]]
      is.null(d) || is.null(saved) || !.wb_same_scenario(d, saved, channels())
    })

    output$dirty <- shiny::renderUI({
      if (dirty()) {
        shiny::span(class = "badge text-bg-warning mb-2", "Unsaved changes")
      } else {
        shiny::span(class = "badge text-bg-light mb-2", "Saved")
      }
    })

    load <- function(name) {
      s <- scenarios()[[name]]
      load_spec(s$spec)
      load_priors(s$priors)
      shiny::updateTextAreaInput(session, "notes", value = s$notes %||% "")
    }
    save <- function(name = shiny::isolate(selected())) {
      d <- tryCatch(shiny::isolate(draft()), error = function(e) e)
      if (inherits(d, "error")) {
        shiny::showNotification(paste("Can't save:", cli::ansi_strip(conditionMessage(d))), type = "error")
        return(FALSE)
      }
      all <- shiny::isolate(scenarios())
      all[[name]] <- d
      scenarios(all)
      TRUE
    }
    refresh_choices <- function() {
      shiny::updateSelectInput(session, "scenario", choices = names(scenarios()), selected = selected())
    }

    shiny::observeEvent(input$save, save())
    shiny::observeEvent(input$save_as, {
      shiny::showModal(shiny::modalDialog(
        title = "Save as a new scenario",
        shiny::textInput(ns("new_name"), "Name", placeholder = "informed_contribution"),
        footer = shiny::tagList(
          shiny::modalButton("Cancel"),
          shiny::actionButton(ns("confirm_save_as"), "Save", class = "btn-primary")
        )
      ))
    })
    shiny::observeEvent(input$confirm_save_as, {
      name <- trimws(input$new_name %||% "")
      if (!nzchar(name) || name %in% names(scenarios())) {
        shiny::showNotification("Choose a new, non-empty name.", type = "warning")
        return()
      }
      if (save(name)) {
        selected(name)
        refresh_choices()
        shiny::removeModal()
      }
    })
    shiny::observeEvent(input$delete, {
      all <- scenarios()
      if (length(all) < 2L) {
        shiny::showNotification("Keep at least one scenario.", type = "warning")
        return()
      }
      all[[selected()]] <- NULL
      scenarios(all)
      selected(names(all)[[1]])
      refresh_choices()
      load(selected())
    })

    shiny::observeEvent(input$scenario, {
      name <- input$scenario
      if (identical(name, selected()) || !name %in% names(scenarios())) return()
      if (isTRUE(dirty())) {
        pending(name)
        shiny::showModal(shiny::modalDialog(
          title = "Unsaved changes",
          sprintf("Switching to '%s' discards your changes to '%s'.", name, selected()),
          footer = shiny::tagList(
            shiny::actionButton(ns("cancel_switch"), "Stay"),
            shiny::actionButton(ns("confirm_switch"), "Discard and switch", class = "btn-danger")
          )
        ))
      } else {
        selected(name)
        load(name)
      }
    }, ignoreInit = TRUE)
    shiny::observeEvent(input$confirm_switch, {
      selected(pending())
      load(pending())
      shiny::removeModal()
    })
    shiny::observeEvent(input$cancel_switch, {
      shiny::updateSelectInput(session, "scenario", selected = selected())
      shiny::removeModal()
    })

    output$list <- shiny::renderUI({
      all <- scenarios()
      shiny::tagList(lapply(names(all), function(nm) {
        shiny::div(
          class = paste("wb-scenario", if (identical(nm, selected())) "wb-scenario-selected"),
          shiny::strong(nm), if (identical(nm, selected())) shiny::span(class = "badge text-bg-primary ms-2", "selected"),
          shiny::tags$pre(paste(format(all[[nm]]), collapse = "\n"))
        )
      }))
    })

    shiny::observeEvent(input$compare, {
      compared(lapply(scenarios(), run_check))
    })
    output$compare_status <- shiny::renderUI({
      res <- compared()
      if (is.null(res)) return(NULL)
      errors <- Filter(function(r) !is.null(r$error), res)
      if (!length(errors)) return(NULL)
      shiny::div(class = "alert alert-danger mt-2", lapply(names(errors), function(nm) {
        shiny::div(shiny::strong(nm), ": ", errors[[nm]]$error)
      }))
    })
    output$compare_plot <- shiny::renderPlot({
      res <- compared()
      shiny::req(res)
      ok <- Filter(function(r) !is.null(r$result), res)
      shiny::req(length(ok))
      .wb_compare_plot(ok, input$metric %||% "pct_of_contribution",
                       if (isTRUE(learn())) truth() else NULL)
    }, res = 96)

    list(draft = draft, scenarios = scenarios, selected = selected, dirty = dirty,
         save = function() save())
  })
}

.wb_compare_plot <- function(results, metric, truth = NULL) {
  d <- do.call(rbind, lapply(names(results), function(nm) {
    m <- results[[nm]]$result$metrics
    rows <- lapply(split(m, m$channel), function(x) {
      v <- stats::setNames(x[[metric]], x$metric)
      data.frame(scenario = nm, channel = x$channel[[1]], median = v[["median"]],
                 lo = v[["ci_lo"]], hi = v[["ci_hi"]], stringsAsFactors = FALSE)
    })
    do.call(rbind, rows)
  }))
  d$scenario <- factor(d$scenario, levels = rev(names(results)))
  channels <- unique(unlist(lapply(results, function(r) r$result$metrics$channel)))
  d$channel <- factor(d$channel, levels = channels)
  p <- ggplot(d, aes(y = .data$scenario, x = .data$median)) +
    geom_pointrange(aes(xmin = .data$lo, xmax = .data$hi), colour = meridian_colors[1]) +
    facet_wrap(~channel, scales = "free_x")
  if (!is.null(truth) && identical(metric, "pct_of_contribution")) {
    tr <- rbind(
      data.frame(channel = truth$channel, value = truth$pct_of_contribution),
      data.frame(channel = "All Channels", value = sum(truth$pct_of_contribution))
    )
    tr$channel <- factor(tr$channel, levels = channels)
    p <- p + geom_vline(data = tr, aes(xintercept = .data$value), linetype = "dashed", colour = "grey20")
  }
  p +
    labs(
      x = if (identical(metric, "roi")) "Prior ROI" else "Prior share of KPI (%)",
      y = NULL,
      subtitle = paste0("Median and ", round(100 * results[[1]]$result$check$confidence_level), "% prior interval",
                        if (!is.null(truth) && identical(metric, "pct_of_contribution")) "; dashed = simulation" else "")
    ) +
    theme_meridian()
}
