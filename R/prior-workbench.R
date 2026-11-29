#' Launch the prior exploration workbench
#'
#' Opens a local Shiny app for mapping a panel data frame into a Meridian model,
#' setting a contribution prior, and checking prior-implied KPI outcomes before
#' fitting. The app does not run MCMC. It is an optional companion for exploring
#' model setup; all selected values are shown as reproducible R code.
#'
#' @param data A data frame in geo-time long form. Defaults to the package's
#'   simulated `sales` data, which can be replaced through the file picker.
#' @param launch.browser Whether to open the app in a browser. Defaults to
#'   `interactive()`.
#'
#' @return The Shiny app's return value, invisibly.
#' @export
run_prior_workbench <- function(data = NULL, launch.browser = interactive()) {
  if (!requireNamespace("shiny", quietly = TRUE)) {
    cli::cli_abort(
      "The prior workbench needs the {.pkg shiny} package. Install it with {.code install.packages('shiny')}."
    )
  }
  initial_data <- data
  if (is.null(initial_data)) {
    initial_data <- get("sales", envir = asNamespace("meridianR"))
  }
  if (!is.data.frame(initial_data)) {
    cli::cli_abort("{.arg data} must be a data frame.")
  }

  app_ui <- shiny::fluidPage(
    shiny::tags$head(shiny::tags$style(shiny::HTML(
      "body { background:#f4f6f7; color:#263039; } .container-fluid { max-width:1450px; }\n       .well { background:white; border:1px solid #dce2e5; border-radius:8px; box-shadow:none; }\n       .btn-primary { background:#28745f; border-color:#28745f; }\n       h1,h2,h3 { font-weight:500; letter-spacing:-.02em; }\n       .workbench-note { background:#e4f2ec; border-radius:6px; padding:10px 12px; margin:10px 0; }\n       pre { border:0; border-radius:6px; background:#f7f9f9; font-size:12px; }\n       .shiny-output-error { color:#9b3b35; }"
    ))),
    shiny::titlePanel("meridianR \u00b7 Prior workbench"),
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        width = 3,
        shiny::h4("Data and model"),
        shiny::fileInput("file", "Load panel data (CSV)", accept = ".csv"),
        shiny::selectInput("kpi", "KPI", choices = names(initial_data), selected = .guess_column(names(initial_data), "kpi")),
        shiny::selectInput("time", "Time", choices = names(initial_data), selected = .guess_column(names(initial_data), "time")),
        shiny::selectInput("geo", "Geo", choices = names(initial_data), selected = .guess_column(names(initial_data), "geo")),
        shiny::selectInput("population", "Population", choices = names(initial_data), selected = .guess_column(names(initial_data), "population")),
        shiny::selectizeInput("media", "Media execution columns", choices = names(initial_data), selected = .guess_columns(names(initial_data), c("impression", "click", "reach")), multiple = TRUE),
        shiny::selectizeInput("spend", "Matching spend columns", choices = names(initial_data), selected = .guess_columns(names(initial_data), "spend"), multiple = TRUE),
        shiny::selectizeInput("controls", "Controls (optional)", choices = names(initial_data), selected = .guess_columns(names(initial_data), c("control", "price")), multiple = TRUE),
        shiny::tags$hr(),
        shiny::h4("Contribution prior"),
        shiny::textInput("prior_alpha", "Beta alpha, one value per media channel", "3, 2"),
        shiny::textInput("prior_beta", "Beta beta, one value per media channel", "20, 30"),
        shiny::numericInput("max_lag", "Maximum lag", value = 8, min = 0, max = 52, step = 1),
        shiny::numericInput("draws", "Prior draws", value = 500, min = 50, max = 5000, step = 50),
        shiny::numericInput("seed", "Random seed", value = 2025, min = 1, max = 999999),
        shiny::actionButton("run", "Run prior check", class = "btn-primary"),
        shiny::div(class = "workbench-note",
          "Prior sampling only; this does not run MCMC. The outcome interval excludes observation-level likelihood noise."
        )
      ),
      shiny::mainPanel(
        width = 9,
        shiny::tabsetPanel(
          shiny::tabPanel("Prior workbench",
            shiny::uiOutput("status"),
            shiny::fluidRow(
              shiny::column(6, shiny::h4("Outcome-level prior check"), shiny::plotOutput("prior_plot", height = 330)),
              shiny::column(6, shiny::h4("Expanded priors"), shiny::tableOutput("prior_table"))
            ),
            shiny::h4("Reproducible R code"),
            shiny::verbatimTextOutput("code")
          ),
          shiny::tabPanel("Data preview", shiny::tableOutput("data_preview"))
        )
      )
    )
  )

  app_server <- function(input, output, session) {
    current_data <- shiny::reactiveVal(initial_data)
    result <- shiny::reactiveVal(NULL)
    error_message <- shiny::reactiveVal(NULL)

    shiny::observeEvent(input$media, {
      n <- length(input$media)
      alpha_n <- tryCatch(length(.parse_prior_values(input$prior_alpha)), error = function(e) 0L)
      beta_n <- tryCatch(length(.parse_prior_values(input$prior_beta)), error = function(e) 0L)
      if (n > 0L && alpha_n != n) {
        shiny::updateTextInput(session, "prior_alpha", value = paste(rep(3, n), collapse = ", "))
      }
      if (n > 0L && beta_n != n) {
        shiny::updateTextInput(session, "prior_beta", value = paste(rep(20, n), collapse = ", "))
      }
    }, ignoreInit = TRUE)

    shiny::observeEvent(input$file, {
      req <- input$file
      if (!is.null(req$datapath)) {
        loaded <- tryCatch(utils::read.csv(req$datapath, check.names = FALSE), error = identity)
        if (inherits(loaded, "error")) {
          error_message(conditionMessage(loaded))
          return()
        }
        current_data(loaded)
        cols <- names(loaded)
        shiny::updateSelectInput(session, "kpi", choices = cols, selected = .guess_column(cols, "kpi"))
        shiny::updateSelectInput(session, "time", choices = cols, selected = .guess_column(cols, "time"))
        shiny::updateSelectInput(session, "geo", choices = cols, selected = .guess_column(cols, "geo"))
        shiny::updateSelectInput(session, "population", choices = cols, selected = .guess_column(cols, "population"))
        shiny::updateSelectizeInput(session, "media", choices = cols, selected = .guess_columns(cols, c("impression", "click", "reach")))
        shiny::updateSelectizeInput(session, "spend", choices = cols, selected = .guess_columns(cols, "spend"))
        shiny::updateSelectizeInput(session, "controls", choices = cols, selected = .guess_columns(cols, c("control", "price")))
        result(NULL)
      }
    })

    output$data_preview <- shiny::renderTable(utils::head(current_data(), 12))
    output$status <- shiny::renderUI({
      if (!is.null(error_message())) shiny::tags$div(class = "alert alert-danger", error_message())
      else if (!is.null(result())) shiny::tags$div(class = "workbench-note", "Prior check complete \u00b7 ", input$draws, " draws \u00b7 no posterior fit")
      else shiny::tags$div(class = "workbench-note", "Map your columns, set prior parameters, then run the prior check.")
    })

    shiny::observeEvent(input$run, {
      error_message(NULL)
      model_result <- tryCatch({
        dat <- current_data()
        validate <- function(ok, msg) if (!ok) stop(msg, call. = FALSE)
        validate(length(input$media) > 0, "Select at least one media execution column.")
        validate(length(input$media) == length(input$spend), "Select the same number of media and spend columns, in matching order.")
        alpha <- .parse_prior_values(input$prior_alpha)
        beta <- .parse_prior_values(input$prior_beta)
        validate(length(alpha) == length(input$media) && length(beta) == length(input$media),
          "Enter one alpha and beta value for each media channel.")
        validate(all(alpha > 0) && all(beta > 0), "Beta prior parameters must be greater than zero.")
        input_data <- as_meridian_input(
          dat, kpi = input$kpi, time = input$time, geo = input$geo,
          population = input$population, media = input$media,
          media_spend = input$spend,
        media_channels = .channel_labels(input$media),
          controls = if (length(input$controls)) input$controls else NULL
        )
        prior <- prior_distribution(contribution_m = prior_beta(alpha, beta))
        spec <- model_spec(media_prior_type = "contribution", prior = prior, max_lag = as.integer(input$max_lag))
        model <- meridian_model(input_data, spec)
        sample_prior(model, n_draws = as.integer(input$draws), seed = as.integer(input$seed))
        code <- .workbench_code(input$kpi, input$time, input$geo, input$population,
          input$media, input$spend, input$controls, alpha, beta, input$max_lag,
          input$draws, input$seed)
        list(model = model, code = code)
      }, error = identity)
      if (inherits(model_result, "error")) {
        error_message(conditionMessage(model_result))
        result(NULL)
      } else {
        result(model_result)
      }
    })

    output$prior_plot <- shiny::renderPlot({
      shiny::req(result())
      plot_prior_predictive(result()$model)
    })
    output$prior_table <- shiny::renderTable({
      shiny::req(result())
      tab <- prior_table(result()$model)
      tab$parameters <- vapply(tab$parameters, function(x) {
        paste(paste0(names(x), " = ", unlist(x, use.names = FALSE)), collapse = ", ")
      }, character(1))
      tab
    }, rownames = FALSE)
    output$code <- shiny::renderText({
      shiny::req(result())
      result()$code
    })
  }

  shiny::runApp(shiny::shinyApp(app_ui, app_server), launch.browser = launch.browser)
}

.guess_column <- function(columns, role) {
  patterns <- switch(role,
    kpi = c("kpi", "conversion", "sales", "revenue"),
    time = c("time", "week", "date"),
    geo = c("geo", "region", "market"),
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
  labels <- gsub("_(impressions?|clicks?|reach|views?|media)$", "", columns, ignore.case = TRUE)
  labels <- tools::toTitleCase(gsub("_", " ", labels))
  labels <- sub("^Tv\\b", "TV", labels)
  labels
}

.parse_prior_values <- function(x) {
  values <- suppressWarnings(as.numeric(trimws(strsplit(x, ",", fixed = TRUE)[[1]])))
  if (!length(values) || anyNA(values) || any(!is.finite(values))) stop("Prior values must be comma-separated numbers.", call. = FALSE)
  values
}

.r_vector <- function(x) paste0("c(", paste(format(x, trim = TRUE, scientific = FALSE), collapse = ", "), ")")

.workbench_code <- function(kpi, time, geo, population, media, spend, controls,
                            alpha, beta, max_lag, draws, seed) {
  quote_vec <- function(x) paste0("c(", paste(encodeString(x, quote = "\""), collapse = ", "), ")")
  quote_one <- function(x) encodeString(x, quote = "\"")
  paste0(
    "input <- as_meridian_input(data, kpi = ", quote_one(kpi), ", time = ", quote_one(time),
    ", geo = ", quote_one(geo), ", population = ", quote_one(population),
    ", media = ", quote_vec(media), ", media_spend = ", quote_vec(spend),
    ", media_channels = ", quote_vec(.channel_labels(media)),
    if (length(controls)) paste0(", controls = ", quote_vec(controls)) else "",
    ")\nprior <- prior_distribution(contribution_m = prior_beta(", .r_vector(alpha), ", ", .r_vector(beta), "))\n",
    "spec <- model_spec(media_prior_type = \"contribution\", prior = prior, max_lag = ", max_lag, ")\n",
    "mmm <- meridian_model(input, spec)\nsample_prior(mmm, n_draws = ", draws, ", seed = ", seed, ")\n",
    "plot_prior_predictive(mmm)"
  )
}
