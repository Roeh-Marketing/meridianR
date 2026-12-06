# Fitting, diagnostics and comparing scenarios

Once the [prior
checks](https://roeh-marketing.github.io/meridianR/articles/prior-checks.md)
look sensible, it is time to fit. This article fits a model to the
bundled `sales` data, checks that the sampler converged, reads the
results, asks whether the data moved the priors, and then fits several
prior scenarios to see how much the answer depends on them.

## Set up

``` r

reticulate::use_virtualenv("r-meridian", required = TRUE)
library(meridianR)

input <- as_meridian_input(
  sales,
  kpi            = "conversions",
  time           = "week",
  geo            = "region",
  population     = "population",
  media          = c("tv_impressions", "search_clicks"),
  media_spend    = c("tv_spend", "search_spend"),
  media_channels = c("TV", "Search"),
  controls       = "price_index"
)

spec <- model_spec(max_lag = 8, knots = 10)
mmm <- meridian_model(input, spec)
```

## Fit

``` r

fit(mmm, prior_draws = 500, n_chains = 4, n_adapt = 1000, n_burnin = 500,
    n_keep = 1000, seed = 2025)
```

[`fit()`](https://generics.r-lib.org/reference/fit.html) runs
[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
and then
[`sample_posterior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
and modifies `mmm` in place: the draws are stored on the model, and the
same object is returned invisibly. To fit a different specification,
build a new
[`meridian_model()`](https://roeh-marketing.github.io/meridianR/reference/meridian_model.md).

These settings suit exploration: about a minute on a laptop for `sales`.
Use more draws, for example
`n_adapt = 2000, n_burnin = 1000, n_keep = 2000`, before trusting
results.

## Diagnostics

Check convergence and fit before reading any ROI.

``` r

rhat_summary(mmm)         # max R-hat per parameter block
plot_rhat(mmm)
predictive_accuracy(mmm)  # R-squared, MAPE and wMAPE, by geo and national
plot_model_fit(mmm)       # expected vs. actual over time
```

- **R-hat** near 1.0 means the chains agree. Above about 1.1 to 1.2, run
  longer, reduce `knots`, or revisit the priors before reading results.

- **Trace plots.**
  [`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md)
  returns tidy draws, so a trace plot is a few lines of ggplot2:

  ``` r

  library(ggplot2)
  draws <- model_draws(mmm, "alpha_m", group = "posterior")
  ggplot(draws, aes(draw, value, colour = factor(chain))) +
    geom_line(alpha = 0.6) +
    facet_wrap(~media_channel)
  ```

- **Model fit**
  ([`plot_model_fit()`](https://roeh-marketing.github.io/meridianR/reference/plot_model_fit.md),
  [`predictive_accuracy()`](https://roeh-marketing.github.io/meridianR/reference/predictive_accuracy.md))
  tells you the model tracks the KPI. It does not tell you the media
  effects are right; see [Comparing prior
  scenarios](#comparing-prior-scenarios) below.

## Results

Most results come from Meridian’s `Analyzer`. Create one with
[`analyzer()`](https://roeh-marketing.github.io/meridianR/reference/analyzer.md)
and reuse it across calls, so it isn’t rebuilt each time.

``` r

a <- analyzer(mmm)

sm <- summary_metrics(a)
sm[sm$distribution == "posterior" & sm$metric == "mean",
   c("channel", "spend", "incremental_outcome", "pct_of_contribution", "roi", "mroi", "cpik")]

plot_roi(a)
plot_contribution(a)
plot_response_curves(a)
plot_hill_curves(a)
plot_adstock_decay(a)

response_curves(a, spend_multipliers = c(0.5, 1, 1.5, 2))
autoplot(mmm, type = "roi")
```

The tidy accessors return prior and posterior rows; filter on
`distribution`.
[`vignette("analysis")`](https://roeh-marketing.github.io/meridianR/articles/analysis.md)
goes through each metric and chart in more detail.

## Did the data move the priors?

``` r

truth <- data.frame(
  parameter     = "alpha_m",
  media_channel = c("TV", "Search"),
  value         = c(0.55, 0.30)
)
plot_prior_posterior(mmm, c("alpha_m", "ec_m", "roi_m"), truth = truth)
```

[`plot_prior_posterior()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_posterior.md)
overlays each parameter’s prior and posterior. The `truth` lines are the
adstock rates used to simulate `sales`, so you can see whether the
posterior found them.

If a posterior looks like its prior, the data say little about that
parameter and the prior is driving the answer. Those are the priors
worth testing.

## Comparing prior scenarios

To see how much the results depend on the priors, fit the same data
under a few plausible scenarios and compare.

``` r

variants <- list(
  baseline = model_spec(max_lag = 8, knots = 10),
  short_carryover = model_spec(
    max_lag = 8, knots = 10,
    prior = prior_distribution(alpha_m = prior_beta(1, 3))
  ),
  informed_contribution = model_spec(
    max_lag = 8, knots = 10,
    media_prior_type = "contribution",
    prior = prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
  )
)

fit_variant <- function(spec) {
  m <- meridian_model(input, spec)
  fit(m, n_chains = 4, n_adapt = 1000, n_burnin = 500, n_keep = 1000, seed = 2025)
  m
}
models <- lapply(variants, fit_variant)
```

Collect the posterior ROI and share of KPI for each:

``` r

compare <- do.call(rbind, lapply(names(models), function(nm) {
  s <- summary_metrics(models[[nm]])
  s <- s[s$distribution == "posterior" & s$channel != "All Channels" &
           s$metric %in% c("mean", "ci_lo", "ci_hi"),
         c("channel", "metric", "roi", "pct_of_contribution")]
  s$variant <- nm
  s
}))
compare
```

And the fit statistics:

``` r

lapply(models, predictive_accuracy)
```

Filter on `distribution == "posterior"` rather than passing
`include_prior = FALSE`, which only exists in Meridian 2.2 and later.

The typical lesson: fit statistics barely change across priors, while
ROI and contribution can move a lot. Fit alone cannot tell you which
prior is right. That is why it pays to check priors before fitting, to
record where their numbers came from, and to report how sensitive the
results are.

The [prior
workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md)
and
[configurations](https://roeh-marketing.github.io/meridianR/articles/configurations.md)
keep scenarios like these named and reproducible;
[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
writes this comparison code for you.

## Save and report

``` r

save_model(mmm, "mmm.binpb")         # versioned schema format
mmm2 <- load_model("mmm.binpb")

model_report(mmm, "meridian_summary.html")
```

A `.binpb` (or `.txtpb`) path uses Meridian’s versioned schema format,
which other Meridian versions can read. A `.pkl` path uses the legacy
pickle format, which only reloads under the same Meridian version.
[`model_report()`](https://roeh-marketing.github.io/meridianR/reference/model_report.md)
writes Meridian’s own HTML summary.
