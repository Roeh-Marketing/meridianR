# Inspect a Meridian prior or model's effective priors

Returns one row per prior field. `parameters` is a named list-column, so
vector-valued and channel-specific parameter values remain intact.

## Usage

``` r
prior_table(x, fields = NULL)
```

## Arguments

- x:

  A `meridian_prior` from
  [`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
  or a `meridian_model`. For a model, Meridian's broadcast priors are
  inspected.

- fields:

  Optional prior field names to include. By default all fields are
  returned.

## Value

A tibble with `parameter`, `distribution`, and `parameters` columns.

## See also

[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
[`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md)

## Examples

``` r
if (FALSE) { # \dontrun{
prior_table(prior_distribution(roi_m = prior_lognormal(0.2, 0.9)))
} # }
```
