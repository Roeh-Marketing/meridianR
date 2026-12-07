# Choosing the Python environment: resolution, lookup order, and binding.
# reticulate's runtime calls are mocked, so the session's own Python is never
# touched.

fake_venv <- function(root = withr::local_tempdir(.local_envir = parent.frame())) {
  dir.create(file.path(root, "bin"), recursive = TRUE, showWarnings = FALSE)
  py <- file.path(root, "bin", "python")
  file.create(py)
  Sys.chmod(py, "755")
  writeLines("home = /usr/bin", file.path(root, "pyvenv.cfg"))
  root
}

test_that("environments resolve from a venv folder, a uv project, an executable or a name", {
  venv <- fake_venv()
  expect_equal(resolve_meridian_python(venv), normalizePath(file.path(venv, "bin", "python")))

  project <- withr::local_tempdir()
  writeLines("[project]", file.path(project, "pyproject.toml"))
  fake_venv(file.path(project, ".venv"))
  expect_equal(resolve_meridian_python(project), normalizePath(file.path(project, ".venv", "bin", "python")))

  exe <- file.path(venv, "bin", "python")
  expect_equal(resolve_meridian_python(exe), normalizePath(exe))

  # A venv's python is a symlink to the base interpreter; resolving it would
  # leave the venv, so the link itself is kept.
  linked <- withr::local_tempdir()
  dir.create(file.path(linked, "bin"))
  writeLines("home = /usr/bin", file.path(linked, "pyvenv.cfg"))
  base <- file.path(withr::local_tempdir(), "python3.12")
  file.create(base)
  Sys.chmod(base, "755")
  file.symlink(base, file.path(linked, "bin", "python"))
  expect_equal(resolve_meridian_python(linked), file.path(normalizePath(file.path(linked, "bin")), "python"))
  expect_equal(resolve_meridian_python(file.path(linked, "bin", "python")),
               file.path(normalizePath(file.path(linked, "bin")), "python"))

  expect_error(resolve_meridian_python(file.path(tempdir(), "no-such-env")), "Can't find a Python environment")
  expect_error(resolve_meridian_python("definitely-not-a-virtualenv-xyz"), "uv project folder")
  expect_error(resolve_meridian_python(c("a", "b")), "single string")
})

test_that("the configured environment comes from the option, then MERIDIANR_PYTHON", {
  withr::local_options(meridianR.python = NULL)
  withr::local_envvar(MERIDIANR_PYTHON = NA)
  expect_null(configured_meridian_env())
  withr::local_envvar(MERIDIANR_PYTHON = "/env/var/venv")
  expect_equal(configured_meridian_env(), "/env/var/venv")
  withr::local_options(meridianR.python = "/option/venv")
  expect_equal(configured_meridian_env(), "/option/venv")
})

test_that("use_meridian_env() binds an environment before Python starts", {
  venv <- fake_venv()
  bound <- NULL
  local_mocked_bindings(
    py_available = function(initialize = FALSE) FALSE,
    use_python = function(python, required = NULL) bound <<- list(python = python, required = required),
    .package = "reticulate"
  )
  withr::local_options(meridianR.python = NULL)
  out <- use_meridian_env(venv)
  expect_equal(out, normalizePath(file.path(venv, "bin", "python")))
  expect_equal(bound$python, out)
  expect_true(bound$required)
  expect_equal(getOption("meridianR.python"), out)
})

test_that("use_meridian_env() with no argument follows the lookup order", {
  venv <- fake_venv()
  other <- fake_venv()
  bound <- NULL
  local_mocked_bindings(
    py_available = function(initialize = FALSE) FALSE,
    use_python = function(python, required = NULL) bound <<- python,
    virtualenv_exists = function(envname = NULL) FALSE,
    .package = "reticulate"
  )
  withr::local_envvar(MERIDIANR_PYTHON = other)
  withr::local_options(meridianR.python = venv)
  use_meridian_env()
  expect_equal(bound, normalizePath(file.path(venv, "bin", "python")))

  withr::local_options(meridianR.python = NULL)
  use_meridian_env()
  expect_equal(bound, normalizePath(file.path(other, "bin", "python")))

  # Nothing configured and no r-meridian: reticulate's automatic environment.
  withr::local_options(meridianR.python = NULL)
  withr::local_envvar(MERIDIANR_PYTHON = NA)
  bound <- NULL
  expect_message(res <- use_meridian_env(), "automatic environment")
  expect_null(res)
  expect_null(bound)
})

test_that("use_meridian_env() refuses to switch a running Python", {
  venv <- fake_venv()
  python <- normalizePath(file.path(venv, "bin", "python"))
  active <- "/usr/local/bin/python3"
  local_mocked_bindings(
    py_available = function(initialize = FALSE) TRUE,
    py_config = function() list(python = active),
    use_python = function(...) stop("must not be called"),
    .package = "reticulate"
  )
  withr::local_options(meridianR.python = NULL)
  expect_error(use_meridian_env(venv), "already running")
  expect_error(use_meridian_env(venv), "Restart R")
  # The same interpreter is fine.
  active <- python
  expect_equal(use_meridian_env(venv), python)
})

test_that("run_prior_workbench(python = ) fails before the app starts on a mismatch", {
  testthat::skip_if_not_installed("shiny", "1.8.1")
  testthat::skip_if_not_installed("bslib", "0.9.0")
  venv <- fake_venv()
  local_mocked_bindings(
    py_available = function(initialize = FALSE) TRUE,
    py_config = function() list(python = "/usr/local/bin/python3"),
    .package = "reticulate"
  )
  local_mocked_bindings(runApp = function(...) stop("the app must not start"), .package = "shiny")
  withr::local_options(meridianR.python = NULL)
  expect_error(run_prior_workbench(python = venv, launch.browser = FALSE), "already running")
})

test_that("the workbench's Python label names the environment in use", {
  local_mocked_bindings(py_available = function(initialize = FALSE) FALSE,
                        virtualenv_exists = function(envname = NULL) FALSE, .package = "reticulate")
  withr::local_options(meridianR.python = "~/proj/.venv")
  expect_equal(meridian_python_label(), "~/proj/.venv")
  withr::local_options(meridianR.python = NULL)
  withr::local_envvar(MERIDIANR_PYTHON = NA)
  expect_match(meridian_python_label(), "automatic")
})

test_that("generated scripts bind the machine's environment portably", {
  cfg <- meridian_config(kpi = "conversions", time = "week", geo = "region",
                         channels = data.frame(channel = "TV", spend = "tv_spend"))
  code <- config_code(cfg, sections = "data")
  expect_true("use_meridian_env()" %in% code)
  expect_false(any(grepl("use_virtualenv", code, fixed = TRUE)))
})
