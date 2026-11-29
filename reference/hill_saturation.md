# Hill saturation

Meridian's Hill function `x^slope / (x^slope + ec^slope)`, the fraction
of a channel's maximum effect reached at media level `x`. In Meridian,
`x` is in channel-median media units: 1 is the channel's median
population-scaled media level, and `ec` is where the channel reaches
half its maximum effect.

## Usage

``` r
hill_saturation(x, ec, slope = 1)
```

## Arguments

- x:

  Media level(s), in channel-median units.

- ec:

  Half-saturation point(s), greater than zero.

- slope:

  Hill slope(s), greater than zero. Above 1 gives an S-shape.

## Value

A numeric vector, recycled over the inputs.

## See also

[`implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md),
[`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md)

## Examples

``` r
hill_saturation(c(0, 0.5, 1, 2), ec = 0.8)
#> [1] 0.0000000 0.3846154 0.5555556 0.7142857
```
