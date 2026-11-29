# Prior-implied adstock and Hill curves, computed in R from prior draws.
# Meridian's own Analyzer.adstock_decay() / hill_curves() need a posterior.

with_local_seed <- function(seed, code) {
  if (is.null(seed)) {
    return(code)
  }
  genv <- globalenv()
  old <- if (exists(".Random.seed", envir = genv, inherits = FALSE)) {
    get(".Random.seed", envir = genv, inherits = FALSE)
  }
  on.exit({
    if (is.null(old)) {
      if (exists(".Random.seed", envir = genv, inherits = FALSE)) rm(".Random.seed", envir = genv)
    } else {
      assign(".Random.seed", old, envir = genv)
    }
  })
  set.seed(seed)
  code
}

as_prior_arg <- function(x, arg, call = rlang::caller_env()) {
  if (inherits(x, "meridian_dist")) return(x)
  if (is.numeric(x) && length(x) && !anyNA(x)) return(prior_deterministic(x))
  cli::cli_abort("{.arg {arg}} must be a {.cls meridian_dist} or numeric values.", call = call)
}

summarise_curves <- function(m, level) {
  a <- (1 - level) / 2
  q <- apply(m, 2, stats::quantile, probs = c(a, 0.5, 1 - a), names = FALSE)
  list(mean = colMeans(m), median = q[2, ], lower = q[1, ], upper = q[3, ])
}

check_level <- function(level, call = rlang::caller_env()) {
  if (!is.numeric(level) || length(level) != 1L || is.na(level) || level <= 0 || level >= 1) {
    cli::cli_abort("{.arg level} must be a single number between 0 and 1.", call = call)
  }
}

#' Prior-implied adstock and Hill curves
#'
#' Draws the adstock decay rate (`alpha`) or the Hill parameters (`ec`, `slope`)
#' from their priors in R and summarizes the curves they imply: the median and
#' a central interval at each lag or media level. This shows what a prior
#' means for carryover and saturation before any model is fitted. No Python is
#' needed.
#'
#' Per-channel priors give one curve per channel. Numeric values are treated as
#' fixed parameters, which is useful for drawing known or assumed curves.
#'
#' @param alpha A `meridian_dist` for the adstock decay rate (for example the
#'   `alpha_m` prior), or fixed numeric values.
#' @param max_lag Maximum lag, in time periods.
#' @param decay Decay type, `"geometric"` or `"binomial"`; one value, or one per
#'   channel.
#' @param normalize Passed to [adstock_weights()].
#' @param ec,slope `meridian_dist` priors (or fixed values) for the Hill
#'   half-saturation point and slope. Meridian's default paid-media slope is
#'   fixed at 1.
#' @param media_units Media levels at which to evaluate the Hill curve, in
#'   channel-median units.
#' @param level Width of the central interval.
#' @param n_draws Number of prior draws.
#' @param channels Optional channel labels for per-channel priors.
#' @param seed Optional random seed; the global random state is restored
#'   afterwards.
#'
#' @return A tibble with `channel`, `lag` (adstock; plus `decay`) or
#'   `media_units` (Hill), and `mean`, `median`, `lower`, `upper`.
#' @seealso [plot_implied_adstock()], [plot_implied_hill()],
#'   [adstock_weights()], [hill_saturation()]
#' @export
#'
#' @examples
#' implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"), seed = 1)
#' implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), seed = 1)
implied_adstock <- function(alpha, max_lag = 8L, decay = "geometric", normalize = FALSE,
                            level = 0.9, n_draws = 2000L, channels = NULL, seed = NULL) {
  alpha <- as_prior_arg(alpha, "alpha")
  check_level(level)
  k <- max(dist_length(alpha), if (length(decay) > 1L) length(decay) else 1L)
  if (!length(decay) || !all(decay %in% c("geometric", "binomial")) ||
      !(length(decay) %in% c(1L, k))) {
    cli::cli_abort("{.arg decay} must be {.val geometric} or {.val binomial}, once or once per channel.")
  }
  decay <- rep_len(unname(decay), k)
  labels <- dist_channels(alpha, channels, dist_length(alpha))
  labels <- rep_len(labels, k)
  draws <- with_local_seed(seed, dist_draws(alpha, as.integer(n_draws), k))
  do.call(rbind, lapply(seq_len(k), function(j) {
    w <- adstock_weights(draws[, j], max_lag = max_lag, decay = decay[[j]], normalize = normalize)
    w <- matrix(w, nrow = nrow(draws))
    s <- summarise_curves(w, level)
    tibble::tibble(
      channel = labels[[j]], decay = decay[[j]], lag = seq_len(ncol(w)) - 1L,
      mean = s$mean, median = s$median, lower = s$lower, upper = s$upper
    )
  }))
}

#' @rdname implied_adstock
#' @export
implied_hill <- function(ec, slope = prior_deterministic(1),
                         media_units = seq(0, 4, length.out = 101),
                         level = 0.9, n_draws = 2000L, channels = NULL, seed = NULL) {
  ec <- as_prior_arg(ec, "ec")
  slope <- as_prior_arg(slope, "slope")
  check_level(level)
  if (!is.numeric(media_units) || anyNA(media_units) || any(media_units < 0)) {
    cli::cli_abort("{.arg media_units} must be non-negative numbers.")
  }
  k_ec <- dist_length(ec)
  k_slope <- dist_length(slope)
  if (k_ec != 1L && k_slope != 1L && k_ec != k_slope) {
    cli::cli_abort("{.arg ec} and {.arg slope} must have the same number of channels, or one of them must be shared.")
  }
  k <- max(k_ec, k_slope)
  labels <- if (k_ec >= k_slope) dist_channels(ec, channels, k_ec) else dist_channels(slope, channels, k_slope)
  labels <- rep_len(labels, k)
  n <- as.integer(n_draws)
  draws <- with_local_seed(seed, list(ec = dist_draws(ec, n, k), slope = dist_draws(slope, n, k)))
  do.call(rbind, lapply(seq_len(k), function(j) {
    e <- draws$ec[, j]
    s <- draws$slope[, j]
    num <- outer(s, media_units, function(s, x) x^s)
    curves <- num / (num + matrix(e^s, nrow = n, ncol = length(media_units)))
    summ <- summarise_curves(curves, level)
    tibble::tibble(
      channel = labels[[j]], media_units = media_units,
      mean = summ$mean, median = summ$median, lower = summ$lower, upper = summ$upper
    )
  }))
}

# ---- Plots ---------------------------------------------------------------------

facet_by_channel <- function(d) {
  if (length(unique(d$channel)) > 1L) facet_wrap(~channel) else NULL
}

# Channels in prior order rather than alphabetical.
channel_factor <- function(d) {
  d$channel <- factor(d$channel, levels = unique(d$channel))
  d
}

# truth: a named numeric vector (names = channels) or a data frame with
# `channel` and the named value columns.
truth_frame <- function(truth, cols, arg = "truth", call = rlang::caller_env()) {
  if (is.null(truth)) return(NULL)
  if (is.numeric(truth) && length(cols) == 1L) {
    nm <- names(truth) %||% rep("all", length(truth))
    out <- data.frame(channel = nm, stringsAsFactors = FALSE)
    out[[cols]] <- unname(truth)
    return(out)
  }
  if (is.data.frame(truth) && all(c("channel", cols) %in% names(truth))) {
    return(as.data.frame(truth[c("channel", cols)]))
  }
  cli::cli_abort(
    "{.arg {arg}} must be a data frame with {.field channel} and {.field {cols}} columns{if (length(cols) == 1L) ', or a named numeric vector' else ''}.",
    call = call
  )
}

#' Plot prior densities
#'
#' Draws the density of each prior (one panel per field and channel), with
#' Meridian's default for that field shown as a dashed reference line.
#' Deterministic priors appear as vertical lines. No Python is needed.
#'
#' @inheritParams prior_density
#' @param priors A `meridian_dist`, a named list of them (names are prior fields
#'   such as `"alpha_m"`), or the result of [prior_table()].
#' @param show_default Overlay Meridian's default prior for each named field?
#' @param truth Optional data frame with `parameter` and `value` columns (and
#'   optionally `channel`) marking known values.
#'
#' @return A ggplot object.
#' @seealso [prior_density()], [prior_fields()], [plot_prior_posterior()]
#' @export
#'
#' @examples
#' plot_prior_density(list(
#'   alpha_m = prior_beta(c(3, 2), c(3, 4)),
#'   ec_m = prior_truncated_normal(1, 0.5, 0.1, 5)
#' ), channels = c("TV", "Search"))
plot_prior_density <- function(priors, show_default = TRUE, truth = NULL, channels = NULL) {
  dists <- as_dist_list(priors)
  d <- prior_density(dists, channels = channels)
  d$source <- "Prior"

  if (isTRUE(show_default)) {
    defaults <- compact(lapply(stats::setNames(names(dists), names(dists)), default_prior))
    if (length(defaults)) {
      dd <- prior_density(defaults)
      panels <- unique(d[c("parameter", "channel")])
      dd$channel <- NULL
      dd <- merge(dd, panels, by = "parameter")
      dd$source <- "Meridian default"
      d <- rbind(d, tibble::as_tibble(dd[names(d)]))
    }
  }
  d$source <- factor(d$source, levels = c("Prior", "Meridian default"))
  per_channel <- any(d$channel != "all")
  d <- channel_factor(d)
  curves <- d[!d$point_mass, ]
  masses <- d[d$point_mass, ]

  p <- ggplot()
  if (nrow(curves)) {
    p <- p +
      geom_area(
        data = curves[curves$source == "Prior", ],
        aes(x = .data$x, y = .data$density), fill = meridian_colors[1], alpha = 0.25
      ) +
      geom_line(
        data = curves,
        aes(x = .data$x, y = .data$density, linetype = .data$source, colour = .data$source)
      )
  }
  if (nrow(masses)) {
    p <- p + geom_vline(
      data = masses,
      aes(xintercept = .data$x, linetype = .data$source, colour = .data$source),
      linewidth = 0.8
    )
  }
  if (!is.null(truth)) {
    if (!is.data.frame(truth) || !all(c("parameter", "value") %in% names(truth))) {
      cli::cli_abort("{.arg truth} must be a data frame with {.field parameter} and {.field value} columns.")
    }
    if ("channel" %in% names(truth)) {
      truth$channel <- factor(truth$channel, levels = union(levels(d$channel), unique(truth$channel)))
    }
    p <- p + geom_vline(
      data = truth, aes(xintercept = .data$value),
      linetype = "dotted", colour = "grey20"
    )
  }
  p +
    (if (per_channel) facet_wrap(~ parameter + channel, scales = "free") else facet_wrap(~parameter, scales = "free")) +
    scale_colour_manual(values = c("Prior" = meridian_colors[1], "Meridian default" = "grey45"), drop = FALSE) +
    scale_linetype_manual(values = c("Prior" = "solid", "Meridian default" = "dashed"), drop = FALSE) +
    labs(title = "Prior densities", x = NULL, y = "Density", colour = NULL, linetype = NULL) +
    theme_meridian() +
    theme(panel.spacing.x = unit(1.5, "lines"))
}

#' Plot prior-implied adstock and Hill curves
#'
#' Shows the median curve and central interval implied by the adstock or Hill
#' priors, from [implied_adstock()] or [implied_hill()]. Known or assumed curves
#' can be added with `truth`. No Python is needed.
#'
#' @inheritParams implied_adstock
#' @param truth Optional known values drawn as dashed curves. For adstock, a
#'   named numeric vector of `alpha` by channel, or a data frame with `channel`
#'   and `alpha`. For Hill, a data frame with `channel`, `ec`, and `slope`.
#' @param observed Optional data frame with `channel` and `media_units`, for
#'   example the observed media levels, drawn as a rug.
#'
#' @return A ggplot object.
#' @export
#'
#' @examples
#' plot_implied_adstock(prior_beta(c(3, 2), c(3, 4)), channels = c("TV", "Search"),
#'                      truth = c(TV = 0.55, Search = 0.30), seed = 1)
#' plot_implied_hill(prior_truncated_normal(0.8, 0.8, 0.1, 10), seed = 1)
plot_implied_adstock <- function(alpha, max_lag = 8L, decay = "geometric", normalize = FALSE,
                                 level = 0.9, n_draws = 2000L, channels = NULL, seed = NULL,
                                 truth = NULL) {
  d <- channel_factor(implied_adstock(alpha, max_lag = max_lag, decay = decay, normalize = normalize,
                                      level = level, n_draws = n_draws, channels = channels, seed = seed))
  p <- ggplot(d, aes(x = .data$lag)) +
    geom_ribbon(aes(ymin = .data$lower, ymax = .data$upper), fill = meridian_colors[1], alpha = 0.25) +
    geom_line(aes(y = .data$median), colour = meridian_colors[1], linewidth = 0.8) +
    geom_point(aes(y = .data$median), colour = meridian_colors[1], size = 1)
  tf <- truth_frame(truth, "alpha")
  if (!is.null(tf)) {
    decay_by_channel <- unique(d[c("channel", "decay")])
    curves <- do.call(rbind, lapply(seq_len(nrow(tf)), function(i) {
      ch <- tf$channel[[i]]
      dec <- decay_by_channel$decay[match(ch, decay_by_channel$channel)]
      if (is.na(dec)) dec <- decay_by_channel$decay[[1]]
      w <- adstock_weights(tf$alpha[[i]], max_lag = max_lag, decay = dec, normalize = normalize)
      data.frame(channel = ch, lag = seq_along(w) - 1L, weight = unname(w))
    }))
    curves <- curves[curves$channel %in% d$channel | all(d$channel == "all"), ]
    if (all(d$channel == "all")) curves$channel <- "all"
    curves$channel <- factor(curves$channel, levels = levels(d$channel))
    p <- p + geom_line(data = curves, aes(x = .data$lag, y = .data$weight),
                       linetype = "dashed", colour = "grey20")
  }
  p +
    facet_by_channel(d) +
    scale_x_continuous(breaks = function(lim) seq(0, ceiling(lim[2]), by = max(1, ceiling(lim[2] / 10)))) +
    labs(
      title = "Prior-implied adstock decay",
      subtitle = sprintf("Median and %d%% interval%s", round(level * 100),
                         if (is.null(tf)) "" else "; dashed = known values"),
      x = "Periods after exposure",
      y = if (isTRUE(normalize)) "Weight (sums to 1)" else "Weight relative to lag 0"
    ) +
    theme_meridian()
}

#' @rdname plot_implied_adstock
#' @export
plot_implied_hill <- function(ec, slope = prior_deterministic(1),
                              media_units = seq(0, 4, length.out = 101),
                              level = 0.9, n_draws = 2000L, channels = NULL, seed = NULL,
                              truth = NULL, observed = NULL) {
  d <- channel_factor(implied_hill(ec, slope = slope, media_units = media_units, level = level,
                                   n_draws = n_draws, channels = channels, seed = seed))
  p <- ggplot(d, aes(x = .data$media_units)) +
    geom_ribbon(aes(ymin = .data$lower, ymax = .data$upper), fill = meridian_colors[3], alpha = 0.2) +
    geom_line(aes(y = .data$median), colour = meridian_colors[3], linewidth = 0.8)
  tf <- truth_frame(truth, c("ec", "slope"))
  if (!is.null(tf)) {
    curves <- do.call(rbind, lapply(seq_len(nrow(tf)), function(i) {
      data.frame(
        channel = tf$channel[[i]], media_units = media_units,
        value = hill_saturation(media_units, tf$ec[[i]], tf$slope[[i]])
      )
    }))
    if (all(d$channel == "all")) curves$channel <- "all"
    curves <- curves[curves$channel %in% d$channel, ]
    curves$channel <- factor(curves$channel, levels = levels(d$channel))
    p <- p + geom_line(data = curves, aes(x = .data$media_units, y = .data$value),
                       linetype = "dashed", colour = "grey20")
  }
  if (!is.null(observed)) {
    if (!is.data.frame(observed) || !all(c("channel", "media_units") %in% names(observed))) {
      cli::cli_abort("{.arg observed} must be a data frame with {.field channel} and {.field media_units} columns.")
    }
    obs <- observed[observed$media_units <= max(media_units), , drop = FALSE]
    if (all(d$channel == "all")) obs$channel <- "all"
    obs$channel <- factor(obs$channel, levels = levels(d$channel))
    p <- p + geom_rug(data = obs, aes(x = .data$media_units), sides = "b",
                      alpha = 0.3, colour = "grey30", inherit.aes = FALSE)
  }
  p +
    facet_by_channel(d) +
    scale_y_continuous(limits = c(0, 1), labels = scales::label_percent()) +
    labs(
      title = "Prior-implied Hill saturation",
      subtitle = sprintf("Median and %d%% interval%s", round(level * 100),
                         if (is.null(tf)) "" else "; dashed = known values"),
      x = "Media units (1 = channel's median level)",
      y = "Share of maximum effect"
    ) +
    theme_meridian()
}
