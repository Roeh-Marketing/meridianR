# Causal maps (DAGs) for choosing what an MMM conditions on. A DAG states the
# causal assumptions; dagitty then says whether the regressors a Meridian
# model includes identify each channel's effect: confounders in, mediators and
# colliders out. Pure R (dagitty); no Python.

check_dagitty <- function(call = rlang::caller_env()) {
  rlang::check_installed("dagitty", reason = "to build and check causal maps.", call = call)
}

# Syntactic node names for labels such as "Paid search".
dag_names <- function(x) {
  x <- as.character(x)
  stats::setNames(make.names(x), x)
}

# Edges from dagify()-style formulas: `y ~ a + b` means a -> y and b -> y.
formula_edges <- function(formulas, call = rlang::caller_env()) {
  rows <- lapply(formulas, function(f) {
    if (!inherits(f, "formula") || length(f) != 3L) {
      cli::cli_abort("Each assumption in {.arg ...} must be a two-sided formula such as {.code search ~ brand_interest}.",
                     call = call)
    }
    to <- all.vars(f[[2]])
    from <- all.vars(f[[3]])
    if (length(to) != 1L || !length(from)) {
      cli::cli_abort("{.code {deparse1(f)}} must have one node on the left and at least one on the right.", call = call)
    }
    data.frame(from = from, to = to, stringsAsFactors = FALSE)
  })
  if (!length(rows)) return(data.frame(from = character(), to = character()))
  do.call(rbind, rows)
}

dag_from_edges <- function(edges, nodes, latent = character()) {
  edges <- unique(edges)
  lines <- c(
    vapply(nodes, function(n) if (n %in% latent) paste0(n, " [latent]") else n, character(1)),
    paste(edges$from, "->", edges$to)
  )
  dagitty::dagitty(paste0("dag {\n", paste(lines, collapse = "\n"), "\n}"))
}

#' Causal maps for choosing MMM controls
#'
#' A causal map (a directed acyclic graph, or DAG) writes down which variables
#' cause which. It answers a question every marketing mix model raises: which
#' variables should the model condition on? Confounders, which drive both a
#' channel and the KPI, belong in the model. Mediators (on the path from a
#' channel to the KPI) and colliders (caused by both) do not, because
#' conditioning on them biases the channel's effect.
#'
#' `mmm_dag()` builds the DAG for a model: the edges every MMM implies (each
#' channel and control affects the KPI, time trend and seasonality affect the
#' KPI) plus the assumptions only you know, given as formulas. It returns a
#' [dagitty][dagitty::dagitty] object, so `dagitty::adjustmentSets()`,
#' `dagitty::localTests()` and `ggdag::ggdag()` work on it directly.
#'
#' `check_controls()` then asks, channel by channel, whether the regressors the
#' model actually includes identify that channel's effect. A Meridian model is
#' one regression, so for each channel it conditions on every other channel,
#' the controls, organic media and the time baseline (knots and geo
#' intercepts). For a [funnel_config()] each stage is checked: Stage 1 for the
#' upper-funnel channels' total effect on the mediator, Stage 2 for the other
#' channels' total effect and the Stage 1 channels' direct effect on the KPI
#' (the "remaining" part of the full-funnel split).
#'
#' A DAG is an assumption, not a finding. Its testable implications can be
#' checked against data with `dagitty::localTests()`.
#'
#' @param cfg Optional [meridian_config()] or [funnel_config()] supplying the
#'   KPI, channels, controls, organic media and, for a full funnel, the mediator
#'   and Stage 1 channels and controls.
#' @param ... Two-sided formulas with your causal assumptions, in the style of
#'   `ggdag::dagify()`: `Search ~ brand_interest + generic_gqv` adds the edges
#'   `brand_interest -> Search` and `generic_gqv -> Search`. Use node names:
#'   channel labels, column names, `time`, or names for unobserved causes.
#' @param kpi,channels,controls,organic Node names used when `cfg` is not given
#'   (or to override it): the KPI, paid channels, controls and organic media.
#' @param mediator,mediator_channels,mediator_controls For a full funnel: the
#'   mediator, the channels that drive it, and Stage 1's controls.
#' @param latent Names of unobserved nodes, such as `"brand_interest"`.
#' @param time Add a `time` node for trend and seasonality, which Meridian's
#'   baseline absorbs and every model conditions on? Add edges such as
#'   `TV ~ time` when spend follows the season.
#'
#' @return `mmm_dag()` returns a `dagitty` object carrying the model's roles.
#'   `check_controls()` returns a tibble with one row per stage and channel:
#'   `stage` (`"single"`, `"mediator"` or `"kpi"`), `channel`, `outcome`,
#'   `effect` (`"total"` or `"direct"`), `valid`, `bad_controls` (conditioned
#'   variables that bias the effect: mediators, colliders, or descendants of the
#'   outcome), `missing` (what the smallest valid adjustment set adds), and a
#'   plain-language `note`.
#' @seealso [funnel_config()], [as_meridian_input()]; `dagitty::adjustmentSets()`
#'   and `ggdag::ggdag()` for exploring the map.
#' @family causal maps
#' @export
#'
#' @examplesIf requireNamespace("dagitty", quietly = TRUE)
#' # sales: TV and Search spend follow the season, and price only affects the KPI.
#' dag <- mmm_dag(
#'   kpi = "conversions", channels = c("TV", "Search"), controls = "price_index",
#'   TV ~ time, Search ~ time
#' )
#' check_controls(dag)
#'
#' # Without the time baseline the season confounds both channels.
#' check_controls(mmm_dag(kpi = "conversions", channels = c("TV", "Search"),
#'                        TV ~ season, Search ~ season, conversions ~ season,
#'                        latent = "season", time = FALSE))
#'
#' # A post-treatment variable is a bad control.
#' check_controls(mmm_dag(kpi = "conversions", channels = "TV", controls = "site_visits",
#'                        site_visits ~ TV))
mmm_dag <- function(cfg = NULL, ..., kpi = NULL, channels = NULL, controls = NULL, organic = NULL,
                    mediator = NULL, mediator_channels = NULL, mediator_controls = NULL,
                    latent = NULL, time = TRUE) {
  check_dagitty()
  assumptions <- list(...)
  # A formula in the first position is an assumption, not a configuration.
  if (inherits(cfg, "formula")) {
    assumptions <- c(list(cfg), assumptions)
    cfg <- NULL
  }
  if (!is_flag(time)) cli::cli_abort("{.arg time} must be TRUE or FALSE.")
  if (inherits(cfg, "meridian_funnel_config")) {
    kpi <- kpi %||% cfg$data$kpi
    channels <- channels %||% cfg$channels$channel
    controls <- controls %||% cfg$data$controls
    mediator <- mediator %||% cfg$mediator
    mediator_channels <- mediator_channels %||% cfg$mediator_channels
    mediator_controls <- mediator_controls %||% cfg$data$mediator_controls
  } else if (inherits(cfg, "meridian_config")) {
    kpi <- kpi %||% cfg$data$kpi
    channels <- channels %||% cfg$channels$channel
    controls <- controls %||% cfg$data$controls
    organic <- organic %||% cfg$organic_media
  } else if (!is.null(cfg)) {
    cli::cli_abort("{.arg cfg} must be a {.cls meridian_config}, a {.cls meridian_funnel_config}, or NULL.")
  }
  if (!is_string(kpi)) cli::cli_abort("Supply {.arg kpi} (or a {.arg cfg}).")
  if (!length(channels)) cli::cli_abort("Supply {.arg channels} (or a {.arg cfg}).")
  if (!is.null(mediator) && !length(mediator_channels)) mediator_channels <- channels

  labels <- unique(c(kpi, channels, controls, organic, mediator, mediator_channels, mediator_controls))
  map <- dag_names(labels)
  renamed <- map[names(map) != map]
  if (length(renamed)) {
    cli::cli_inform(c("i" = "Node names must be syntactic; renamed {.val {names(renamed)}} to {.val {unname(renamed)}}."))
  }
  nm <- function(x) if (length(x)) unname(map[as.character(x)]) else character()
  roles <- list(
    kpi = nm(kpi), channels = nm(channels), controls = nm(controls), organic = nm(organic),
    mediator = nm(mediator), mediator_channels = nm(mediator_channels),
    mediator_controls = nm(mediator_controls), time = time, labels = map
  )

  edge <- function(from, to) if (length(from)) data.frame(from = from, to = to, stringsAsFactors = FALSE)
  edges <- rbind(
    edge(roles$channels, roles$kpi),
    edge(setdiff(roles$controls, roles$mediator), roles$kpi),
    edge(roles$organic, roles$kpi),
    if (length(roles$mediator)) rbind(
      edge(roles$mediator, roles$kpi),
      edge(roles$mediator_channels, roles$mediator),
      edge(roles$mediator_controls, roles$mediator)
    ),
    if (time) rbind(edge("time", roles$kpi), if (length(roles$mediator)) edge("time", roles$mediator)),
    formula_edges(assumptions)
  )
  latent <- as.character(latent %||% character())
  nodes <- unique(c(roles$kpi, roles$channels, roles$controls, roles$organic, roles$mediator,
                    roles$mediator_controls, if (time) "time", edges$from, edges$to, latent))
  dag <- tryCatch(dag_from_edges(edges, nodes, latent), error = function(e) {
    cli::cli_abort("Could not build the causal map.", parent = e)
  })
  if (!dagitty::isAcyclic(dag)) cli::cli_abort("The causal map has a cycle; a DAG must be acyclic.")
  attr(dag, "meridian_roles") <- roles
  dag
}

# Is the effect of x on y identified by conditioning on z?
dag_check_one <- function(dag, x, y, z, effect = c("total", "direct")) {
  effect <- match.arg(effect)
  latent <- dagitty::latents(dag)
  z <- setdiff(z, c(x, y))
  if (effect == "total") {
    valid <- isTRUE(dagitty::isAdjustmentSet(dag, z, exposure = x, outcome = y))
    # Nodes on causal paths from x to y (other than x), and their descendants,
    # must not be conditioned on: mediators and descendants of them, such as
    # colliders of x and y.
    on_path <- setdiff(intersect(dagitty::descendants(dag, x), c(dagitty::ancestors(dag, y), y)), x)
    forbidden <- unique(unlist(lapply(on_path, function(v) dagitty::descendants(dag, v))))
  } else {
    forbidden <- dagitty::descendants(dag, y)
    e <- as.data.frame(dagitty::edges(dag))
    e <- e[!(e$v == x & e$w == y), c("v", "w")]
    names(e) <- c("from", "to")
    g0 <- dag_from_edges(e, names(dag), latent)
    valid <- !length(intersect(z, forbidden)) && isTRUE(dagitty::dseparated(g0, x, y, z))
  }
  bad <- intersect(z, forbidden)
  sets <- tryCatch(dagitty::adjustmentSets(dag, exposure = x, outcome = y, type = "minimal", effect = effect),
                   error = function(e) list())
  missing <- character()
  note <- if (valid) "ok"
  if (!valid) {
    if (length(sets)) {
      adds <- lapply(sets, function(s) setdiff(as.character(s), z))
      missing <- adds[[which.min(lengths(adds))]]
    }
    note <- paste(c(
      if (length(bad)) sprintf("conditions on %s, which %s", paste(bad, collapse = ", "),
                               if (effect == "total") "the effect runs through (or a collider of it)" else "the outcome causes"),
      if (length(missing)) sprintf("add %s to block a back-door path", paste(missing, collapse = ", ")),
      if (!length(sets)) "no adjustment with observed variables identifies it (an open path runs through a latent variable)"
    ), collapse = "; ")
  }
  tibble::tibble(channel = x, outcome = y, effect = effect, valid = valid,
                 bad_controls = paste(bad, collapse = ", "),
                 missing = paste(missing, collapse = ", "), note = note)
}

#' @rdname mmm_dag
#' @param dag A causal map from `mmm_dag()`.
#' @export
check_controls <- function(dag, cfg = NULL, controls = NULL) {
  check_dagitty()
  roles <- attr(dag, "meridian_roles")
  if (is.null(roles)) cli::cli_abort("{.arg dag} must come from {.fn mmm_dag}.")
  if (!is.null(cfg)) {
    from_cfg <- attr(mmm_dag(cfg, time = roles$time), "meridian_roles")
    roles[c("kpi", "channels", "controls", "organic", "mediator", "mediator_channels", "mediator_controls")] <-
      from_cfg[c("kpi", "channels", "controls", "organic", "mediator", "mediator_channels", "mediator_controls")]
  }
  if (!is.null(controls)) roles$controls <- unname(dag_names(controls)[as.character(controls)])
  missing_nodes <- setdiff(unlist(roles[c("kpi", "channels", "controls", "organic", "mediator")]), names(dag))
  if (length(missing_nodes)) {
    cli::cli_abort("The causal map has no node for {.val {missing_nodes}}.")
  }
  base <- if (isTRUE(roles$time)) "time"
  rows <- list()
  if (length(roles$mediator)) {
    for (ch in roles$mediator_channels) {
      z <- c(setdiff(roles$mediator_channels, ch), roles$mediator_controls, base)
      rows[[length(rows) + 1L]] <- cbind(stage = "mediator", dag_check_one(dag, ch, roles$mediator, z, "total"))
    }
    for (ch in roles$channels) {
      z <- c(setdiff(roles$channels, ch), roles$controls, roles$organic, roles$mediator, base)
      eff <- if (ch %in% roles$mediator_channels) "direct" else "total"
      rows[[length(rows) + 1L]] <- cbind(stage = "kpi", dag_check_one(dag, ch, roles$kpi, z, eff))
    }
  } else {
    for (ch in roles$channels) {
      z <- c(setdiff(roles$channels, ch), roles$controls, roles$organic, base)
      rows[[length(rows) + 1L]] <- cbind(stage = "single", dag_check_one(dag, ch, roles$kpi, z, "total"))
    }
  }
  tibble::as_tibble(do.call(rbind, rows))
}
