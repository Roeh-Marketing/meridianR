# Paired scenarios for a full-funnel configuration

A full-funnel scenario holds one
[`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
per stage: the **mediator** model (Stage 1: upper-funnel media drive the
mediator, such as branded search volume) and the **KPI** model (Stage 2:
all media plus the mediator drive the KPI).

## Usage

``` r
funnel_scenario(
  mediator = config_scenario(),
  kpi = config_scenario(),
  notes = NULL
)
```

## Arguments

- mediator, kpi:

  [`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
  objects for Stage 1 (mediator model) and Stage 2 (KPI model).

- notes:

  Optional free-text description.

## Value

A `meridian_funnel_scenario` object.

## Details

In the KPI stage the mediator is organic media, so its priors use the
organic fields: `alpha_om` for its carryover and `contribution_om` (the
default `organic_media_prior_type`) or `beta_om` for its effect.
Meridian's default `contribution_om` prior, Beta(1, 99), says the
mediator drives about 1% of the KPI; set it explicitly when the mediator
is a major driver.
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
makes the mediator's effect linear (`saturation_spec` `"none"`), which
Meridian's full-funnel analysis needs.

## See also

[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)

Other full-funnel modelling:
[`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md),
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
[`implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)

## Examples

``` r
funnel_scenario(
  mediator = config_scenario(spec = list(max_lag = 8, knots = 8)),
  kpi = config_scenario(
    spec = list(max_lag = 8, knots = 8),
    priors = list(contribution_om = prior_beta(3, 7))
  ),
  notes = "Brand search drives about 30% of conversions"
)
#> <meridian_funnel_scenario>
#>   Stage 1 (mediator) spec: max_lag = 8, knots = 8
#>   Stage 1 (mediator) prior: Meridian defaults
#>   Stage 2 (KPI)      spec: max_lag = 8, knots = 8
#>   Stage 2 (KPI)      prior: contribution_om = prior_beta(3, 7)
#>   notes: Brand search drives about 30% of conversions
```
