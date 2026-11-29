# Prior distribution constructors

Describe a prior for use inside
[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
or a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md).
The constructors return a pure-R `meridian_dist` object, so priors can
be printed, plotted with
[`plot_prior_density()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_density.md),
summarized with
[`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md),
saved in a configuration, and turned into code without starting Python.
[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
converts them to Meridian's TensorFlow-Probability distributions; call
[`as_tfd()`](https://roeh-marketing.github.io/meridianR/reference/as_tfd.md)
to do that yourself.

## Usage

``` r
prior_lognormal(loc, scale, name = NULL)

prior_normal(loc, scale, name = NULL)

prior_halfnormal(scale, name = NULL)

prior_truncated_normal(loc, scale, low, high, name = NULL)

prior_uniform(low, high, name = NULL)

prior_beta(concentration1, concentration0, name = NULL)

prior_deterministic(loc, name = NULL)
```

## Arguments

- loc, scale, low, high, concentration1, concentration0:

  Distribution parameters (numeric). `prior_beta(a, b)` has mean
  `a / (a + b)`.

- name:

  Optional distribution name passed to Meridian.

## Value

A `meridian_dist` object.

## Details

A parameter of length one applies to every channel. A vector gives one
value per channel, in channel order; all vector parameters must have the
same length. Named vectors keep their names for display; Meridian
receives the values in the order given.

## See also

[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
[`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md),
[`as_tfd()`](https://roeh-marketing.github.io/meridianR/reference/as_tfd.md)

## Examples

``` r
prior_beta(c(3, 2), c(20, 30))
#> <meridian_dist> prior_beta(c(3, 2), c(20, 30))
prior_truncated_normal(loc = 0.8, scale = 0.8, low = 0.1, high = 10)
#> <meridian_dist> prior_truncated_normal(0.8, 0.8, 0.1, 10)
```
