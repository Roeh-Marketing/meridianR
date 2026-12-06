# Full-funnel (two-stage) analysis. A thin wrapper around Meridian's own
# AnalyzerFullFunnel, which the Meridian full-funnel notebook defines and
# meridianR bundles unchanged in inst/python/meridian_full_funnel.py.

full_funnel_min_version <- "2.2.0"

full_funnel_module <- function() {
  path <- system.file("python", package = "meridianR")
  reticulate::import_from_path("meridian_full_funnel", path = path, convert = FALSE)
}

check_full_funnel_version <- function(call = rlang::caller_env()) {
  version <- as.character(meridian_version())
  if (numeric_version(version) < numeric_version(full_funnel_min_version)) {
    cli::cli_abort(c(
      "Full-funnel analysis needs Meridian {full_funnel_min_version} or later; this session has {version}.",
      "i" = "Upgrade with {.run meridianR::install_meridian()}."
    ), call = call)
  }
  invisible(version)
}

#' Full-funnel analysis of a two-stage Meridian model
#'
#' Meridian's [full-funnel
#' approach](https://developers.google.com/meridian/docs/advanced-modeling/full-funnel)
#' handles a brand-health metric (such as branded search volume) that upper-
#' funnel media drive and that in turn drives the KPI. It uses two models:
#'
#' * a **Stage 1** (mediator) model per mediator, with the mediator as its KPI
#'   and the brand media as treatments;
#' * a **Stage 2** model of the KPI with all paid media, where each mediator is
#'   an `organic_media` channel with `saturation_spec` `"none"` for it.
#'
#' `full_funnel_analyzer()` combines them with Meridian's `AnalyzerFullFunnel`
#' (defined in Meridian's full-funnel notebook and bundled unchanged with
#' meridianR). For every posterior draw it takes Stage 1's incremental mediator
#' volume per geo, week and channel, rescales it to Stage 2, applies Stage 2's
#' adstock for the mediator and multiplies by Stage 2's geo-level mediator
#' coefficient: the **indirect** effect. The **remaining** effect is Stage 2's
#' own incremental outcome; **total** is their sum. Draws are paired by chain
#' and draw index, so both stages must have the same numbers of chains and
#' draws.
#'
#' The analyzer is an `Analyzer` subclass, so it can also be passed to analysis
#' functions that take an [analyzer()], where Meridian's methods use its
#' total (indirect plus remaining) incremental outcome.
#'
#' @param model The fitted Stage 2 `meridian_model`.
#' @param mediator_models A named list of fitted Stage 1 `meridian_model`s. Each
#'   name must be the Stage 2 organic-media channel for that mediator.
#'
#' @return `full_funnel_analyzer()` returns a `meridian_full_funnel_analyzer`
#'   (also a [analyzer()]).
#' @seealso [funnel_config()] to set up and script both stages,
#'   [analyzer()], [summary_metrics()]; `scripts/learn_full_funnel.R` in the
#'   source repository for a worked example on [funnel_sales].
#' @family full-funnel modelling
#' @export
#'
#' @examples
#' \dontrun{
#' ff <- full_funnel_analyzer(mmm_stage2, list(bgqv = mmm_stage1))
#' full_funnel_roi(ff)
#' }
full_funnel_analyzer <- function(model, mediator_models) {
  ensure_meridian()
  check_full_funnel_version()
  if (!inherits(model, "meridian_model")) {
    cli::cli_abort("{.arg model} must be the fitted Stage 2 {.cls meridian_model}.")
  }
  if (!is.list(mediator_models) || !length(mediator_models) ||
      is.null(names(mediator_models)) || any(!nzchar(names(mediator_models))) ||
      !all(vapply(mediator_models, inherits, logical(1), "meridian_model"))) {
    cli::cli_abort(
      "{.arg mediator_models} must be a named list of fitted Stage 1 {.cls meridian_model}s, named by mediator channel."
    )
  }
  mediators <- do.call(reticulate::dict, mediator_models)
  ff <- tryCatch(
    full_funnel_module()$AnalyzerFullFunnel(meridian = model, mediator_models = mediators),
    error = function(e) {
      cli::cli_abort("Could not set up the full-funnel analyzer.", parent = e)
    }
  )
  add_class(ff, c("meridian_full_funnel_analyzer", "meridian_analyzer"))
}

check_full_funnel_analyzer <- function(x, call = rlang::caller_env()) {
  if (!inherits(x, "meridian_full_funnel_analyzer")) {
    cli::cli_abort("{.arg analyzer} must come from {.fn full_funnel_analyzer}.", call = call)
  }
}

#' @rdname full_funnel_analyzer
#' @param analyzer A `meridian_full_funnel_analyzer`.
#' @param confidence_level Width of the credible intervals.
#' @param use_posterior Use posterior draws (the default) or prior draws? With
#'   `FALSE`, both stages need only [sample_prior()] with the same number of
#'   draws, so the decomposition shows what the priors imply before any MCMC.
#' @return `full_funnel_roi()` returns a tibble with one row per paid channel
#'   and effect (`"indirect"`, `"remaining"`, `"total"`) and the columns
#'   `mean`, `ci_lo`, and `ci_hi`. It is Meridian's `compute_roi_decomposition()`
#'   in long form: ROI is incremental outcome (revenue when `revenue_per_kpi` is
#'   available, otherwise KPI) divided by total spend, per draw. For prior draws
#'   the same ratio is computed in R from the analyzer's prior incremental
#'   outcome.
#' @export
full_funnel_roi <- function(analyzer, confidence_level = 0.9, use_posterior = TRUE) {
  check_full_funnel_analyzer(analyzer)
  check_level(confidence_level)
  if (!is_flag(use_posterior)) cli::cli_abort("{.arg use_posterior} must be TRUE or FALSE.")
  if (!use_posterior) return(full_funnel_prior_roi(analyzer, confidence_level))
  res <- tryCatch(
    reticulate::py_to_r(full_funnel_module()$compute_roi_decomposition(
      analyzer, confidence_level = confidence_level
    )),
    error = function(e) cli::cli_abort("Could not compute the full-funnel ROI.", parent = e)
  )
  res <- as.data.frame(res)
  effects <- c("indirect", "remaining", "total")
  out <- do.call(rbind, lapply(effects, function(k) {
    tibble::tibble(
      channel = as.character(res$channel),
      effect = k,
      mean = as.double(res[[paste0(k, "_roi_mean")]]),
      ci_lo = as.double(res[[paste0(k, "_roi_ci_lo")]]),
      ci_hi = as.double(res[[paste0(k, "_roi_ci_hi")]])
    )
  }))
  out$channel <- factor(out$channel, levels = unique(as.character(res$channel)))
  out <- out[order(out$channel, match(out$effect, effects)), ]
  out$channel <- as.character(out$channel)
  out
}

#' @rdname full_funnel_analyzer
#' @param effect_type `"total"`, `"indirect"` (through the mediators), or
#'   `"remaining"` (Stage 2's own effect).
#' @param use_kpi Report KPI units instead of revenue?
#' @param draws Return one row per draw instead of a summary?
#' @return `full_funnel_incremental()` returns a tibble of incremental outcome
#'   for each paid channel, summed over geos and time: `channel`, `metric`
#'   (`mean`, `median`, `ci_lo`, `ci_hi`) and `incremental_outcome`, or with
#'   `draws = TRUE` one row per `chain`, `draw` and `channel`.
#' @export
full_funnel_incremental <- function(analyzer, effect_type = c("total", "indirect", "remaining"),
                                    use_kpi = FALSE, confidence_level = 0.9, draws = FALSE,
                                    use_posterior = TRUE) {
  check_full_funnel_analyzer(analyzer)
  effect_type <- match.arg(effect_type)
  check_level(confidence_level)
  if (!is_flag(use_posterior)) cli::cli_abort("{.arg use_posterior} must be TRUE or FALSE.")
  long <- full_funnel_draws(analyzer, effect_type, use_kpi, use_posterior)
  channels <- unique(long$channel)
  if (isTRUE(draws)) return(long)
  a <- (1 - confidence_level) / 2
  do.call(rbind, lapply(channels, function(ch) {
    v <- long$incremental_outcome[long$channel == ch]
    tibble::tibble(
      channel = ch,
      metric = c("mean", "median", "ci_lo", "ci_hi"),
      incremental_outcome = c(mean(v), stats::median(v),
                              stats::quantile(v, a, names = FALSE),
                              stats::quantile(v, 1 - a, names = FALSE))
    )
  }))
}

# Incremental outcome per draw and paid channel, summed over geos and time.
full_funnel_draws <- function(analyzer, effect_type, use_kpi = FALSE, use_posterior = TRUE,
                              call = rlang::caller_env()) {
  x <- tryCatch(
    analyzer$incremental_outcome(
      effect_type = effect_type, use_kpi = use_kpi, use_posterior = use_posterior,
      include_non_paid_channels = FALSE
    ),
    error = function(e) {
      cli::cli_abort("Could not compute the full-funnel incremental outcome.", parent = e, call = call)
    }
  )
  np <- reticulate::import("numpy", convert = FALSE)
  arr <- reticulate::py_to_r(np$asarray(x)) # chain x draw x channel
  channels <- as.character(reticulate::py_to_r(analyzer$model_context$input_data$get_all_paid_channels()))
  d <- dim(arr)
  tibble::tibble(
    chain = rep(rep(seq_len(d[1]), times = d[2]), times = d[3]),
    draw = rep(rep(seq_len(d[2]), each = d[1]), times = d[3]),
    channel = rep(channels, each = d[1] * d[2]),
    incremental_outcome = as.vector(arr)
  )
}

# compute_roi_decomposition() for prior draws: incremental outcome over total
# spend per draw, summarized by the mean and an equal-tailed interval.
full_funnel_prior_roi <- function(analyzer, confidence_level) {
  np <- reticulate::import("numpy", convert = FALSE)
  spend <- reticulate::py_to_r(np$asarray(analyzer$model_context$total_spend))
  spend <- if (is.null(dim(spend))) as.double(spend) else colSums(matrix(spend, ncol = utils::tail(dim(spend), 1)))
  parts <- lapply(c(indirect = "indirect", remaining = "remaining"), function(k) {
    full_funnel_draws(analyzer, k, use_posterior = FALSE)
  })
  channels <- unique(parts$indirect$channel)
  roi <- lapply(parts, function(p) p$incremental_outcome / spend[match(p$channel, channels)])
  roi$total <- roi$indirect + roi$remaining
  a <- (1 - confidence_level) / 2
  out <- do.call(rbind, lapply(channels, function(ch) {
    i <- parts$indirect$channel == ch
    do.call(rbind, lapply(c("indirect", "remaining", "total"), function(k) {
      v <- roi[[k]][i]
      tibble::tibble(channel = ch, effect = k, mean = mean(v),
                     ci_lo = stats::quantile(v, a, names = FALSE),
                     ci_hi = stats::quantile(v, 1 - a, names = FALSE))
    }))
  }))
  out
}
