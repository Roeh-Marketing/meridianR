# Python environment and backends

meridianR is an R interface to Google Meridian, which is a Python
library. R talks to it through
[reticulate](https://rstudio.github.io/reticulate/). This article covers
installing the Python side, binding the right interpreter in each
session, choosing a compute backend, and how Meridian’s Python warnings
appear in R.

## Install once

``` r

library(meridianR)

install_meridian()                              # Meridian 2.2.1 in the "r-meridian" virtualenv
install_meridian(meridian_version = "1.7.1")    # pin another supported release
install_meridian(backend = "tensorflow")        # or "jax"; NULL uses Meridian's default
install_meridian(gpu = TRUE)                    # CUDA build
```

- Meridian needs **Python 3.11 to 3.13**. If no suitable Python is
  found,
  [`install_meridian()`](https://roeh-marketing.github.io/meridianR/reference/install_meridian.md)
  installs one first (via `uv` when available).
- It installs tested Meridian releases in the range **1.7.1 through
  2.2.1**, 2.2.1 by default. Choose an exact version in this range with
  `meridian_version`; versions outside it are refused. The boundary
  versions have passed the integration suite; intermediate releases are
  in the supported range but not individually listed in the test matrix
  yet.
- Restart R after installing.

If you skip this step, reticulate provisions an environment
automatically the first time you use a Meridian function. A persistent
`r-meridian` environment is faster to start and easier to reason about.

## Every session: bind Python first

Make this the first line of any script that uses meridianR:

``` r

reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)
meridian_version()
```

reticulate can bind only **one** Python per R session, and an
interpreter pinned by `RETICULATE_PYTHON` or your IDE takes precedence
over meridianR’s default. meridianR warns at load time when
`RETICULATE_PYTHON` points elsewhere.

If another Python was initialized first, you will see:

    ERROR: The requested version of Python (...) cannot be used, as another version
    of Python (...) has already been initialized.

Retrying won’t help. Restart R and point reticulate at `r-meridian`
**before** anything else touches Python:

- In **RStudio**: Tools \> Global Options \> Python \> Select \> Virtual
  Environments \> `r-meridian` (or set it per project), then restart the
  session.
- In a **fresh session**, put the
  [`use_virtualenv()`](https://rstudio.github.io/reticulate/reference/use_python.html)
  line above first.

To see which Python is active, run
[`reticulate::py_config()`](https://rstudio.github.io/reticulate/reference/py_config.html).

Note that
[`meridian_available()`](https://roeh-marketing.github.io/meridianR/reference/meridian_available.md)
imports Meridian, which starts Python. Don’t call it where Python should
not start yet, for example in code that runs while a package or app is
loading.

## Backend

meridianR uses **Meridian’s default backend**: JAX from Meridian 2.2
(where TensorFlow is deprecated upstream), TensorFlow before that. To
override it:

``` r

reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)
use_backend("tensorflow")   # or "jax"
```

Call
[`use_backend()`](https://roeh-marketing.github.io/meridianR/reference/use_backend.md)
before Meridian is first imported in the session. A switch after import
may need a restart.

## Supported versions

[`meridian_version()`](https://roeh-marketing.github.io/meridianR/reference/meridian_version.md)
returns the installed Meridian version. When Meridian is first imported,
meridianR warns (with class `meridianR_version_warning`) if the active
environment holds a release outside the supported window.

## Saved models across versions

[`save_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md)
writes Meridian’s versioned schema format for `.binpb` and `.txtpb`
paths, which other Meridian versions can read, and the legacy pickle
format for `.pkl` paths, which only reloads under the same Meridian
version and is deprecated from Meridian 2.2. Prefer `.binpb` if you
might upgrade Meridian later.

``` r

save_model(mmm, "mmm.binpb")
mmm <- load_model("mmm.binpb")
```

## Python warnings

Meridian emits warnings through Python’s `warnings` module, which
normally print raw, with a file path and line number. meridianR reroutes
them so they arrive as ordinary R warnings of class
`meridian_python_warning`, formatted with cli. That means the usual R
tools work:

``` r

suppressWarnings(fit(mmm))

withCallingHandlers(
  fit(mmm),
  meridian_python_warning = function(w) {
    message("Meridian: ", conditionMessage(w))
    invokeRestart("muffleWarning")
  }
)
```

To keep the raw Python output instead, set this before first use:

``` r

options(meridianR.reformat_warnings = FALSE)
```

## Dropping down to Python

Everything in Meridian is reachable through the `meridian` module
handle, the low-level escape hatch beneath the wrappers. Use it for
things meridianR does not wrap:

``` r

meridian$constants$ADSTOCK_DECAY_FUNCTIONS
meridian$analysis$analyzer$Analyzer(mmm)
```
