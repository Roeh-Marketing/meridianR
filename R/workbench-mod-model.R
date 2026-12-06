# Workbench model module: model_spec() options. The module returns only the
# options that differ from Meridian's defaults, so a scenario reads as "what
# this scenario changes".

.wb_spec_defaults <- list(
  max_lag = 8L, adstock_decay_spec = "geometric", hill_before_adstock = FALSE,
  media_prior_type = "roi", knots = NULL, media_effects_dist = "log_normal",
  unique_sigma_for_each_geo = FALSE, enable_aks = FALSE, organic_media_prior_type = "contribution"
)

.wb_prior_type_choices <- c(
  "ROI: return per unit of spend (Meridian's default)" = "roi",
  "Marginal ROI: return on the next unit of spend" = "mroi",
  "Contribution: share of the KPI driven by each channel" = "contribution",
  "Coefficient: the raw media coefficient" = "coefficient"
)

# UI fragments, one per guided step. All use the "model" namespace, so the
# server sees the same inputs wherever they are placed.
.wb_hint <- function(...) shiny::p(class = "wb-hint", ...)

.wb_model_carryover_ui <- function(id, spec) {
  ns <- shiny::NS(id)
  decay <- spec$adstock_decay_spec %||% "geometric"
  decay_mode <- if (is.list(decay) || length(decay) > 1L) "per_channel" else decay
  bslib::card(
    bslib::card_header("Carryover settings"),
    shiny::numericInput(ns("max_lag"), "Maximum lag (periods)", value = spec$max_lag %||% 8L,
                        min = 0, max = 52, step = 1),
    shiny::radioButtons(
      ns("decay"), "Decay",
      choices = c(Geometric = "geometric", Binomial = "binomial", "Per channel" = "per_channel"),
      selected = decay_mode, inline = TRUE
    ),
    shiny::conditionalPanel("input.decay == 'per_channel'", ns = ns, shiny::uiOutput(ns("decay_channels")))
  )
}

.wb_model_saturation_ui <- function(id, spec) {
  ns <- shiny::NS(id)
  bslib::card(
    bslib::card_header("Saturation settings"),
    shiny::checkboxInput(ns("hill_before_adstock"), "Apply saturation before adstock",
                         value = isTRUE(spec$hill_before_adstock)),
    .wb_hint("Meridian applies adstock first by default: carryover builds up, then saturates.")
  )
}

.wb_model_effect_ui <- function(id, spec) {
  ns <- shiny::NS(id)
  bslib::card(
    bslib::card_header("Media effect prior type"),
    shiny::radioButtons(ns("media_prior_type"), NULL, choices = .wb_prior_type_choices,
                        selected = spec$media_prior_type %||% "roi"),
    .wb_hint("Only one effect-size prior is active for paid media; its card is below.")
  )
}

.wb_model_mediator_ui <- function(id, spec) {
  ns <- shiny::NS(id)
  bslib::card(
    bslib::card_header("The mediator in the KPI model"),
    .wb_hint(
      "Stage 2 treats the mediator as organic media with a linear effect (no saturation), which",
      "Meridian's full-funnel analysis needs. Its carryover and effect size are set here; the indirect",
      "effect of a Stage 1 channel is its extra mediator volume carried through this effect."
    ),
    shiny::radioButtons(
      ns("organic_media_prior_type"), "Mediator effect prior",
      choices = c("Contribution: share of the KPI the mediator drives (default)" = "contribution",
                  "Coefficient: the raw organic-media coefficient" = "coefficient"),
      selected = spec$organic_media_prior_type %||% "contribution"
    )
  )
}

.wb_model_baseline_ui <- function(id, spec) {
  ns <- shiny::NS(id)
  bslib::card(
    bslib::card_header("Baseline and model structure"),
    shiny::textInput(ns("knots"), "Knots", value = paste(spec$knots, collapse = ", "),
                     placeholder = "Meridian default"),
    .wb_hint(
      "Blank uses Meridian's default: one knot per time period for geo models (very flexible",
      "and slower to fit) and one for national models. A single number such as 10 gives a smoother",
      "baseline; several comma-separated numbers set the knot locations."
    ),
    shiny::checkboxInput(ns("enable_aks"), "Automatic knot selection", value = isTRUE(spec$enable_aks)),
    shiny::selectInput(
      ns("media_effects_dist"), "Geo distribution of media effects",
      choices = c("Log-normal (default)" = "log_normal", Normal = "normal"),
      selected = spec$media_effects_dist %||% "log_normal"
    ),
    shiny::checkboxInput(ns("unique_sigma_for_each_geo"), "Separate residual noise for each geo",
                         value = isTRUE(spec$unique_sigma_for_each_geo))
  )
}

# "10" -> 10L; "5, 20, 40" -> c(5L, 20L, 40L); "" -> NULL.
.wb_parse_knots <- function(text) {
  text <- trimws(text %||% "")
  if (!nzchar(text)) return(NULL)
  values <- suppressWarnings(as.numeric(trimws(strsplit(text, ",", fixed = TRUE)[[1]])))
  if (!length(values) || anyNA(values) || !is_whole(values)) {
    cli::cli_abort("Knots must be blank, one whole number, or comma-separated whole numbers.")
  }
  as.integer(values)
}

.wb_model_server <- function(id, channels, initial = list()) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    init_decay <- initial$adstock_decay_spec
    decay_values <- shiny::reactiveVal(if (is.list(init_decay)) unlist(init_decay) else character())
    rendered <- character()
    load_version <- shiny::reactiveVal(0L)

    # Per-channel decay choices typed so far, named by channel.
    current_decay <- function(ch) {
      vals <- decay_values()
      typed <- vapply(seq_along(rendered), function(j) input[[paste0("decay_", j)]] %||% NA_character_, character(1))
      names(typed) <- rendered
      typed <- typed[!is.na(typed)]
      vals[names(typed)] <- typed
      out <- vals[ch]
      out[is.na(out)] <- "geometric"
      stats::setNames(out, ch)
    }

    output$decay_channels <- shiny::renderUI({
      load_version()
      ch <- channels()
      vals <- shiny::isolate(current_decay(ch))
      decay_values(vals)
      rendered <<- ch
      shiny::tagList(lapply(seq_along(ch), function(j) {
        shiny::selectInput(ns(paste0("decay_", j)), ch[[j]], choices = c("geometric", "binomial"),
                           selected = vals[[j]])
      }))
    })

    decay <- shiny::reactive({
      init <- loaded()$adstock_decay_spec %||% "geometric"
      mode <- input$decay %||% (if (is.list(init) || length(init) > 1L) "per_channel" else init)
      if (mode == "per_channel") current_decay(channels()) else mode
    })

    # Inputs fall back to the scenario last loaded until the browser has
    # sent them (and in testServer()).
    loaded <- shiny::reactiveVal(initial)
    value <- function(name, default = .wb_spec_defaults[[name]]) {
      input[[name]] %||% loaded()[[name]] %||% default
    }

    spec <- shiny::reactive({
      out <- list()
      max_lag <- value("max_lag")
      shiny::validate(shiny::need(
        is.numeric(max_lag) && length(max_lag) == 1L && !is.na(max_lag) && max_lag >= 0 && max_lag == round(max_lag),
        "Maximum lag must be a whole number of periods."
      ))
      if (max_lag != .wb_spec_defaults$max_lag) out$max_lag <- as.integer(max_lag)
      d <- decay()
      if (length(d) > 1L || (length(d) == 1L && !is.null(names(d)))) {
        if (any(d != "geometric")) out$adstock_decay_spec <- as.list(d)
      } else if (identical(d, "binomial")) {
        out$adstock_decay_spec <- "binomial"
      }
      if (isTRUE(value("hill_before_adstock"))) out$hill_before_adstock <- TRUE
      type <- value("media_prior_type")
      if (type != "roi") out$media_prior_type <- type
      knots_text <- input$knots %||% paste(loaded()$knots, collapse = ", ")
      knots <- tryCatch(.wb_parse_knots(knots_text), error = function(e) e)
      shiny::validate(shiny::need(!inherits(knots, "error"), "Knots must be blank, one whole number, or comma-separated whole numbers."))
      if (!is.null(knots)) out$knots <- knots
      if (isTRUE(value("enable_aks"))) out$enable_aks <- TRUE
      dist <- value("media_effects_dist")
      if (dist != "log_normal") out$media_effects_dist <- dist
      if (isTRUE(value("unique_sigma_for_each_geo"))) out$unique_sigma_for_each_geo <- TRUE
      organic <- value("organic_media_prior_type")
      if (organic != "contribution") out$organic_media_prior_type <- organic
      normalize_spec(out)
    })

    load <- function(spec) {
      loaded(spec)
      d <- spec$adstock_decay_spec %||% "geometric"
      per_channel <- is.list(d) || length(d) > 1L
      shiny::updateNumericInput(session, "max_lag", value = spec$max_lag %||% .wb_spec_defaults$max_lag)
      shiny::updateRadioButtons(session, "decay", selected = if (per_channel) "per_channel" else d)
      decay_values(if (per_channel) unlist(d) else character())
      rendered <<- character()
      load_version(load_version() + 1L)
      shiny::updateCheckboxInput(session, "hill_before_adstock", value = isTRUE(spec$hill_before_adstock))
      shiny::updateRadioButtons(session, "media_prior_type", selected = spec$media_prior_type %||% "roi")
      shiny::updateTextInput(session, "knots", value = paste(spec$knots, collapse = ", "))
      shiny::updateCheckboxInput(session, "enable_aks", value = isTRUE(spec$enable_aks))
      shiny::updateSelectInput(session, "media_effects_dist", selected = spec$media_effects_dist %||% "log_normal")
      shiny::updateCheckboxInput(session, "unique_sigma_for_each_geo", value = isTRUE(spec$unique_sigma_for_each_geo))
      shiny::updateRadioButtons(session, "organic_media_prior_type",
                                selected = spec$organic_media_prior_type %||% "contribution")
    }

    list(
      spec = spec,
      max_lag = shiny::reactive(value("max_lag")),
      decay = decay,
      load = load
    )
  })
}
