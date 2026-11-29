# Meridian's prior fields and their defaults

Lists the fields of Meridian's `PriorDistribution`, as accepted by
[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
with what each one controls and Meridian's default prior. The defaults
are identical across the supported Meridian releases (1.7.1 to 2.2.1).
No Python is needed.

## Usage

``` r
prior_fields()
```

## Value

A tibble with `field`, `channel_type`, `role` (for example `"roi"`,
`"contribution"`, `"adstock"`, `"hill_ec"`), `support` (`"positive"`,
`"unit"` for 0 to 1, `"signed_unit"` for -1 to 1, or `"real"`),
`default` (a list-column of `meridian_dist`), and `description`.

## Details

Suffixes name the channel type: `_m` paid media, `_rf` paid reach and
frequency, `_om` organic media, `_orf` organic reach and frequency, `_c`
controls, `_n` non-media treatments.

## See also

[`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
[`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md)

## Examples

``` r
fields <- prior_fields()
fields[fields$channel_type == "paid_media", c("field", "role", "description")]
#> # A tibble: 8 × 3
#>   field          role          description                                      
#>   <chr>          <chr>         <chr>                                            
#> 1 beta_m         coefficient   "Raw media coefficient (media_prior_type = \"coe…
#> 2 eta_m          geo_variation "Geo-to-geo variation of the media effect"       
#> 3 alpha_m        adstock       "Adstock decay rate; higher means longer carryov…
#> 4 ec_m           hill_ec       "Hill half-saturation point, in channel-median m…
#> 5 slope_m        hill_slope    "Hill slope; fixed at 1 by default (concave curv…
#> 6 roi_m          roi           "Return on investment (media_prior_type = \"roi\…
#> 7 mroi_m         mroi          "Marginal ROI (media_prior_type = \"mroi\")"     
#> 8 contribution_m contribution  "Share of the KPI driven by the channel (media_p…
fields$default[[which(fields$field == "ec_m")]]
#> <meridian_dist> prior_truncated_normal(0.8, 0.8, 0.1, 10)
```
