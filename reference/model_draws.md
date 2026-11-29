# Extract tidy draws from a Meridian model

Returns draws for one model variable with chain, draw, and coordinate
columns preserved. Call
[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
or
[`sample_posterior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
first if the requested group is not present.

## Usage

``` r
model_draws(model, variable, group = c("posterior", "prior"))
```

## Arguments

- model:

  A `meridian_model`.

- variable:

  Name of a variable in Meridian's inference data, such as `"alpha_m"`
  or `"roi_m"`.

- group:

  Which draw group to extract: `"prior"` or `"posterior"`.

## Value

A tibble with `chain`, `draw`, the variable's coordinate columns,
`value`, `parameter`, and `group`.

## See also

[`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
[`sample_posterior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
[`plot_prior_posterior()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_posterior.md)

## Examples

``` r
if (FALSE) { # \dontrun{
model_draws(mmm, "alpha_m", group = "posterior")
} # }
```
