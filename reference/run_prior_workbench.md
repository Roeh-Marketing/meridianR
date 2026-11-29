# Launch the prior exploration workbench

Opens a local Shiny app for mapping a panel data frame into a Meridian
model, setting a contribution prior, and checking prior-implied KPI
outcomes before fitting. The app does not run MCMC. It is an optional
companion for exploring model setup; all selected values are shown as
reproducible R code.

## Usage

``` r
run_prior_workbench(data = NULL, launch.browser = interactive())
```

## Arguments

- data:

  A data frame in geo-time long form. Defaults to the package's
  simulated `sales` data, which can be replaced through the file picker.

- launch.browser:

  Whether to open the app in a browser. Defaults to
  [`interactive()`](https://rdrr.io/r/base/interactive.html).

## Value

The Shiny app's return value, invisibly.
