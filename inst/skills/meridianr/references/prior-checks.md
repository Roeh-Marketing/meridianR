# Prior-only checks

Sample only the prior and look at what it implies before running MCMC. This
takes seconds.

```r
mmm <- meridian_model(input, spec)
sample_prior(mmm, n_draws = 500, seed = 2025)
```

## 1. Outcome level

```r
prior_outcome <- prior_predictive(mmm)                            # chain, draw, time, expected, actual
plot_prior_predictive(mmm)                                        # summed over geos, over time
plot_prior_predictive(mmm, aggregate_geos = FALSE)                # one panel per geo
plot_prior_predictive(mmm, aggregate_times = TRUE)                # one total per series
plot_prior_predictive(mmm, confidence_level = 0.8)
```

`prior_predictive()` evaluates Meridian's expected KPI under each prior draw and
puts it beside the observed KPI (`actual`). `plot_prior_predictive()` draws the
central interval and median of the expected KPI against the observed series.

### What the interval means

The interval represents uncertainty in the expected outcome across prior
parameter draws and excludes observation-level likelihood noise.

- It is the spread of Meridian's *expected* KPI (the mean of the likelihood),
  not of simulated observations. Residual noise (`sigma`) is not added.
- So observed points can fall outside the band even when the priors are sensible.
  Judge the band's scale, level and trend, not whether it covers every
  observation.
- Warning signs: a band orders of magnitude away from the observed KPI, a median
  far above or below it, or a trend the data never show. Revisit the effect-size
  priors, the baseline (`knots`), or the control priors.
- It is not a forecast interval and not a posterior predictive check.

Plain-language wording for users: "The shaded band shows the range of expected
KPI that the priors allow (90% of prior draws). It leaves out week-to-week
observation noise, so individual weeks can sit outside it."

## 2. Channel level: ROI and contribution

```r
pm <- prior_metrics(mmm)
pm[pm$metric %in% c("mean", "ci_lo", "ci_hi"),
   c("channel", "metric", "roi", "pct_of_contribution")]
prior_metrics(mmm, draws = TRUE)   # one row per prior draw
```

- `prior_metrics()` works with every supported Meridian release and matches
  Meridian's `summary_metrics()` definitions. Use it rather than
  `summary_metrics(include_posterior = FALSE)`, which needs Meridian 2.2 or
  later.
- `pct_of_contribution` is relative to the mean prior expected outcome. The
  `"All Channels"` row adds the paid channels together.
- Compare the prior intervals with what the business believes. If the prior says
  media drives 1% or 90% of the KPI and nobody believes that, change it now.

## 3. Parameter level

```r
model_draws(mmm, "alpha_m", group = "prior")
prior_table(mmm, fields = c("roi_m", "contribution_m", "alpha_m", "ec_m"))
```

## Comparing specifications without MCMC

```r
prior_check <- function(input, spec, n_draws = 500, seed = 2025) {
  mmm <- meridian_model(input, spec)
  sample_prior(mmm, n_draws = n_draws, seed = seed)
  list(model = mmm, metrics = prior_metrics(mmm), plot = plot_prior_predictive(mmm))
}

checks <- lapply(
  list(
    default = model_spec(max_lag = 8, knots = 10),
    informed_contribution = model_spec(
      max_lag = 8, knots = 10,
      media_prior_type = "contribution",
      prior = prior_distribution(contribution_m = prior_beta(c(3, 2), c(20, 30)))
    )
  ),
  prior_check, input = input
)
checks$informed_contribution$plot
```

To record scenarios like these for review and generate this code, use a
configuration; see `config-to-code.md`.
