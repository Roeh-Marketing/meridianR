# Workbench priors module: one editor per paid-media prior field, a live
# density plot against Meridian's defaults, and notes on what Meridian will do
# with the priors (the ROI replacement for non-revenue KPIs and known errors).

.wb_effect_fields <- c(roi = "roi_m", mroi = "mroi_m", contribution = "contribution_m", coefficient = "beta_m")
.wb_shape_fields <- c("alpha_m", "ec_m", "slope_m")
.wb_advanced_fields <- c("eta_m", "sigma")
# The mediator in Stage 2 of a full-funnel model is organic media: its
# carryover, and its effect as a contribution or a coefficient.
.wb_organic_fields <- c("alpha_om", "contribution_om", "beta_om")
.wb_mediator_fields <- function(organic_type = NULL) {
  c("alpha_om", if (identical(organic_type, "coefficient")) "beta_om" else "contribution_om")
}
.wb_prior_fields <- c(unname(.wb_effect_fields), .wb_shape_fields, .wb_advanced_fields, .wb_organic_fields)

.wb_families <- list(
  positive = c("LogNormal", "HalfNormal", "TruncatedNormal", "Uniform", "Deterministic"),
  unit = c("Beta", "Uniform", "TruncatedNormal", "Deterministic"),
  signed_unit = c("TruncatedNormal", "Uniform", "Deterministic"),
  real = c("Normal", "TruncatedNormal", "Uniform", "Deterministic")
)

.wb_param_label <- function(family, param) {
  labels <- switch(family,
    LogNormal = c(loc = "mu (log scale)", scale = "sigma (log scale)"),
    Normal = ,
    TruncatedNormal = c(loc = "mean", scale = "sd", low = "low", high = "high"),
    HalfNormal = c(scale = "scale"),
    Uniform = c(low = "low", high = "high"),
    Beta = c(concentration1 = "a", concentration0 = "b"),
    Deterministic = c(loc = "value"),
    stats::setNames(param, param)
  )
  labels[[param]] %||% param
}

# Starting values when a family is picked: Meridian's default when it uses
# that family, otherwise a neutral template for the field's support.
.wb_family_template <- function(family, field) {
  default <- default_prior(field)
  if (!is.null(default) && identical(default$family, family)) {
    return(lapply(default$params, function(v) unname(v[[1]])))
  }
  support <- prior_field_table()$support[match(field, prior_field_table()$field)]
  unit <- support %in% c("unit", "signed_unit")
  switch(family,
    LogNormal = list(loc = 0, scale = 0.5),
    HalfNormal = list(scale = 1),
    Normal = list(loc = 0, scale = 1),
    TruncatedNormal = if (unit) list(loc = 0.5, scale = 0.25, low = 0, high = 1) else list(loc = 1, scale = 1, low = 0, high = 10),
    Uniform = if (unit) list(low = 0, high = 1) else list(low = 0, high = 5),
    Beta = list(concentration1 = 2, concentration0 = 2),
    Deterministic = list(loc = if (unit) 0.5 else 1)
  )
}

# format() for display, with parameters rounded to 4 significant digits.
.wb_format_dist <- function(d) {
  d$params <- lapply(d$params, function(v) stats::setNames(signif(v, 4), names(v)))
  format(d)
}

.wb_fmt <- function(x, pct = FALSE) {
  if (pct) return(paste0(formatC(100 * x, digits = 3, format = "fg", flag = "#"), "%"))
  formatC(x, digits = 3, format = "fg", flag = "#", big.mark = ",")
}

# "median 0.80 (90%: 0.18 to 2.1)", one line per channel.
.wb_prior_summary_text <- function(dist, field) {
  if (is.null(dist)) return(character())
  if (identical(dist$family, "Deterministic")) {
    v <- unlist(dist$params$loc)
    labels <- dist_channels(dist)
    return(if (length(v) == 1L) paste("Fixed at", .wb_fmt(v)) else paste0(labels, ": fixed at ", .wb_fmt(v)))
  }
  s <- prior_summary(dist, level = 0.9)
  pct <- startsWith(field, "contribution")
  lead <- if (all(s$channel == "all")) "" else paste0(s$channel, ": ")
  paste0(lead, "median ", .wb_fmt(s$median, pct), " (90%: ", .wb_fmt(s$lower, pct), " to ", .wb_fmt(s$upper, pct), ")")
}

# ---- One prior editor -------------------------------------------------------------

.wb_prior_editor_ui <- function(id, field, initial = NULL) {
  ns <- shiny::NS(id)
  tab <- prior_field_table()
  i <- match(field, tab$field)
  default <- tab$default[[i]]
  families <- .wb_families[[tab$support[[i]]]]
  family <- initial$family %||% default$family
  if (!family %in% families) families <- c(families, family)
  per_channel_ok <- identical(tab$channel_type[[i]], "paid_media")
  bslib::card(
    class = "wb-prior",
    bslib::card_header(shiny::tags$code(field), shiny::span(class = "wb-hint ms-2", tab$description[[i]])),
    bslib::card_body(
      bslib::input_switch(ns("custom"), "Set my own prior", value = !is.null(initial)),
      shiny::conditionalPanel(
        "input.custom", ns = ns,
        bslib::layout_columns(
          col_widths = c(6, 6),
          shiny::selectInput(ns("family"), "Distribution", choices = families, selected = family),
          if (per_channel_ok) {
            shiny::checkboxInput(ns("per_channel"), "Different values per channel",
                                 value = !is.null(initial) && dist_length(initial) > 1L)
          }
        ),
        shiny::uiOutput(ns("params"))
      ),
      shiny::uiOutput(ns("summary"))
    )
  )
}

.wb_prior_editor_server <- function(id, field, channels, initial = NULL,
                                    effective_default = NULL) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    tab <- prior_field_table()
    i <- match(field, tab$field)
    default <- tab$default[[i]]
    per_channel_ok <- identical(tab$channel_type[[i]], "paid_media")
    memory <- new.env(parent = emptyenv())
    memory$values <- if (!is.null(initial)) initial$params else list()
    memory$rendered <- NULL
    memory$skip_snapshot <- FALSE
    version <- shiny::reactiveVal(0L)

    param_id <- function(p, j = NULL) if (is.null(j)) paste0("p_", p) else paste0("p_", p, "_", j)

    # Values typed into a rendered grid; NA where an input is missing.
    read_inputs <- function(family, per_channel, ch) {
      params <- dist_families[[family]]$params
      stats::setNames(lapply(params, function(p) {
        if (per_channel) {
          v <- vapply(seq_along(ch), function(j) as.numeric(input[[param_id(p, j)]] %||% NA_real_), numeric(1))
          stats::setNames(v, ch)
        } else {
          as.numeric(input[[param_id(p)]] %||% NA_real_)
        }
      }), params)
    }

    # Remembered values for a family, shaped for shared or per-channel input.
    values_for <- function(family, per_channel, ch) {
      params <- dist_families[[family]]$params
      template <- .wb_family_template(family, field)
      stats::setNames(lapply(params, function(p) {
        v <- memory$values[[p]]
        if (is.null(v) || !length(v) || all(is.na(v))) v <- template[[p]]
        if (!per_channel) return(unname(v[[1]]))
        out <- if (length(v) == 1L) {
          rep(unname(v), length(ch))
        } else if (!is.null(names(v)) && any(ch %in% names(v))) {
          o <- unname(v[ch])
          o[is.na(o)] <- unname(v[[1]])
          o
        } else {
          rep_len(unname(v), length(ch))
        }
        stats::setNames(as.numeric(out), ch)
      }), params)
    }

    # Inputs fall back to the prior last loaded until the browser has sent
    # them (and in testServer()).
    loaded <- shiny::reactiveVal(initial)
    custom <- shiny::reactive(isTRUE(input$custom %||% !is.null(loaded())))
    family <- shiny::reactive(input$family %||% loaded()$family %||% default$family)
    per_channel <- shiny::reactive({
      per_channel_ok && isTRUE(input$per_channel %||% (!is.null(loaded()) && dist_length(loaded()) > 1L))
    })

    output$params <- shiny::renderUI({
      version()
      fam <- family()
      pc <- per_channel()
      ch <- channels()
      shiny::isolate({
        r <- memory$rendered
        if (!memory$skip_snapshot && !is.null(r)) {
          snap <- read_inputs(r$family, r$per_channel, r$channels)
          for (p in names(snap)) if (!anyNA(snap[[p]])) memory$values[[p]] <- snap[[p]]
        }
        memory$skip_snapshot <- FALSE
        vals <- values_for(fam, pc, ch)
        memory$rendered <- list(family = fam, per_channel = pc, channels = ch)
      })
      params <- names(vals)
      labels <- vapply(params, function(p) .wb_param_label(fam, p), character(1))
      if (!pc) {
        return(shiny::div(class = "wb-param-row", lapply(seq_along(params), function(k) {
          shiny::numericInput(ns(param_id(params[[k]])), labels[[k]], value = vals[[k]], step = 0.1)
        })))
      }
      cols <- sprintf("grid-template-columns: minmax(5rem, 1fr) repeat(%d, minmax(4.5rem, 1fr));", length(params))
      shiny::div(
        class = "wb-param-grid", style = cols,
        shiny::span(class = "wb-grid-head", "Channel"),
        lapply(labels, function(l) shiny::span(class = "wb-grid-head", l)),
        lapply(seq_along(ch), function(j) {
          shiny::tagList(
            shiny::span(class = "wb-grid-label", ch[[j]]),
            lapply(params, function(p) shiny::numericInput(ns(param_id(p, j)), NULL, value = vals[[p]][[j]], step = 0.1))
          )
        })
      )
    })

    # The prior as typed: NULL when Meridian's default is used, or a
    # condition object when the values are invalid.
    state <- shiny::reactive({
      version()
      if (!custom()) return(NULL)
      fam <- family()
      pc <- per_channel()
      ch <- channels()
      typed <- read_inputs(fam, pc, ch)
      remembered <- shiny::isolate(values_for(fam, pc, ch))
      params <- lapply(names(typed), function(p) {
        v <- typed[[p]]
        if (anyNA(v)) v <- remembered[[p]]
        v
      })
      names(params) <- names(typed)
      tryCatch(new_meridian_dist(fam, params), error = function(e) e)
    })

    dist <- shiny::reactive({
      s <- state()
      if (inherits(s, "condition")) NULL else s
    })
    error <- shiny::reactive({
      s <- state()
      if (inherits(s, "condition")) cli::ansi_strip(conditionMessage(s)) else NULL
    })
    effective <- shiny::reactive({
      if (custom()) return(dist())
      (if (is.null(effective_default)) NULL else effective_default()) %||% default
    })

    output$summary <- shiny::renderUI({
      err <- error()
      if (!is.null(err)) return(shiny::div(class = "text-danger small", err))
      eff <- effective()
      lines <- .wb_prior_summary_text(eff, field)
      lead <- if (custom()) {
        NULL
      } else if (!is.null(effective_default) && !is.null(effective_default())) {
        shiny::div(class = "small", "Meridian default ", shiny::tags$code(format(default)),
                   ", replaced for this data by ", shiny::tags$code(.wb_format_dist(eff)), ".")
      } else {
        shiny::div(class = "small", "Meridian default: ", shiny::tags$code(format(default)))
      }
      shiny::tagList(lead, shiny::div(class = "wb-summary", lapply(lines, shiny::div)))
    })

    load <- function(d) {
      loaded(d)
      memory$values <- if (is.null(d)) list() else d$params
      memory$skip_snapshot <- TRUE
      shiny::updateCheckboxInput(session, "custom", value = !is.null(d))
      if (!is.null(d)) {
        shiny::updateSelectInput(session, "family", selected = d$family)
        if (per_channel_ok) shiny::updateCheckboxInput(session, "per_channel", value = dist_length(d) > 1L)
      }
      version(version() + 1L)
    }

    list(dist = dist, error = error, effective = effective, load = load)
  })
}

# ---- The priors tab ---------------------------------------------------------------

# UI fragments for the guided steps, all in the "priors" namespace. The
# editors' inputs and the per-step density plots live in different steps but
# share one module server.
.wb_priors_editors_ui <- function(id, scenario, fields) {
  ns <- shiny::NS(id)
  lapply(fields, function(f) .wb_prior_editor_ui(ns(f), f, scenario$priors[[f]]))
}

.wb_priors_effect_editors_ui <- function(id, scenario) {
  ns <- shiny::NS(id)
  lapply(names(.wb_effect_fields), function(type) {
    f <- .wb_effect_fields[[type]]
    shiny::conditionalPanel(sprintf("output.effect_type == '%s'", type), ns = ns,
                            .wb_prior_editor_ui(ns(f), f, scenario$priors[[f]]))
  })
}

.wb_priors_density_ui <- function(id, step, height = 300) {
  ns <- shiny::NS(id)
  bslib::card(
    full_screen = TRUE,
    bslib::card_header("Prior densities"),
    shiny::p(class = "wb-hint", "Solid: the prior in use. Dashed: Meridian's default for the field."),
    shiny::plotOutput(ns(paste0("density_", step)), height = height)
  )
}

.wb_priors_notes_ui <- function(id) {
  shiny::uiOutput(shiny::NS(id)("notes"))
}

# The mediator's priors for the guided Mediator step (Stage 2 only).
.wb_priors_mediator_editors_ui <- function(id, scenario) {
  ns <- shiny::NS(id)
  shiny::tagList(
    .wb_prior_editor_ui(ns("alpha_om"), "alpha_om", scenario$priors$alpha_om),
    shiny::conditionalPanel("output.organic_type != 'coefficient'", ns = ns,
                            .wb_prior_editor_ui(ns("contribution_om"), "contribution_om", scenario$priors$contribution_om)),
    shiny::conditionalPanel("output.organic_type == 'coefficient'", ns = ns,
                            .wb_prior_editor_ui(ns("beta_om"), "beta_om", scenario$priors$beta_om))
  )
}

# Fields shown in each step's density plot.
.wb_step_fields <- list(
  carryover = "alpha_m",
  saturation = c("ec_m", "slope_m"),
  effect = unname(.wb_effect_fields),
  mediator = .wb_organic_fields,
  baseline = .wb_advanced_fields
)

.wb_priors_server <- function(id, channels, prior_type, data, mapping, learn, truth,
                              initial = list(), mediator = shiny::reactive(NULL),
                              organic_type = shiny::reactive("contribution")) {
  shiny::moduleServer(id, function(input, output, session) {
    output$effect_type <- shiny::renderText(prior_type())
    shiny::outputOptions(output, "effect_type", suspendWhenHidden = FALSE)
    output$organic_type <- shiny::renderText(organic_type())
    shiny::outputOptions(output, "organic_type", suspendWhenHidden = FALSE)
    # Mediator priors count only in a stage with the mediator as organic media.
    mediator_fields <- shiny::reactive(if (!is.null(mediator())) .wb_mediator_fields(organic_type()) else character())

    # Meridian's replacement for the default ROI prior (non-revenue KPI
    # without revenue per KPI).
    roi_rewrite <- shiny::reactive({
      m <- mapping()
      if (!identical(prior_type(), "roi") || !identical(m$kpi_type, "non_revenue") ||
          !is.null(m$revenue_per_kpi) || !nrow(m$channels)) {
        return(NULL)
      }
      df <- data()
      tryCatch(
        roi_prior_from_contribution(df[[m$kpi]], df[m$channels$spend]),
        error = function(e) NULL
      )
    })

    editors <- lapply(stats::setNames(.wb_prior_fields, .wb_prior_fields), function(f) {
      .wb_prior_editor_server(
        f, f, channels, initial = initial[[f]],
        effective_default = if (identical(f, "roi_m")) roi_rewrite else NULL
      )
    })

    active_fields <- shiny::reactive({
      custom_adv <- .wb_advanced_fields[vapply(.wb_advanced_fields, function(f) !is.null(editors[[f]]$dist()), logical(1))]
      c(.wb_effect_fields[[prior_type()]], .wb_shape_fields, custom_adv, mediator_fields())
    })

    # Priors that differ from Meridian's defaults, for the scenario. Custom
    # priors for inactive effect fields are kept in their editors but left out.
    priors <- shiny::reactive({
      fields <- c(.wb_effect_fields[[prior_type()]], .wb_shape_fields, .wb_advanced_fields, mediator_fields())
      errors <- unlist(lapply(fields, function(f) {
        e <- editors[[f]]$error()
        if (!is.null(e)) paste0(f, ": ", e)
      }))
      shiny::validate(shiny::need(!length(errors), paste(errors, collapse = "\n")))
      out <- lapply(stats::setNames(fields, fields), function(f) editors[[f]]$dist())
      compact(out)
    })

    # The prior each active field will use: custom, effective, or default.
    all <- shiny::reactive({
      fields <- active_fields()
      out <- lapply(stats::setNames(fields, fields), function(f) editors[[f]]$effective())
      compact(out)
    })

    output$notes <- shiny::renderUI({
      notes <- .wb_prior_notes(prior_type(), mapping(), priors_or_empty(), roi_rewrite())
      if (!length(notes)) return(NULL)
      bslib::card(
        bslib::card_header("What Meridian will do"),
        lapply(notes, function(n) shiny::div(class = paste0("alert alert-", n$type, " py-2 mb-2"), n$text))
      )
    })
    priors_or_empty <- shiny::reactive(tryCatch(priors(), error = function(e) list()))

    # One density plot per guided step. Effect fields show only the active
    # one; baseline fields show their prior in use, custom or default.
    density_for <- function(step) {
      fields <- .wb_step_fields[[step]]
      p <- if (identical(step, "baseline")) {
        lapply(stats::setNames(fields, fields), function(f) editors[[f]]$effective())
      } else {
        all()[intersect(fields, names(all()))]
      }
      p <- compact(p)
      shiny::req(length(p) > 0L)
      if (!is.null(roi_rewrite()) && is.null(editors$roi_m$dist()) && "roi_m" %in% names(p)) {
        names(p)[names(p) == "roi_m"] <- "roi_m (replaced)"
      }
      tr <- if (isTRUE(learn())) .wb_truth_density(truth(), p) else NULL
      plot_prior_density(p, truth = tr) + labs(title = NULL)
    }
    for (step in names(.wb_step_fields)) {
      local({
        st <- step
        output[[paste0("density_", st)]] <- shiny::renderPlot(density_for(st), res = 96)
      })
    }

    load <- function(priors) {
      for (f in .wb_prior_fields) editors[[f]]$load(priors[[f]])
    }

    list(priors = priors, all = all, load = load)
  })
}

# Notes on what Meridian will do with the priors for this data.
.wb_prior_notes <- function(type, mapping, priors, roi_rewrite) {
  notes <- list()
  add <- function(type, text) notes[[length(notes) + 1L]] <<- list(type = type, text = text)
  non_revenue <- identical(mapping$kpi_type, "non_revenue") && is.null(mapping$revenue_per_kpi)
  if (identical(type, "roi") && is.null(priors$roi_m) && !is.null(roi_rewrite)) {
    s <- prior_summary(roi_rewrite)
    add("info", paste0(
      "The KPI is not revenue, so Meridian replaces its default ROI prior (written for revenue) with ",
      .wb_format_dist(roi_rewrite), ", derived from a 40% \u00b1 20% share of the KPI for all paid media. ",
      "Median ROI: ", .wb_fmt(s$median), " ", mapping$kpi, " per unit of spend (90%: ",
      .wb_fmt(s$lower), " to ", .wb_fmt(s$upper), ")."
    ))
  }
  if (identical(type, "roi") && non_revenue && !is.null(priors$roi_m) && dist_length(priors$roi_m) > 1L) {
    d <- priors$roi_m
    is_default <- identical(d$family, "LogNormal") &
      abs(rep_len(d$params$loc, dist_length(d)) - 0.2) < 1e-8 &
      abs(rep_len(d$params$scale, dist_length(d)) - 0.9) < 1e-8
    if (any(is_default) && !all(is_default)) {
      add("danger", "Some channels use Meridian's default ROI prior and others don't. Meridian raises an error for this with a non-revenue KPI; change every channel or none.")
    }
  }
  if (identical(type, "mroi") && non_revenue && is.null(priors$mroi_m)) {
    add("danger", "Meridian raises an error for its default mROI prior with a non-revenue KPI. Set your own mroi_m prior, or add revenue per KPI on the Data tab.")
  }
  if (identical(type, "contribution")) {
    d <- priors$contribution_m %||% default_prior("contribution_m")
    if (identical(d$family, "Beta")) {
      k <- max(dist_length(d), nrow(mapping$channels))
      a <- rep_len(d$params$concentration1, k)
      b <- rep_len(d$params$concentration0, k)
      total <- sum(a / (a + b))
      add(if (total > 1) "warning" else "secondary", paste0(
        "Contribution priors are shares of the KPI; Beta(a, b) has mean a / (a + b). ",
        "Across the ", k, " channels the prior means add up to ", .wb_fmt(total, pct = TRUE), " of the KPI."
      ))
    }
  }
  if (isTRUE(mapping$national)) {
    add("secondary", "National model: Meridian fixes the geo-variation priors (eta_m) at 0.")
  }
  notes
}

# Learn-mode reference lines for plot_prior_density().
.wb_truth_density <- function(truth, priors) {
  if (is.null(truth)) return(NULL)
  cols <- c(alpha_m = "alpha", ec_m = "ec", slope_m = "slope", contribution_m = "pct_of_contribution")
  med <- attr(truth, "mediator")
  om <- list(alpha_om = med$alpha, contribution_om = med$share)
  om <- om[!vapply(om, is.null, logical(1))]
  om_rows <- lapply(intersect(names(priors), names(om)), function(f) {
    data.frame(parameter = f, channel = "all", value = om[[f]], stringsAsFactors = FALSE)
  })
  fields <- intersect(names(priors), names(cols))
  if (!length(fields) && !length(om_rows)) return(NULL)
  rows <- lapply(fields, function(f) {
    v <- truth[[cols[[f]]]]
    if (identical(f, "contribution_m")) v <- v / 100
    per_channel <- dist_length(priors[[f]]) > 1L
    out <- data.frame(parameter = f, channel = if (per_channel) truth$channel else "all", value = v,
                      stringsAsFactors = FALSE)
    out[!is.na(out$value), , drop = FALSE]
  })
  out <- do.call(rbind, c(rows, om_rows))
  if (is.null(out) || !nrow(out)) NULL else out
}
