#' Prior distributions for a Meridian model
#'
#' `prior_distribution()` builds Meridian's `PriorDistribution`, the container of
#' priors used by a [model_spec()]. Supply named priors built with the
#' `prior_*()` distribution constructors; anything you omit keeps Meridian's
#' default. The most commonly customized priors are the ROI priors `roi_m`
#' (media) and `roi_rf` (reach & frequency).
#'
#' Accepted names are the fields of Meridian's `PriorDistribution`; see
#' [prior_fields()] for the full list with descriptions and defaults.
#'
#' @param ... Named priors, e.g. `roi_m = prior_lognormal(0.2, 0.9)`. Each value
#'   is a `meridian_dist` from a `prior_*()` constructor, or a Python
#'   TensorFlow-Probability distribution.
#'
#' @return A `meridian_prior` object.
#' @seealso [prior_lognormal()] and friends for the distribution constructors;
#'   [model_spec()] to attach the priors to a model configuration.
#' @export
#'
#' @examples
#' \dontrun{
#' prior_distribution(
#'   roi_m  = prior_lognormal(0.2, 0.9),
#'   roi_rf = prior_lognormal(0.2, 0.9)
#' )
#' }
prior_distribution <- function(...) {
  priors <- list(...)
  if (length(priors) && (is.null(names(priors)) || any(!nzchar(names(priors))))) {
    cli::cli_abort("Every prior passed to {.fn prior_distribution} must be named, e.g. {.code roi_m = prior_lognormal(0.2, 0.9)}.")
  }
  ensure_meridian()
  priors <- lapply(priors, as_tfd)
  spec <- do.call(meridian$model$prior_distribution$PriorDistribution, priors)
  add_class(spec, "meridian_prior")
}

# Backend-aware access to the TensorFlow-Probability distributions module.
tfd <- function() {
  ensure_meridian()
  meridian$backend$tfd
}

# Construct a tfd distribution by class name, dropping NULL arguments.
tfd_dist <- function(cls, ...) {
  args <- compact(list(...))
  # Meridian's backend precision can be float64 on JAX, while TFP otherwise
  # infers float32 from scalar parameters. Cast numeric parameters before
  # construction so the distributions match the selected Meridian backend.
  dtype <- meridian_float_dtype()
  numpy <- reticulate::import("numpy", convert = FALSE)
  numeric_args <- intersect(
    names(args),
    c("loc", "scale", "low", "high", "concentration1", "concentration0", "shift")
  )
  for (arg in numeric_args) {
    if (is.numeric(args[[arg]])) {
      args[[arg]] <- numpy$asarray(unname(args[[arg]]), dtype = dtype)
    }
  }
  do.call(tfd()[[cls]], args)
}

# ---- meridian_dist: a pure-R description of a prior distribution ----------

# Family name -> constructor name and parameter names, in constructor order.
# "ShiftedLogNormal" has no exported constructor: it only describes Meridian's
# default `ec_rf` / `ec_orf` priors (a LogNormal shifted by a constant).
dist_families <- list(
  LogNormal        = list(fn = "prior_lognormal", params = c("loc", "scale")),
  Normal           = list(fn = "prior_normal", params = c("loc", "scale")),
  HalfNormal       = list(fn = "prior_halfnormal", params = "scale"),
  TruncatedNormal  = list(fn = "prior_truncated_normal", params = c("loc", "scale", "low", "high")),
  Uniform          = list(fn = "prior_uniform", params = c("low", "high")),
  Beta             = list(fn = "prior_beta", params = c("concentration1", "concentration0")),
  Deterministic    = list(fn = "prior_deterministic", params = "loc"),
  ShiftedLogNormal = list(fn = NA_character_, params = c("loc", "scale", "shift"))
)

new_meridian_dist <- function(family, params, name = NULL, call = rlang::caller_env()) {
  spec <- dist_families[[family]]
  if (is.null(spec)) {
    cli::cli_abort("Unknown distribution family {.val {family}}.", call = call)
  }
  params <- params[spec$params]
  for (p in names(params)) {
    value <- params[[p]]
    if (!is.numeric(value) || !length(value) || anyNA(value) || any(!is.finite(value))) {
      cli::cli_abort("{.arg {p}} must be a non-empty vector of finite numbers.", call = call)
    }
    params[[p]] <- stats::setNames(as.double(value), names(value))
  }
  lens <- lengths(params)
  n <- max(lens)
  if (any(lens != 1L & lens != n)) {
    cli::cli_abort(
      "Distribution parameters must have length 1 or a common length (one value per channel).",
      call = call
    )
  }
  positive <- intersect(names(params), c("scale", "concentration1", "concentration0"))
  for (p in positive) {
    if (any(params[[p]] <= 0)) cli::cli_abort("{.arg {p}} must be greater than zero.", call = call)
  }
  if (all(c("low", "high") %in% names(params)) &&
      any(rep_len(params$low, n) >= rep_len(params$high, n))) {
    cli::cli_abort("{.arg low} must be less than {.arg high}.", call = call)
  }
  if (!is.null(name) && (!is.character(name) || length(name) != 1L)) {
    cli::cli_abort("{.arg name} must be a single string.", call = call)
  }
  structure(list(family = family, params = params, name = name), class = "meridian_dist")
}

#' Prior distribution constructors
#'
#' Describe a prior for use inside [prior_distribution()] or a
#' [meridian_config()]. The constructors return a pure-R `meridian_dist`
#' object, so priors can be printed, plotted with [plot_prior_density()],
#' summarized with [prior_density()], saved in a configuration, and turned into
#' code without starting Python. [prior_distribution()] converts them to
#' Meridian's TensorFlow-Probability distributions; call [as_tfd()] to do that
#' yourself.
#'
#' A parameter of length one applies to every channel. A vector gives one
#' value per channel, in channel order; all vector parameters must have the
#' same length. Named vectors keep their names for display; Meridian receives
#' the values in the order given.
#'
#' @param loc,scale,low,high,concentration1,concentration0 Distribution
#'   parameters (numeric). `prior_beta(a, b)` has mean `a / (a + b)`.
#' @param name Optional distribution name passed to Meridian.
#'
#' @return A `meridian_dist` object.
#' @name prior_constructors
#' @seealso [prior_distribution()], [prior_density()], [as_tfd()]
#'
#' @examples
#' prior_beta(c(3, 2), c(20, 30))
#' prior_truncated_normal(loc = 0.8, scale = 0.8, low = 0.1, high = 10)
NULL

#' @rdname prior_constructors
#' @export
prior_lognormal <- function(loc, scale, name = NULL) {
  new_meridian_dist("LogNormal", list(loc = loc, scale = scale), name)
}

#' @rdname prior_constructors
#' @export
prior_normal <- function(loc, scale, name = NULL) {
  new_meridian_dist("Normal", list(loc = loc, scale = scale), name)
}

#' @rdname prior_constructors
#' @export
prior_halfnormal <- function(scale, name = NULL) {
  new_meridian_dist("HalfNormal", list(scale = scale), name)
}

#' @rdname prior_constructors
#' @export
prior_truncated_normal <- function(loc, scale, low, high, name = NULL) {
  new_meridian_dist("TruncatedNormal", list(loc = loc, scale = scale, low = low, high = high), name)
}

#' @rdname prior_constructors
#' @export
prior_uniform <- function(low, high, name = NULL) {
  new_meridian_dist("Uniform", list(low = low, high = high), name)
}

#' @rdname prior_constructors
#' @export
prior_beta <- function(concentration1, concentration0, name = NULL) {
  new_meridian_dist("Beta", list(concentration1 = concentration1, concentration0 = concentration0), name)
}

#' @rdname prior_constructors
#' @export
prior_deterministic <- function(loc, name = NULL) {
  new_meridian_dist("Deterministic", list(loc = loc), name)
}

#' Convert a prior to a TensorFlow-Probability distribution
#'
#' Turns a `meridian_dist` from a `prior_*()` constructor into the Python
#' distribution Meridian samples from, using the active Meridian backend and
#' its float precision. Python objects are returned unchanged.
#' [prior_distribution()] calls this for you.
#'
#' @param x A `meridian_dist`, or a Python distribution.
#'
#' @return A Python TensorFlow-Probability distribution.
#' @seealso [prior_constructors]
#' @export
as_tfd <- function(x) {
  UseMethod("as_tfd")
}

#' @export
as_tfd.meridian_dist <- function(x) {
  p <- x$params
  if (identical(x$family, "ShiftedLogNormal")) {
    base <- tfd_dist("LogNormal", loc = p$loc, scale = p$scale)
    numpy <- reticulate::import("numpy", convert = FALSE)
    shift <- numpy$asarray(unname(p$shift), dtype = meridian_float_dtype())
    args <- compact(list(base, meridian$backend$bijectors$Shift(shift), name = x$name))
    return(do.call(tfd()$TransformedDistribution, args))
  }
  do.call(tfd_dist, c(list(x$family), p, list(name = x$name)))
}

#' @export
as_tfd.default <- function(x) {
  if (inherits(x, "python.builtin.object")) {
    return(x)
  }
  cli::cli_abort(
    "Can't convert {.obj_type_friendly {x}} to a distribution. Use a {.fn prior_*} constructor such as {.fn prior_lognormal}."
  )
}

#' @exportS3Method reticulate::r_to_py
r_to_py.meridian_dist <- function(x, convert = FALSE) {
  as_tfd(x)
}

# Number of components (channels) a distribution describes.
dist_length <- function(x) max(lengths(x$params))

# Parameters recycled to a common length.
dist_params <- function(x, n = dist_length(x)) {
  lapply(x$params, rep_len, length.out = n)
}

# The call that rebuilds `x`, e.g. prior_beta(c(3, 2), c(20, 30)).
dist_call <- function(x) {
  spec <- dist_families[[x$family]]
  if (is.na(spec$fn)) {
    cli::cli_abort("{.val {x$family}} priors have no {.fn prior_*} constructor.")
  }
  # Keep channel names on per-channel values: they document the mapping and
  # prior_*() accepts them. config_code() drops them after ordering by channel.
  args <- lapply(x$params, function(v) if (length(v) == 1L) unname(v) else v)
  names(args) <- NULL
  if (!is.null(x$name)) args$name <- x$name
  rlang::call2(spec$fn, !!!args)
}

#' @export
format.meridian_dist <- function(x, ...) {
  if (identical(x$family, "ShiftedLogNormal")) {
    p <- x$params
    return(sprintf(
      "LogNormal(%s, %s) shifted by %s",
      deparse_num(p$loc), deparse_num(p$scale), deparse_num(p$shift)
    ))
  }
  deparse1(dist_call(x), width.cutoff = 500L)
}

#' @export
print.meridian_dist <- function(x, ...) {
  cat("<meridian_dist> ", format(x), "\n", sep = "")
  nms <- unique(unlist(lapply(x$params, names)))
  if (length(nms)) {
    cat("Channels: ", paste(nms, collapse = ", "), "\n", sep = "")
  }
  invisible(x)
}

deparse_num <- function(x) {
  x <- unname(x)
  if (length(x) == 1L) format(x, digits = 15) else deparse1(x)
}
