# Setup: Python, backends, versions

## Install once

```r
library(meridianR)
install_meridian()                              # Meridian 2.2.1 in the "r-meridian" virtualenv
install_meridian(meridian_version = "1.7.1")    # pin another supported release
install_meridian(backend = "tensorflow")        # or "jax"; NULL uses Meridian's default
install_meridian(gpu = TRUE)                    # CUDA build
```

- `install_meridian()` needs Python 3.11 to 3.13. If no suitable Python exists,
  it installs one (with `uv` when available).
- Supported Meridian releases are 1.7.1 to 2.2.1. Other versions are refused.
- After installing, restart R.

## Every session

The first line of any script that uses meridianR:

```r
reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)
```

- reticulate binds one Python per R session. An interpreter pinned by
  `RETICULATE_PYTHON` or the IDE wins over meridianR's default. The error
  "another version of Python has already been initialized" means the wrong one
  started: restart R and put the line above first.
- In RStudio you can instead select the `r-meridian` virtualenv under
  Tools > Global Options > Python.
- `reticulate::py_config()` shows which Python is active.
- Meridian in another environment (a uv or venv folder): call
  `use_meridian_env("~/project/.venv")` first instead, or set
  `options(meridianR.python = "~/project/.venv")` in `.Rprofile` (or
  `MERIDIANR_PYTHON` in `.Renviron`) so it is bound when meridianR loads.
  `run_prior_workbench(python = "~/project/.venv")` does the same for the app.
  Generated scripts start with `use_meridian_env()`, which uses the option, the
  variable, then `r-meridian`.
- `meridian_available()` imports Meridian, which starts Python. Don't call it
  where Python should not start yet (for example while an app is loading).

## Backend

- Meridian 2.2 defaults to JAX; earlier releases use TensorFlow.
- `use_backend("jax")` or `use_backend("tensorflow")` must run before Meridian is
  first imported in the session. A switch after import may need a restart.

## Version and warnings

- `meridian_version()` returns the installed Meridian version. meridianR warns
  (class `meridianR_version_warning`) if it is outside the supported window.
- Meridian's Python warnings arrive as R warnings of class
  `meridian_python_warning`, so `suppressWarnings()` and `withCallingHandlers()`
  work. `options(meridianR.reformat_warnings = FALSE)` restores the raw output.

## Escape hatch

`meridian` is the imported Python module. Use it only for things meridianR does
not wrap:

```r
meridian$constants$ADSTOCK_DECAY_FUNCTIONS
```
