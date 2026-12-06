# Workbench code module: the generated script, the configuration, downloads,
# and the MCMC settings used in the script's fitting section.

.wb_code_ui <- function(id, fit) {
  ns <- shiny::NS(id)
  shiny::tagList(
    .wb_learn_panel("code"),
    bslib::layout_columns(
      col_widths = c(8, 4),
      bslib::card(
        full_screen = TRUE,
        bslib::card_header(
          class = "d-flex justify-content-between align-items-center",
          "Reproducible script",
          shiny::div(
            shiny::tags$button(type = "button", class = "btn btn-sm btn-outline-primary",
                               onclick = sprintf("wbCopy('%s', this)", ns("code")), "Copy"),
            shiny::downloadButton(ns("download_r"), ".R", class = "btn-sm btn-outline-primary")
          )
        ),
        shiny::checkboxGroupInput(
          ns("sections"), NULL, inline = TRUE,
          choices = c("Data and input" = "data", "Prior checks" = "prior_check", "Fit and compare" = "fit_compare"),
          selected = c("data", "prior_check", "fit_compare")
        ),
        shiny::uiOutput(ns("dirty_note")),
        shiny::verbatimTextOutput(ns("code"))
      ),
      shiny::div(
        bslib::card(
          bslib::card_header("Fitting settings"),
          shiny::p(class = "wb-hint", "Used in the script's fitting section. The app itself never fits."),
          bslib::layout_columns(
            col_widths = c(6, 6),
            shiny::numericInput(ns("n_chains"), "Chains", value = fit$n_chains, min = 1, step = 1),
            shiny::numericInput(ns("n_adapt"), "Adaptation draws", value = fit$n_adapt, min = 1, step = 100),
            shiny::numericInput(ns("n_burnin"), "Burn-in draws", value = fit$n_burnin, min = 1, step = 100),
            shiny::numericInput(ns("n_keep"), "Kept draws", value = fit$n_keep, min = 1, step = 100)
          ),
          shiny::numericInput(ns("fit_seed"), "Seed (blank uses the prior-check seed)", value = fit$seed %||% NA, step = 1)
        ),
        bslib::card(
          bslib::card_header(
            class = "d-flex justify-content-between align-items-center",
            "Configuration",
            shiny::div(
              shiny::downloadButton(ns("download_yml"), ".yml", class = "btn-sm btn-outline-primary"),
              shiny::downloadButton(ns("download_json"), ".json", class = "btn-sm btn-outline-primary")
            )
          ),
          shiny::p(class = "wb-hint",
            "Done returns this configuration to R. Read a saved file with read_config() or reopen it with",
            "run_prior_workbench(config = )."),
          shiny::verbatimTextOutput(ns("config"))
        )
      )
    )
  )
}

.wb_code_server <- function(id, config_args, dirty, initial = list(n_chains = 4L, n_adapt = 1000L, n_burnin = 500L, n_keep = 1000L)) {
  shiny::moduleServer(id, function(input, output, session) {
    whole <- function(x, min = 1) is.numeric(x) && length(x) == 1L && !is.na(x) && x >= min
    fit <- shiny::reactive({
      # Inputs fall back to the starting settings until the browser has sent
      # them (and in testServer()).
      vals <- list(n_chains = input$n_chains %||% initial$n_chains, n_adapt = input$n_adapt %||% initial$n_adapt,
                   n_burnin = input$n_burnin %||% initial$n_burnin, n_keep = input$n_keep %||% initial$n_keep)
      shiny::validate(shiny::need(all(vapply(vals, whole, logical(1))), "Fitting settings must be positive whole numbers."))
      seed <- if (is.null(input$fit_seed)) initial$seed else input$fit_seed
      c(lapply(vals, as.integer), list(seed = if (is.numeric(seed) && !is.na(seed)) as.integer(seed) else NULL))
    })

    config <- shiny::reactive({
      args <- config_args()
      args$fit <- fit()
      do.call(.wb_build_config, args)
    })
    checked <- shiny::reactive({
      cfg <- tryCatch(config(), error = function(e) e)
      if (inherits(cfg, "error")) shiny::validate(cli::ansi_strip(conditionMessage(cfg)))
      cfg
    })
    code <- shiny::reactive({
      sections <- input$sections %||% c("data", "prior_check", "fit_compare")
      shiny::validate(shiny::need(length(sections), "Choose at least one section."))
      as.character(config_code(checked(), sections = sections))
    })

    output$code <- shiny::renderText(paste(code(), collapse = "\n"))
    output$config <- shiny::renderPrint(print(checked()))
    output$dirty_note <- shiny::renderUI({
      if (!isTRUE(dirty())) return(NULL)
      shiny::div(class = "alert alert-warning py-2",
                 "The script uses saved scenarios. Save the current scenario to include your latest changes.")
    })

    write_temp <- function(ext, writer) {
      function(file) {
        tmp <- tempfile(fileext = ext)
        on.exit(unlink(tmp))
        writer(tmp)
        file.copy(tmp, file, overwrite = TRUE)
      }
    }
    output$download_r <- shiny::downloadHandler(
      filename = "meridian-workbench.R",
      content = write_temp(".R", function(path) writeLines(code(), path))
    )
    output$download_yml <- shiny::downloadHandler(
      filename = "meridian-config.yml",
      content = write_temp(".yml", function(path) write_config(checked(), path))
    )
    output$download_json <- shiny::downloadHandler(
      filename = "meridian-config.json",
      content = write_temp(".json", function(path) write_config(checked(), path))
    )

    list(config = config)
  })
}
