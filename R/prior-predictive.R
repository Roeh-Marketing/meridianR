# Python converts Meridian's backend tensor to a labeled pandas table before
# reticulate sees it, avoiding eager conversion of xarray/JAX intermediates.
.prior_predictive_cache <- new.env(parent = emptyenv())

prior_predictive_helpers <- function() {
  if (is.null(.prior_predictive_cache$python)) {
    .prior_predictive_cache$python <- reticulate::py_run_string(
      paste(
        "def tidy_prior_outcome(analyzer, aggregate_geos=True, aggregate_times=False):",
        "    import numpy as np",
        "    import xarray as xr",
        "    expected = np.asarray(analyzer.expected_outcome(",
        "        use_posterior=False, aggregate_geos=False, aggregate_times=False, use_kpi=True))",
        "    context = analyzer.model_context",
        "    actual = np.asarray(context.kpi)",
        "    coords = {'chain': np.arange(expected.shape[0]), 'draw': np.arange(expected.shape[1])}",
        "    dims = ['chain', 'draw', 'geo', 'time']",
        "    geo = np.asarray(context.input_data.geo.data)",
        "    time = np.asarray(context.input_data.time.data)",
        "    if aggregate_geos:",
        "        expected = expected.sum(axis=2)",
        "        actual = actual.sum(axis=0)",
        "        dims.remove('geo')",
        "    else:",
        "        coords['geo'] = geo",
        "    if aggregate_times:",
        "        expected = expected.sum(axis=-1)",
        "        actual = actual.sum(axis=-1)",
        "        dims.remove('time')",
        "    else:",
        "        coords['time'] = time",
        "    draw_dims = [d for d in dims if d in ('geo', 'time')]",
        "    expected_da = xr.DataArray(expected, dims=dims, coords=coords, name='expected')",
        "    out = expected_da.to_dataframe().reset_index()",
        "    actual_dims = draw_dims",
        "    actual_coords = {d: coords[d] for d in actual_dims}",
        "    actual_da = xr.DataArray(actual, dims=actual_dims, coords=actual_coords, name='actual')",
        "    actual_df = actual_da.to_dataframe().reset_index()",
        "    return out.merge(actual_df, on=actual_dims, how='left') if actual_dims else out.assign(actual=float(actual))",
        "",
        "def prior_metric_draws(analyzer):",
        "    import warnings",
        "    import numpy as np",
        "    import pandas as pd",
        "    with warnings.catch_warnings():",
        "        warnings.simplefilter('ignore')",
        "        use_kpi = bool(analyzer._use_kpi(False))",
        "    data = analyzer.model_context.input_data",
        "    channels = [str(c) for c in np.asarray(data.get_all_paid_channels())]",
        "    inc = np.asarray(analyzer.incremental_outcome(",
        "        use_posterior=False, aggregate_geos=True, aggregate_times=True,",
        "        use_kpi=use_kpi, include_non_paid_channels=False), dtype=float)",
        "    expected = np.asarray(analyzer.expected_outcome(",
        "        use_posterior=False, aggregate_geos=True, aggregate_times=True,",
        "        use_kpi=use_kpi), dtype=float)",
        "    spend = np.asarray(data.get_total_spend(), dtype=float)",
        "    spend = spend.reshape(-1, spend.shape[-1]).sum(axis=0)",
        "    n_chain, n_draw, n_channel = inc.shape",
        "    draws = pd.DataFrame({",
        "        'chain': np.repeat(np.arange(n_chain), n_draw * n_channel),",
        "        'draw': np.tile(np.repeat(np.arange(n_draw), n_channel), n_chain),",
        "        'channel': np.tile(np.asarray(channels, dtype=object), n_chain * n_draw),",
        "        'incremental_outcome': inc.reshape(-1)})",
        "    return {'draws': draws, 'expected': expected.reshape(-1).tolist(),",
        "            'spend': pd.DataFrame({'channel': channels, 'spend': spend}),",
        "            'use_kpi': use_kpi}",
        sep = "\n"
      ),
      local = TRUE,
      convert = FALSE
    )
  }
  .prior_predictive_cache$python
}

#' Calculate the outcome-level prior distribution
#'
#' Evaluates Meridian's expected KPI under each sampled prior draw. This is
#' useful for checking whether the configured priors imply plausible outcomes
#' before fitting. It reports the distribution of expected outcomes; it does
#' not add observation-level likelihood noise.
#'
#' @param model A `meridian_model` with prior draws already sampled.
#' @param aggregate_geos Sum expected KPI over geographies? Defaults to `TRUE`.
#' @param aggregate_times Sum expected KPI over time? Defaults to `FALSE`.
#'
#' @return A tibble with `chain`, `draw`, optional `geo` and `time`, and the
#'   expected and observed `actual` KPI values.
#' @seealso [sample_prior()], [plot_prior_predictive()]
#' @export
prior_predictive <- function(model, aggregate_geos = TRUE, aggregate_times = FALSE) {
  ensure_meridian()
  if (!inherits(model, "meridian_model")) {
    cli::cli_abort("{.arg model} must be a {.cls meridian_model}.")
  }
  if (!is.logical(aggregate_geos) || length(aggregate_geos) != 1L || is.na(aggregate_geos) ||
      !is.logical(aggregate_times) || length(aggregate_times) != 1L || is.na(aggregate_times)) {
    cli::cli_abort("{.arg aggregate_geos} and {.arg aggregate_times} must be single TRUE/FALSE values.")
  }
  check_prior_draws(model)
  out <- tryCatch(
    reticulate::py_to_r(prior_predictive_helpers()$tidy_prior_outcome(
      new_analyzer(model), aggregate_geos, aggregate_times
    )),
    error = function(e) {
      cli::cli_abort("Could not calculate the prior expected outcome.", parent = e)
    }
  )
  tibble::as_tibble(out)
}

check_prior_draws <- function(model, call = rlang::caller_env()) {
  groups <- tryCatch(
    reticulate::py_to_r(model$inference_data$groups()),
    error = function(e) character()
  )
  if (!"prior" %in% groups) {
    cli::cli_abort("No prior draws are available. Run {.code sample_prior(model)} first.", call = call)
  }
  invisible(TRUE)
}

#' Prior-implied ROI and contribution by channel
#'
#' Summarizes what the sampled priors imply for each paid channel's ROI and
#' share of the KPI, before any MCMC. It uses Meridian's own calculations with
#' prior draws only, so it works with every supported Meridian release
#' (`summary_metrics(include_posterior = FALSE)` needs Meridian 2.2 or later).
#'
#' Definitions follow Meridian's `summary_metrics()`:
#'
#' * `incremental_outcome`: the KPI (or revenue, when `revenue_per_kpi` is
#'   available) attributed to the channel, summed over geos and time.
#' * `roi`: incremental outcome divided by the channel's total spend.
#' * `pct_of_contribution`: incremental outcome as a percentage of the mean
#'   prior expected outcome.
#'
#' The `"All Channels"` row adds the paid channels together.
#'
#' @param model A `meridian_model` with prior draws, from [sample_prior()].
#' @param confidence_level Width of the central interval.
#' @param draws Return one row per prior draw instead of a summary?
#'
#' @return With `draws = FALSE`, a tibble with `channel`, `metric` (`mean`,
#'   `median`, `ci_lo`, `ci_hi`), `distribution` (`"prior"`), `spend`,
#'   `incremental_outcome`, `roi`, and `pct_of_contribution`. With
#'   `draws = TRUE`, one row per chain, draw and channel with the same value
#'   columns.
#' @seealso [sample_prior()], [prior_predictive()], [summary_metrics()]
#' @export
#'
#' @examples
#' \dontrun{
#' sample_prior(mmm, n_draws = 500, seed = 2025)
#' prior_metrics(mmm)
#' }
prior_metrics <- function(model, confidence_level = 0.9, draws = FALSE) {
  ensure_meridian()
  if (!inherits(model, "meridian_model")) {
    cli::cli_abort("{.arg model} must be a {.cls meridian_model}.")
  }
  check_level(confidence_level)
  check_prior_draws(model)
  res <- tryCatch(
    reticulate::py_to_r(prior_predictive_helpers()$prior_metric_draws(new_analyzer(model))),
    error = function(e) {
      cli::cli_abort("Could not calculate prior ROI and contribution.", parent = e)
    }
  )
  d <- tibble::as_tibble(res$draws)
  spend <- tibble::as_tibble(res$spend)
  channels <- spend$channel
  mean_expected <- mean(unlist(res$expected))

  d$spend <- spend$spend[match(d$channel, channels)]
  total <- stats::aggregate(
    cbind(incremental_outcome = d$incremental_outcome, spend = d$spend),
    by = list(chain = d$chain, draw = d$draw), FUN = sum
  )
  total$channel <- "All Channels"
  d <- rbind(d[c("chain", "draw", "channel", "incremental_outcome", "spend")],
             tibble::as_tibble(total[c("chain", "draw", "channel", "incremental_outcome", "spend")]))
  d$roi <- d$incremental_outcome / d$spend
  d$pct_of_contribution <- d$incremental_outcome / mean_expected * 100
  d$channel <- factor(d$channel, levels = c(channels, "All Channels"))
  d <- d[order(d$channel, d$chain, d$draw), ]
  d$channel <- as.character(d$channel)
  if (isTRUE(draws)) {
    return(tibble::as_tibble(d))
  }

  a <- (1 - confidence_level) / 2
  stats_of <- function(x) c(mean = mean(x), median = stats::median(x),
                            ci_lo = stats::quantile(x, a, names = FALSE),
                            ci_hi = stats::quantile(x, 1 - a, names = FALSE))
  out <- do.call(rbind, lapply(c(channels, "All Channels"), function(ch) {
    x <- d[d$channel == ch, ]
    tibble::tibble(
      channel = ch,
      metric = c("mean", "median", "ci_lo", "ci_hi"),
      distribution = "prior",
      spend = x$spend[[1]],
      incremental_outcome = unname(stats_of(x$incremental_outcome)),
      roi = unname(stats_of(x$roi)),
      pct_of_contribution = unname(stats_of(x$pct_of_contribution))
    )
  }))
  out
}
