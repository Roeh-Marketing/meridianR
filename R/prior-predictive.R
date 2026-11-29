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
  groups <- tryCatch(
    reticulate::py_to_r(model$inference_data$groups()),
    error = function(e) character()
  )
  if (!"prior" %in% groups) {
    cli::cli_abort("No prior draws are available. Run {.code sample_prior(model)} first.")
  }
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
