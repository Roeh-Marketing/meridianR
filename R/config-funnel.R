# Two-stage (full-funnel) configurations. A funnel_config holds the shared
# column mapping, the paid channels of both stages, and paired scenarios. Each
# stage is rebuilt as an ordinary meridian_config by funnel_stage_config(), so
# every single-stage validator, builder and code generator is reused.

funnel_stages <- c("mediator", "kpi")

#' Paired scenarios for a full-funnel configuration
#'
#' A full-funnel scenario holds one [config_scenario()] per stage: the
#' **mediator** model (Stage 1: upper-funnel media drive the mediator, such as
#' branded search volume) and the **KPI** model (Stage 2: all media plus the
#' mediator drive the KPI).
#'
#' In the KPI stage the mediator is organic media, so its priors use the
#' organic fields: `alpha_om` for its carryover and `contribution_om` (the
#' default `organic_media_prior_type`) or `beta_om` for its effect.
#' Meridian's default `contribution_om` prior, Beta(1, 99), says the mediator
#' drives about 1% of the KPI; set it explicitly when the mediator is a major
#' driver. [funnel_config()] makes the mediator's effect linear
#' (`saturation_spec` `"none"`), which Meridian's full-funnel analysis needs.
#'
#' @param mediator,kpi [config_scenario()] objects for Stage 1 (mediator
#'   model) and Stage 2 (KPI model).
#' @param notes Optional free-text description.
#'
#' @return A `meridian_funnel_scenario` object.
#' @seealso [funnel_config()]
#' @family full-funnel modelling
#' @export
#'
#' @examples
#' funnel_scenario(
#'   mediator = config_scenario(spec = list(max_lag = 8, knots = 8)),
#'   kpi = config_scenario(
#'     spec = list(max_lag = 8, knots = 8),
#'     priors = list(contribution_om = prior_beta(3, 7))
#'   ),
#'   notes = "Brand search drives about 30% of conversions"
#' )
funnel_scenario <- function(mediator = config_scenario(), kpi = config_scenario(), notes = NULL) {
  for (arg in funnel_stages) {
    if (!inherits(get(arg), "meridian_config_scenario")) {
      cli::cli_abort("{.arg {arg}} must come from {.fn config_scenario}.")
    }
  }
  if (!is.null(notes) && !is_string(notes)) cli::cli_abort("{.arg notes} must be a single string.")
  structure(list(mediator = mediator, kpi = kpi, notes = notes), class = "meridian_funnel_scenario")
}

#' Full-funnel model configurations
#'
#' A `meridian_funnel_config` records a two-stage full-funnel setup, following
#' Meridian's full-funnel approach:
#'
#' * **Stage 1, the mediator model:** the mediator (for example branded search
#'   volume) is the KPI, and the treatments are the upper-funnel channels in
#'   `mediator_channels`.
#' * **Stage 2, the KPI model:** the KPI with all paid `channels`, and the
#'   mediator as organic media with a linear effect (`saturation_spec`
#'   `"none"`, set automatically).
#'
#' After fitting both stages with the same numbers of chains and draws,
#' [full_funnel_analyzer()] splits each channel's effect into the part that
#' runs through the mediator (indirect) and the rest. Full-funnel analysis
#' needs Meridian 2.2 or later.
#'
#' Like [meridian_config()], it is plain R data: [write_config()] saves it,
#' [config_code()] turns it into a script, and [config_model()] builds both
#' models, returned as `list(mediator = , kpi = )`.
#'
#' @param kpi,time,geo,population Column names, as in [as_meridian_input()].
#' @param mediator The mediator column, such as branded search volume. It is
#'   the KPI of Stage 1 and organic media in Stage 2.
#' @param channels A data frame of paid channels for Stage 2, as in
#'   [meridian_config()].
#' @param mediator_channels Labels of the channels whose effect on the mediator
#'   Stage 1 models (usually the upper-funnel channels). Defaults to all
#'   channels.
#' @param controls Controls for Stage 2.
#' @param mediator_controls Controls for Stage 1: confounders of the
#'   upper-funnel media and the mediator. Defaults to `controls`.
#' @param revenue_per_kpi,kpi_type,national,data_source As in
#'   [meridian_config()]. They apply to Stage 2; the mediator is always a
#'   non-revenue KPI.
#' @param scenarios A named list of [funnel_scenario()] objects.
#' @param selected The name of the scenario under review. Defaults to the first.
#' @param check,fit Prior-check and fit settings, as in [meridian_config()],
#'   shared by both stages: the full-funnel analysis pairs draw `d` of Stage 1
#'   with draw `d` of Stage 2, so both need the same chains and draws.
#'
#' @return A `meridian_funnel_config` object.
#' @seealso [funnel_scenario()], [full_funnel_analyzer()], [funnel_sales]
#' @family full-funnel modelling
#' @export
#'
#' @examples
#' cfg <- funnel_config(
#'   kpi = "conversions", mediator = "bgqv", time = "week", geo = "geo",
#'   channels = data.frame(
#'     channel = c("Video", "Search", "Social"),
#'     media = c("video_impressions", "search_clicks", "social_impressions"),
#'     spend = c("video_spend", "search_spend", "social_spend")
#'   ),
#'   mediator_channels = "Video",
#'   controls = "generic_gqv",
#'   revenue_per_kpi = "revenue_per_conversion",
#'   data_source = "package:funnel_sales",
#'   scenarios = list(brand_search_30pct = funnel_scenario(
#'     mediator = config_scenario(spec = list(max_lag = 8, knots = 8)),
#'     kpi = config_scenario(
#'       spec = list(max_lag = 8, knots = 8, population_scaled_controls = "generic_gqv"),
#'       priors = list(contribution_om = prior_beta(3, 7))
#'     )
#'   )),
#'   check = list(seed = 2025)
#' )
#' cfg
#' config_code(cfg)
funnel_config <- function(kpi,
                          mediator,
                          channels,
                          mediator_channels = NULL,
                          time = "time",
                          geo = "geo",
                          population = "population",
                          controls = NULL,
                          mediator_controls = controls,
                          revenue_per_kpi = NULL,
                          kpi_type = c("non_revenue", "revenue"),
                          national = FALSE,
                          data_source = NULL,
                          scenarios = list(baseline = funnel_scenario()),
                          selected = NULL,
                          check = list(),
                          fit = list()) {
  kpi_type <- match.arg(kpi_type)
  if (!is_string(mediator)) cli::cli_abort("{.arg mediator} must be a column name.")
  if (identical(mediator, kpi)) cli::cli_abort("{.arg mediator} and {.arg kpi} must be different columns.")
  if (mediator %in% controls || mediator %in% mediator_controls) {
    cli::cli_abort("The mediator {.val {mediator}} cannot also be a control.")
  }
  channels <- normalize_channels(channels)
  mediator_channels <- mediator_channels %||% channels$channel
  if (!is.character(mediator_channels) || !length(mediator_channels) || anyNA(mediator_channels) ||
      anyDuplicated(mediator_channels)) {
    cli::cli_abort("{.arg mediator_channels} must be unique channel labels.")
  }
  unknown <- setdiff(mediator_channels, channels$channel)
  if (length(unknown)) {
    cli::cli_abort("{.arg mediator_channels} names {.val {unknown}}, which {?is/are} not in {.arg channels}.")
  }
  mediator_channels <- channels$channel[channels$channel %in% mediator_channels]
  if (!is.null(mediator_controls) && (!is.character(mediator_controls) || anyNA(mediator_controls))) {
    cli::cli_abort("{.arg mediator_controls} must be a character vector of column names.")
  }
  if (!length(mediator_controls)) mediator_controls <- NULL

  if (inherits(scenarios, "meridian_funnel_scenario")) scenarios <- list(baseline = scenarios)
  if (!is.list(scenarios) || !length(scenarios) || is.null(names(scenarios)) ||
      any(!nzchar(names(scenarios))) || anyDuplicated(names(scenarios))) {
    cli::cli_abort("{.arg scenarios} must be a non-empty list of {.fn funnel_scenario} objects with unique names.")
  }
  if (!all(vapply(scenarios, inherits, logical(1), "meridian_funnel_scenario"))) {
    cli::cli_abort("Every element of {.arg scenarios} must come from {.fn funnel_scenario}.")
  }
  for (nm in names(scenarios)) {
    sat <- scenarios[[nm]]$kpi$spec$saturation_spec
    if (is.list(sat) && !is.null(sat[[mediator]]) && !identical(sat[[mediator]], "none")) {
      cli::cli_abort(c(
        "Scenario {.val {nm}}: the mediator {.val {mediator}} must have {.code saturation_spec} {.val none} in the KPI stage.",
        "i" = "Meridian's full-funnel analysis needs a linear mediator effect; {.fn funnel_config} sets it for you."
      ))
    }
  }
  selected <- selected %||% names(scenarios)[[1]]
  if (!is_string(selected) || !selected %in% names(scenarios)) {
    cli::cli_abort("{.arg selected} must name one of the scenarios: {.val {names(scenarios)}}.")
  }

  cfg <- structure(
    list(
      schema_version = config_schema_version,
      mediator = mediator,
      data = list(
        source = data_source, kpi = kpi, kpi_type = kpi_type, time = time, geo = geo,
        population = population, revenue_per_kpi = revenue_per_kpi, controls = controls,
        mediator_controls = mediator_controls, national = national
      ),
      channels = channels,
      mediator_channels = mediator_channels,
      scenarios = scenarios,
      selected = selected,
      check = check,
      fit = fit
    ),
    class = "meridian_funnel_config"
  )
  # Building both stages runs every single-stage check (columns, priors per
  # channel, settings) and normalizes check and fit.
  here <- rlang::current_env()
  build <- function(s, label) {
    tryCatch(funnel_stage_config(cfg, s), error = function(e) {
      cli::cli_abort("Invalid {label} settings.", parent = e, call = here)
    })
  }
  build("mediator", "Stage 1 (mediator model)")
  stage <- build("kpi", "Stage 2 (KPI model)")
  cfg$data$controls <- stage$data$controls
  cfg$check <- stage$check
  cfg$fit <- stage$fit
  cfg
}

# Saturation for the KPI stage with the mediator forced linear.
funnel_kpi_spec <- function(spec, mediator, channels) {
  sat <- spec$saturation_spec
  if (is.null(sat) || identical(sat, "hill")) {
    sat <- list()
  } else if (identical(sat, "none")) {
    sat <- stats::setNames(as.list(rep("none", length(channels))), channels)
  }
  sat[[mediator]] <- "none"
  spec$saturation_spec <- sat
  spec
}

#' @noRd
funnel_stage_config <- function(cfg, stage = c("mediator", "kpi")) {
  stage <- match.arg(stage)
  d <- cfg$data
  if (identical(stage, "mediator")) {
    channels <- cfg$channels[cfg$channels$channel %in% cfg$mediator_channels, , drop = FALSE]
    scenarios <- lapply(cfg$scenarios, `[[`, "mediator")
    meridian_config(
      kpi = cfg$mediator, channels = channels, time = d$time, geo = d$geo,
      population = d$population, controls = d$mediator_controls, kpi_type = "non_revenue",
      national = d$national, data_source = d$source, scenarios = scenarios,
      selected = cfg$selected, check = cfg$check, fit = cfg$fit
    )
  } else {
    scenarios <- lapply(cfg$scenarios, function(s) {
      sc <- s$kpi
      sc$spec <- funnel_kpi_spec(sc$spec, cfg$mediator, cfg$channels$channel)
      sc
    })
    meridian_config(
      kpi = d$kpi, channels = cfg$channels, time = d$time, geo = d$geo,
      population = d$population, controls = d$controls, organic_media = cfg$mediator,
      revenue_per_kpi = d$revenue_per_kpi, kpi_type = d$kpi_type, national = d$national,
      data_source = d$source, scenarios = scenarios, selected = cfg$selected,
      check = cfg$check, fit = cfg$fit
    )
  }
}

#' @export
format.meridian_funnel_scenario <- function(x, ...) {
  c(paste0("Stage 1 (mediator) ", format(x$mediator)),
    paste0("Stage 2 (KPI)      ", format(x$kpi)),
    if (!is.null(x$notes)) paste0("notes: ", x$notes))
}

#' @export
print.meridian_funnel_scenario <- function(x, ...) {
  cat("<meridian_funnel_scenario>\n")
  cat(paste0("  ", format(x)), sep = "\n")
  invisible(x)
}

#' @export
print.meridian_funnel_config <- function(x, ...) {
  d <- x$data
  cat("<meridian_funnel_config> ", length(x$scenarios), " scenario",
      if (length(x$scenarios) != 1L) "s", " (selected: ", x$selected, ")\n", sep = "")
  if (!is.null(d$source)) cat("Data: ", d$source, "\n", sep = "")
  cat("Time: ", d$time, if (isTRUE(d$national)) " (national)" else paste0("  Geo: ", d$geo, "  Population: ", d$population), "\n", sep = "")
  cat("Stage 1 (mediator model): ", x$mediator, " ~ ", paste(x$mediator_channels, collapse = ", "),
      if (length(d$mediator_controls)) paste0("  controls: ", paste(d$mediator_controls, collapse = ", ")), "\n", sep = "")
  cat("Stage 2 (KPI model):      ", d$kpi, " (", d$kpi_type, ") ~ ", paste(x$channels$channel, collapse = ", "),
      " + ", x$mediator, " (organic, linear)",
      if (length(d$controls)) paste0("  controls: ", paste(d$controls, collapse = ", ")), "\n", sep = "")
  if (!is.null(d$revenue_per_kpi)) cat("Revenue per KPI: ", d$revenue_per_kpi, "\n", sep = "")
  cat("Channels:\n")
  ch <- x$channels
  media <- ifelse(is.na(ch$media), "(spend)", ch$media)
  for (i in seq_len(nrow(ch))) {
    cat("  ", formatC(ch$channel[[i]], width = -max(nchar(ch$channel))),
        "  media: ", formatC(media[[i]], width = -max(nchar(media))),
        "  spend: ", ch$spend[[i]],
        if (ch$channel[[i]] %in% x$mediator_channels) "  [stages 1 & 2]" else "  [stage 2]", "\n", sep = "")
  }
  cat("Scenarios:\n")
  for (nm in names(x$scenarios)) {
    cat(if (identical(nm, x$selected)) "* " else "  ", nm, "\n", sep = "")
    cat(paste0("    ", format(x$scenarios[[nm]])), sep = "\n")
  }
  invisible(x)
}

funnel_config_model <- function(cfg, data, scenario) {
  scenario <- check_scenario_name(cfg, scenario)
  list(
    mediator = config_model(funnel_stage_config(cfg, "mediator"), data, scenario),
    kpi = config_model(funnel_stage_config(cfg, "kpi"), data, scenario)
  )
}

# ---- Reading and writing ----------------------------------------------------------

funnel_config_to_list <- function(cfg) {
  ch <- cfg$channels
  stage_list <- function(s) list(spec = s$spec, priors = lapply(s$priors, dist_to_list))
  list(
    type = "funnel",
    schema_version = cfg$schema_version,
    mediator = cfg$mediator,
    data = cfg$data,
    channels = lapply(seq_len(nrow(ch)), function(i) {
      compact(list(channel = ch$channel[[i]], media = if (is.na(ch$media[[i]])) NULL else ch$media[[i]],
                   spend = ch$spend[[i]]))
    }),
    mediator_channels = as.list(cfg$mediator_channels),
    scenarios = lapply(cfg$scenarios, function(s) {
      list(notes = s$notes, mediator = stage_list(s$mediator), kpi = stage_list(s$kpi))
    }),
    selected = cfg$selected,
    check = cfg$check,
    fit = cfg$fit
  )
}

scenario_from_list <- function(s, call = rlang::caller_env()) {
  spec <- s$spec %||% list()
  if (!is.null(spec$knots)) spec$knots <- unlist(spec$knots)
  for (nm in c("adstock_decay_spec", "saturation_spec")) {
    if (is.list(spec[[nm]])) spec[[nm]] <- lapply(spec[[nm]], as.character)
  }
  if (!is.null(spec$population_scaled_controls)) spec$population_scaled_controls <- as_chr(spec$population_scaled_controls)
  config_scenario(
    spec = spec,
    priors = lapply(s$priors %||% list(), dist_from_list, call = call),
    notes = s$notes
  )
}

funnel_config_from_list <- function(x, call = rlang::caller_env()) {
  d <- x$data
  channels <- do.call(rbind, lapply(x$channels, function(r) {
    data.frame(channel = as_chr(r$channel), media = as_chr(r$media) %||% NA_character_,
               spend = as_chr(r$spend), stringsAsFactors = FALSE)
  }))
  scenarios <- lapply(x$scenarios, function(s) {
    funnel_scenario(
      mediator = scenario_from_list(s$mediator %||% list(), call = call),
      kpi = scenario_from_list(s$kpi %||% list(), call = call),
      notes = s$notes
    )
  })
  funnel_config(
    kpi = as_chr(d$kpi), mediator = as_chr(x$mediator), channels = channels,
    mediator_channels = as_chr(x$mediator_channels), time = as_chr(d$time), geo = as_chr(d$geo),
    population = as_chr(d$population), controls = as_chr(d$controls),
    mediator_controls = as_chr(d$mediator_controls),
    revenue_per_kpi = as_chr(d$revenue_per_kpi), kpi_type = as_chr(d$kpi_type) %||% "non_revenue",
    national = isTRUE(d$national), data_source = as_chr(d$source),
    scenarios = scenarios, selected = as_chr(x$selected),
    check = x$check %||% list(), fit = x$fit %||% list()
  )
}

# ---- Code generation ----------------------------------------------------------------

funnel_config_code <- function(cfg, scenarios, sections, data_expr) {
  check <- cfg$check
  fit <- cfg$fit
  multi <- length(scenarios) > 1L
  med <- funnel_stage_config(cfg, "mediator")
  kpi <- funnel_stage_config(cfg, "kpi")
  lines <- c(
    "# Generated by meridianR::config_code() from a reviewed full-funnel configuration.",
    paste0("# Scenario", if (multi) "s", ": ", paste(scenarios, collapse = ", "), "."),
    paste0("# Stage 1 models ", cfg$mediator, " (the mediator); Stage 2 models ", cfg$data$kpi,
           " with ", cfg$mediator, " as linear organic media."),
    "# Full-funnel analysis needs Meridian 2.2 or later."
  )

  if ("data" %in% sections) {
    lines <- c(lines,
      "",
      "library(meridianR)",
      "# Binds this machine's Meridian environment: options(meridianR.python) or",
      "# MERIDIANR_PYTHON if set, else the \"r-meridian\" virtualenv.",
      "use_meridian_env()",
      "meridian_version()  # record the Meridian release used",
      "",
      data_lines(cfg, data_expr),
      "",
      "# Stage 1: upper-funnel media -> mediator.",
      assign_code("input_mediator", rlang::call2("as_meridian_input", quote(data), !!!config_input_args(med))),
      "",
      "# Stage 2: all media + mediator -> KPI.",
      assign_code("input_kpi", rlang::call2("as_meridian_input", quote(data), !!!config_input_args(kpi)))
    )
  }

  stage_calls <- function(s) {
    rlang::call2("list", mediator = scenario_spec_call(med, s), kpi = scenario_spec_call(kpi, s))
  }
  if (any(c("prior_check", "fit_compare") %in% sections)) {
    notes <- c(
      if (length(med$channels$channel) > 1L) {
        paste0("# Stage 1 per-channel prior values follow the channel order: ", paste(med$channels$channel, collapse = ", "), ".")
      },
      if (length(kpi$channels$channel) > 1L) {
        paste0("# Stage 2 per-channel prior values follow the channel order: ", paste(kpi$channels$channel, collapse = ", "), ".")
      }
    )
    if (multi) {
      variants <- rlang::call2("list", !!!stats::setNames(lapply(scenarios, stage_calls), scenarios))
      lines <- c(lines, "", notes, assign_code("variants", variants))
    } else {
      lines <- c(lines, "", notes,
        assign_code("spec_mediator", scenario_spec_call(med, scenarios)),
        "",
        assign_code("spec_kpi", scenario_spec_call(kpi, scenarios))
      )
    }
  }

  sample_call <- function(model) rlang::call2("sample_prior", model, n_draws = as.double(check$n_draws), !!!seed_arg(check$seed))
  cl <- check$confidence_level
  cl_args <- if (isTRUE(all.equal(cl, 0.9))) list() else list(confidence_level = cl)
  caveat <- c(
    "# The interval represents uncertainty in the expected outcome across prior",
    "# parameter draws and excludes observation-level likelihood noise."
  )

  if ("prior_check" %in% sections) {
    lines <- c(lines, "", "# ---- Prior check (no MCMC) ----")
    if (multi) {
      lines <- c(lines,
        "prior_models <- lapply(variants, function(v) {",
        "  m <- list(",
        "    mediator = meridian_model(input_mediator, v$mediator),",
        "    kpi = meridian_model(input_kpi, v$kpi)",
        "  )",
        paste0("  ", deparse1(sample_call(quote(m$mediator)))),
        paste0("  ", deparse1(sample_call(quote(m$kpi)))),
        "  m",
        "})",
        "# Stage 1: how much of the mediator the upper-funnel channels explain a priori.",
        paste0("lapply(prior_models, function(m) ", deparse1(rlang::call2("prior_metrics", quote(m$mediator), !!!cl_args)), ")"),
        "# Stage 2: prior ROI and share of the KPI, including the mediator.",
        paste0("lapply(prior_models, function(m) ", deparse1(rlang::call2("prior_metrics", quote(m$kpi), !!!cl_args)), ")"),
        caveat,
        paste0("plot_prior_predictive(prior_models[[",
               encodeString(if (cfg$selected %in% scenarios) cfg$selected else scenarios[[1]], quote = "\""),
               "]]$kpi", if (length(cl_args)) paste0(", confidence_level = ", cl), ")")
      )
    } else {
      lines <- c(lines,
        "mmm_mediator <- meridian_model(input_mediator, spec_mediator)",
        "mmm_kpi <- meridian_model(input_kpi, spec_kpi)",
        "prior_table(mmm_mediator, compare = TRUE)",
        "prior_table(mmm_kpi, compare = TRUE)",
        deparse1(sample_call(quote(mmm_mediator))),
        deparse1(sample_call(quote(mmm_kpi))),
        "# Stage 1: how much of the mediator the upper-funnel channels explain a priori.",
        deparse1(rlang::call2("prior_metrics", quote(mmm_mediator), !!!cl_args)),
        "# Stage 2: prior ROI and share of the KPI, including the mediator.",
        deparse1(rlang::call2("prior_metrics", quote(mmm_kpi), !!!cl_args)),
        caveat,
        deparse1(rlang::call2("plot_prior_predictive", quote(mmm_kpi), !!!cl_args))
      )
    }
  }

  if ("fit_compare" %in% sections) {
    fit_args <- c(
      list(prior_draws = as.double(check$n_draws)),
      lapply(fit[c("n_chains", "n_adapt", "n_burnin", "n_keep")], as.double),
      seed_arg(fit$seed %||% check$seed)
    )
    mediators <- function(model) rlang::call2("list", !!!stats::setNames(list(model), cfg$mediator))
    lines <- c(lines, "", "# ---- Fit both stages (MCMC) ----",
      "# Both stages use the same chains and draws: the full-funnel analysis pairs",
      "# draw d of Stage 1 with draw d of Stage 2.")
    if (multi) {
      lines <- c(lines,
        "fit_variant <- function(v) {",
        "  m <- list(",
        "    mediator = meridian_model(input_mediator, v$mediator),",
        "    kpi = meridian_model(input_kpi, v$kpi)",
        "  )",
        paste0("  ", format_code(rlang::call2("fit", quote(m$mediator), !!!fit_args), indent = 2L)),
        paste0("  ", format_code(rlang::call2("fit", quote(m$kpi), !!!fit_args), indent = 2L)),
        "  m",
        "}",
        "models <- lapply(variants, fit_variant)",
        "# Check Stage 1 converged before trusting anything downstream.",
        "lapply(models, function(m) list(mediator = rhat_summary(m$mediator), kpi = rhat_summary(m$kpi)))",
        "",
        "# ---- Full-funnel ROI: indirect (through the mediator), remaining and total ----",
        "roi <- do.call(rbind, lapply(names(models), function(nm) {",
        paste0("  ff <- ", deparse1(rlang::call2("full_funnel_analyzer", quote(models[[nm]]$kpi),
                                                 mediator_models = mediators(quote(models[[nm]]$mediator))))),
        paste0("  r <- ", deparse1(rlang::call2("full_funnel_roi", quote(ff), !!!cl_args))),
        "  r$variant <- nm",
        "  r",
        "}))",
        "roi"
      )
    } else {
      if (!"prior_check" %in% sections) {
        lines <- c(lines,
          "mmm_mediator <- meridian_model(input_mediator, spec_mediator)",
          "mmm_kpi <- meridian_model(input_kpi, spec_kpi)")
      }
      lines <- c(lines,
        format_code(rlang::call2("fit", quote(mmm_mediator), !!!fit_args)),
        format_code(rlang::call2("fit", quote(mmm_kpi), !!!fit_args)),
        "# Check Stage 1 converged before trusting anything downstream.",
        "rhat_summary(mmm_mediator)",
        "rhat_summary(mmm_kpi)",
        "",
        "# ---- Full-funnel ROI: indirect (through the mediator), remaining and total ----",
        assign_code("ff", rlang::call2("full_funnel_analyzer", quote(mmm_kpi), mediator_models = mediators(quote(mmm_mediator)))),
        deparse1(rlang::call2("full_funnel_roi", quote(ff), !!!cl_args)),
        deparse1(rlang::call2("full_funnel_incremental", quote(ff), "indirect", use_kpi = TRUE, !!!cl_args))
      )
    }
  }

  structure(lines, class = "meridian_code")
}
