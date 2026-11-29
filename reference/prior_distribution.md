# Prior distributions for a Meridian model

`prior_distribution()` builds Meridian's `PriorDistribution`, the
container of priors used by a
[`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md).
Supply named priors built with the `prior_*()` distribution
constructors; anything you omit keeps Meridian's default. The most
commonly customized priors are the ROI priors `roi_m` (media) and
`roi_rf` (reach & frequency).

## Usage

``` r
prior_distribution(...)
```

## Arguments

- ...:

  Named priors, e.g. `roi_m = prior_lognormal(0.2, 0.9)`. Each value is
  a `meridian_dist` from a `prior_*()` constructor, or a Python
  TensorFlow-Probability distribution.

## Value

A `meridian_prior` object.

## Details

Accepted names are the fields of Meridian's `PriorDistribution`; see
[`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)
for the full list with descriptions and defaults.

## See also

[`prior_lognormal()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
and friends for the distribution constructors;
[`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md)
to attach the priors to a model configuration.

## Examples

``` r
if (FALSE) { # \dontrun{
prior_distribution(
  roi_m  = prior_lognormal(0.2, 0.9),
  roi_rf = prior_lognormal(0.2, 0.9)
)
} # }
```
