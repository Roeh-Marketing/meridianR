# Build a model from a configuration

Creates the (unsampled) `meridian_model` for one scenario of a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md):
[`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md),
[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
[`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md),
and
[`meridian_model()`](https://roeh-marketing.github.io/meridianR/reference/meridian_model.md)
with the configured values.

## Usage

``` r
config_model(cfg, data, scenario = NULL)
```

## Arguments

- cfg:

  A `meridian_config`.

- data:

  The data frame the configuration describes.

- scenario:

  Scenario name. Defaults to `cfg$selected`.

## Value

A `meridian_model`.

## See also

[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
for the same steps as a script.

## Examples

``` r
if (FALSE) { # \dontrun{
mmm <- config_model(cfg, sales)
sample_prior(mmm, n_draws = 500)
prior_metrics(mmm)
} # }
```
