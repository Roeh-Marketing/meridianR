# Prior scenarios for a model configuration

A scenario is one candidate set of model options and priors. Collect
several in a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
to compare what they imply before fitting.

## Usage

``` r
config_scenario(spec = list(), priors = list(), notes = NULL)
```

## Arguments

- spec:

  A named list of
  [`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md)
  options. Supported: `max_lag`, `adstock_decay_spec` (`"geometric"`,
  `"binomial"`, or a named list by channel), `hill_before_adstock`,
  `media_prior_type`, `rf_prior_type`, `knots`, `media_effects_dist`,
  `unique_sigma_for_each_geo`, `baseline_geo`, `enable_aks`,
  `saturation_spec` (`"hill"`, `"none"`, or a named list by channel),
  `organic_media_prior_type` (`"contribution"` or `"coefficient"`), and
  `population_scaled_controls` (control column names). Options you leave
  out use Meridian's defaults.

- priors:

  A named list of priors from the `prior_*()` constructors, named by
  prior field (see
  [`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)).
  Per-channel paid-media priors take one value per channel; name the
  values by channel (for example
  `prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))`) to make
  the mapping explicit. Per-channel organic-media priors (`*_om`) work
  the same way, named by organic-media column.

- notes:

  Optional free-text description.

## Value

A `meridian_config_scenario` object.

## See also

[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)

## Examples

``` r
config_scenario(
  spec = list(max_lag = 8, knots = 10, media_prior_type = "contribution"),
  priors = list(contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))),
  notes = "TV drives about 13% of conversions, Search about 6%"
)
#> <meridian_config_scenario>
#>   spec: max_lag = 8, media_prior_type = "contribution", knots = 10
#>   prior: contribution_m = prior_beta(c(TV = 3, Search = 2), c(TV = 20, Search = 30))
#>   notes: TV drives about 13% of conversions, Search about 6%
```
