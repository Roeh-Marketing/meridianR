# Workbench scenarios module: the scenario bar in the sidebar (select and
# delete), saving in the guided tab's last step, and the Compare tab. The
# guided Priors tab edits a draft of the selected scenario; saving writes the
# draft back under its name or a new one.

.wb_scenarios_sidebar_ui <- function(id, initial) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::selectInput(ns("scenario"), "Scenario", choices = names(initial$scenarios), selected = initial$selected),
    shiny::uiOutput(ns("dirty")),
    shiny::div(
      class = "wb-button-row",
      shiny::actionButton(ns("delete"), "Delete scenario", class = "btn-sm btn-outline-danger")
    ),
    shiny::p(class = "wb-hint", "Edit priors on the Priors tab; save them in its last step.")
  )
}

.wb_free_scenario_name <- function(taken) {
  i <- length(taken) + 1L
  while (paste0("scenario_", i) %in% taken) i <- i + 1L
  paste0("scenario_", i)
}

.wb_scenarios_save_ui <- function(id, initial) {
  ns <- shiny::NS(id)
  bslib::card(
    bslib::card_header("Save this scenario"),
    shiny::textInput(ns("save_name"), "Name", value = .wb_free_scenario_name(names(initial$scenarios))),
    shiny::textAreaInput(ns("notes"), "Notes", value = initial$scenarios[[initial$selected]]$notes %||% "",
                         rows = 3, placeholder = "Where the numbers came from"),
    shiny::div(
      class = "wb-button-row",
      shiny::actionButton(ns("save_new"), "Save as new scenario", class = "btn-accent"),
      shiny::uiOutput(ns("update_button"), inline = TRUE)
    ),
    shiny::p(class = "wb-hint",
      "Saved scenarios can be compared on the Compare tab and are returned by Done.")
  )
}

.wb_scenarios_review_ui <- function(id) {
  ns <- shiny::NS(id)
  bslib::card(
    bslib::card_header("This scenario"),
    shiny::p(class = "wb-hint", "What differs from Meridian's defaults, as it will appear in the configuration."),
    shiny::verbatimTextOutput(ns("draft_summary"))
  )
}

.wb_compare_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    .wb_learn_panel("compare"),
    bslib::layout_columns(
      col_widths = c(3, 9),
      shiny::div(
        bslib::card(
          bslib::card_header("Scenarios to compare"),
          shiny::selectizeInput(ns("compare_set"), NULL, choices = NULL, multiple = TRUE,
                                options = list(maxItems = 5, placeholder = "Pick up to five")),
          shiny::p(class = "wb-hint", "Up to five saved scenarios. Colours stay with each scenario.")
        ),
        bslib::card(bslib::card_header("Saved scenarios"), shiny::uiOutput(ns("list")))
      ),
      bslib::navset_card_underline(
        id = ns("compare_view"),
        full_screen = TRUE,
        bslib::nav_panel("Priors", shiny::plotOutput(ns("compare_density"), height = 520)),
        bslib::nav_panel("Carryover", shiny::plotOutput(ns("compare_adstock"), height = 460)),
        bslib::nav_panel("Saturation", shiny::plotOutput(ns("compare_hill"), height = 460)),
        bslib::nav_panel(
          "Prior check",
          shiny::p(class = "wb-hint",
            "Runs the prior check for the selected scenarios, reusing results when nothing changed.",
            "The app never fits; fit the scenarios with the script on the Code tab."),
          shiny::div(bslib::input_task_button(ns("compare"), "Check these scenarios",
                                              label_busy = "Sampling priors\u2026")),
          shiny::uiOutput(ns("compare_status")),
          shiny::radioButtons(ns("metric"), NULL, inline = TRUE,
                              choices = c("Share of KPI (%)" = "pct_of_contribution", "ROI" = "roi")),
          shiny::plotOutput(ns("compare_plot"), height = 420)
        ),
        bslib::nav_panel("Table", shiny::tableOutput(ns("compare_table")))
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
                                 run_check, learn, truth, data, mapping) {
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
    output$draft_summary <- shiny::renderText({
      d <- tryCatch(draft(), error = function(e) e)
      if (inherits(d, "error")) return(paste("Not valid yet:", cli::ansi_strip(conditionMessage(d))))
      paste(format(d), collapse = "\n")
    })
    output$update_button <- shiny::renderUI({
      shiny::actionButton(ns("save_update"), paste0("Update '", selected(), "'"),
                          class = "btn-outline-primary")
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
      shiny::updateTextInput(session, "save_name", value = .wb_free_scenario_name(names(scenarios())))
    }

    shiny::observeEvent(input$save_new, {
      name <- trimws(input$save_name %||% "")
      if (!nzchar(name)) {
        shiny::showNotification("Give the scenario a name.", type = "warning")
        return()
      }
      if (name %in% names(scenarios())) {
        shiny::showNotification(sprintf("'%s' already exists. Choose another name, or use Update.", name),
                                type = "warning")
        return()
      }
      if (save(name)) {
        selected(name)
        refresh_choices()
        shiny::showNotification(sprintf("Saved '%s'.", name), type = "message")
      }
    })
    shiny::observeEvent(input$save_update, {
      if (save()) shiny::showNotification(sprintf("Updated '%s'.", selected()), type = "message")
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
      cols <- .wb_scenario_colors(names(all))
      shiny::tagList(lapply(names(all), function(nm) {
        shiny::div(
          class = paste("wb-scenario", if (identical(nm, selected())) "wb-scenario-selected"),
          shiny::span(class = "wb-swatch", style = paste0("background:", cols[[nm]])),
          shiny::strong(nm),
          if (identical(nm, selected())) shiny::span(class = "badge wb-badge-accent ms-2", "editing"),
          shiny::tags$pre(paste(format(all[[nm]]), collapse = "\n"))
        )
      }))
    })

    # ---- Comparison -----------------------------------------------------------
    # Keep the selection valid as scenarios are saved and deleted: start with
    # the first five, and add newly saved scenarios while there is room.
    known_names <- names(initial$scenarios)
    shiny::observe({
      all <- names(scenarios())
      current <- shiny::isolate(input$compare_set) %||% utils::head(known_names, 5L)
      keep <- intersect(current, all)
      added <- setdiff(all, known_names)
      keep <- utils::head(unique(c(keep, added)), 5L)
      if (!length(keep)) keep <- utils::head(all, 5L)
      known_names <<- all
      shiny::updateSelectizeInput(session, "compare_set", choices = all, selected = keep)
    })
    compare_set <- shiny::reactive({
      all <- scenarios()
      chosen <- intersect(input$compare_set %||% utils::head(names(all), 5L), names(all))
      shiny::validate(shiny::need(length(chosen), "Pick at least one saved scenario to compare."))
      all[utils::head(chosen, 5L)]
    })
    colors <- shiny::reactive({
      .wb_selection_colors(names(scenarios()), names(compare_set()))
    })
    known <- shiny::reactive(if (isTRUE(learn())) truth() else NULL)

    output$compare_density <- shiny::renderPlot({
      d <- .wb_compare_density_data(compare_set(), mapping(), data())
      .wb_compare_plot_density(d, colors(), truth = known())
    }, res = 96)
    output$compare_adstock <- shiny::renderPlot({
      d <- .wb_compare_curves_data(compare_set(), mapping(), data(), "adstock")
      .wb_compare_plot_curves(d, colors(), "adstock", truth = known())
    }, res = 96)
    output$compare_hill <- shiny::renderPlot({
      d <- .wb_compare_curves_data(compare_set(), mapping(), data(), "hill")
      .wb_compare_plot_curves(d, colors(), "hill", truth = known(),
                              observed = .wb_media_units(data(), mapping()))
    }, res = 96)
    output$compare_table <- shiny::renderTable(
      .wb_compare_table(compare_set(), mapping(), data()),
      striped = TRUE, spacing = "s"
    )

    shiny::observeEvent(input$compare, {
      compared(lapply(compare_set(), run_check))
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
      .wb_compare_check_plot(ok, input$metric %||% "pct_of_contribution",
                             .wb_selection_colors(names(scenarios()), names(ok)),
                             truth = known())
    }, res = 96)

    list(draft = draft, scenarios = scenarios, selected = selected, dirty = dirty,
         save = function() save())
  })
}

.wb_compare_check_plot <- function(results, metric, colors, truth = NULL) {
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
  p <- ggplot(d, aes(y = .data$scenario, x = .data$median, colour = .data$scenario)) +
    geom_pointrange(aes(xmin = .data$lo, xmax = .data$hi), linewidth = 0.7) +
    scale_colour_manual(values = colors, breaks = names(results), name = NULL) +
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
      subtitle = paste0("Median, ", round(100 * results[[1]]$result$check$confidence_level), "% interval",
                        if (!is.null(truth) && identical(metric, "pct_of_contribution")) "; dashed: simulation" else "")
    ) +
    theme_meridian()
}
