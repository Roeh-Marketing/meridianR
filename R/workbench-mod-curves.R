# Workbench curves module: the adstock and Hill curves the current priors
# allow, drawn in R from prior draws (Meridian's own curve functions need a
# posterior).

.wb_curves_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    .wb_learn_panel("curves"),
    bslib::layout_columns(
      col_widths = c(6, 6),
      bslib::card(
        full_screen = TRUE,
        bslib::card_header("Adstock: carryover after one period of media"),
        shiny::checkboxInput(ns("normalize"), "Show weights as used in the model (summing to 1)", value = FALSE),
        shiny::plotOutput(ns("adstock"), height = 420)
      ),
      bslib::card(
        full_screen = TRUE,
        bslib::card_header("Hill: saturation as media grows"),
        shiny::p(class = "wb-hint",
          "Media units: 1 is the channel's median population-scaled media level. The rug marks the",
          "observed levels (approximate: Meridian scales media the same way)."),
        shiny::plotOutput(ns("hill"), height = 420)
      )
    )
  )
}

# Observed media in channel-median units: per-capita media divided by the
# median of its positive values, as Meridian scales it.
.wb_media_units <- function(data, mapping) {
  ch <- mapping$channels
  if (is.null(ch) || !nrow(ch)) return(NULL)
  pop <- if (isTRUE(mapping$national) || is.null(mapping$population)) 1 else data[[mapping$population]]
  do.call(rbind, lapply(seq_len(nrow(ch)), function(i) {
    col <- if (is.na(ch$media[[i]])) ch$spend[[i]] else ch$media[[i]]
    x <- data[[col]] / pop
    med <- stats::median(x[x > 0])
    if (!is.finite(med) || med <= 0) return(NULL)
    data.frame(channel = ch$channel[[i]], media_units = x / med, stringsAsFactors = FALSE)
  }))
}

# Repeat a shared prior once per channel, named by channel.
.wb_expand_dist <- function(dist, channels) {
  if (dist_length(dist) != 1L || length(channels) < 2L) return(dist)
  dist$params <- lapply(dist$params, function(v) stats::setNames(rep(unname(v), length(channels)), channels))
  dist
}

.wb_curves_server <- function(id, channels, priors, model, data, mapping, learn, truth) {
  shiny::moduleServer(id, function(input, output, session) {
    # Curves are drawn per channel (when there are several) so the observed
    # media levels and learn-mode values sit with their channel.
    known <- shiny::reactive(if (isTRUE(learn())) truth() else NULL)

    output$adstock <- shiny::renderPlot({
      ch <- channels()
      max_lag <- model$max_lag()
      shiny::req(length(ch), is.numeric(max_lag), !is.na(max_lag), max_lag >= 0)
      alpha <- .wb_expand_dist(priors()$alpha_m %||% default_prior("alpha_m"), ch)
      labels <- if (dist_length(alpha) > 1L) ch else NULL
      decay <- model$decay()
      # The simulation's adstock rates are geometric; skip them otherwise.
      tr <- if (all(decay == "geometric")) known()
      plot_implied_adstock(
        alpha, max_lag = as.integer(max_lag), decay = unname(decay),
        normalize = isTRUE(input$normalize), channels = labels, seed = 1L,
        truth = if (!is.null(tr)) tr[c("channel", "alpha")]
      ) + labs(title = NULL)
    }, res = 96)

    output$hill <- shiny::renderPlot({
      ch <- channels()
      shiny::req(length(ch))
      p <- priors()
      ec <- .wb_expand_dist(p$ec_m %||% default_prior("ec_m"), ch)
      slope <- p$slope_m %||% default_prior("slope_m")
      labels <- if (max(dist_length(ec), dist_length(slope)) > 1L) ch else NULL
      obs <- .wb_media_units(data(), mapping())
      upper <- if (is.null(obs)) 4 else max(4, min(10, stats::quantile(obs$media_units, 0.99, names = FALSE)))
      tr <- known()
      plot_implied_hill(
        ec, slope = slope, media_units = seq(0, upper, length.out = 101), channels = labels,
        seed = 1L, truth = if (!is.null(tr)) tr[c("channel", "ec", "slope")], observed = obs
      ) + labs(title = NULL)
    }, res = 96)
  })
}
