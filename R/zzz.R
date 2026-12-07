.onLoad <- function(libname, pkgname) {
  # Honor a backend selected via the `meridianR.backend` option (or an existing
  # MERIDIAN_BACKEND value) before Python starts. Meridian reads this
  # environment variable at import time to choose its TensorFlow or JAX backend.
  backend <- getOption(
    "meridianR.backend",
    default = Sys.getenv("MERIDIAN_BACKEND", unset = "")
  )
  if (nzchar(backend)) {
    Sys.setenv(MERIDIAN_BACKEND = tolower(backend))
  }

  # Prefer, in order: an environment configured for this machine
  # (options(meridianR.python = ) or MERIDIANR_PYTHON, e.g. a uv .venv), then
  # the persistent environment created by install_meridian(). These calls only
  # record a preference; Python is not started here, and RETICULATE_PYTHON
  # still takes precedence inside reticulate.
  has_meridian_env <- FALSE
  configured <- configured_meridian_env()
  if (!is.null(configured)) {
    python <- tryCatch(resolve_meridian_python(configured), error = function(e) NULL)
    if (!is.null(python)) {
      try(reticulate::use_python(python, required = FALSE), silent = TRUE)
      has_meridian_env <- TRUE
    }
  }
  venv <- getOption("meridianR.virtualenv", default = "r-meridian")
  if (!has_meridian_env && nzchar(venv) && reticulate::virtualenv_exists(venv)) {
    try(reticulate::use_virtualenv(venv, required = FALSE), silent = TRUE)
    has_meridian_env <- TRUE
  }

  # Declare the Python dependency for reticulate's automatic environment only
  # when no persistent Meridian environment exists. Respect an explicit
  # version selection so a supported older release is not replaced by default.
  if (!has_meridian_env) {
    meridian_version <- getOption(
      "meridianR.meridian_version",
      default = Sys.getenv("MERIDIAN_VERSION", unset = meridian_default_version)
    )
    reticulate::py_require(meridian_pip_spec(meridian_version = meridian_version))
  }

  # Populate the module handle declared in tethers.R with a lazy proxy. The
  # `<<-` superassignment updates the namespace binding while it is still
  # mutable inside .onLoad(). Python is NOT started here; the import is realized
  # on first access to `meridian$...`.
  meridian <<- reticulate::import("meridian", delay_load = list(
    on_load = function() {
      configure_py_warnings()
      check_meridian_version()
    }
  ))
}

.onAttach <- function(libname, pkgname) {
  # Warn (without starting Python) when RETICULATE_PYTHON is pinned to an
  # interpreter other than the Meridian environment -- a common cause of
  # "another version of Python has already been initialized" errors, e.g. when
  # an IDE selects a different interpreter.
  configured <- configured_meridian_env()
  if (!is.null(configured)) {
    python <- tryCatch(resolve_meridian_python(configured), error = function(e) NULL)
    if (is.null(python)) {
      packageStartupMessage(sprintf(
        "meridianR: the configured Python environment '%s' (meridianR.python / MERIDIANR_PYTHON) was not found.",
        configured
      ))
    } else {
      rp <- Sys.getenv("RETICULATE_PYTHON", unset = "")
      if (nzchar(rp) && !same_python(rp, python)) {
        packageStartupMessage(sprintf(
          "meridianR: RETICULATE_PYTHON ('%s') overrides the configured environment '%s'.",
          rp, configured
        ))
      }
    }
    return(invisible())
  }
  venv <- getOption("meridianR.virtualenv", default = "r-meridian")
  rp <- Sys.getenv("RETICULATE_PYTHON", unset = "")
  if (nzchar(rp) && !grepl(venv, rp, fixed = TRUE) &&
      reticulate::virtualenv_exists(venv)) {
    packageStartupMessage(
      sprintf(
        paste0(
          "meridianR: RETICULATE_PYTHON is set to '%s', not the '%s' environment.\n",
          "If Meridian fails to import, run reticulate::use_virtualenv(\"%s\", required = TRUE)\n",
          "before other code, or point your IDE's Python interpreter at that environment."
        ),
        rp, venv, venv
      )
    )
  }
}
