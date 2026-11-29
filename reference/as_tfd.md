# Convert a prior to a TensorFlow-Probability distribution

Turns a `meridian_dist` from a `prior_*()` constructor into the Python
distribution Meridian samples from, using the active Meridian backend
and its float precision. Python objects are returned unchanged.
[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
calls this for you.

## Usage

``` r
as_tfd(x)
```

## Arguments

- x:

  A `meridian_dist`, or a Python distribution.

## Value

A Python TensorFlow-Probability distribution.

## See also

[prior_constructors](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
