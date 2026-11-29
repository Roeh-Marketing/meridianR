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
#' For a model, the table shows Meridian's broadcast priors: the priors the
#' model will actually sample from, after Meridian expands them to one per
#' channel, geo or knot and applies data-dependent rules. Two rules change the
#' prior itself:
#'
#' * For a non-revenue KPI without `revenue_per_kpi`, when every paid channel
#'   uses the default ROI prior, `roi_m` (and `roi_rf`) is replaced by a prior
#'   derived from total media contribution; see [roi_prior_from_contribution()].
#' * For a national model, the geo-level priors (`tau_g_excl_baseline`,
#'   `eta_*`, `xi_*`) are fixed at zero.
#'
#' Use `compare = TRUE` to see the configured prior next to the effective one.
#'
#' @param x A `meridian_prior` from [prior_distribution()] or a
#'   `meridian_model`. For a model, Meridian's broadcast priors are inspected.
#' @param fields Optional prior field names to include. By default all fields
#'   are returned.
#' @param compare For a model only: add the configured prior
#'   (`configured_distribution`, `configured_parameters`), whether Meridian
#'   changed it (`changed`), and a short explanation (`note`).
#'
#' @return A tibble with `parameter`, `distribution`, and `parameters` columns,
#'   plus the comparison columns when `compare = TRUE`.
#' @seealso [prior_distribution()], [model_draws()], [prior_fields()]
#' @export
#'
#' @examples
#' \dontrun{
#' prior_table(prior_distribution(roi_m = prior_lognormal(0.2, 0.9)))
#' prior_table(mmm, fields = c("roi_m", "alpha_m"), compare = TRUE)
#' }
prior_table <- function(x, fields = NULL, compare = FALSE) {
  ensure_meridian()
  if (!is.logical(compare) || length(compare) != 1L || is.na(compare)) {
    cli::cli_abort("{.arg compare} must be TRUE or FALSE.")
  }

  prior <- if (inherits(x, "meridian_model")) {
    x$prior_broadcast
  } else if (inherits(x, "meridian_prior")) {
    x
  } else {
    cli::cli_abort("{.arg x} must be a {.cls meridian_prior} or {.cls meridian_model}.")
  }
  if (compare && !inherits(x, "meridian_model")) {
    cli::cli_abort("{.arg compare = TRUE} needs a {.cls meridian_model}.")
  }

  effective <- prior_rows(prior, fields)
  if (!compare) {
    return(effective)
  }
  configured <- prior_rows(x$model_spec$prior, effective$parameter)
  changed <- vapply(seq_len(nrow(effective)), function(i) {
    !same_prior(
      configured$distribution[[i]], configured$parameters[[i]],
      effective$distribution[[i]], effective$parameters[[i]]
    )
  }, logical(1))
  effective$configured_distribution <- configured$distribution
  effective$configured_parameters <- configured$parameters
  effective$changed <- changed
  effective$note <- vapply(seq_len(nrow(effective)), function(i) {
    prior_change_note(effective$parameter[[i]], effective$distribution[[i]], changed[[i]])
  }, character(1))
  effective
}

prior_rows <- function(prior, fields = NULL) {
  py <- prior_inspection_helpers()
  available <- reticulate::py_to_r(py$prior_fields(prior))
  if (is.null(fields)) fields <- available
  if (!is.character(fields) || anyNA(fields) || any(!fields %in% available)) {
    cli::cli_abort(
      c(
        "Unknown prior field requested.",
        "i" = "Available fields include: {paste(available, collapse = ', ')}."
      ),
      call = rlang::caller_env()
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

# Same family and the same parameter values, allowing for broadcasting (a
# scalar configured value against a per-channel effective vector) and for
# float32 rounding.
same_prior <- function(family_a, params_a, family_b, params_b, tol = 1e-5) {
  if (!identical(family_a, family_b)) return(FALSE)
  if (!setequal(names(params_a), names(params_b))) return(FALSE)
  for (p in names(params_a)) {
    a <- params_a[[p]]
    b <- params_b[[p]]
    if (!is.numeric(unlist(a)) || !is.numeric(unlist(b))) {
      if (!identical(a, b)) return(FALSE)
      next
    }
    a <- as.double(unlist(a))
    b <- as.double(unlist(b))
    n <- max(length(a), length(b))
    if (!length(a) || !length(b) || n %% length(a) != 0L || n %% length(b) != 0L) return(FALSE)
    a <- rep_len(a, n)
    b <- rep_len(b, n)
    if (any(abs(a - b) > tol * pmax(1, abs(a), abs(b)))) return(FALSE)
  }
  TRUE
}

prior_change_note <- function(field, family, changed) {
  if (!changed) return("")
  if (field %in% c("roi_m", "roi_rf")) {
    return("Replaced by Meridian's total media contribution prior (non-revenue KPI without revenue_per_kpi).")
  }
  geo_fields <- c("tau_g_excl_baseline", "eta_m", "eta_rf", "eta_om", "eta_orf", "xi_c", "xi_n")
  if (field %in% geo_fields && identical(family, "Deterministic")) {
    return("Fixed at 0 because the model is national.")
  }
  "Differs from the configured prior."
}
