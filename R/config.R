# A reviewable, serializable model configuration: the column mapping, one or
# more prior scenarios, and prior-check / fit settings. Pure R; only
# config_model() needs Python.

config_schema_version <- 2L

spec_fields <- c(
  "max_lag", "adstock_decay_spec", "hill_before_adstock", "media_prior_type",
  "rf_prior_type", "knots", "media_effects_dist", "unique_sigma_for_each_geo",
  "baseline_geo", "enable_aks", "saturation_spec", "organic_media_prior_type",
  "population_scaled_controls"
)
prior_types <- c("roi", "mroi", "contribution", "coefficient")

is_string <- function(x) is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
is_flag <- function(x) is.logical(x) && length(x) == 1L && !is.na(x)
is_whole <- function(x, min = 0) {
  is.numeric(x) && length(x) && !anyNA(x) && all(x >= min) && all(abs(x - round(x)) < 1e-8)
}

#' Prior scenarios for a model configuration
#'
#' A scenario is one candidate set of model options and priors. Collect several
#' in a [meridian_config()] to compare what they imply before fitting.
#'
#' @param spec A named list of [model_spec()] options. Supported: `max_lag`,
#'   `adstock_decay_spec` (`"geometric"`, `"binomial"`, or a named list by
#'   channel), `hill_before_adstock`, `media_prior_type`, `rf_prior_type`,
#'   `knots`, `media_effects_dist`, `unique_sigma_for_each_geo`,
#'   `baseline_geo`, `enable_aks`, `saturation_spec` (`"hill"`, `"none"`, or a
#'   named list by channel), `organic_media_prior_type` (`"contribution"` or
#'   `"coefficient"`), and `population_scaled_controls` (control column names).
#'   Options you leave out use Meridian's defaults.
#' @param priors A named list of priors from the `prior_*()` constructors,
#'   named by prior field (see [prior_fields()]). Per-channel paid-media priors
#'   take one value per channel; name the values by channel (for example
#'   `prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))`) to make the
#'   mapping explicit. Per-channel organic-media priors (`*_om`) work the same
#'   way, named by organic-media column.
#' @param notes Optional free-text description.
#'
#' @return A `meridian_config_scenario` object.
#' @seealso [meridian_config()]
#' @export
#'
#' @examples
#' config_scenario(
#'   spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
#'   priors = list(contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))),
#'   notes = "TV drives about 13% of conversions, Search about 6%"
#' )
config_scenario <- function(spec = list(), priors = list(), notes = NULL) {
  spec <- normalize_spec(spec)
  if (!is.list(priors) || (length(priors) && (is.null(names(priors)) || any(!nzchar(names(priors)))))) {
    cli::cli_abort("{.arg priors} must be a named list of priors, e.g. {.code list(alpha_m = prior_beta(1, 3))}.")
  }
  bad <- !vapply(priors, inherits, logical(1), "meridian_dist")
  if (any(bad)) {
    cli::cli_abort("Every prior must come from a {.fn prior_*} constructor. Not a prior: {.val {names(priors)[bad]}}.")
  }
  unknown <- setdiff(names(priors), prior_field_table()$field)
  if (length(unknown)) {
    cli::cli_abort("Unknown prior field{?s}: {.val {unknown}}. See {.fn prior_fields}.")
  }
  if (!is.null(notes) && !is_string(notes)) {
    cli::cli_abort("{.arg notes} must be a single string.")
  }
  structure(list(spec = spec, priors = priors, notes = notes), class = "meridian_config_scenario")
}

normalize_spec <- function(spec, call = rlang::caller_env()) {
  if (!is.list(spec) || (length(spec) && (is.null(names(spec)) || any(!nzchar(names(spec)))))) {
    cli::cli_abort("{.arg spec} must be a named list of {.fn model_spec} options.", call = call)
  }
  spec <- spec[!vapply(spec, is.null, logical(1))]
  unknown <- setdiff(names(spec), spec_fields)
  if (length(unknown)) {
    cli::cli_abort(c(
      "Unsupported {.arg spec} option{?s}: {.val {unknown}}.",
      "i" = "Supported: {.val {spec_fields}}."
    ), call = call)
  }
  out <- list()
  for (nm in intersect(spec_fields, names(spec))) {
    v <- spec[[nm]]
    out[[nm]] <- switch(nm,
      max_lag = {
        if (!is_whole(v) || length(v) != 1L) cli::cli_abort("{.arg max_lag} must be one non-negative whole number.", call = call)
        as.integer(v)
      },
      knots = {
        if (!is_whole(v)) cli::cli_abort("{.arg knots} must be whole numbers.", call = call)
        as.integer(unlist(v))
      },
      media_prior_type = ,
      rf_prior_type = {
        if (!is_string(v) || !v %in% prior_types) {
          cli::cli_abort("{.arg {nm}} must be one of {.val {prior_types}}.", call = call)
        }
        v
      },
      organic_media_prior_type = {
        if (!is_string(v) || !v %in% c("contribution", "coefficient")) {
          cli::cli_abort("{.arg organic_media_prior_type} must be {.val contribution} or {.val coefficient}.", call = call)
        }
        v
      },
      saturation_spec = {
        if (is.list(v) || length(v) > 1L) {
          v <- as.list(v)
          if (is.null(names(v)) || any(!nzchar(names(v)))) {
            cli::cli_abort("A per-channel {.arg saturation_spec} must be named by channel.", call = call)
          }
        }
        vals <- unlist(v, use.names = FALSE)
        if (!is.character(vals) || !all(vals %in% c("hill", "none"))) {
          cli::cli_abort("{.arg saturation_spec} must be {.val hill} or {.val none}.", call = call)
        }
        if (is.list(v)) lapply(v, as.character) else v
      },
      population_scaled_controls = {
        vals <- unlist(v, use.names = FALSE)
        if (!is.character(vals) || !length(vals) || anyNA(vals) || any(!nzchar(vals))) {
          cli::cli_abort("{.arg population_scaled_controls} must be control column names.", call = call)
        }
        unname(vals)
      },
      media_effects_dist = {
        if (!is_string(v) || !v %in% c("log_normal", "normal")) {
          cli::cli_abort("{.arg media_effects_dist} must be {.val log_normal} or {.val normal}.", call = call)
        }
        v
      },
      adstock_decay_spec = {
        if (is.list(v) || length(v) > 1L) {
          v <- as.list(v)
          if (is.null(names(v)) || any(!nzchar(names(v)))) {
            cli::cli_abort("A per-channel {.arg adstock_decay_spec} must be named by channel.", call = call)
          }
        }
        vals <- unlist(v, use.names = FALSE)
        if (!is.character(vals) || !all(vals %in% c("geometric", "binomial"))) {
          cli::cli_abort("{.arg adstock_decay_spec} must be {.val geometric} or {.val binomial}.", call = call)
        }
        if (is.list(v)) lapply(v, as.character) else v
      },
      baseline_geo = {
        if (!(is_string(v) || (is_whole(v) && length(v) == 1L))) {
          cli::cli_abort("{.arg baseline_geo} must be a geo name or index.", call = call)
        }
        if (is.numeric(v)) as.integer(v) else v
      },
      hill_before_adstock = ,
      unique_sigma_for_each_geo = ,
      enable_aks = {
        if (!is_flag(v)) cli::cli_abort("{.arg {nm}} must be TRUE or FALSE.", call = call)
        v
      }
    )
  }
  out
}

normalize_settings <- function(x, defaults, integers, arg, call = rlang::caller_env()) {
  if (!is.list(x) || (length(x) && is.null(names(x)))) {
    cli::cli_abort("{.arg {arg}} must be a named list.", call = call)
  }
  unknown <- setdiff(names(x), names(defaults))
  if (length(unknown)) {
    cli::cli_abort("Unknown {.arg {arg}} setting{?s}: {.val {unknown}}.", call = call)
  }
  out <- defaults
  for (nm in names(x)) out[nm] <- list(x[[nm]])
  for (nm in integers) {
    v <- out[[nm]]
    if (is.null(v)) next
    if (!is_whole(v, min = if (nm == "seed") -.Machine$integer.max else 1) || length(v) != 1L) {
      cli::cli_abort("{.arg {arg}${nm}} must be a single whole number.", call = call)
    }
    out[[nm]] <- as.integer(v)
  }
  out
}

#' Model configurations
#'
#' A `meridian_config` records everything needed to rebuild a model setup: how
#' the data columns map to Meridian's inputs, one or more prior scenarios, and
#' prior-check and fit settings. It is plain R data, so it can be reviewed,
#' saved with [write_config()], shared, and turned into a reproducible script
#' with [config_code()]. [run_prior_workbench()] returns one.
#'
#' This version covers paid media channels (with optional execution metrics),
#' organic media, controls, and `revenue_per_kpi`. Use [as_meridian_input()]
#' directly for reach and frequency or non-media treatments. For a two-stage
#' full-funnel setup, see [funnel_config()].
#'
#' @param kpi,time,geo,population Column names, as in [as_meridian_input()].
#' @param channels A data frame with one row per paid media channel and columns
#'   `channel` (label), `spend` (spend column), and optionally `media` (the
#'   execution metric column, such as impressions; `NA` uses spend). Row order
#'   is the channel order Meridian uses.
#' @param organic_media Optional character vector of organic-media columns
#'   (for example branded search volume). Meridian names organic channels by
#'   their column.
#' @param controls,revenue_per_kpi,kpi_type,national As in [as_meridian_input()].
#' @param data_source Optional note on where the data came from, used by
#'   [config_code()]: `"package:sales"`, `"file:<path>"`, or `"object:<R
#'   expression>"`.
#' @param scenarios A named list of [config_scenario()] objects.
#' @param selected The name of the scenario currently under review. Defaults to
#'   the first.
#' @param check Prior-check settings: `n_draws` (500), `seed` (`NULL`), and
#'   `confidence_level` (0.9).
#' @param fit MCMC settings for the generated fitting code: `n_chains` (4),
#'   `n_adapt` (1000), `n_burnin` (500), `n_keep` (1000), and `seed` (`NULL`).
#'
#' @return A `meridian_config` object.
#' @seealso [config_scenario()], [config_code()], [config_model()],
#'   [write_config()]
#' @export
#'
#' @examples
#' cfg <- meridian_config(
#'   kpi = "conversions", time = "week", geo = "region", population = "population",
#'   channels = data.frame(
#'     channel = c("TV", "Search"),
#'     media = c("tv_impressions", "search_clicks"),
#'     spend = c("tv_spend", "search_spend")
#'   ),
#'   controls = "price_index",
#'   data_source = "package:sales",
#'   scenarios = list(
#'     default_priors = config_scenario(spec = list(max_lag = 8, knots = 10)),
#'     informed_contribution = config_scenario(
#'       spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
#'       priors = list(contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30)))
#'     )
#'   ),
#'   check = list(seed = 2025)
#' )
#' cfg
meridian_config <- function(kpi,
                            channels,
                            time = "time",
                            geo = "geo",
                            population = "population",
                            controls = NULL,
                            organic_media = NULL,
                            revenue_per_kpi = NULL,
                            kpi_type = c("non_revenue", "revenue"),
                            national = FALSE,
                            data_source = NULL,
                            scenarios = list(baseline = config_scenario()),
                            selected = NULL,
                            check = list(),
                            fit = list()) {
  kpi_type <- match.arg(kpi_type)
  for (arg in c("kpi", "time", "geo", "population")) {
    if (!is_string(get(arg))) cli::cli_abort("{.arg {arg}} must be a column name.")
  }
  if (!is.null(revenue_per_kpi) && !is_string(revenue_per_kpi)) {
    cli::cli_abort("{.arg revenue_per_kpi} must be a column name or NULL.")
  }
  if (!is.null(controls) && (!is.character(controls) || anyNA(controls))) {
    cli::cli_abort("{.arg controls} must be a character vector of column names.")
  }
  if (!length(controls)) controls <- NULL
  if (!is.null(organic_media) && (!is.character(organic_media) || anyNA(organic_media) ||
                                  any(!nzchar(organic_media)) || anyDuplicated(organic_media))) {
    cli::cli_abort("{.arg organic_media} must be a character vector of unique column names.")
  }
  if (!length(organic_media)) organic_media <- NULL
  if (!is_flag(national)) cli::cli_abort("{.arg national} must be TRUE or FALSE.")
  if (!is.null(data_source) && !is_string(data_source)) {
    cli::cli_abort("{.arg data_source} must be a single string.")
  }

  channels <- normalize_channels(channels)
  clash <- intersect(organic_media, c(channels$channel, channels$spend, channels$media))
  if (length(clash)) {
    cli::cli_abort("{.val {clash}} cannot be both paid and organic media.")
  }

  if (inherits(scenarios, "meridian_config_scenario")) scenarios <- list(baseline = scenarios)
  if (!is.list(scenarios) || !length(scenarios) || is.null(names(scenarios)) ||
      any(!nzchar(names(scenarios))) || anyDuplicated(names(scenarios))) {
    cli::cli_abort("{.arg scenarios} must be a non-empty list of {.fn config_scenario} objects with unique names.")
  }
  if (!all(vapply(scenarios, inherits, logical(1), "meridian_config_scenario"))) {
    cli::cli_abort("Every element of {.arg scenarios} must come from {.fn config_scenario}.")
  }
  for (nm in names(scenarios)) {
    check_scenario_channels(scenarios[[nm]], channels$channel, nm, organic = organic_media, controls = controls)
  }

  selected <- selected %||% names(scenarios)[[1]]
  if (!is_string(selected) || !selected %in% names(scenarios)) {
    cli::cli_abort("{.arg selected} must name one of the scenarios: {.val {names(scenarios)}}.")
  }

  check <- normalize_settings(check, list(n_draws = 500L, seed = NULL, confidence_level = 0.9),
                              c("n_draws", "seed"), "check")
  cl <- check$confidence_level
  if (!is.numeric(cl) || length(cl) != 1L || is.na(cl) || cl <= 0 || cl >= 1) {
    cli::cli_abort("{.arg check$confidence_level} must be between 0 and 1.")
  }
  check$confidence_level <- as.double(cl)
  fit <- normalize_settings(fit, list(n_chains = 4L, n_adapt = 1000L, n_burnin = 500L, n_keep = 1000L, seed = NULL),
                            c("n_chains", "n_adapt", "n_burnin", "n_keep", "seed"), "fit")

  structure(
    list(
      schema_version = config_schema_version,
      data = list(
        source = data_source, kpi = kpi, kpi_type = kpi_type, time = time, geo = geo,
        population = population, revenue_per_kpi = revenue_per_kpi, controls = controls,
        national = national
      ),
      channels = channels,
      organic_media = organic_media,
      scenarios = scenarios,
      selected = selected,
      check = check,
      fit = fit
    ),
    class = "meridian_config"
  )
}

normalize_channels <- function(channels, call = rlang::caller_env()) {
  if (!is.data.frame(channels) || !all(c("channel", "spend") %in% names(channels)) || !nrow(channels)) {
    cli::cli_abort(
      "{.arg channels} must be a data frame with {.field channel} and {.field spend} columns (and optionally {.field media}), one row per channel.",
      call = call
    )
  }
  media <- if ("media" %in% names(channels)) as.character(channels$media) else rep(NA_character_, nrow(channels))
  media[!is.na(media) & !nzchar(media)] <- NA_character_
  out <- data.frame(
    channel = as.character(channels$channel),
    media = media,
    spend = as.character(channels$spend),
    stringsAsFactors = FALSE
  )
  if (anyNA(out$channel) || any(!nzchar(out$channel)) || anyDuplicated(out$channel)) {
    cli::cli_abort("Channel labels must be unique and non-empty.", call = call)
  }
  if (anyNA(out$spend) || any(!nzchar(out$spend))) {
    cli::cli_abort("Every channel needs a spend column.", call = call)
  }
  out
}

# Per-channel priors must match the channel table: paid-media fields the paid
# channels, organic-media fields the organic columns. Unnamed vectors match by
# length, named vectors by channel label.
check_scenario_channels <- function(scenario, channels, scenario_name, organic = NULL, controls = NULL,
                                    call = rlang::caller_env()) {
  tab <- prior_field_table()
  for (field in names(scenario$priors)) {
    type <- tab$channel_type[match(field, tab$field)]
    targets <- switch(type, paid_media = channels, organic_media = organic, next)
    kind <- if (identical(type, "paid_media")) "channels" else "organic media columns"
    if (!length(targets)) {
      cli::cli_abort("Scenario {.val {scenario_name}}: {.field {field}} needs organic media, but none is configured.", call = call)
    }
    for (p in names(scenario$priors[[field]]$params)) {
      v <- scenario$priors[[field]]$params[[p]]
      if (length(v) == 1L) next
      if (!is.null(names(v)) && all(nzchar(names(v)))) {
        if (!setequal(names(v), targets) || length(v) != length(targets)) {
          cli::cli_abort(
            "Scenario {.val {scenario_name}}: {.field {field}} {.arg {p}} is named for {.val {names(v)}}, but the {kind} are {.val {targets}}.",
            call = call
          )
        }
      } else if (length(v) != length(targets)) {
        cli::cli_abort(
          "Scenario {.val {scenario_name}}: {.field {field}} {.arg {p}} has {length(v)} values for {length(targets)} {kind}.",
          call = call
        )
      }
    }
  }
  spec <- scenario$spec$adstock_decay_spec
  if (is.list(spec) && !all(names(spec) %in% c(channels, organic))) {
    cli::cli_abort(
      "Scenario {.val {scenario_name}}: {.arg adstock_decay_spec} names unknown channels {.val {setdiff(names(spec), c(channels, organic))}}.",
      call = call
    )
  }
  spec <- scenario$spec$saturation_spec
  if (is.list(spec) && !all(names(spec) %in% c(channels, organic))) {
    cli::cli_abort(
      "Scenario {.val {scenario_name}}: {.arg saturation_spec} names unknown channels {.val {setdiff(names(spec), c(channels, organic))}}.",
      call = call
    )
  }
  psc <- scenario$spec$population_scaled_controls
  if (length(psc) && !all(psc %in% controls)) {
    cli::cli_abort(
      "Scenario {.val {scenario_name}}: {.arg population_scaled_controls} names {.val {setdiff(psc, controls)}}, which {?is/are} not among the controls.",
      call = call
    )
  }
  invisible(TRUE)
}

# A scenario's priors with per-channel values in channel order and names
# dropped, ready for prior_distribution().
scenario_priors <- function(cfg, scenario) {
  tab <- prior_field_table()
  priors <- cfg$scenarios[[scenario]]$priors
  stats::setNames(lapply(names(priors), function(field) {
    d <- priors[[field]]
    order <- if (identical(tab$channel_type[match(field, tab$field)], "organic_media")) {
      cfg$organic_media
    } else {
      cfg$channels$channel
    }
    d$params <- lapply(d$params, function(v) {
      if (length(v) > 1L && !is.null(names(v)) && all(nzchar(names(v)))) v <- v[order]
      unname(v)
    })
    d
  }), names(priors))
}

# Spec options as model_spec() needs them: Meridian expects a list of control
# names, not a single string.
scenario_spec_args <- function(cfg, scenario) {
  spec <- cfg$scenarios[[scenario]]$spec
  if (!is.null(spec$population_scaled_controls)) {
    spec$population_scaled_controls <- as.list(spec$population_scaled_controls)
  }
  spec
}

config_input_args <- function(cfg) {
  ch <- cfg$channels
  media <- ifelse(is.na(ch$media), ch$spend, ch$media)
  d <- cfg$data
  args <- list(
    kpi = d$kpi, time = d$time, geo = d$geo, population = d$population,
    media = if (all(is.na(ch$media))) NULL else media,
    media_spend = ch$spend,
    media_channels = ch$channel,
    controls = d$controls,
    organic_media = cfg$organic_media,
    revenue_per_kpi = d$revenue_per_kpi,
    kpi_type = if (identical(d$kpi_type, "non_revenue")) NULL else d$kpi_type,
    national = if (isTRUE(d$national)) TRUE else NULL
  )
  compact(args)
}

check_scenario_name <- function(cfg, scenario, call = rlang::caller_env()) {
  scenario <- scenario %||% cfg$selected
  if (!is_string(scenario) || !scenario %in% names(cfg$scenarios)) {
    cli::cli_abort("{.arg scenario} must name one of the scenarios: {.val {names(cfg$scenarios)}}.", call = call)
  }
  scenario
}

#' Build a model from a configuration
#'
#' Creates the (unsampled) `meridian_model` for one scenario of a
#' [meridian_config()]: [as_meridian_input()], [prior_distribution()],
#' [model_spec()], and [meridian_model()] with the configured values.
#'
#' For a [funnel_config()], both stages are built and returned as
#' `list(mediator = , kpi = )`.
#'
#' @param cfg A `meridian_config` or `meridian_funnel_config`.
#' @param data The data frame the configuration describes.
#' @param scenario Scenario name. Defaults to `cfg$selected`.
#'
#' @return A `meridian_model`, or for a full-funnel configuration a list of
#'   two (`mediator` and `kpi`).
#' @seealso [config_code()] for the same steps as a script.
#' @export
#'
#' @examples
#' \dontrun{
#' mmm <- config_model(cfg, sales)
#' sample_prior(mmm, n_draws = 500)
#' prior_metrics(mmm)
#' }
config_model <- function(cfg, data, scenario = NULL) {
  if (inherits(cfg, "meridian_funnel_config")) return(funnel_config_model(cfg, data, scenario))
  if (!inherits(cfg, "meridian_config")) cli::cli_abort("{.arg cfg} must be a {.cls meridian_config}.")
  scenario <- check_scenario_name(cfg, scenario)
  input <- do.call(as_meridian_input, c(list(data), config_input_args(cfg)))
  spec_args <- scenario_spec_args(cfg, scenario)
  priors <- scenario_priors(cfg, scenario)
  if (length(priors)) spec_args$prior <- do.call(prior_distribution, priors)
  spec <- do.call(model_spec, spec_args)
  meridian_model(input, spec)
}

# ---- Printing -------------------------------------------------------------------

#' @export
format.meridian_config_scenario <- function(x, ...) {
  spec <- if (length(x$spec)) {
    paste(vapply(names(x$spec), function(nm) paste0(nm, " = ", deparse1(spec_value_code(x$spec[[nm]]))), character(1)), collapse = ", ")
  } else {
    "Meridian defaults"
  }
  priors <- vapply(names(x$priors), function(nm) paste0(nm, " = ", format(x$priors[[nm]])), character(1))
  c(paste0("spec: ", spec), if (length(priors)) paste0("prior: ", priors) else "prior: Meridian defaults",
    if (!is.null(x$notes)) paste0("notes: ", x$notes))
}

#' @export
print.meridian_config_scenario <- function(x, ...) {
  cat("<meridian_config_scenario>\n")
  cat(paste0("  ", format(x)), sep = "\n")
  invisible(x)
}

#' @export
print.meridian_config <- function(x, ...) {
  d <- x$data
  cat("<meridian_config> ", length(x$scenarios), " scenario",
      if (length(x$scenarios) != 1L) "s", " (selected: ", x$selected, ")\n", sep = "")
  if (!is.null(d$source)) cat("Data: ", d$source, "\n", sep = "")
  cat("KPI: ", d$kpi, " (", d$kpi_type, ")", if (!is.null(d$revenue_per_kpi)) paste0(", revenue per KPI: ", d$revenue_per_kpi),
      "\nTime: ", d$time, if (isTRUE(d$national)) " (national)" else paste0("  Geo: ", d$geo, "  Population: ", d$population), "\n", sep = "")
  if (length(d$controls)) cat("Controls: ", paste(d$controls, collapse = ", "), "\n", sep = "")
  if (length(x$organic_media)) cat("Organic media: ", paste(x$organic_media, collapse = ", "), "\n", sep = "")
  cat("Channels:\n")
  ch <- x$channels
  media <- ifelse(is.na(ch$media), "(spend)", ch$media)
  for (i in seq_len(nrow(ch))) {
    cat("  ", formatC(ch$channel[[i]], width = -max(nchar(ch$channel))),
        "  media: ", formatC(media[[i]], width = -max(nchar(media))),
        "  spend: ", ch$spend[[i]], "\n", sep = "")
  }
  cat("Scenarios:\n")
  for (nm in names(x$scenarios)) {
    cat(if (identical(nm, x$selected)) "* " else "  ", nm, "\n", sep = "")
    cat(paste0("    ", format(x$scenarios[[nm]])), sep = "\n")
  }
  invisible(x)
}

# ---- Reading and writing ----------------------------------------------------------

dist_to_list <- function(d) {
  params <- lapply(d$params, function(v) {
    if (!is.null(names(v)) && all(nzchar(names(v)))) as.list(v) else unname(v)
  })
  c(list(family = d$family), params, if (!is.null(d$name)) list(name = d$name))
}

dist_from_list <- function(x, call = rlang::caller_env()) {
  family <- x$family
  if (!is_string(family) || is.null(dist_families[[family]])) {
    cli::cli_abort("Unknown prior family {.val {family}} in the configuration file.", call = call)
  }
  params <- lapply(x[dist_families[[family]]$params], function(v) {
    if (is.list(v)) {
      out <- as.double(unlist(v, use.names = FALSE))
      if (!is.null(names(v)) && all(nzchar(names(v)))) names(out) <- names(v)
      out
    } else {
      stats::setNames(as.double(v), names(v))
    }
  })
  new_meridian_dist(family, params, x$name, call = call)
}

config_to_list <- function(cfg) {
  ch <- cfg$channels
  list(
    schema_version = cfg$schema_version,
    data = cfg$data,
    channels = lapply(seq_len(nrow(ch)), function(i) {
      compact(list(channel = ch$channel[[i]], media = if (is.na(ch$media[[i]])) NULL else ch$media[[i]],
                   spend = ch$spend[[i]]))
    }),
    organic_media = cfg$organic_media,
    scenarios = lapply(cfg$scenarios, function(s) {
      list(notes = s$notes, spec = s$spec, priors = lapply(s$priors, dist_to_list))
    }),
    selected = cfg$selected,
    check = cfg$check,
    fit = cfg$fit
  )
}

as_chr <- function(x) if (is.null(x) || !length(x)) NULL else as.character(unlist(x, use.names = FALSE))

config_from_list <- function(x, call = rlang::caller_env()) {
  version <- x$schema_version
  if (is.null(version) || !is_whole(version) || version > config_schema_version) {
    cli::cli_abort("Unsupported configuration schema version {.val {version}}; this meridianR reads version {config_schema_version}.", call = call)
  }
  if (identical(x$type, "funnel")) return(funnel_config_from_list(x, call = call))
  d <- x$data
  channels <- do.call(rbind, lapply(x$channels, function(r) {
    data.frame(channel = as_chr(r$channel), media = as_chr(r$media) %||% NA_character_,
               spend = as_chr(r$spend), stringsAsFactors = FALSE)
  }))
  scenarios <- lapply(x$scenarios, scenario_from_list, call = call)
  meridian_config(
    kpi = as_chr(d$kpi), channels = channels, time = as_chr(d$time), geo = as_chr(d$geo),
    population = as_chr(d$population), controls = as_chr(d$controls),
    organic_media = as_chr(x$organic_media),
    revenue_per_kpi = as_chr(d$revenue_per_kpi), kpi_type = as_chr(d$kpi_type) %||% "non_revenue",
    national = isTRUE(d$national), data_source = as_chr(d$source),
    scenarios = scenarios, selected = as_chr(x$selected),
    check = x$check %||% list(), fit = x$fit %||% list()
  )
}

config_format <- function(path, call = rlang::caller_env()) {
  ext <- tolower(tools::file_ext(path))
  if (ext == "json") return("json")
  if (ext %in% c("yml", "yaml")) return("yaml")
  cli::cli_abort("Use a {.file .json}, {.file .yml}, or {.file .yaml} file.", call = call)
}

#' Save and load model configurations
#'
#' Writes a [meridian_config()] or [funnel_config()] to a JSON or YAML file,
#' chosen by the file extension, and reads it back. Files are plain text, so they can be reviewed
#' and kept under version control. Prior-check results attached by the
#' workbench are not saved. YAML needs the \pkg{yaml} package.
#'
#' @param cfg A `meridian_config` or `meridian_funnel_config`.
#' @param path A `.json`, `.yml`, or `.yaml` file path.
#'
#' @return `write_config()` returns `path` invisibly; `read_config()` returns a
#'   `meridian_config` or `meridian_funnel_config`.
#' @seealso [config_code()]
#' @export
#'
#' @examples
#' cfg <- meridian_config(
#'   kpi = "conversions", time = "week", geo = "region",
#'   channels = data.frame(channel = "TV", spend = "tv_spend")
#' )
#' path <- tempfile(fileext = ".json")
#' write_config(cfg, path)
#' read_config(path)
write_config <- function(cfg, path) {
  if (!inherits(cfg, c("meridian_config", "meridian_funnel_config"))) {
    cli::cli_abort("{.arg cfg} must be a {.cls meridian_config} or {.cls meridian_funnel_config}.")
  }
  if (!is_string(path)) cli::cli_abort("{.arg path} must be a file path.")
  x <- if (inherits(cfg, "meridian_funnel_config")) funnel_config_to_list(cfg) else config_to_list(cfg)
  if (identical(config_format(path), "json")) {
    txt <- jsonlite::toJSON(x, auto_unbox = TRUE, digits = NA, pretty = TRUE, null = "null")
    writeLines(txt, path, useBytes = TRUE)
  } else {
    rlang::check_installed("yaml", reason = "to write YAML configurations.")
    yaml::write_yaml(x, path, precision = 15L)
  }
  invisible(path)
}

#' @rdname write_config
#' @export
read_config <- function(path) {
  if (!is_string(path) || !file.exists(path)) cli::cli_abort("{.arg path} must be an existing file.")
  x <- if (identical(config_format(path), "json")) {
    jsonlite::fromJSON(path, simplifyVector = FALSE)
  } else {
    rlang::check_installed("yaml", reason = "to read YAML configurations.")
    yaml::read_yaml(path)
  }
  config_from_list(x)
}
