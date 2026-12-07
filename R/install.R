# Installation and Python environment management.

meridian_default_version <- "2.2.1"
meridian_min_version <- "1.7.1"
meridian_max_version <- "2.2.1"

#' Install Meridian and its Python dependencies
#'
#' Creates (or reuses) a persistent Python virtual environment and installs the
#' `google-meridian` package together with the backend of your choice. Once
#' installed, meridianR will use this environment automatically in future
#' sessions.
#'
#' If you skip this step, meridianR still works: [reticulate::py_require()] (set
#' up on load) will provision an ephemeral environment containing Meridian the
#' first time Python is used. `install_meridian()` is recommended when you want
#' a reusable environment, a specific Meridian version, or GPU support.
#'
#' If no Python interpreter satisfying `python_version` is found, one is
#' installed first -- with `uv` when it is on the `PATH`, otherwise with
#' [reticulate::install_python()].
#'
#' @param envname Name of (or path to) the virtual environment to install into.
#'   Defaults to `"r-meridian"`.
#' @param ... Additional arguments passed to [reticulate::py_install()].
#' @param backend `NULL` (default) to use Meridian's own default backend --
#'   JAX from Meridian 2.2, TensorFlow before that -- or `"tensorflow"` /
#'   `"jax"` to choose one. `"jax"` also installs the `google-meridian[jax]`
#'   extra (needed on Meridian 1.x). An explicit choice applies to the current
#'   session; use [use_backend()] at the start of later sessions.
#' @param gpu Logical; if `TRUE`, install the CUDA GPU build
#'   (`google-meridian[and-cuda]`). Ignored on platforms without CUDA support.
#' @param meridian_version Exact version of `google-meridian` to install.
#'   Supported versions currently range from 1.7.1 through 2.2.1; the default
#'   is the newest tested release.
#' @param python_version Python version constraint used when creating a new
#'   environment. Meridian's JAX dependency needs Python >= 3.11, and
#'   TensorFlow does not yet publish wheels for Python 3.14.
#' @param new_env If `TRUE`, any existing environment of the same name is
#'   removed before installing. Defaults to `TRUE` only for the default
#'   `"r-meridian"` environment.
#'
#' @return The environment name, invisibly.
#' @export
#'
#' @examples
#' \dontrun{
#' # Default CPU install of the newest tested Meridian release
#' install_meridian()
#'
#' # A specific supported release, in its own environment
#' install_meridian("r-meridian-1.7.1", meridian_version = "1.7.1")
#'
#' # GPU build
#' install_meridian(gpu = TRUE)
#'
#' # Force a backend instead of Meridian's default
#' install_meridian(backend = "tensorflow")
#' }
install_meridian <- function(envname = "r-meridian",
                             ...,
                             backend = NULL,
                             gpu = FALSE,
                             meridian_version = meridian_default_version,
                             python_version = ">=3.11,<3.14",
                             new_env = identical(envname, "r-meridian")) {
  if (!is.null(backend)) {
    backend <- match.arg(backend, c("tensorflow", "jax"))
  }
  validate_meridian_version(meridian_version)
  pkg <- meridian_pip_spec(
    backend = backend,
    gpu = gpu,
    meridian_version = meridian_version
  )

  python_floor <- regmatches(
    python_version,
    regexpr("[0-9]+\\.[0-9]+", python_version)
  )
  if (!length(python_floor) || !nzchar(python_floor) ||
      numeric_version(python_floor) < "3.11") {
    cli::cli_abort("Meridian requires Python 3.11 or newer in this package.")
  }

  if (isTRUE(new_env) && reticulate::virtualenv_exists(envname)) {
    reticulate::virtualenv_remove(envname, confirm = FALSE)
  }

  # reticulate's uv-backed provisioning may otherwise use a user cache that
  # is not writable in managed or containerized environments.
  old_uv_cache <- Sys.getenv("UV_CACHE_DIR", unset = NA_character_)
  if (is.na(old_uv_cache)) {
    uv_cache <- file.path(tempdir(), "meridianR-uv-cache")
    dir.create(uv_cache, recursive = TRUE, showWarnings = FALSE)
    Sys.setenv(UV_CACHE_DIR = uv_cache)
    on.exit(Sys.unsetenv("UV_CACHE_DIR"), add = TRUE)
  }
  on.exit({
    if (!is.na(old_uv_cache)) Sys.setenv(UV_CACHE_DIR = old_uv_cache)
  }, add = TRUE)

  # py_install() creates virtual environments but does not install Python
  # itself, so make sure an interpreter satisfying `python_version` exists.
  ensure_python_starter(python_version, python_floor)

  tryCatch(
    reticulate::py_install(
      packages = pkg,
      envname = envname,
      pip = TRUE,
      python_version = python_version,
      ...
    ),
    error = function(e) {
      cli::cli_abort(
        c(
          "Could not install Meridian into {.val {envname}}.",
          "i" = "Requested Python: {.val {python_version}}; package: {.val {pkg}}.",
          "i" = "Check that Python can be downloaded and that the environment path is writable.",
          "x" = conditionMessage(e)
        ),
        parent = e
      )
    }
  )

  options(
    meridianR.virtualenv = envname,
    meridianR.meridian_version = meridian_version
  )
  if (!is.null(backend)) options(meridianR.backend = backend)

  cli::cli_alert_success("Installed {.val {pkg}} into virtualenv {.val {envname}}.")
  cli::cli_alert_info(
    "Restart R to use it, or call reticulate::use_virtualenv({.val {envname}}) first."
  )
  invisible(envname)
}

# Make sure reticulate can find a Python interpreter satisfying `constraint` to
# seed the virtual environment. When none exists, provision one: prefer uv
# (fast, prebuilt, already used by reticulate), falling back to pyenv via
# reticulate::install_python() (which compiles from source).
ensure_python_starter <- function(constraint, floor) {
  if (!is.null(reticulate::virtualenv_starter(constraint))) {
    return(invisible(TRUE))
  }
  cli::cli_alert_info(
    "No Python satisfying {.val {constraint}} found; installing Python {floor}."
  )
  uv <- Sys.which("uv")
  if (nzchar(uv)) {
    status <- system2(uv, c("python", "install", floor))
    if (identical(status, 0L) &&
        !is.null(reticulate::virtualenv_starter(constraint))) {
      return(invisible(TRUE))
    }
  }
  tryCatch(
    reticulate::install_python(version = paste0(floor, ":latest"), optimized = FALSE),
    error = function(e) {
      cli::cli_abort(
        c(
          "Could not install Python {.val {floor}}.",
          "i" = "Meridian needs Python {.val {constraint}}.",
          "i" = "Install a compatible Python (e.g. {.code uv python install {floor}}) and retry.",
          "x" = conditionMessage(e)
        ),
        parent = e
      )
    }
  )
  invisible(TRUE)
}

validate_meridian_version <- function(version) {
  if (length(version) != 1L || is.na(version) ||
      !grepl("^[0-9]+\\.[0-9]+\\.[0-9]+$", version)) {
    cli::cli_abort("{.arg meridian_version} must be an exact release version.")
  }
  version <- numeric_version(version)
  if (version < numeric_version(meridian_min_version) ||
      version > numeric_version(meridian_max_version)) {
    cli::cli_abort(
      "Supported Meridian versions are {.val {meridian_min_version}} through {.val {meridian_max_version}}."
    )
  }
  invisible(TRUE)
}

# Build the pip requirement string with the appropriate extras. The `schema`
# extra is always included: it provides Meridian's schema-based model
# serializer used by save_model() / load_model().
meridian_pip_spec <- function(backend = NULL, gpu = FALSE,
                              meridian_version = meridian_default_version) {
  extras <- character()
  if (isTRUE(gpu)) extras <- c(extras, "and-cuda")
  if (identical(backend, "jax")) extras <- c(extras, "jax")
  extras <- c(extras, "schema")
  sprintf(
    "google-meridian[%s]==%s",
    paste(extras, collapse = ","), meridian_version
  )
}

#' Select the Meridian compute backend
#'
#' Meridian can run on a TensorFlow or a JAX backend. Meridian 1.x defaults to
#' TensorFlow; from Meridian 2.2, JAX is the default and TensorFlow is
#' deprecated upstream.
#' The backend is read from the `MERIDIAN_BACKEND` environment variable when the
#' Meridian Python module is first imported, so for a reliable switch call
#' `use_backend()` *before* any other meridianR function in a session. If
#' Meridian is already loaded, `use_backend()` additionally attempts a runtime
#' switch, which may not take full effect until the session is restarted.
#'
#' @param backend `"tensorflow"` or `"jax"`.
#'
#' @return The selected backend, invisibly.
#' @export
#'
#' @examples
#' \dontrun{
#' use_backend("jax")
#' }
use_backend <- function(backend = c("tensorflow", "jax")) {
  backend <- match.arg(backend)
  options(meridianR.backend = backend)
  Sys.setenv(MERIDIAN_BACKEND = backend)

  if (meridian_available()) {
    meridian$backend$config$set_backend(backend)
    cli::cli_alert_info(
      "Meridian is already loaded; backend switched to {.val {backend}} at runtime. Restart R if you hit backend errors."
    )
  } else {
    cli::cli_alert_success("Meridian backend set to {.val {backend}}.")
  }
  invisible(backend)
}

#' Is the Meridian Python package available?
#'
#' Checks whether the `meridian` Python module can be imported in the active
#' reticulate configuration. The first call may initialize Python (and, if no
#' environment is configured, trigger [reticulate::py_require()] provisioning).
#'
#' @return `TRUE` or `FALSE`.
#' @export
meridian_available <- function() {
  reticulate::py_module_available("meridian")
}

#' Installed Meridian version
#'
#' @return A string with the Meridian Python package version.
#' @export
meridian_version <- function() {
  ensure_meridian()
  reticulate::py_to_r(meridian[["__version__"]])
}

# Internal: error helpfully if Meridian cannot be imported, distinguishing
# "not installed" from "the wrong Python interpreter is active" (a common
# reticulate pitfall when an IDE or RETICULATE_PYTHON pins another environment).
ensure_meridian <- function(call = rlang::caller_env()) {
  if (meridian_available()) {
    return(invisible(TRUE))
  }

  venv <- getOption("meridianR.virtualenv", default = "r-meridian")
  cfg <- tryCatch(reticulate::py_config(), error = function(e) NULL)
  active <- if (!is.null(cfg)) {
    sprintf("%s (Python %s)", cfg$python, cfg$version)
  } else {
    "none initialized"
  }

  msg <- c("Meridian could not be imported.", "i" = "Active Python: {active}.")
  configured <- configured_meridian_env()
  if (!is.null(configured)) {
    msg <- c(
      msg,
      "i" = "This machine is configured to use {.val {configured}} (option {.code meridianR.python} or {.envvar MERIDIANR_PYTHON}).",
      ">" = "Check that Meridian is installed there, or restart R and call {.code meridianR::use_meridian_env()} before anything else uses Python."
    )
  } else if (reticulate::virtualenv_exists(venv)) {
    msg <- c(
      msg,
      "i" = "Meridian is installed in the {.val {venv}} environment, but a different Python is active.",
      ">" = "Restart R, then run {.code meridianR::use_meridian_env(\"{venv}\")} before anything else -- or set your IDE's Python interpreter to that environment."
    )
  } else {
    msg <- c(
      msg,
      "i" = "Install it with {.run meridianR::install_meridian()}, or use an existing environment (such as a uv {.file .venv}): restart R and call {.code meridianR::use_meridian_env(\"path/to/.venv\")}, or set {.code options(meridianR.python = )} in your {.file .Rprofile}."
    )
  }
  cli::cli_abort(msg, call = call)
}

# ---- Choosing the Python environment --------------------------------------------

# The environment the user configured for this machine, if any: the
# `meridianR.python` option, else the MERIDIANR_PYTHON environment variable.
configured_meridian_env <- function() {
  opt <- getOption("meridianR.python")
  if (is_string(opt)) return(opt)
  env <- Sys.getenv("MERIDIANR_PYTHON", unset = "")
  if (nzchar(env)) env else NULL
}

# An absolute path that keeps the last component as given. A venv's
# bin/python is a symlink to the base interpreter, and Python only knows it is
# in the venv when started through the link, so the link must not be resolved.
abs_python_path <- function(path) {
  file.path(normalizePath(dirname(path.expand(path)), mustWork = TRUE), basename(path))
}

# A Python executable from a virtualenv name, a venv folder, a uv project
# folder (with .venv/), or an executable path.
resolve_meridian_python <- function(env, call = rlang::caller_env()) {
  if (!is_string(env)) cli::cli_abort("{.arg env} must be a single string.", call = call)
  path <- path.expand(env)
  if (file.exists(path) && !dir.exists(path)) {
    return(abs_python_path(path))
  }
  if (dir.exists(path) && dir.exists(file.path(path, ".venv")) &&
      !file.exists(file.path(path, "pyvenv.cfg"))) {
    path <- file.path(path, ".venv")
  }
  python <- tryCatch(
    reticulate::virtualenv_python(if (dir.exists(path)) normalizePath(path) else env),
    error = function(e) NULL
  )
  if (is.null(python) || !file.exists(python)) {
    cli::cli_abort(c(
      "Can't find a Python environment at {.val {env}}.",
      "i" = "Give a virtualenv name (such as {.val r-meridian}), a venv folder (such as {.file ~/project/.venv}), a uv project folder that contains {.file .venv}, or the path to a Python executable.",
      "i" = "For a conda environment, use {.fn reticulate::use_condaenv} instead."
    ), call = call)
  }
  abs_python_path(python)
}

same_python <- function(a, b) {
  norm <- function(p) tryCatch(abs_python_path(p), error = function(e) path.expand(p))
  identical(norm(a), norm(b))
}

#' Use a specific Python environment for Meridian
#'
#' Points meridianR (through reticulate) at the Python environment that has
#' Meridian installed. Call it at the start of a session, before anything else
#' uses Python, or pass the same value to `run_prior_workbench(python = )`.
#'
#' Any environment works, including one created with uv:
#'
#' ```sh
#' uv venv --python 3.12 ~/project/.venv
#' uv pip install --python ~/project/.venv "google-meridian[schema]==2.2.1"
#' ```
#'
#' To use it in every session without calling this function, set
#' `options(meridianR.python = "~/project/.venv")` in your `.Rprofile`, or
#' `MERIDIANR_PYTHON=~/project/.venv` in your `.Renviron`. meridianR binds it
#' when the package loads.
#'
#' reticulate can only start one Python per R session. If a different Python is
#' already running, `use_meridian_env()` errors: restart R and call it first.
#'
#' @param env A virtualenv name (such as `"r-meridian"`), a venv folder (such
#'   as `"~/project/.venv"`), a uv project folder that contains `.venv`, or the
#'   path to a Python executable. `NULL` (the default) uses, in order, the
#'   `meridianR.python` option, the `MERIDIANR_PYTHON` environment variable,
#'   and the `r-meridian` virtualenv from [install_meridian()]. If none is set,
#'   reticulate's automatic environment with Meridian is used.
#' @param required Passed to [reticulate::use_python()]: with `TRUE`, fail
#'   instead of falling back to another Python.
#'
#' @return The path of the Python executable, invisibly (`NULL` when
#'   reticulate's automatic environment is used).
#' @seealso [install_meridian()], [run_prior_workbench()]
#' @export
#'
#' @examples
#' \dontrun{
#' use_meridian_env("~/project/.venv")       # a uv or venv environment
#' use_meridian_env("r-meridian")            # the install_meridian() default
#' use_meridian_env()                        # whatever this machine is configured to use
#' run_prior_workbench(python = "~/project/.venv")
#' }
use_meridian_env <- function(env = NULL, required = TRUE) {
  if (!is_flag(required)) cli::cli_abort("{.arg required} must be TRUE or FALSE.")
  env <- env %||% configured_meridian_env()
  if (is.null(env)) {
    venv <- getOption("meridianR.virtualenv", default = "r-meridian")
    if (nzchar(venv) && reticulate::virtualenv_exists(venv)) {
      env <- venv
    } else {
      cli::cli_inform(c("i" = "No Meridian environment is configured; reticulate's automatic environment will be used."))
      return(invisible(NULL))
    }
  }
  python <- resolve_meridian_python(env)
  if (reticulate::py_available(initialize = FALSE)) {
    active <- reticulate::py_config()$python
    if (same_python(active, python)) return(invisible(python))
    cli::cli_abort(c(
      "Python is already running from another environment.",
      "i" = "Active: {.file {active}}.",
      "i" = "Requested: {.file {python}}.",
      ">" = "Restart R and call {.code meridianR::use_meridian_env({deparse(env)})} before anything else uses Python, or set {.code options(meridianR.python = {deparse(env)})} in your {.file .Rprofile}."
    ))
  }
  reticulate::use_python(python, required = required)
  options(meridianR.python = python)
  invisible(python)
}

# A short description of the Python meridianR will use or is using, for
# messages and the workbench.
meridian_python_label <- function() {
  if (reticulate::py_available(initialize = FALSE)) {
    return(tryCatch(reticulate::py_config()$python, error = function(e) "unknown"))
  }
  env <- configured_meridian_env()
  if (!is.null(env)) return(env)
  venv <- getOption("meridianR.virtualenv", default = "r-meridian")
  if (nzchar(venv) && reticulate::virtualenv_exists(venv)) return(venv)
  "reticulate's automatic environment"
}
