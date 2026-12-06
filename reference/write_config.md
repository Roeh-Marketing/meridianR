# Save and load model configurations

Writes a
[`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
or
[`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
to a JSON or YAML file, chosen by the file extension, and reads it back.
Files are plain text, so they can be reviewed and kept under version
control. Prior-check results attached by the workbench are not saved.
YAML needs the yaml package.

## Usage

``` r
write_config(cfg, path)

read_config(path)
```

## Arguments

- cfg:

  A `meridian_config` or `meridian_funnel_config`.

- path:

  A `.json`, `.yml`, or `.yaml` file path.

## Value

`write_config()` returns `path` invisibly; `read_config()` returns a
`meridian_config` or `meridian_funnel_config`.

## See also

[`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)

## Examples

``` r
cfg <- meridian_config(
  kpi = "conversions", time = "week", geo = "region",
  channels = data.frame(channel = "TV", spend = "tv_spend")
)
path <- tempfile(fileext = ".json")
write_config(cfg, path)
read_config(path)
#> <meridian_config> 1 scenario (selected: baseline)
#> KPI: conversions (non_revenue)
#> Time: week  Geo: region  Population: population
#> Channels:
#>   TV  media: (spend)  spend: tv_spend
#> Scenarios:
#> * baseline
#>     spec: Meridian defaults
#>     prior: Meridian defaults
```
