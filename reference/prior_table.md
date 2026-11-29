# Inspect a Meridian prior or model's effective priors

Returns one row per prior field. `parameters` is a named list-column, so
vector-valued and channel-specific parameter values remain intact.

## Usage

``` r
prior_table(x, fields = NULL, compare = FALSE)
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

- compare:

  For a model only: add the configured prior (`configured_distribution`,
  `configured_parameters`), whether Meridian changed it (`changed`), and
  a short explanation (`note`).

## Value

A tibble with `parameter`, `distribution`, and `parameters` columns,
plus the comparison columns when `compare = TRUE`.

## Details

For a model, the table shows Meridian's broadcast priors: the priors the
model will actually sample from, after Meridian expands them to one per
channel, geo or knot and applies data-dependent rules. Two rules change
the prior itself:

- For a non-revenue KPI without `revenue_per_kpi`, when every paid
  channel uses the default ROI prior, `roi_m` (and `roi_rf`) is replaced
  by a prior derived from total media contribution; see
  [`roi_prior_from_contribution()`](https://roeh-marketing.github.io/meridianR/reference/roi_prior_from_contribution.md).

- For a national model, the geo-level priors (`tau_g_excl_baseline`,
  `eta_*`, `xi_*`) are fixed at zero.

Use `compare = TRUE` to see the configured prior next to the effective
one.

## See also

[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
[`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md),
[`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)

## Examples

``` r
if (FALSE) { # \dontrun{
prior_table(prior_distribution(roi_m = prior_lognormal(0.2, 0.9)))
prior_table(mmm, fields = c("roi_m", "alpha_m"), compare = TRUE)
} # }
```
