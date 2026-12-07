# Turn a meridian_config into a reproducible R script. Config-dependent calls
# are built as R expressions and formatted one argument per line; the fixed
# scaffolding around them is plain text. The result only calls exported
# meridianR functions and base R.

code_value <- function(x) {
  if (inherits(x, "meridian_dist")) return(dist_call(x))
  if (is.list(x)) return(rlang::call2("list", !!!lapply(x, code_value)))
  if (is.integer(x)) x <- as.double(x)
  unname(x)
}

spec_value_code <- function(x) code_value(x)

syntactic_name <- function(x) {
  ifelse(make.names(x) == x, x, paste0("`", gsub("`", "\\\\`", x), "`"))
}

# Format a call one argument per line when it does not fit on one line.
# `indent` is the indentation of the line the call starts on and `used` the
# width already taken on that line (for example by "name = ").
format_code <- function(x, indent = 0L, width = 80L, used = indent) {
  one <- deparse1(x, width.cutoff = 500L)
  if (!is.call(x) || nchar(one) + used <= width) return(one)
  fn <- deparse1(x[[1]])
  args <- as.list(x)[-1]
  if (!length(args)) return(one)
  nms <- names(args) %||% rep("", length(args))
  inner <- indent + 2L
  pad <- strrep(" ", inner)
  parts <- vapply(seq_along(args), function(i) {
    lead <- if (nzchar(nms[[i]])) paste0(syntactic_name(nms[[i]]), " = ") else ""
    paste0(lead, format_code(args[[i]], inner, width, used = inner + nchar(lead)))
  }, character(1))
  paste0(fn, "(\n", pad, paste(parts, collapse = paste0(",\n", pad)), "\n", strrep(" ", indent), ")")
}

assign_code <- function(name, value) {
  paste0(name, " <- ", format_code(value, indent = 0L, used = nchar(name) + 4L))
}

scenario_spec_call <- function(cfg, scenario) {
  args <- lapply(scenario_spec_args(cfg, scenario), code_value)
  priors <- scenario_priors(cfg, scenario)
  if (length(priors)) {
    args$prior <- rlang::call2("prior_distribution", !!!lapply(priors, dist_call))
  }
  rlang::call2("model_spec", !!!args)
}

data_lines <- function(cfg, data_expr) {
  if (!is.null(data_expr)) {
    if (is.call(data_expr) || is.symbol(data_expr)) data_expr <- deparse1(data_expr)
    return(paste0("data <- ", data_expr))
  }
  src <- cfg$data$source
  if (is.null(src)) {
    return(c("# Replace with your long-format data frame.", "data <- read.csv(\"path/to/data.csv\")"))
  }
  kind <- sub(":.*$", "", src)
  value <- sub("^[^:]*:", "", src)
  switch(kind,
    package = paste0("data <- meridianR::", value),
    file = c("# Update this path to where the data file lives.",
             paste0("data <- read.csv(", encodeString(value, quote = "\""), ", check.names = FALSE)")),
    object = {
      ok <- !inherits(tryCatch(parse(text = value), error = identity), "error")
      if (ok) paste0("data <- ", value) else c("# Replace with your long-format data frame.", "data <- NULL")
    },
    c("# Replace with your long-format data frame.", "data <- read.csv(\"path/to/data.csv\")")
  )
}

seed_arg <- function(seed) if (is.null(seed)) list() else list(seed = as.double(seed))

#' Generate R code from a model configuration
#'
#' Writes a reproducible script for a [meridian_config()]: binding Python,
#' loading the data, [as_meridian_input()], one [model_spec()] per scenario,
#' prior-only checks, and the fitting and comparison code. For a
#' [funnel_config()], the script builds, checks and fits both stages and ends
#' with the full-funnel ROI decomposition ([full_funnel_analyzer()]). The script only
#' uses exported meridianR functions, so it keeps working outside the
#' workbench.
#'
#' @param cfg A `meridian_config` or `meridian_funnel_config`.
#' @param scenarios Scenario names to include. Defaults to all of them.
#' @param sections Which parts to write: `"data"` (setup, data, and model
#'   input), `"prior_check"` (prior sampling and checks, no MCMC), and
#'   `"fit_compare"` (MCMC fitting, diagnostics, and comparison across
#'   scenarios).
#' @param data_expr Optional R expression (or string) for the data, replacing
#'   the one derived from the configuration's `data_source`.
#'
#' @return A `meridian_code` object: a character vector of lines, printed as
#'   code. Write it to a file with `writeLines()`.
#' @seealso [meridian_config()], [config_model()]
#' @export
#'
#' @examples
#' cfg <- meridian_config(
#'   kpi = "conversions", time = "week", geo = "region",
#'   channels = data.frame(
#'     channel = c("TV", "Search"),
#'     media = c("tv_impressions", "search_clicks"),
#'     spend = c("tv_spend", "search_spend")
#'   ),
#'   controls = "price_index", data_source = "package:sales",
#'   scenarios = list(informed = config_scenario(
#'     spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
#'     priors = list(contribution_m = prior_beta(c(3, 2), c(20, 30)))
#'   )),
#'   check = list(seed = 2025)
#' )
#' config_code(cfg)
config_code <- function(cfg, scenarios = NULL, sections = c("data", "prior_check", "fit_compare"),
                        data_expr = NULL) {
  funnel <- inherits(cfg, "meridian_funnel_config")
  if (!funnel && !inherits(cfg, "meridian_config")) {
    cli::cli_abort("{.arg cfg} must be a {.cls meridian_config} or {.cls meridian_funnel_config}.")
  }
  scenarios <- scenarios %||% names(cfg$scenarios)
  if (!is.character(scenarios) || !length(scenarios) || !all(scenarios %in% names(cfg$scenarios))) {
    cli::cli_abort("{.arg scenarios} must name scenarios in {.arg cfg}: {.val {names(cfg$scenarios)}}.")
  }
  sections <- unique(match.arg(sections, several.ok = TRUE))
  if (funnel) return(funnel_config_code(cfg, scenarios, sections, data_expr))
  check <- cfg$check
  fit <- cfg$fit
  multi <- length(scenarios) > 1L
  channels <- cfg$channels$channel
  lines <- c(
    "# Generated by meridianR::config_code() from a reviewed configuration.",
    paste0("# Scenario", if (multi) "s", ": ", paste(scenarios, collapse = ", "), ".")
  )

  if ("data" %in% sections) {
    input_call <- rlang::call2("as_meridian_input", quote(data), !!!config_input_args(cfg))
    lines <- c(lines,
      "",
      "library(meridianR)",
      "# Binds this machine's Meridian environment: options(meridianR.python) or",
      "# MERIDIANR_PYTHON if set, else the \"r-meridian\" virtualenv.",
      "use_meridian_env()",
      "meridian_version()  # record the Meridian release used",
      "",
      data_lines(cfg, data_expr),
      "",
      assign_code("input", input_call)
    )
  }

  needs_specs <- any(c("prior_check", "fit_compare") %in% sections)
  if (needs_specs) {
    order_note <- if (length(channels) > 1L) {
      paste0("# Per-channel prior values follow the channel order: ", paste(channels, collapse = ", "), ".")
    }
    if (multi) {
      variants <- rlang::call2("list", !!!stats::setNames(
        lapply(scenarios, function(s) scenario_spec_call(cfg, s)), scenarios
      ))
      lines <- c(lines, "", order_note, assign_code("variants", variants))
    } else {
      lines <- c(lines, "", order_note, assign_code("spec", scenario_spec_call(cfg, scenarios)))
    }
  }

  sample_call <- rlang::call2("sample_prior", quote(mmm), n_draws = as.double(check$n_draws), !!!seed_arg(check$seed))
  cl <- check$confidence_level
  cl_args <- if (isTRUE(all.equal(cl, 0.9))) list() else list(confidence_level = cl)
  caveat <- c(
    "# The interval represents uncertainty in the expected outcome across prior",
    "# parameter draws and excludes observation-level likelihood noise."
  )

  if ("prior_check" %in% sections) {
    lines <- c(lines, "", "# ---- Prior check (no MCMC) ----")
    if (multi) {
      lines <- c(lines,
        "prior_models <- lapply(variants, function(spec) {",
        "  mmm <- meridian_model(input, spec)",
        paste0("  ", deparse1(sample_call)),
        "  mmm",
        "})",
        "lapply(prior_models, prior_table, compare = TRUE)",
        "prior_summary <- do.call(rbind, lapply(names(prior_models), function(nm) {",
        paste0("  pm <- ", deparse1(rlang::call2("prior_metrics", quote(prior_models[[nm]]), !!!cl_args))),
        "  pm$variant <- nm",
        "  pm",
        "}))",
        "prior_summary[prior_summary$metric %in% c(\"mean\", \"ci_lo\", \"ci_hi\"),",
        "              c(\"variant\", \"channel\", \"metric\", \"roi\", \"pct_of_contribution\")]",
        caveat,
        paste0(
          "plot_prior_predictive(prior_models[[",
          encodeString(if (cfg$selected %in% scenarios) cfg$selected else scenarios[[1]], quote = "\""),
          "]]", if (length(cl_args)) paste0(", confidence_level = ", cl), ")"
        )
      )
    } else {
      lines <- c(lines,
        "mmm <- meridian_model(input, spec)",
        "prior_table(mmm, compare = TRUE)",
        deparse1(sample_call),
        deparse1(rlang::call2("prior_metrics", quote(mmm), !!!cl_args)),
        caveat,
        deparse1(rlang::call2("plot_prior_predictive", quote(mmm), !!!cl_args))
      )
    }
  }

  if ("fit_compare" %in% sections) {
    fit_args <- c(
      list(prior_draws = as.double(check$n_draws)),
      lapply(fit[c("n_chains", "n_adapt", "n_burnin", "n_keep")], as.double),
      seed_arg(fit$seed %||% check$seed)
    )
    lines <- c(lines, "", "# ---- Fit (MCMC) ----")
    if (multi) {
      fit_call <- rlang::call2("fit", quote(mmm), !!!fit_args)
      lines <- c(lines,
        "fit_variant <- function(spec) {",
        "  mmm <- meridian_model(input, spec)",
        paste0("  ", format_code(fit_call, indent = 2L)),
        "  mmm",
        "}",
        "models <- lapply(variants, fit_variant)",
        "lapply(models, rhat_summary)",
        "",
        "# Posterior ROI and contribution by scenario. Fit statistics usually barely",
        "# move across priors while ROI and contribution can, so fit alone cannot",
        "# pick the prior.",
        "compare <- do.call(rbind, lapply(names(models), function(nm) {",
        "  s <- summary_metrics(models[[nm]])",
        "  s <- s[s$distribution == \"posterior\" & s$metric %in% c(\"mean\", \"ci_lo\", \"ci_hi\"),",
        "         c(\"channel\", \"metric\", \"roi\", \"pct_of_contribution\")]",
        "  s$variant <- nm",
        "  s",
        "}))",
        "compare"
      )
    } else {
      if (!"prior_check" %in% sections) lines <- c(lines, "mmm <- meridian_model(input, spec)")
      lines <- c(lines,
        format_code(rlang::call2("fit", quote(mmm), !!!fit_args)),
        "rhat_summary(mmm)",
        "summary(mmm)",
        "plot_roi(mmm)"
      )
    }
  }

  structure(lines, class = "meridian_code")
}

#' @export
print.meridian_code <- function(x, ...) {
  cat(unclass(x), sep = "\n")
  invisible(x)
}

#' @export
as.character.meridian_code <- function(x, ...) unclass(x)
