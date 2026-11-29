# The bundled agent skill (inst/skills/meridianr) must stay in sync with the
# package: valid frontmatter, parseable R examples, and only exported functions.

skill_path <- function() {
  path <- system.file("skills", "meridianr", package = "meridianR")
  testthat::skip_if(!nzchar(path), "The meridianr skill is not installed.")
  path
}

skill_files <- function(path) {
  c(
    file.path(path, "SKILL.md"),
    list.files(file.path(path, "references"), pattern = "[.]md$", full.names = TRUE)
  )
}

read_lines_utf8 <- function(file) readLines(file, warn = FALSE, encoding = "UTF-8")

split_frontmatter <- function(lines) {
  fences <- which(lines == "---")
  if (length(fences) < 2L || fences[1] != 1L) {
    return(list(yaml = NULL, body = lines))
  }
  list(
    yaml = paste(lines[2:(fences[2] - 1L)], collapse = "\n"),
    body = lines[-seq_len(fences[2])]
  )
}

# Fenced code blocks as list(lang, code); prose is everything outside them.
code_blocks <- function(lines) {
  opens <- grep("^```", lines)
  blocks <- list()
  prose <- lines
  i <- 1L
  while (i < length(opens)) {
    start <- opens[i]
    end <- opens[i + 1L]
    lang <- sub("^```\\{?([A-Za-z]*).*$", "\\1", lines[start])
    code <- if (end - start > 1L) lines[(start + 1L):(end - 1L)] else character()
    blocks[[length(blocks) + 1L]] <- list(lang = tolower(lang), code = code)
    prose[start:end] <- ""
    i <- i + 2L
  }
  list(blocks = blocks, prose = prose)
}

r_code_blocks <- function(file) {
  parts <- code_blocks(split_frontmatter(read_lines_utf8(file))$body)
  Filter(function(b) identical(b$lang, "r"), parts$blocks)
}

# Every call in an expression: the function name, its package for `pkg::fn()`
# calls, and the call itself. `x$method()` calls (Python methods) are skipped.
collect_calls <- function(expr) {
  out <- list()
  walk <- function(x) {
    if (!is.call(x)) return(invisible())
    head <- x[[1]]
    if (is.symbol(head)) {
      out[[length(out) + 1L]] <<- list(pkg = NA_character_, fn = as.character(head), call = x)
    } else if (is.call(head) && is.symbol(head[[1]]) &&
               as.character(head[[1]]) %in% c("::", ":::")) {
      out[[length(out) + 1L]] <<- list(
        pkg = as.character(head[[2]]), fn = as.character(head[[3]]),
        call = x, internal = identical(as.character(head[[1]]), ":::")
      )
    } else {
      walk(head)
    }
    args <- as.list(x)[-1L]
    for (i in seq_along(args)) {
      if (!identical(args[[i]], quote(expr = ))) walk(args[[i]])
    }
    invisible()
  }
  for (e in as.list(expr)) walk(e)
  out
}

locally_defined <- function(code) {
  hits <- regmatches(code, regexpr("^\\s*[A-Za-z.][A-Za-z0-9._]*\\s*(<-|=)\\s*function\\b", code))
  trimws(sub("(<-|=).*$", "", hits))
}

meridianr_exports <- function() getNamespaceExports("meridianR")

# Functions an example may call without a namespace prefix besides meridianR's.
known_other_function <- function(fn) {
  pkgs <- c("base", "stats", "utils", "graphics", "grDevices", "methods", "ggplot2")
  any(vapply(pkgs, function(p) {
    p == "base" && exists(fn, envir = baseenv(), mode = "function") ||
      (p != "base" && requireNamespace(p, quietly = TRUE) && fn %in% getNamespaceExports(p))
  }, logical(1)))
}

test_that("SKILL.md frontmatter is valid", {
  testthat::skip_if_not_installed("yaml")
  path <- skill_path()
  fm <- split_frontmatter(read_lines_utf8(file.path(path, "SKILL.md")))
  expect_false(is.null(fm$yaml))
  meta <- yaml::yaml.load(fm$yaml)

  allowed <- c("name", "description", "license", "compatibility", "metadata", "allowed-tools")
  expect_true(all(names(meta) %in% allowed))
  expect_identical(meta$name, basename(path))
  expect_match(meta$name, "^[a-z0-9]([a-z0-9-]*[a-z0-9])?$")
  expect_false(grepl("--", meta$name, fixed = TRUE))
  expect_true(nchar(meta$name) <= 64)
  expect_true(is.character(meta$description) && nzchar(meta$description))
  expect_true(nchar(meta$description) <= 1024)
  expect_true(is.null(meta$compatibility) || nchar(meta$compatibility) <= 500)
  expect_true(is.null(meta$metadata) || is.list(meta$metadata))
})

test_that("every reference file is linked from SKILL.md and every link exists", {
  path <- skill_path()
  skill <- paste(read_lines_utf8(file.path(path, "SKILL.md")), collapse = "\n")
  refs <- list.files(file.path(path, "references"), pattern = "[.]md$")
  expect_true(length(refs) > 0)
  for (ref in refs) {
    expect_true(grepl(paste0("(references/", ref, ")"), skill, fixed = TRUE), info = ref)
  }
  links <- regmatches(skill, gregexpr("\\]\\((references/[^)]+)\\)", skill))[[1]]
  targets <- sub("^\\]\\((.*)\\)$", "\\1", links)
  for (target in targets) {
    expect_true(file.exists(file.path(path, target)), info = target)
  }
})

test_that("every R example in the skill parses", {
  path <- skill_path()
  for (file in skill_files(path)) {
    for (block in r_code_blocks(file)) {
      code <- paste(block$code, collapse = "\n")
      result <- tryCatch(parse(text = code, keep.source = FALSE), error = identity)
      expect_false(inherits(result, "error"), info = paste(basename(file), conditionMessage(result)))
    }
  }
})

test_that("R examples only call exported meridianR functions with valid arguments", {
  path <- skill_path()
  exports <- meridianr_exports()
  for (file in skill_files(path)) {
    for (block in r_code_blocks(file)) {
      code <- block$code
      local_fns <- locally_defined(code)
      exprs <- parse(text = paste(code, collapse = "\n"), keep.source = FALSE)
      for (call in collect_calls(exprs)) {
        where <- paste0(basename(file), ": ", call$fn, "()")
        if (isTRUE(call$internal)) {
          fail(paste("Examples must not use ':::' -", where))
          next
        }
        is_meridianr <- identical(call$pkg, "meridianR") ||
          (is.na(call$pkg) && call$fn %in% exports)
        if (is_meridianr) {
          expect_true(call$fn %in% exports, info = where)
          fun <- getExportedValue("meridianR", call$fn)
          if (is.function(fun) && !"..." %in% names(formals(fun))) {
            matched <- tryCatch(match.call(fun, call$call), error = identity)
            expect_false(inherits(matched, "error"), info = where)
          }
        } else if (is.na(call$pkg)) {
          expect_true(call$fn %in% local_fns || known_other_function(call$fn), info = where)
        } else if (requireNamespace(call$pkg, quietly = TRUE)) {
          expect_true(call$fn %in% getNamespaceExports(call$pkg), info = where)
        }
      }
    }
  }
})

test_that("functions named in the skill's prose exist", {
  path <- skill_path()
  exports <- meridianr_exports()
  for (file in skill_files(path)) {
    prose <- code_blocks(split_frontmatter(read_lines_utf8(file))$body)$prose
    prose <- paste(prose, collapse = "\n")
    hits <- regmatches(prose, gregexpr("`[A-Za-z.][A-Za-z0-9._]*(::[A-Za-z.][A-Za-z0-9._]*)?\\(", prose))[[1]]
    names <- unique(sub("\\($", "", sub("^`", "", hits)))
    for (name in names) {
      where <- paste0(basename(file), ": ", name, "()")
      if (grepl("::", name, fixed = TRUE)) {
        pkg <- sub("::.*$", "", name)
        fn <- sub("^.*::", "", name)
        if (pkg == "meridianR") {
          expect_true(fn %in% exports, info = where)
        } else if (requireNamespace(pkg, quietly = TRUE)) {
          expect_true(fn %in% getNamespaceExports(pkg), info = where)
        }
      } else {
        expect_true(name %in% exports || known_other_function(name), info = where)
      }
    }
  }
})

test_that("the skill states the outcome-interval noise caveat verbatim", {
  path <- skill_path()
  caveat <- paste(
    "The interval represents uncertainty in the expected outcome across prior",
    "parameter draws and excludes observation-level likelihood noise."
  )
  squish <- function(file) gsub("\\s+", " ", paste(read_lines_utf8(file), collapse = " "))
  expect_true(grepl(caveat, squish(file.path(path, "SKILL.md")), fixed = TRUE))
  expect_true(grepl(caveat, squish(file.path(path, "references", "prior-checks.md")), fixed = TRUE))
})

test_that("the skill's pure-R examples run without Python", {
  path <- skill_path()
  for (block in r_code_blocks(file.path(path, "references", "curves.md"))) {
    env <- new.env(parent = asNamespace("meridianR"))
    expect_no_error(eval(parse(text = paste(block$code, collapse = "\n")), envir = env))
  }
})
