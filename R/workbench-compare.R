# Comparing saved scenarios on the workbench's Compare tab: prior densities,
# prior-implied carryover and saturation curves, and a table. Pure R.

# Five categorical colours, led by the meridianR accent. Validated with the
# dataviz palette checks (lightness, chroma, colour-vision separation) on a
# white surface; the yellow is low-contrast, so plots always carry a legend
# and the Table view repeats the numbers.
.wb_compare_palette <- c("#0E9AA7", "#eb6834", "#6250d6", "#eda100", "#d6336c")

# Colours follow the scenario, by its position among the saved scenarios.
.wb_scenario_colors <- function(saved) {
  stats::setNames(rep_len(.wb_compare_palette, length(saved)), saved)
}

# Colours for a selection of at most five scenarios. Each keeps its own
# colour; only with more than five saved scenarios can two share one, and
# then the later one takes the first free colour.
.wb_selection_colors <- function(saved, chosen) {
  cols <- .wb_scenario_colors(saved)[chosen]
  dup <- duplicated(cols)
  if (any(dup)) {
    free <- setdiff(.wb_compare_palette, cols[!dup])
    cols[dup] <- rep_len(free, sum(dup))
  }
  cols
}

# The prior each active field of a scenario will use: the scenario's own,
# Meridian's replacement ROI prior for a non-revenue KPI, or the default.
.wb_effective_priors <- function(scenario, mapping, data) {
  type <- scenario$spec$media_prior_type %||% "roi"
  fields <- c(.wb_effect_fields[[type]], .wb_shape_fields,
              intersect(.wb_advanced_fields, names(scenario$priors)))
  if (!is.null(mapping$organic)) {
    fields <- c(fields, .wb_mediator_fields(scenario$spec$organic_media_prior_type))
  }
  rewrite <- NULL
  if (identical(type, "roi") && is.null(scenario$priors$roi_m) &&
      identical(mapping$kpi_type, "non_revenue") && is.null(mapping$revenue_per_kpi) &&
      nrow(mapping$channels)) {
    rewrite <- tryCatch(
      roi_prior_from_contribution(data[[mapping$kpi]], data[mapping$channels$spend]),
      error = function(e) NULL
    )
  }
  out <- lapply(stats::setNames(fields, fields), function(f) {
    scenario$priors[[f]] %||% (if (identical(f, "roi_m")) rewrite) %||% default_prior(f)
  })
  # Name per-channel values by channel so densities and curves are labelled.
  ch <- mapping$channels$channel
  lapply(out, function(d) {
    if (dist_length(d) == length(ch) && length(ch) > 1L) {
      d$params <- lapply(d$params, function(v) {
        if (length(v) == length(ch)) stats::setNames(unname(v), ch) else v
      })
    }
    d
  })
}

# Density rows for each scenario and field. A field is split by channel only
# when at least one compared scenario has per-channel values for it.
.wb_compare_density_data <- function(scenarios, mapping, data) {
  ch <- mapping$channels$channel
  eff <- lapply(scenarios, .wb_effective_priors, mapping = mapping, data = data)
  fields <- unique(unlist(lapply(eff, names)))
  per_channel <- vapply(fields, function(f) {
    any(vapply(eff, function(e) !is.null(e[[f]]) && dist_length(e[[f]]) > 1L, logical(1)))
  }, logical(1))
  rows <- list()
  for (nm in names(eff)) {
    for (f in intersect(fields, names(eff[[nm]]))) {
      d <- eff[[nm]][[f]]
      if (per_channel[[f]]) d <- .wb_expand_dist(d, ch)
      dens <- prior_density(stats::setNames(list(d), f))
      dens$scenario <- nm
      rows[[length(rows) + 1L]] <- dens
    }
  }
  out <- do.call(rbind, rows)
  out$panel <- ifelse(out$channel == "all", out$parameter, paste0(out$parameter, " \u00b7 ", out$channel))
  out$panel <- factor(out$panel, levels = unique(out$panel))
  out$scenario <- factor(out$scenario, levels = names(scenarios))
  out
}

# Compounded carryover of the indirect path for full-funnel scenarios: each
# Stage 1 channel's alpha_m (with that stage's max_lag and decay) followed by
# the mediator's Stage 2 alpha_om.
.wb_compare_funnel_data <- function(scenarios, mapping, data) {
  m1 <- .wb_stage_mapping(mapping, "mediator")
  m2 <- .wb_stage_mapping(mapping, "kpi")
  rows <- lapply(names(scenarios), function(nm) {
    d <- .wb_funnel_adstock_data(scenarios[[nm]]$mediator, scenarios[[nm]]$kpi, m1, m2, data)
    d <- d[d$path == "compounded", ]
    d$scenario <- nm
    d
  })
  out <- do.call(rbind, rows)
  out$path <- NULL
  out$scenario <- factor(out$scenario, levels = names(scenarios))
  out$channel <- factor(out$channel, levels = unique(out$channel))
  out
}

# implied_funnel_adstock() for one pair of stage scenarios, channel by channel
# so each Stage 1 channel keeps its own decay.
.wb_funnel_adstock_data <- function(s1, s2, m1, m2, data) {
  ch <- m1$channels$channel
  e1 <- .wb_effective_priors(s1, m1, data)
  e2 <- .wb_effective_priors(s2, m2, data)
  alpha <- .wb_expand_dist(e1$alpha_m, ch)
  decay <- s1$spec$adstock_decay_spec %||% "geometric"
  decay <- if (is.list(decay) || length(decay) > 1L) unlist(decay)[ch] else rep(decay, length(ch))
  decay[is.na(decay)] <- "geometric"
  decay_om <- s2$spec$adstock_decay_spec %||% "geometric"
  decay_om <- if (is.list(decay_om)) unlist(decay_om)[[m2$organic]] %||% "geometric" else decay_om[[1]]
  rows <- lapply(seq_along(ch), function(j) {
    a <- alpha
    if (dist_length(a) > 1L) a$params <- lapply(a$params, function(v) unname(v[[j]]))
    implied_funnel_adstock(
      a, e2$alpha_om %||% default_prior("alpha_om"),
      max_lag = s1$spec$max_lag %||% 8L, max_lag_om = s2$spec$max_lag %||% 8L,
      decay = decay[[j]], decay_om = decay_om, channels = ch[[j]], seed = 1L
    )
  })
  do.call(rbind, rows)
}

# The guided Mediator step's plot: compounded carryover for the draft.
.wb_plot_funnel_adstock <- function(s1, s2, mapping, data = NULL) {
  m1 <- .wb_stage_mapping(mapping, "mediator")
  m2 <- .wb_stage_mapping(mapping, "kpi")
  d <- .wb_funnel_adstock_data(s1, s2, m1, m2, data)
  d$channel <- factor(d$channel, levels = unique(d$channel))
  cols <- c("media -> mediator" = meridian_colors[5], "mediator -> KPI" = meridian_colors[4],
            compounded = .wb_compare_palette[[1]])
  comp <- d[d$path == "compounded", ]
  ggplot(d, aes(x = .data$lag, y = .data$median, colour = .data$path)) +
    geom_ribbon(data = comp, aes(ymin = .data$lower, ymax = .data$upper), fill = .wb_compare_palette[[1]],
                alpha = 0.15, colour = NA) +
    geom_line(aes(linewidth = .data$path)) +
    scale_colour_manual(values = cols, name = NULL) +
    scale_linewidth_manual(values = c("media -> mediator" = 0.6, "mediator -> KPI" = 0.6, compounded = 1.1), name = NULL) +
    (if (length(levels(d$channel)) > 1L) facet_wrap(~channel) else NULL) +
    labs(x = "Periods after exposure", y = "Weight (sums to 1)",
         subtitle = "Prior medians; band: 90% interval of the compounded path") +
    theme_meridian() +
    theme(legend.position = "bottom")
}

# Line widths that shrink with scenario order, so a later scenario drawn on
# top of an identical earlier one leaves the earlier colour visible.
.wb_overlap_widths <- function(levels) {
  n <- length(levels)
  stats::setNames(if (n > 1L) seq(2.4, 0.8, length.out = n) else 0.9, levels)
}

.wb_compare_plot_density <- function(d, colors, truth = NULL) {
  curves <- d[!d$point_mass, ]
  masses <- d[d$point_mass, ]
  p <- ggplot() +
    scale_colour_manual(values = colors, breaks = levels(d$scenario), name = NULL, drop = FALSE) +
    scale_linewidth_manual(values = .wb_overlap_widths(levels(d$scenario)), guide = "none")
  if (nrow(curves)) {
    p <- p + geom_line(data = curves, aes(x = .data$x, y = .data$density, colour = .data$scenario,
                                          linewidth = .data$scenario))
  }
  if (nrow(masses)) {
    p <- p + geom_vline(data = masses, aes(xintercept = .data$x, colour = .data$scenario,
                                           linewidth = .data$scenario), key_glyph = "path")
  }
  tr <- .wb_compare_truth_lines(truth, d)
  if (!is.null(tr)) {
    p <- p + geom_vline(data = tr, aes(xintercept = .data$value), linetype = "dotted", colour = "grey20")
  }
  p +
    facet_wrap(~panel, scales = "free") +
    labs(x = NULL, y = "Density",
         subtitle = if (is.null(tr)) NULL else "Dotted: the values used to simulate sales") +
    theme_meridian() +
    theme(panel.spacing.x = unit(1.5, "lines"))
}

# Learn-mode reference lines matched to the density panels.
.wb_compare_truth_lines <- function(truth, d) {
  if (is.null(truth)) return(NULL)
  cols <- c(alpha_m = "alpha", ec_m = "ec", slope_m = "slope", contribution_m = "pct_of_contribution")
  panels <- unique(d[c("parameter", "channel", "panel")])
  rows <- lapply(seq_len(nrow(panels)), function(i) {
    f <- panels$parameter[[i]]
    if (!f %in% names(cols)) return(NULL)
    v <- truth[[cols[[f]]]]
    if (identical(f, "contribution_m")) v <- v / 100
    ch <- panels$channel[[i]]
    if (!identical(ch, "all")) v <- v[truth$channel == ch]
    if (!length(v)) return(NULL)
    data.frame(panel = panels$panel[[i]], value = v)
  })
  out <- do.call(rbind, rows)
  if (is.null(out) || !nrow(out)) NULL else out
}

# Prior-implied curves for each scenario, per channel, each with its own
# max_lag and decay.
.wb_compare_curves_data <- function(scenarios, mapping, data, kind = c("adstock", "hill")) {
  kind <- match.arg(kind)
  ch <- mapping$channels$channel
  labels <- if (length(ch) > 1L) ch else NULL
  upper <- 4
  if (identical(kind, "hill")) {
    obs <- .wb_media_units(data, mapping)
    if (!is.null(obs)) upper <- max(4, min(10, stats::quantile(obs$media_units, 0.99, names = FALSE)))
  }
  rows <- lapply(names(scenarios), function(nm) {
    s <- scenarios[[nm]]
    eff <- .wb_effective_priors(s, mapping, data)
    d <- if (identical(kind, "adstock")) {
      decay <- s$spec$adstock_decay_spec %||% "geometric"
      if (is.list(decay) || length(decay) > 1L) {
        decay <- unlist(decay)[ch]
        decay[is.na(decay)] <- "geometric"
      }
      implied_adstock(.wb_expand_dist(eff$alpha_m, ch), max_lag = s$spec$max_lag %||% 8L,
                      decay = unname(decay), channels = labels, seed = 1L)
    } else {
      implied_hill(.wb_expand_dist(eff$ec_m, ch), slope = eff$slope_m,
                   media_units = seq(0, upper, length.out = 101), channels = labels, seed = 1L)
    }
    d$scenario <- nm
    d
  })
  out <- do.call(rbind, rows)
  out$scenario <- factor(out$scenario, levels = names(scenarios))
  out$channel <- factor(out$channel, levels = unique(out$channel))
  out
}

.wb_compare_plot_curves <- function(d, colors, kind = c("adstock", "hill", "compounded"), truth = NULL,
                                    observed = NULL) {
  kind <- match.arg(kind)
  x <- if (identical(kind, "hill")) "media_units" else "lag"
  if (identical(kind, "compounded")) truth <- NULL
  p <- ggplot(d, aes(x = .data[[x]])) +
    geom_ribbon(aes(ymin = .data$lower, ymax = .data$upper, fill = .data$scenario), alpha = 0.12) +
    geom_line(aes(y = .data$median, colour = .data$scenario, linewidth = .data$scenario)) +
    scale_linewidth_manual(values = .wb_overlap_widths(levels(d$scenario)), guide = "none") +
    scale_colour_manual(values = colors, breaks = levels(d$scenario), name = NULL, drop = FALSE) +
    scale_fill_manual(values = colors, breaks = levels(d$scenario), name = NULL, drop = FALSE)
  multi <- length(levels(d$channel)) > 1L
  if (!is.null(truth)) {
    tr <- if (identical(kind, "adstock")) {
      do.call(rbind, lapply(seq_len(nrow(truth)), function(i) {
        w <- adstock_weights(truth$alpha[[i]], max_lag = max(d$lag))
        data.frame(channel = truth$channel[[i]], x = seq_along(w) - 1L, y = unname(w))
      }))
    } else {
      u <- sort(unique(d$media_units))
      do.call(rbind, lapply(seq_len(nrow(truth)), function(i) {
        data.frame(channel = truth$channel[[i]], x = u, y = hill_saturation(u, truth$ec[[i]], truth$slope[[i]]))
      }))
    }
    if (!multi) tr$channel <- levels(d$channel)[1]
    tr <- tr[tr$channel %in% levels(d$channel), ]
    tr$channel <- factor(tr$channel, levels = levels(d$channel))
    p <- p + geom_line(data = tr, aes(x = .data$x, y = .data$y, group = .data$channel),
                       linetype = "dashed", colour = "grey20", inherit.aes = FALSE)
  }
  if (identical(kind, "hill") && !is.null(observed)) {
    obs <- observed[observed$media_units <= max(d$media_units), , drop = FALSE]
    if (!multi) obs$channel <- levels(d$channel)[1]
    obs$channel <- factor(obs$channel, levels = levels(d$channel))
    p <- p + geom_rug(data = obs, aes(x = .data$media_units), sides = "b", alpha = 0.3,
                      colour = "grey30", inherit.aes = FALSE)
  }
  p +
    (if (multi) facet_wrap(~channel) else NULL) +
    labs(
      x = if (identical(kind, "hill")) "Media units (1 = channel's median level)" else "Periods after exposure",
      y = switch(kind, adstock = "Weight relative to lag 0", hill = "Share of maximum effect",
                 compounded = "Weight (sums to 1)"),
      subtitle = paste0("Median and 90% interval per scenario",
                        if (!is.null(truth)) "; dashed: the simulation's curve" else "")
    ) +
    (if (identical(kind, "hill")) scale_y_continuous(labels = scales::label_percent()) else NULL) +
    theme_meridian()
}

# One row per scenario and field: the prior in use and its median and
# interval (per channel when the prior has per-channel values).
.wb_compare_table <- function(scenarios, mapping, data) {
  rows <- lapply(names(scenarios), function(nm) {
    eff <- .wb_effective_priors(scenarios[[nm]], mapping, data)
    custom <- names(scenarios[[nm]]$priors)
    do.call(rbind, lapply(names(eff), function(f) {
      data.frame(
        Scenario = nm,
        Field = f,
        Prior = .wb_format_dist(eff[[f]]),
        Source = if (f %in% custom) "set in scenario" else "Meridian",
        `Median and 90% interval` = paste(.wb_prior_summary_text(eff[[f]], f), collapse = "; "),
        check.names = FALSE, stringsAsFactors = FALSE
      )
    }))
  })
  do.call(rbind, rows)
}
