# ggplot2-native plots, built from the tidy analysis accessors in analysis.R.
# Each plot_*() returns a ggplot object the user can further customize.

meridian_colors <- c(
  "#4C72B0", "#55A868", "#C44E52", "#8172B2", "#CCB974", "#64B5CD"
)

# Minimal shared theme.
theme_meridian <- function(base_size = 12) {
  theme_minimal(base_size = base_size) +
    theme(
      plot.title = element_text(face = "bold"),
      legend.position = "bottom",
      panel.grid.minor = element_blank()
    )
}

# Reshape a long "metric" tibble (mean/ci_lo/ci_hi rows) to wide columns
# estimate/ci_lo/ci_hi, keyed by `id` columns. Base merge -> no extra deps.
pivot_ci <- function(df, value, id) {
  grab <- function(m, nm) {
    x <- df[df$metric == m, c(id, value), drop = FALSE]
    names(x)[names(x) == value] <- nm
    x
  }
  out <- grab("mean", "estimate")
  out <- merge(out, grab("ci_lo", "ci_lo"), by = id, all.x = TRUE)
  out <- merge(out, grab("ci_hi", "ci_hi"), by = id, all.x = TRUE)
  tibble::as_tibble(out)
}

# Order a factor column by an associated numeric column (for sorted bar charts).
order_factor <- function(df, col, by) {
  df <- df[order(df[[by]]), ]
  df[[col]] <- factor(df[[col]], levels = df[[col]])
  df
}

#' Plot expected versus actual KPI over time
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param ... Passed to [expected_vs_actual()].
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_model_fit <- function(model, ...) {
  d <- expected_vs_actual(model, ...)
  d$time <- as.Date(d$time)
  expected <- pivot_ci(d, "expected", "time")
  actual <- unique(d[d$metric == "mean", c("time", "actual")])

  ggplot(expected, aes(x = .data$time)) +
    geom_ribbon(aes(ymin = .data$ci_lo, ymax = .data$ci_hi),
      alpha = 0.2, fill = meridian_colors[1]
    ) +
    geom_line(aes(y = .data$estimate, colour = "Expected"), linewidth = 0.7) +
    geom_line(data = actual, aes(y = .data$actual, colour = "Actual"), linewidth = 0.5) +
    scale_colour_manual(
      values = c(Expected = meridian_colors[1], Actual = "grey30"), name = NULL
    ) +
    labs(x = NULL, y = "KPI", title = "Model fit: expected vs. actual") +
    theme_meridian()
}

#' Plot the outcome-level prior predictive check
#'
#' Shows the prior interval for Meridian's expected KPI alongside the observed
#' KPI. The interval represents uncertainty in the expected outcome across
#' prior parameter draws and excludes observation-level likelihood noise.
#'
#' @param model A `meridian_model` with prior draws already sampled, or the
#'   tibble returned by [prior_predictive()] (which can be computed once and
#'   plotted without Python).
#' @param confidence_level Width of the central prior interval.
#' @param aggregate_geos,aggregate_times Passed to [prior_predictive()] when
#'   `model` is a model; ignored for a tibble.
#' @return A ggplot object.
#' @seealso [prior_predictive()], [sample_prior()]
#' @export
plot_prior_predictive <- function(model,
                                 confidence_level = 0.9,
                                 aggregate_geos = TRUE,
                                 aggregate_times = FALSE) {
  if (!is.numeric(confidence_level) || length(confidence_level) != 1L ||
      is.na(confidence_level) || confidence_level <= 0 || confidence_level >= 1) {
    cli::cli_abort("{.arg confidence_level} must be between 0 and 1.")
  }
  d <- if (is.data.frame(model)) {
    if (!all(c("expected", "actual") %in% names(model))) {
      cli::cli_abort("A data frame {.arg model} must come from {.fn prior_predictive}.")
    }
    model
  } else {
    prior_predictive(model, aggregate_geos, aggregate_times)
  }
  keys <- intersect(c("geo", "time"), names(d))
  if (length(keys)) {
    groups <- split(seq_len(nrow(d)), interaction(d[keys], drop = TRUE, lex.order = TRUE))
    summary <- do.call(rbind, lapply(groups, function(i) {
      x <- d$expected[i]
      q <- stats::quantile(x, c((1 - confidence_level) / 2, 0.5,
        1 - (1 - confidence_level) / 2), names = FALSE, na.rm = TRUE)
      row <- d[i[1], keys, drop = FALSE]
      row$ci_lo <- q[1]
      row$estimate <- q[2]
      row$ci_hi <- q[3]
      row$actual <- d$actual[i[1]]
      row
    }))
    summary <- tibble::as_tibble(summary)
  } else {
    q <- stats::quantile(d$expected, c((1 - confidence_level) / 2, 0.5,
      1 - (1 - confidence_level) / 2), names = FALSE, na.rm = TRUE)
    summary <- tibble::tibble(
      x = "All data", ci_lo = q[1], estimate = q[2], ci_hi = q[3],
      actual = d$actual[1]
    )
  }

  if ("time" %in% names(summary)) {
    summary$time <- as.Date(summary$time)
    p <- ggplot(summary, aes(x = .data$time)) +
      geom_ribbon(aes(ymin = .data$ci_lo, ymax = .data$ci_hi),
        alpha = 0.2, fill = meridian_colors[4]
      ) +
      geom_line(aes(y = .data$estimate, colour = "Prior expected KPI"), linewidth = 0.7) +
      geom_line(aes(y = .data$actual, colour = "Observed KPI"), linewidth = 0.5)
    if ("geo" %in% names(summary)) p <- p + facet_wrap(~geo, scales = "free_y")
  } else {
    x <- if ("geo" %in% names(summary)) summary$geo else summary$x
    summary$.x <- factor(x, levels = unique(x))
    p <- ggplot(summary, aes(x = .data$.x)) +
      geom_linerange(aes(ymin = .data$ci_lo, ymax = .data$ci_hi),
        colour = meridian_colors[4], linewidth = 1
      ) +
      geom_point(aes(y = .data$estimate, colour = "Prior expected KPI"), size = 2) +
      geom_point(aes(y = .data$actual, colour = "Observed KPI"), size = 2)
  }
  p +
    scale_colour_manual(
      values = c("Prior expected KPI" = meridian_colors[4], "Observed KPI" = "grey30"),
      name = NULL
    ) +
    labs(
      x = NULL, y = "KPI", title = "Prior predictive check",
      subtitle = sprintf("Central %.0f%% interval of expected outcomes across prior draws", confidence_level * 100)
    ) +
    theme_meridian()
}

#' Plot return on investment by channel
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param confidence_level Credible-interval width for the error bars.
#' @param ... Passed to [summary_metrics()].
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_roi <- function(model, confidence_level = 0.9, ...) {
  d <- summary_metrics(model, confidence_level = confidence_level, ...)
  d <- d[d$distribution == "posterior" & d$channel != "All Channels", ]
  w <- order_factor(pivot_ci(d, "roi", "channel"), "channel", "estimate")

  ggplot(w, aes(x = .data$channel, y = .data$estimate)) +
    geom_col(fill = meridian_colors[1], width = 0.7) +
    geom_errorbar(aes(ymin = .data$ci_lo, ymax = .data$ci_hi), width = 0.2) +
    coord_flip() +
    labs(x = NULL, y = "ROI", title = "Return on investment by channel") +
    theme_meridian()
}

#' Plot each channel's share of KPI contribution
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param ... Passed to [summary_metrics()].
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_contribution <- function(model, ...) {
  d <- summary_metrics(model, ...)
  d <- d[d$distribution == "posterior" & d$metric == "mean" & d$channel != "All Channels", ]
  d <- order_factor(d, "channel", "pct_of_contribution")

  ggplot(d, aes(x = .data$channel, y = .data$pct_of_contribution)) +
    geom_col(fill = meridian_colors[2], width = 0.7) +
    coord_flip() +
    labs(x = NULL, y = "% of contribution", title = "Contribution to KPI by channel") +
    theme_meridian()
}

#' Plot response curves (incremental outcome versus spend)
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param ... Passed to [response_curves()].
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_response_curves <- function(model, ...) {
  d <- response_curves(model, ...)
  w <- pivot_ci(d, "incremental_outcome", c("channel", "spend_multiplier", "spend"))
  w <- w[!is.na(w$estimate), ]

  ggplot(w, aes(x = .data$spend, y = .data$estimate, colour = .data$channel, fill = .data$channel)) +
    geom_ribbon(aes(ymin = .data$ci_lo, ymax = .data$ci_hi), alpha = 0.15, colour = NA) +
    geom_line(linewidth = 0.7) +
    scale_x_continuous(labels = scales::label_number(scale_cut = scales::cut_short_scale())) +
    labs(
      x = "Spend", y = "Incremental outcome", colour = NULL, fill = NULL,
      title = "Response curves"
    ) +
    theme_meridian()
}

#' Plot Hill saturation curves
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param ... Passed to [hill_curves()].
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_hill_curves <- function(model, ...) {
  d <- hill_curves(model, ...)
  d <- d[d$distribution == "posterior" & !is.na(d$mean), ]

  ggplot(d, aes(x = .data$media_units, y = .data$mean, colour = .data$channel, fill = .data$channel)) +
    geom_ribbon(aes(ymin = .data$ci_lo, ymax = .data$ci_hi), alpha = 0.15, colour = NA) +
    geom_line(linewidth = 0.7) +
    labs(
      x = "Media units", y = "Hill saturation", colour = NULL, fill = NULL,
      title = "Hill saturation curves"
    ) +
    theme_meridian()
}

#' Plot adstock decay curves
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param ... Passed to [adstock_decay()].
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_adstock_decay <- function(model, ...) {
  d <- adstock_decay(model, ...)
  d <- d[d$distribution == "posterior" & !is.na(d$mean), ]

  ggplot(d, aes(x = .data$time_units, y = .data$mean, colour = .data$channel, fill = .data$channel)) +
    geom_ribbon(aes(ymin = .data$ci_lo, ymax = .data$ci_hi), alpha = 0.15, colour = NA) +
    geom_line(linewidth = 0.7) +
    labs(
      x = "Time units", y = "Adstock weight", colour = NULL, fill = NULL,
      title = "Adstock decay"
    ) +
    theme_meridian()
}

#' Plot convergence diagnostics (max R-hat by parameter)
#'
#' @param model A fitted `meridian_model` (or an [analyzer()]).
#' @param bad_rhat_threshold Threshold drawn as a reference line.
#' @return A ggplot object.
#' @family meridian plots
#' @export
plot_rhat <- function(model, bad_rhat_threshold = 1.1) {
  d <- rhat_summary(model)
  d <- order_factor(d, "param", "max_rhat")

  ggplot(d, aes(x = .data$param, y = .data$max_rhat)) +
    geom_point(colour = meridian_colors[1], size = 2) +
    geom_hline(yintercept = bad_rhat_threshold, linetype = "dashed", colour = "grey50") +
    coord_flip() +
    labs(x = NULL, y = "Max R-hat", title = "Convergence: max R-hat by parameter") +
    theme_meridian()
}

#' Plot prior and posterior draws for model parameters
#'
#' Draws are sampled by Meridian and returned in a density plot, faceted by
#' parameter and any Meridian coordinates (for example, media channel). Use
#' `truth` to add known values from a simulation or experiment.
#'
#' @param model A `meridian_model` with prior and posterior draws.
#' @param parameters Character vector of variables to plot.
#' @param truth Optional data frame with `parameter` and numeric `value`
#'   columns. Add coordinate columns, such as `media_channel`, to provide
#'   different reference values for different coordinates. If omitted,
#'   parameter-level values are repeated across their coordinates.
#' @param adjust Bandwidth adjustment passed to [ggplot2::geom_density()].
#'
#' @return A ggplot object.
#' @seealso [model_draws()], [prior_table()]
#' @export
#'
#' @examples
#' \dontrun{
#' plot_prior_posterior(mmm, c("alpha_m", "ec_m"))
#' }
plot_prior_posterior <- function(model, parameters, truth = NULL, adjust = 1) {
  if (!is.character(parameters) || !length(parameters) || anyNA(parameters) ||
      any(!nzchar(parameters))) {
    cli::cli_abort("{.arg parameters} must contain one or more variable names.")
  }
  if (!is.numeric(adjust) || length(adjust) != 1L || is.na(adjust) || adjust <= 0) {
    cli::cli_abort("{.arg adjust} must be one positive number.")
  }

  draw_frames <- lapply(parameters, function(parameter) {
    do.call(rbind, lapply(c("prior", "posterior"), function(group) {
      model_draws(model, parameter, group = group)
    }))
  })
  draw_columns <- unique(unlist(lapply(draw_frames, names), use.names = FALSE))
  draw_frames <- lapply(draw_frames, function(d) {
    for (column in setdiff(draw_columns, names(d))) d[[column]] <- NA
    d[draw_columns]
  })
  draws <- do.call(rbind, draw_frames)
  draws <- tibble::as_tibble(draws)

  coordinates <- setdiff(
    names(draws), c("chain", "draw", "value", "parameter", "group")
  )
  for (coordinate in coordinates) {
    if (anyNA(draws[[coordinate]])) {
      draws[[coordinate]] <- as.character(draws[[coordinate]])
      draws[[coordinate]][is.na(draws[[coordinate]])] <- "(all)"
    }
  }
  facet_vars <- c("parameter", coordinates)
  facet_formula <- stats::reformulate(facet_vars)

  group_vars <- c(facet_vars, "group")
  draw_groups <- split(draws, interaction(draws[group_vars], drop = TRUE))
  is_constant <- vapply(
    draw_groups,
    function(d) length(unique(d$value[is.finite(d$value)])) < 2L,
    logical(1)
  )
  constant_draws <- do.call(rbind, lapply(draw_groups[is_constant], function(d) {
    row <- d[1, c(facet_vars, "group"), drop = FALSE]
    row$value <- d$value[which(is.finite(d$value))[1]]
    row
  }))
  if (is.null(constant_draws)) {
    constant_draws <- draws[FALSE, c(facet_vars, "group"), drop = FALSE]
    constant_draws$value <- numeric()
  }
  density_draws <- do.call(rbind, draw_groups[!is_constant])
  if (is.null(density_draws)) density_draws <- draws[FALSE, , drop = FALSE]

  p <- ggplot()
  if (nrow(density_draws)) {
    p <- p + geom_density(
      data = density_draws,
      aes(x = .data$value, fill = .data$group),
      alpha = 0.4, colour = NA, adjust = adjust
    )
  }
  if (nrow(constant_draws)) {
    p <- p + geom_vline(
      data = constant_draws,
      aes(xintercept = .data$value, colour = .data$group),
      linetype = "solid"
    )
  }
  p <- p +
    facet_wrap(facet_formula, scales = "free") +
    scale_fill_manual(values = c(prior = "#4C72B0", posterior = "#C44E52")) +
    scale_colour_manual(values = c(prior = "#4C72B0", posterior = "#C44E52"), guide = "none") +
    labs(
      title = "Prior and posterior draws",
      x = NULL, y = "Density", fill = NULL
    ) +
    theme_meridian()

  if (!is.null(truth)) {
    if (!is.data.frame(truth) ||
        !all(c("parameter", "value") %in% names(truth)) ||
        !is.numeric(truth$value) || anyNA(truth$value)) {
      cli::cli_abort(
        "{.arg truth} must be a data frame with `parameter` and numeric `value` columns."
      )
    }
    if (!all(setdiff(names(truth), "value") %in% facet_vars)) {
      cli::cli_abort("{.arg truth} can only use parameter and model coordinate columns.")
    }
    panel_data <- unique(draws[facet_vars])
    join_by <- intersect(facet_vars, names(truth))
    truth <- merge(truth, panel_data, by = join_by, all = FALSE)
    if (nrow(truth)) {
      p <- p + geom_vline(
        data = truth,
        aes(xintercept = .data$value),
        inherit.aes = FALSE,
        linetype = "dashed",
        colour = "grey30"
      )
    }
  }
  p
}
