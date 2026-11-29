# Pure-R prior maths: no Python is needed for anything in this file.

# ---- Meridian's prior fields ------------------------------------------------

prior_field_table <- function() {
  ln_shift <- new_meridian_dist("ShiftedLogNormal", list(loc = 0.7, scale = 0.4, shift = 0.1))
  rows <- list(
    list("knot_values", "baseline", "baseline", "real", prior_normal(0, 5),
         "Time-varying baseline (spline knot values), scaled KPI"),
    list("tau_g_excl_baseline", "geo", "intercept", "real", prior_normal(0, 5),
         "Geo intercepts relative to the baseline geo, scaled KPI"),
    list("beta_m", "paid_media", "coefficient", "positive", prior_halfnormal(5),
         "Raw media coefficient (media_prior_type = \"coefficient\")"),
    list("beta_rf", "paid_rf", "coefficient", "positive", prior_halfnormal(5),
         "Raw reach-and-frequency coefficient (rf_prior_type = \"coefficient\")"),
    list("beta_om", "organic_media", "coefficient", "positive", prior_halfnormal(5),
         "Raw organic media coefficient"),
    list("beta_orf", "organic_rf", "coefficient", "positive", prior_halfnormal(5),
         "Raw organic reach-and-frequency coefficient"),
    list("eta_m", "paid_media", "geo_variation", "positive", prior_halfnormal(1),
         "Geo-to-geo variation of the media effect"),
    list("eta_rf", "paid_rf", "geo_variation", "positive", prior_halfnormal(1),
         "Geo-to-geo variation of the reach-and-frequency effect"),
    list("eta_om", "organic_media", "geo_variation", "positive", prior_halfnormal(1),
         "Geo-to-geo variation of the organic media effect"),
    list("eta_orf", "organic_rf", "geo_variation", "positive", prior_halfnormal(1),
         "Geo-to-geo variation of the organic reach-and-frequency effect"),
    list("gamma_c", "controls", "effect", "real", prior_normal(0, 5),
         "Control-variable effects, scaled KPI"),
    list("gamma_n", "non_media", "effect", "real", prior_normal(0, 5),
         "Non-media treatment effects, scaled KPI"),
    list("xi_c", "controls", "geo_variation", "positive", prior_halfnormal(5),
         "Geo-to-geo variation of control effects"),
    list("xi_n", "non_media", "geo_variation", "positive", prior_halfnormal(5),
         "Geo-to-geo variation of non-media treatment effects"),
    list("alpha_m", "paid_media", "adstock", "unit", prior_uniform(0, 1),
         "Adstock decay rate; higher means longer carryover"),
    list("alpha_rf", "paid_rf", "adstock", "unit", prior_uniform(0, 1),
         "Adstock decay rate for reach and frequency"),
    list("alpha_om", "organic_media", "adstock", "unit", prior_uniform(0, 1),
         "Adstock decay rate for organic media"),
    list("alpha_orf", "organic_rf", "adstock", "unit", prior_uniform(0, 1),
         "Adstock decay rate for organic reach and frequency"),
    list("ec_m", "paid_media", "hill_ec", "positive", prior_truncated_normal(0.8, 0.8, 0.1, 10),
         "Hill half-saturation point, in channel-median media units"),
    list("ec_rf", "paid_rf", "hill_ec", "positive", ln_shift,
         "Hill half-saturation point for reach and frequency"),
    list("ec_om", "organic_media", "hill_ec", "positive", prior_truncated_normal(0.8, 0.8, 0.1, 10),
         "Hill half-saturation point for organic media"),
    list("ec_orf", "organic_rf", "hill_ec", "positive", ln_shift,
         "Hill half-saturation point for organic reach and frequency"),
    list("slope_m", "paid_media", "hill_slope", "positive", prior_deterministic(1),
         "Hill slope; fixed at 1 by default (concave curves)"),
    list("slope_rf", "paid_rf", "hill_slope", "positive", prior_lognormal(0.7, 0.4),
         "Hill slope for reach and frequency"),
    list("slope_om", "organic_media", "hill_slope", "positive", prior_deterministic(1),
         "Hill slope for organic media"),
    list("slope_orf", "organic_rf", "hill_slope", "positive", prior_lognormal(0.7, 0.4),
         "Hill slope for organic reach and frequency"),
    list("sigma", "noise", "noise", "positive", prior_halfnormal(5),
         "Residual noise, scaled KPI"),
    list("roi_m", "paid_media", "roi", "positive", prior_lognormal(0.2, 0.9),
         "Return on investment (media_prior_type = \"roi\", the default)"),
    list("roi_rf", "paid_rf", "roi", "positive", prior_lognormal(0.2, 0.9),
         "Return on investment for reach and frequency"),
    list("mroi_m", "paid_media", "mroi", "positive", prior_lognormal(0, 0.5),
         "Marginal ROI (media_prior_type = \"mroi\")"),
    list("mroi_rf", "paid_rf", "mroi", "positive", prior_lognormal(0, 0.5),
         "Marginal ROI for reach and frequency"),
    list("contribution_m", "paid_media", "contribution", "unit", prior_beta(1, 99),
         "Share of the KPI driven by the channel (media_prior_type = \"contribution\")"),
    list("contribution_rf", "paid_rf", "contribution", "unit", prior_beta(1, 99),
         "Share of the KPI driven by the reach-and-frequency channel"),
    list("contribution_om", "organic_media", "contribution", "unit", prior_beta(1, 99),
         "Share of the KPI driven by the organic channel"),
    list("contribution_orf", "organic_rf", "contribution", "unit", prior_beta(1, 99),
         "Share of the KPI driven by the organic reach-and-frequency channel"),
    list("contribution_n", "non_media", "contribution", "signed_unit",
         prior_truncated_normal(0, 0.1, -1, 1),
         "Share of the KPI from a non-media treatment")
  )
  tibble::tibble(
    field = vapply(rows, `[[`, character(1), 1L),
    channel_type = vapply(rows, `[[`, character(1), 2L),
    role = vapply(rows, `[[`, character(1), 3L),
    support = vapply(rows, `[[`, character(1), 4L),
    default = lapply(rows, `[[`, 5L),
    description = vapply(rows, `[[`, character(1), 6L)
  )
}

#' Meridian's prior fields and their defaults
#'
#' Lists the fields of Meridian's `PriorDistribution`, as accepted by
#' [prior_distribution()], with what each one controls and Meridian's default
#' prior. The defaults are identical across the supported Meridian releases
#' (1.7.1 to 2.2.1). No Python is needed.
#'
#' Suffixes name the channel type: `_m` paid media, `_rf` paid reach and
#' frequency, `_om` organic media, `_orf` organic reach and frequency, `_c`
#' controls, `_n` non-media treatments.
#'
#' @return A tibble with `field`, `channel_type`, `role` (for example `"roi"`,
#'   `"contribution"`, `"adstock"`, `"hill_ec"`), `support` (`"positive"`,
#'   `"unit"` for 0 to 1, `"signed_unit"` for -1 to 1, or `"real"`), `default`
#'   (a list-column of `meridian_dist`), and `description`.
#' @seealso [prior_distribution()], [prior_density()]
#' @export
#'
#' @examples
#' fields <- prior_fields()
#' fields[fields$channel_type == "paid_media", c("field", "role", "description")]
#' fields$default[[which(fields$field == "ec_m")]]
prior_fields <- function() {
  prior_field_table()
}

default_prior <- function(field) {
  tab <- prior_field_table()
  i <- match(field, tab$field)
  if (is.na(i)) NULL else tab$default[[i]]
}

# ---- Densities, quantiles, and draws ----------------------------------------

dist_quantile <- function(dist, p, j = 1L) {
  par <- lapply(dist_params(dist), `[[`, j)
  switch(dist$family,
    LogNormal = stats::qlnorm(p, par$loc, par$scale),
    Normal = stats::qnorm(p, par$loc, par$scale),
    HalfNormal = par$scale * stats::qnorm((1 + p) / 2),
    TruncatedNormal = {
      a <- stats::pnorm(par$low, par$loc, par$scale)
      b <- stats::pnorm(par$high, par$loc, par$scale)
      stats::qnorm(a + p * (b - a), par$loc, par$scale)
    },
    Uniform = stats::qunif(p, par$low, par$high),
    Beta = stats::qbeta(p, par$concentration1, par$concentration0),
    Deterministic = rep(par$loc, length(p)),
    ShiftedLogNormal = par$shift + stats::qlnorm(p, par$loc, par$scale)
  )
}

dist_pdf <- function(dist, x, j = 1L) {
  par <- lapply(dist_params(dist), `[[`, j)
  switch(dist$family,
    LogNormal = stats::dlnorm(x, par$loc, par$scale),
    Normal = stats::dnorm(x, par$loc, par$scale),
    HalfNormal = ifelse(x < 0, 0, 2 * stats::dnorm(x, 0, par$scale)),
    TruncatedNormal = {
      z <- stats::pnorm(par$high, par$loc, par$scale) - stats::pnorm(par$low, par$loc, par$scale)
      ifelse(x < par$low | x > par$high, 0, stats::dnorm(x, par$loc, par$scale) / z)
    },
    Uniform = stats::dunif(x, par$low, par$high),
    Beta = stats::dbeta(x, par$concentration1, par$concentration0),
    Deterministic = rep(NA_real_, length(x)),
    ShiftedLogNormal = stats::dlnorm(x - par$shift, par$loc, par$scale)
  )
}

# n draws for each component: an n x k matrix.
dist_draws <- function(dist, n, k = dist_length(dist)) {
  vapply(seq_len(k), function(j) {
    jj <- if (dist_length(dist) == 1L) 1L else j
    par <- lapply(dist_params(dist), `[[`, jj)
    switch(dist$family,
      LogNormal = stats::rlnorm(n, par$loc, par$scale),
      Normal = stats::rnorm(n, par$loc, par$scale),
      HalfNormal = abs(stats::rnorm(n, 0, par$scale)),
      Uniform = stats::runif(n, par$low, par$high),
      Beta = stats::rbeta(n, par$concentration1, par$concentration0),
      Deterministic = rep(par$loc, n),
      dist_quantile(dist, stats::runif(n), jj)
    )
  }, numeric(n))
}

# A sensible plotting grid for component j.
dist_grid <- function(dist, j = 1L, n = 400L) {
  par <- lapply(dist_params(dist), `[[`, j)
  q <- function(p) dist_quantile(dist, p, j)
  range <- switch(dist$family,
    LogNormal = c(0, q(0.995)),
    Normal = par$loc + c(-4, 4) * par$scale,
    HalfNormal = c(0, 3.5 * par$scale),
    TruncatedNormal = c(max(par$low, par$loc - 4 * par$scale), min(par$high, par$loc + 4 * par$scale)),
    Uniform = c(par$low, par$high),
    Beta = {
      lo <- if (par$concentration1 >= 1) 0 else q(0.001)
      hi <- q(0.999)
      if (hi > 0.95 && par$concentration0 >= 1) hi <- 1
      c(lo, hi)
    },
    ShiftedLogNormal = c(par$shift, q(0.995)),
    Deterministic = c(par$loc, par$loc)
  )
  if (identical(dist$family, "Deterministic")) return(par$loc)
  seq(range[1], range[2], length.out = n)
}

# Component labels: explicit `channels`, else names of a named parameter
# vector, else "all" for a shared prior, else the component index.
dist_channels <- function(dist, channels = NULL, k = dist_length(dist)) {
  if (!is.null(channels)) {
    if (length(channels) != k && k != 1L) {
      cli::cli_abort("{.arg channels} must have one label per prior component ({k}).")
    }
    return(if (k == 1L) rep("all", 1L) else as.character(channels))
  }
  nms <- unlist(lapply(dist$params, function(p) if (length(p) == k) names(p)), use.names = FALSE)
  if (k > 1L && length(nms) >= k && all(nzchar(nms[seq_len(k)]))) return(nms[seq_len(k)])
  if (k == 1L) "all" else as.character(seq_len(k))
}

# Normalize prior_density() / plot_prior_density() input to a named list of
# meridian_dist objects.
as_dist_list <- function(x, call = rlang::caller_env()) {
  if (inherits(x, "meridian_dist")) {
    return(list(prior = x))
  }
  if (is.data.frame(x) && all(c("parameter", "distribution", "parameters") %in% names(x))) {
    out <- lapply(seq_len(nrow(x)), function(i) {
      dist_from_details(x$distribution[[i]], x$parameters[[i]])
    })
    names(out) <- x$parameter
    keep <- !vapply(out, is.null, logical(1))
    if (any(!keep)) {
      cli::cli_warn("Skipped priors with unsupported families: {.val {names(out)[!keep]}}.")
    }
    return(out[keep])
  }
  if (is.list(x) && length(x) && all(vapply(x, inherits, logical(1), "meridian_dist"))) {
    if (is.null(names(x)) || any(!nzchar(names(x)))) {
      cli::cli_abort("A list of priors must be named, e.g. {.code list(alpha_m = prior_beta(1, 3))}.", call = call)
    }
    return(x)
  }
  cli::cli_abort(
    "{.arg prior} must be a {.cls meridian_dist}, a named list of them, or a {.fn prior_table} result.",
    call = call
  )
}

# Build a meridian_dist from prior_table()'s distribution name and parameters.
dist_from_details <- function(distribution, parameters) {
  family <- switch(distribution,
    "LogNormal + Shift" = "ShiftedLogNormal",
    distribution
  )
  spec <- dist_families[[family]]
  if (is.null(spec) || !all(spec$params %in% names(parameters))) {
    return(NULL)
  }
  params <- lapply(parameters[spec$params], function(v) as.double(unlist(v)))
  tryCatch(new_meridian_dist(family, params), error = function(e) NULL)
}

#' Prior densities
#'
#' Evaluates the density of one or more priors on a grid, using R's own
#' distribution functions, so no Python is needed. Per-channel priors give one
#' curve per channel. Deterministic priors are point masses: they have one row
#' with `point_mass = TRUE` and `density = NA`.
#'
#' @param prior A `meridian_dist`, a named list of them (names are prior fields
#'   such as `"alpha_m"`), or the result of [prior_table()].
#' @param x Optional numeric grid used for every curve. By default each curve
#'   gets a grid covering most of its mass.
#' @param n Number of grid points for the default grid.
#' @param channels Optional channel labels for per-channel priors.
#'
#' @return A tibble with `parameter`, `channel`, `distribution`, `x`,
#'   `density`, and `point_mass`.
#' @seealso [plot_prior_density()], [prior_fields()]
#' @export
#'
#' @examples
#' d <- prior_density(prior_beta(c(3, 2), c(20, 30)), channels = c("TV", "Search"))
#' head(d)
#' prior_density(list(alpha_m = prior_beta(1, 3), ec_m = prior_truncated_normal(0.8, 0.8, 0.1, 10)))
prior_density <- function(prior, x = NULL, n = 400L, channels = NULL) {
  priors <- as_dist_list(prior)
  if (!is.null(x) && (!is.numeric(x) || anyNA(x))) {
    cli::cli_abort("{.arg x} must be a numeric vector.")
  }
  rows <- lapply(names(priors), function(field) {
    dist <- priors[[field]]
    k <- dist_length(dist)
    labels <- dist_channels(dist, channels, k)
    do.call(rbind, lapply(seq_len(k), function(j) {
      grid <- if (is.null(x) || identical(dist$family, "Deterministic")) dist_grid(dist, j, n) else x
      tibble::tibble(
        parameter = field,
        channel = labels[[j]],
        distribution = dist$family,
        x = grid,
        density = dist_pdf(dist, grid, j),
        point_mass = identical(dist$family, "Deterministic")
      )
    }))
  })
  do.call(rbind, rows)
}

# Median, mean and a central interval for each component of a prior.
prior_summary <- function(dist, level = 0.9, channels = NULL) {
  k <- dist_length(dist)
  labels <- dist_channels(dist, channels, k)
  a <- (1 - level) / 2
  tibble::tibble(
    channel = labels,
    median = vapply(seq_len(k), function(j) dist_quantile(dist, 0.5, j), numeric(1)),
    lower = vapply(seq_len(k), function(j) dist_quantile(dist, a, j), numeric(1)),
    upper = vapply(seq_len(k), function(j) dist_quantile(dist, 1 - a, j), numeric(1))
  )
}

# ---- Adstock and Hill ---------------------------------------------------------

#' Adstock decay weights
#'
#' Meridian's adstock weights at lags `0, 1, ..., W - 1`, where the window is
#' `W = min(max_lag + 1, n_times)`:
#'
#' * geometric: `alpha^l`
#' * binomial: `(1 - l / W)^(1 / alpha - 1)`
#'
#' Higher `alpha` means longer carryover in both, but the same `alpha` means
#' different things under the two decay types. Binomial weights reach zero at
#' the end of the window, so `max_lag` bounds the carryover.
#'
#' Inside the model Meridian normalizes the weights to sum to 1
#' (`normalize = TRUE`). Its adstock decay chart, [plot_adstock_decay()], shows
#' them relative to lag 0 (`normalize = FALSE`, the default here).
#'
#' @param alpha Decay rate(s) between 0 and 1.
#' @param max_lag Maximum lag, in time periods.
#' @param decay `"geometric"` or `"binomial"`.
#' @param normalize Scale the weights to sum to 1?
#' @param n_times Number of time periods in the data; caps the window.
#'
#' @return For a single `alpha`, a numeric vector with one weight per lag. For
#'   several, a matrix with one row per `alpha` and one column per lag.
#' @seealso [implied_adstock()], [hill_saturation()]
#' @export
#'
#' @examples
#' adstock_weights(0.5)
#' adstock_weights(c(0.3, 0.7), max_lag = 4, decay = "binomial")
adstock_weights <- function(alpha, max_lag = 8L, decay = c("geometric", "binomial"),
                            normalize = FALSE, n_times = Inf) {
  decay <- match.arg(decay)
  if (!is.numeric(alpha) || !length(alpha) || anyNA(alpha) || any(alpha < 0 | alpha > 1)) {
    cli::cli_abort("{.arg alpha} must be numeric values between 0 and 1.")
  }
  if (!is.numeric(max_lag) || length(max_lag) != 1L || is.na(max_lag) || max_lag < 0) {
    cli::cli_abort("{.arg max_lag} must be a single non-negative number.")
  }
  window <- as.integer(min(max_lag + 1, n_times))
  lags <- seq_len(window) - 1L
  w <- if (identical(decay, "geometric")) {
    outer(alpha, lags, `^`)
  } else {
    outer(1 / alpha - 1, lags, function(e, l) (1 - l / window)^e)
  }
  if (isTRUE(normalize)) w <- w / rowSums(w)
  colnames(w) <- paste0("lag_", lags)
  if (length(alpha) == 1L) stats::setNames(w[1, ], colnames(w)) else w
}

#' Hill saturation
#'
#' Meridian's Hill function `x^slope / (x^slope + ec^slope)`, the fraction of a
#' channel's maximum effect reached at media level `x`. In Meridian, `x` is in
#' channel-median media units: 1 is the channel's median population-scaled
#' media level, and `ec` is where the channel reaches half its maximum effect.
#'
#' @param x Media level(s), in channel-median units.
#' @param ec Half-saturation point(s), greater than zero.
#' @param slope Hill slope(s), greater than zero. Above 1 gives an S-shape.
#'
#' @return A numeric vector, recycled over the inputs.
#' @seealso [implied_hill()], [adstock_weights()]
#' @export
#'
#' @examples
#' hill_saturation(c(0, 0.5, 1, 2), ec = 0.8)
hill_saturation <- function(x, ec, slope = 1) {
  if (!is.numeric(x) || anyNA(x) || any(x < 0)) cli::cli_abort("{.arg x} must be non-negative numbers.")
  if (!is.numeric(ec) || anyNA(ec) || any(ec <= 0)) cli::cli_abort("{.arg ec} must be greater than zero.")
  if (!is.numeric(slope) || anyNA(slope) || any(slope <= 0)) cli::cli_abort("{.arg slope} must be greater than zero.")
  xs <- x^slope
  xs / (xs + ec^slope)
}

# ---- Meridian's ROI prior for non-revenue KPIs -------------------------------

#' ROI prior implied by a total media contribution prior
#'
#' For a non-revenue KPI without `revenue_per_kpi`, when every paid channel uses
#' Meridian's default ROI prior, Meridian replaces `roi_m` with a LogNormal
#' derived from a prior on the share of the KPI driven by all paid media (mean
#' `p_mean`, standard deviation `p_sd`). This function reproduces that
#' calculation in R so you can see the effective prior without building a
#' model. It is also a reasonable way to set an ROI prior yourself.
#'
#' With `K = sum(kpi)` and per-channel total spend `s`:
#' `mean = p_mean * K / sum(s)`, `sd = p_sd * K / sqrt(sum(s^2))`,
#' `sigma = sqrt(log(sd^2 / mean^2 + 1))`, `mu = log(mean) - sigma^2 / 2`.
#'
#' @param kpi Numeric KPI values (all geos and times); they are summed.
#' @param spend Total spend per paid channel, or a data frame or matrix of spend
#'   columns (one per channel), which are summed by column.
#' @param p_mean,p_sd Mean and standard deviation of the share of the KPI
#'   driven by all paid media. Meridian uses 0.4 and 0.2.
#' @param name Optional distribution name.
#'
#' @return A `meridian_dist` from [prior_lognormal()].
#' @seealso [prior_table()] with `compare = TRUE` to see the replacement in a
#'   model.
#' @export
#'
#' @examples
#' roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")])
roi_prior_from_contribution <- function(kpi, spend, p_mean = 0.4, p_sd = 0.2, name = NULL) {
  if (!is.numeric(kpi) || anyNA(kpi)) cli::cli_abort("{.arg kpi} must be numeric without missing values.")
  if (is.data.frame(spend) || is.matrix(spend)) spend <- colSums(as.matrix(spend))
  if (!is.numeric(spend) || !length(spend) || anyNA(spend) || any(spend < 0) || sum(spend) <= 0) {
    cli::cli_abort("{.arg spend} must be non-negative totals with a positive sum.")
  }
  if (p_mean <= 0 || p_sd <= 0) cli::cli_abort("{.arg p_mean} and {.arg p_sd} must be positive.")
  total <- sum(kpi)
  roi_mean <- p_mean * total / sum(spend)
  roi_sd <- p_sd * total / sqrt(sum(spend^2))
  sigma <- sqrt(log(roi_sd^2 / roi_mean^2 + 1))
  mu <- log(roi_mean) - sigma^2 / 2
  prior_lognormal(mu, sigma, name = name)
}
