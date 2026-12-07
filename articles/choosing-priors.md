# Choosing priors

Meridian is Bayesian, so every parameter has a prior, and with typical
marketing data the priors for media effects, carryover and saturation
shape the results. This vignette works through choosing priors for the
simulated `sales` data. The pure-R steps run without Python. The prior
checks need Meridian and are shown but not run here.

``` r

library(meridianR)
```

## What the priors are

[`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)
lists every field of Meridian’s prior, what it controls, and Meridian’s
default. The `_m` suffix means paid media.

``` r

fields <- prior_fields()
fields[fields$channel_type == "paid_media", c("field", "role", "description")]
#> # A tibble: 8 × 3
#>   field          role          description                                      
#>   <chr>          <chr>         <chr>                                            
#> 1 beta_m         coefficient   "Raw media coefficient (media_prior_type = \"coe…
#> 2 eta_m          geo_variation "Geo-to-geo variation of the media effect"       
#> 3 alpha_m        adstock       "Adstock decay rate; higher means longer carryov…
#> 4 ec_m           hill_ec       "Hill half-saturation point, in channel-median m…
#> 5 slope_m        hill_slope    "Hill slope; fixed at 1 by default (concave curv…
#> 6 roi_m          roi           "Return on investment (media_prior_type = \"roi\…
#> 7 mroi_m         mroi          "Marginal ROI (media_prior_type = \"mroi\")"     
#> 8 contribution_m contribution  "Share of the KPI driven by the channel (media_p…
```

Only one effect-size prior is active for paid media, chosen with
`model_spec(media_prior_type = )`. It can be an ROI prior (the default),
a marginal ROI prior, a contribution prior (the share of the KPI each
channel drives) or a raw coefficient. The others shape the response.
`alpha_m` sets adstock carryover. `ec_m` and `slope_m` set Hill
saturation.

The `prior_*()` constructors return plain R objects that print as the
code that rebuilds them:

``` r

prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
#> <meridian_dist> prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
#> Channels: TV, Search
```

## The KPI type changes the ROI prior

`sales` measures conversions, not revenue. ROI is therefore in
conversions per dollar, about 0.02, and Meridian’s default ROI prior,
written for revenue, doesn’t apply. When every channel keeps the default
ROI prior, Meridian replaces it with a prior derived from “all paid
media drive 40% ± 20% of the KPI”. You can compute that replacement
without building a model:

``` r

roi_prior_from_contribution(sales$conversions, sales[c("tv_spend", "search_spend")])
#> <meridian_dist> prior_lognormal(-3.76718576409319, 0.593850521192304)
```

For a non-revenue KPI, a contribution prior is often easier to reason
about. Suppose TV drives about 13% of conversions and Search about 6%. A
Beta(a, b) prior has mean `a / (a + b)`:

``` r

informed <- prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
plot_prior_density(list(contribution_m = informed))
```

![Prior densities for the share of conversions each channel drives. TV's
Beta(3, 20) prior peaks near 10% with a mean of about 13%; Search's
Beta(2, 30) prior peaks lower with a mean of about 6%. A dashed curve
shows Meridian's default Beta(1, 99), concentrated near
1%.](choosing-priors_files/figure-html/contribution-density-1.png)

The dashed line is Meridian’s default contribution prior, Beta(1, 99),
which puts each channel near 1% of the KPI.

## Carryover and saturation

A prior on `alpha` is a prior over decay curves.
[`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md)
draws `alpha` from the prior and summarizes the curves. The default
Uniform(0, 1) allows anything from no carryover to very long carryover.
Here it is next to a prior that favours short carryover, with the decay
rates used to simulate `sales` drawn dashed:

``` r

truth_alpha <- c(TV = 0.55, Search = 0.30)
plot_implied_adstock(prior_uniform(0, 1), max_lag = 8, truth = truth_alpha, seed = 1)
```

![Adstock decay curves implied by Meridian's default Uniform(0, 1) prior
on alpha, over lags 0 to 8. The median weight halves roughly every
period, and the 90% band runs from almost no carryover to a weight still
near 0.7 at lag 8. Two dashed curves show the decay rates used to
simulate sales, 0.55 for TV and 0.30 for Search, both inside the
band.](choosing-priors_files/figure-html/adstock-priors-1.png)

``` r

plot_implied_adstock(prior_beta(c(TV = 1, Search = 1), c(TV = 3, Search = 3)),
                     max_lag = 8, truth = truth_alpha, seed = 1)
```

![Adstock decay curves implied by a Beta(1, 3) prior on alpha, one panel
each for TV and Search. The band is much narrower and favours short
carryover, with most weight in the first two or three periods. The
dashed simulation curves sit near the upper part of the band, more so
for TV.](choosing-priors_files/figure-html/adstock-priors-2.png)

[`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md)
gives the exact weights, for example to compare geometric and binomial
decay at the same `alpha`:

``` r

rbind(
  geometric = adstock_weights(0.5, max_lag = 6, decay = "geometric"),
  binomial  = adstock_weights(0.5, max_lag = 6, decay = "binomial")
)
#>           lag_0     lag_1     lag_2     lag_3     lag_4     lag_5     lag_6
#> geometric     1 0.5000000 0.2500000 0.1250000 0.0625000 0.0312500 0.0156250
#> binomial      1 0.8571429 0.7142857 0.5714286 0.4285714 0.2857143 0.1428571
```

Hill saturation is measured in media units, where 1 is a channel’s
median media level. Meridian fixes the slope at 1 by default, so curves
are concave. A slope prior allows S-shaped curves:

``` r

ec <- prior_truncated_normal(0.8, 0.8, 0.1, 10)
plot_implied_hill(ec, seed = 1)
```

![Hill saturation curves implied by Meridian's default half-saturation
prior with the slope fixed at 1, over media levels from 0 to 4 times the
channel median. All curves are concave: the effect rises fastest at low
media levels, and the median curve reaches half its maximum near the
channel's median
level.](choosing-priors_files/figure-html/hill-priors-1.png)

``` r

plot_implied_hill(ec, slope = prior_lognormal(0.7, 0.4), seed = 1)
```

![The same half-saturation prior with a LogNormal(0.7, 0.4) slope prior.
Slopes above 1 make S-shaped curves possible, so the median curve starts
flatter and rises more steeply, and the band is wider at low media
levels.](choosing-priors_files/figure-html/hill-priors-2.png)

## Prior checks before fitting

The most useful habit is to sample only the prior and check what it
implies for the numbers you care about. This takes seconds and needs no
MCMC.

``` r

reticulate::use_virtualenv("r-meridian", required = TRUE)

input <- as_meridian_input(
  sales, kpi = "conversions", time = "week", geo = "region",
  population = "population",
  media = c("tv_impressions", "search_clicks"),
  media_spend = c("tv_spend", "search_spend"),
  media_channels = c("TV", "Search"), controls = "price_index"
)
spec <- model_spec(
  max_lag = 8, knots = 10, media_prior_type = "contribution",
  prior = prior_distribution(contribution_m = informed)
)
mmm <- meridian_model(input, spec)

prior_table(mmm, compare = TRUE)  # what Meridian will sample, and what it changed
sample_prior(mmm, n_draws = 500, seed = 2025)
prior_metrics(mmm)                # prior ROI and share of KPI by channel
plot_prior_predictive(mmm)        # prior expected KPI vs. observed KPI
```

The prior predictive interval represents uncertainty in the expected
outcome across prior parameter draws and excludes observation-level
likelihood noise. Observed points can fall outside it even when the
priors are sensible, so judge its scale, level and trend.

## Comparing scenarios and keeping them

Record candidate priors as scenarios in a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md),
save them as plain text, and generate a script that runs the checks and
the fits:

``` r

cfg <- meridian_config(
  kpi = "conversions", time = "week", geo = "region", population = "population",
  channels = data.frame(
    channel = c("TV", "Search"),
    media = c("tv_impressions", "search_clicks"),
    spend = c("tv_spend", "search_spend")
  ),
  controls = "price_index",
  data_source = "package:sales",
  scenarios = list(
    default_priors = config_scenario(spec = list(knots = 10)),
    informed_contribution = config_scenario(
      spec = list(knots = 10, media_prior_type = "contribution"),
      priors = list(contribution_m = informed),
      notes = "TV drives about 13% of conversions, Search about 6%"
    )
  ),
  check = list(seed = 2025)
)
cfg
#> <meridian_config> 2 scenarios (selected: default_priors)
#> Data: package:sales
#> KPI: conversions (non_revenue)
#> Time: week  Geo: region  Population: population
#> Controls: price_index
#> Channels:
#>   TV      media: tv_impressions  spend: tv_spend
#>   Search  media: search_clicks   spend: search_spend
#> Scenarios:
#> * default_priors
#>     spec: knots = 10
#>     prior: Meridian defaults
#>   informed_contribution
#>     spec: media_prior_type = "contribution", knots = 10
#>     prior: contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
#>     notes: TV drives about 13% of conversions, Search about 6%
```

``` r

write_config(cfg, "mmm-config.yml")
writeLines(config_code(cfg), "mmm.R")
```

## The prior workbench

[`run_prior_workbench()`](https://roeh-marketing.github.io/meridianR/reference/run_prior_workbench.md)
puts all of this in a local Shiny app. You map the data, edit the
priors, see the curves they allow, run the prior checks, and compare
saved scenarios. Learn mode explains each step and, with `sales`, marks
the values used to simulate the data. **Done** returns a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md),
and `run_prior_workbench(config = "mmm-config.yml")` picks up where you
left off.

``` r

cfg <- run_prior_workbench(learn = TRUE)
config_code(cfg)
```
