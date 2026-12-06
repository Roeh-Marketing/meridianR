# The guided Priors tab: steps that set the shape of the media response
# first (carryover, then saturation), then its size, then the baseline, and
# finally save the scenario. Each step composes UI fragments from the model,
# priors, curves and scenarios modules, so their servers are unchanged. In
# full-funnel mode a stage switch above the steps chooses which stage they
# edit, and Stage 2 adds the Mediator step.

.wb_steps <- c(
  carryover = "1 Carryover",
  saturation = "2 Saturation",
  effect = "3 Effect size",
  mediator = "3b Mediator",
  baseline = "4 Baseline & noise",
  save = "5 Review & save"
)

# The steps in order, with the Mediator step only in Stage 2 of a full funnel.
.wb_visible_steps <- function(funnel_stage2 = FALSE) {
  keys <- names(.wb_steps)
  if (isTRUE(funnel_stage2)) keys else setdiff(keys, "mediator")
}

# Back / Next for a step. The buttons next to the optional Mediator step are
# rendered by the server, which knows whether the step is shown.
.wb_step_footer <- function(key) {
  keys <- .wb_visible_steps(FALSE)
  back <- if (key %in% c("baseline", "mediator")) {
    shiny::uiOutput(paste0("step_back_ui_", key), inline = TRUE)
  } else {
    i <- match(key, keys)
    if (i > 1L) {
      shiny::actionButton(paste0("step_back_", key), paste("\u2190", .wb_steps[[keys[[i - 1L]]]]),
                          class = "btn-outline-secondary")
    }
  }
  nxt <- if (key %in% c("effect", "mediator")) {
    shiny::uiOutput(paste0("step_next_ui_", key), inline = TRUE)
  } else {
    i <- match(key, keys)
    if (i < length(keys)) {
      shiny::actionButton(paste0("step_next_", key), paste(.wb_steps[[keys[[i + 1L]]]], "\u2192"),
                          class = "btn-accent")
    }
  }
  shiny::div(class = "wb-step-nav", back, shiny::span(class = "flex-grow-1"), nxt)
}

.wb_stage_switch_ui <- function(initial) {
  funnel <- isTRUE(initial$mapping$funnel)
  shiny::conditionalPanel(
    "output.funnel_mode",
    shiny::div(
      class = "wb-stage-switch",
      shiny::radioButtons(
        "stage", NULL, inline = TRUE,
        choiceNames = c("Stage 1 \u00b7 Mediator model", "Stage 2 \u00b7 KPI model"),
        choiceValues = c("mediator", "kpi"),
        selected = if (funnel) "mediator" else "kpi"
      ),
      shiny::uiOutput("stage_caption")
    )
  )
}

.wb_guided_ui <- function(initial) {
  scenario <- initial$scenarios[[initial$selected]]
  if (inherits(scenario, "meridian_funnel_scenario")) {
    kpi_stage <- scenario$kpi
    scenario <- scenario$mediator
  } else {
    kpi_stage <- scenario
  }
  spec <- scenario$spec
  step <- function(key, left, right) {
    bslib::nav_panel(
      title = .wb_steps[[key]], value = key,
      .wb_learn_panel(key),
      bslib::layout_columns(
        col_widths = c(5, 7),
        shiny::div(left),
        shiny::div(class = "wb-sticky", right)
      ),
      .wb_step_footer(key)
    )
  }
  bslib::navset_pill(
    id = "priors_step",
    step(
      "carryover",
      shiny::tagList(.wb_model_carryover_ui("model", spec),
                     .wb_priors_editors_ui("priors", scenario, "alpha_m")),
      shiny::tagList(.wb_curves_adstock_ui("curves"), .wb_priors_density_ui("priors", "carryover", 240))
    ),
    step(
      "saturation",
      shiny::tagList(.wb_model_saturation_ui("model", spec),
                     .wb_priors_editors_ui("priors", scenario, c("ec_m", "slope_m"))),
      shiny::tagList(.wb_curves_hill_ui("curves"), .wb_priors_density_ui("priors", "saturation", 260))
    ),
    step(
      "effect",
      shiny::tagList(.wb_model_effect_ui("model", spec), .wb_priors_effect_editors_ui("priors", scenario)),
      shiny::tagList(.wb_priors_notes_ui("priors"), .wb_priors_density_ui("priors", "effect", 320))
    ),
    step(
      "mediator",
      shiny::tagList(.wb_model_mediator_ui("model", kpi_stage$spec),
                     .wb_priors_mediator_editors_ui("priors", kpi_stage)),
      shiny::tagList(
        bslib::card(
          full_screen = TRUE,
          bslib::card_header("Compounded carryover of the indirect path"),
          shiny::p(class = "wb-hint",
            "A Stage 1 channel's effect reaches the KPI through two carryovers: its own on the mediator",
            "(Stage 1 alpha_m) and the mediator's on the KPI (alpha_om here). Weights sum to 1, so the",
            "curves show when the indirect effect arrives."),
          shiny::plotOutput("funnel_adstock", height = 320)
        ),
        .wb_priors_density_ui("priors", "mediator", 260)
      )
    ),
    step(
      "baseline",
      shiny::tagList(.wb_model_baseline_ui("model", spec),
                     .wb_priors_editors_ui("priors", scenario, .wb_advanced_fields)),
      .wb_priors_density_ui("priors", "baseline", 300)
    ),
    step(
      "save",
      .wb_scenarios_save_ui("scenarios", initial),
      .wb_scenarios_review_ui("scenarios")
    )
  )
}

# Back / Next move between the visible steps; the Mediator step is shown only
# in Stage 2 of a full-funnel model.
.wb_guided_server <- function(input, session, funnel_stage2 = shiny::reactive(FALSE)) {
  output <- session$output
  keys <- names(.wb_steps)
  neighbour <- function(key, by) {
    vis <- .wb_visible_steps(funnel_stage2())
    i <- match(key, vis)
    if (is.na(i)) return(NULL)
    j <- i + by
    if (j < 1L || j > length(vis)) NULL else vis[[j]]
  }
  for (k in keys) {
    local({
      key <- k
      shiny::observeEvent(input[[paste0("step_back_", key)]], {
        to <- neighbour(key, -1L)
        if (!is.null(to)) bslib::nav_select("priors_step", to, session = session)
      })
      shiny::observeEvent(input[[paste0("step_next_", key)]], {
        to <- neighbour(key, 1L)
        if (!is.null(to)) bslib::nav_select("priors_step", to, session = session)
      })
    })
  }
  dynamic_button <- function(key, by) {
    shiny::renderUI({
      to <- neighbour(key, by)
      if (is.null(to)) return(NULL)
      if (by < 0) {
        shiny::actionButton(paste0("step_back_", key), paste("\u2190", .wb_steps[[to]]), class = "btn-outline-secondary")
      } else {
        shiny::actionButton(paste0("step_next_", key), paste(.wb_steps[[to]], "\u2192"), class = "btn-accent")
      }
    })
  }
  output$step_back_ui_baseline <- dynamic_button("baseline", -1L)
  output$step_back_ui_mediator <- dynamic_button("mediator", -1L)
  output$step_next_ui_effect <- dynamic_button("effect", 1L)
  output$step_next_ui_mediator <- dynamic_button("mediator", 1L)

  # Show the Mediator step only where it applies; leave it if it disappears.
  shiny::observe({
    if (isTRUE(funnel_stage2())) {
      bslib::nav_show("priors_step", "mediator", session = session)
    } else {
      if (identical(shiny::isolate(input$priors_step), "mediator")) {
        bslib::nav_select("priors_step", "effect", session = session)
      }
      bslib::nav_hide("priors_step", "mediator", session = session)
    }
  })
}
