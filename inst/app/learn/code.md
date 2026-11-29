**Learn: from the app to a script.** Everything you set here is a `meridian_config()`: the column mapping, the saved scenarios, and the check and fit settings. **Done** returns it to R.

```r
cfg <- run_prior_workbench()
write_config(cfg, "mmm-config.yml")   # plain text for version control
writeLines(config_code(cfg), "mmm.R") # the script shown here
mmm <- config_model(cfg, sales)       # or build the selected scenario's model
```

The script uses only exported meridianR functions, so you can read, edit and rerun it without the app.
