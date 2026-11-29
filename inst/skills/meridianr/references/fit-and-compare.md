# Fitting, diagnostics, and comparing scenarios

## Fit

```r
fit(mmm, prior_draws = 500, n_chains = 4, n_adapt = 1000, n_burnin = 500,
    n_keep = 1000, seed = 2025)
```

- `fit()` runs `sample_prior()` then `sample_posterior()` and modifies `mmm` in
  place.
- Those settings suit exploration (about a minute on a laptop for `sales`). Use
  more draws, for example `n_adapt = 2000, n_burnin = 1000, n_keep = 2000`,
  before trusting results.

## Diagnostics

```r
rhat_summary(mmm)        # max R-hat per parameter block
plot_rhat(mmm)
predictive_accuracy(mmm) # R-squared, MAPE, wMAPE, geo and national
plot_model_fit(mmm)      # expected vs. actual over time
```

- R-hat near 1.0 means the chains agree. Above about 1.1 to 1.2, run longer,
  reduce `knots`, or revisit the priors before reading results.
- Trace plot: `model_draws(mmm, "alpha_m", group = "posterior")`, then plot
  `value` against `draw` coloured by `chain`.

## Results

```r
a <- analyzer(mmm)       # reuse one analyzer across calls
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

The tidy accessors return prior and posterior rows; filter on `distribution`.

## Did the data move the priors?

```r
truth <- data.frame(
  parameter = "alpha_m",
  media_channel = c("TV", "Search"),
  value = c(0.55, 0.30)
)
plot_prior_posterior(mmm, c("alpha_m", "ec_m", "roi_m"), truth = truth)
```

If a posterior looks like its prior, the data say little about that parameter and
the prior is driving the answer. Those are the priors worth testing.

## Comparing prior scenarios

```r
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

compare <- do.call(rbind, lapply(names(models), function(nm) {
  s <- summary_metrics(models[[nm]])
  s <- s[s$distribution == "posterior" & s$channel != "All Channels" &
           s$metric %in% c("mean", "ci_lo", "ci_hi"),
         c("channel", "metric", "roi", "pct_of_contribution")]
  s$variant <- nm
  s
}))
```

- Filter on `distribution == "posterior"` rather than passing
  `include_prior = FALSE`, which only exists in Meridian 2.2 and later.
- Typical lesson: fit statistics barely change across priors while ROI and
  contribution can move a lot. Fit alone cannot tell you which prior is right.

## Save and report

```r
save_model(mmm, "mmm.binpb")      # versioned schema format, reloadable across Meridian versions
mmm2 <- load_model("mmm.binpb")
model_report(mmm, "meridian_summary.html")
```
