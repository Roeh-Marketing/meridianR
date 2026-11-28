# Python performs the xarray -> pandas conversion before reticulate sees the
# result; otherwise reticulate may eagerly convert the intermediate objects.
.model_draws_cache <- new.env(parent = emptyenv())

model_draw_helpers <- function() {
  if (is.null(.model_draws_cache$python)) {
    .model_draws_cache$python <- reticulate::py_run_string(
      paste(
        "def tidy_model_draws(inference_data, group, variable):",
        "    return getattr(inference_data, group)[variable].to_dataframe().reset_index()",
        sep = "\n"
      ),
      local = TRUE,
      convert = FALSE
    )
  }
  .model_draws_cache$python
}

#' Extract tidy draws from a Meridian model
#'
#' Returns draws for one model variable with chain, draw, and coordinate columns
#' preserved. Call [sample_prior()] or [sample_posterior()] first if the
#' requested group is not present.
#'
#' @param model A `meridian_model`.
#' @param variable Name of a variable in Meridian's inference data, such as
#'   `"alpha_m"` or `"roi_m"`.
#' @param group Which draw group to extract: `"prior"` or `"posterior"`.
#'
#' @return A tibble with `chain`, `draw`, the variable's coordinate columns,
#'   `value`, `parameter`, and `group`.
#' @seealso [sample_prior()], [sample_posterior()], [plot_prior_posterior()]
#' @export
#'
#' @examples
#' \dontrun{
#' model_draws(mmm, "alpha_m", group = "posterior")
#' }
model_draws <- function(model, variable, group = c("posterior", "prior")) {
  ensure_meridian()
  if (!inherits(model, "meridian_model")) {
    cli::cli_abort("{.arg model} must be a {.cls meridian_model}.")
  }
  if (!is.character(variable) || length(variable) != 1L || is.na(variable) ||
      !nzchar(variable)) {
    cli::cli_abort("{.arg variable} must be one non-empty variable name.")
  }
  group <- match.arg(group)

  inference_data <- model$inference_data
  available_groups <- tryCatch(
    reticulate::py_to_r(inference_data$groups()),
    error = function(e) character()
  )
  if (!group %in% available_groups) {
    method <- if (identical(group, "prior")) "sample_prior(model)" else "sample_posterior(model)"
    cli::cli_abort(
      "No {.val {group}} draws are available. Run {.code {method}} first."
    )
  }

  draws <- tryCatch(
    reticulate::py_to_r(
      model_draw_helpers()$tidy_model_draws(inference_data, group, variable)
    ),
    error = function(e) {
      cli::cli_abort(
        "Variable {.val {variable}} is not present in the {.val {group}} draws.",
        parent = e
      )
    }
  )
  draws <- tibble::as_tibble(draws)
  if (!variable %in% names(draws)) {
    cli::cli_abort(
      "Meridian returned draws for {.val {variable}} without a value column."
    )
  }
  names(draws)[names(draws) == variable] <- "value"
  draws$parameter <- variable
  draws$group <- group
  tibble::as_tibble(draws)
}
