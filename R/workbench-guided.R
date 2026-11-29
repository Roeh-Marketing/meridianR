# The guided Priors tab: five steps that set the shape of the media response
# first (carryover, then saturation), then its size, then the baseline, and
# finally save the scenario. Each step composes UI fragments from the model,
# priors, curves and scenarios modules, so their servers are unchanged.

.wb_steps <- c(
  carryover = "1 Carryover",
  saturation = "2 Saturation",
  effect = "3 Effect size",
  baseline = "4 Baseline & noise",
  save = "5 Review & save"
)

.wb_step_footer <- function(key) {
  keys <- names(.wb_steps)
  i <- match(key, keys)
  shiny::div(
    class = "wb-step-nav",
    if (i > 1L) {
      shiny::actionButton(paste0("step_back_", key), paste("\u2190", .wb_steps[[i - 1L]]),
                          class = "btn-outline-secondary")
    },
    shiny::span(class = "flex-grow-1"),
    if (i < length(keys)) {
      shiny::actionButton(paste0("step_next_", key), paste(.wb_steps[[i + 1L]], "\u2192"),
                          class = "btn-accent")
    }
  )
}

.wb_guided_ui <- function(initial) {
  scenario <- initial$scenarios[[initial$selected]]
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

# Back / Next buttons move between the steps.
.wb_guided_server <- function(input, session) {
  keys <- names(.wb_steps)
  for (i in seq_along(keys)) {
    local({
      k <- keys[[i]]
      j <- i
      if (j > 1L) {
        shiny::observeEvent(input[[paste0("step_back_", k)]], {
          bslib::nav_select("priors_step", keys[[j - 1L]], session = session)
        })
      }
      if (j < length(keys)) {
        shiny::observeEvent(input[[paste0("step_next_", k)]], {
          bslib::nav_select("priors_step", keys[[j + 1L]], session = session)
        })
      }
    })
  }
}
