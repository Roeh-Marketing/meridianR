# Python helpers are created only when a prior is inspected, so loading the
# package does not initialize Python.
.prior_inspection_cache <- new.env(parent = emptyenv())

prior_inspection_helpers <- function() {
  if (is.null(.prior_inspection_cache$python)) {
    .prior_inspection_cache$python <- reticulate::py_run_string(
      paste(
        "def prior_fields(prior):",
        "    import dataclasses",
        "    return [field.name for field in dataclasses.fields(prior)]",
        "",
        "def prior_details(distribution):",
        "    import numpy as np",
        "    if type(distribution).__name__ == 'BatchBroadcast':",
        "        distribution = distribution.distribution",
        "    family = type(distribution).__name__",
        "    params = dict(distribution.parameters)",
        "    if family == 'TransformedDistribution':",
        "        base = distribution.distribution",
        "        bijector = distribution.bijector",
        "        family = type(base).__name__ + ' + ' + type(bijector).__name__",
        "        params = dict(base.parameters)",
        "        shift = getattr(bijector, 'shift', None)",
        "        if shift is not None:",
        "            params['shift'] = shift",
        "    skip = ('validate_args', 'allow_nan_stats', 'name',",
        "            'force_probs_to_zero_outside_support')",
        "    out = {'distribution': family}",
        "    for name, value in params.items():",
        "        if name in skip or value is None:",
        "            continue",
        "        try:",
        "            out[name] = np.atleast_1d(value).astype(float).tolist()",
        "        except Exception:",
        "            out[name] = '<' + type(value).__name__ + '>'",
        "    return out",
        sep = "\n"
      ),
      local = TRUE,
      convert = FALSE
    )
  }
  .prior_inspection_cache$python
}

#' Inspect a Meridian prior or model's effective priors
#'
#' Returns one row per prior field. `parameters` is a named list-column, so
#' vector-valued and channel-specific parameter values remain intact.
#'
#' @param x A `meridian_prior` from [prior_distribution()] or a
#'   `meridian_model`. For a model, Meridian's broadcast priors are inspected.
#' @param fields Optional prior field names to include. By default all fields
#'   are returned.
#'
#' @return A tibble with `parameter`, `distribution`, and `parameters` columns.
#' @seealso [prior_distribution()], [model_draws()]
#' @export
#'
#' @examples
#' \dontrun{
#' prior_table(prior_distribution(roi_m = prior_lognormal(0.2, 0.9)))
#' }
prior_table <- function(x, fields = NULL) {
  ensure_meridian()

  prior <- if (inherits(x, "meridian_model")) {
    x$prior_broadcast
  } else if (inherits(x, "meridian_prior")) {
    x
  } else {
    cli::cli_abort("{.arg x} must be a {.cls meridian_prior} or {.cls meridian_model}.")
  }

  py <- prior_inspection_helpers()
  available <- reticulate::py_to_r(py$prior_fields(prior))
  if (is.null(fields)) fields <- available
  if (!is.character(fields) || anyNA(fields) || any(!fields %in% available)) {
    cli::cli_abort(
      c(
        "Unknown prior field requested.",
        "i" = "Available fields include: {paste(available, collapse = ', ')}."
      )
    )
  }

  rows <- lapply(fields, function(field) {
    info <- reticulate::py_to_r(
      py$prior_details(reticulate::py_get_attr(prior, field))
    )
    parameters <- info[setdiff(names(info), "distribution")]
    tibble::tibble(
      parameter = field,
      distribution = info$distribution,
      parameters = list(parameters)
    )
  })
  if (!length(rows)) {
    return(tibble::tibble(
      parameter = character(), distribution = character(), parameters = list()
    ))
  }
  do.call(rbind, rows)
}
