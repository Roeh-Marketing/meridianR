# Package index

## Installation & environment

Provision Meridian’s Python dependencies and select a backend.

- [`install_meridian()`](https://roeh-marketing.github.io/meridianR/reference/install_meridian.md)
  : Install Meridian and its Python dependencies
- [`use_backend()`](https://roeh-marketing.github.io/meridianR/reference/use_backend.md)
  : Select the Meridian compute backend
- [`meridian_available()`](https://roeh-marketing.github.io/meridianR/reference/meridian_available.md)
  : Is the Meridian Python package available?
- [`meridian_version()`](https://roeh-marketing.github.io/meridianR/reference/meridian_version.md)
  : Installed Meridian version
- [`meridian`](https://roeh-marketing.github.io/meridianR/reference/meridian.md)
  : Direct handle to the Meridian Python module

## Input data

Assemble Meridian input data from R data frames.

- [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md)
  : Assemble Meridian input data from a data frame
- [`input_data_builder()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_kpi()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_population()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_controls()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_revenue_per_kpi()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_media()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_reach()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_organic_media()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`with_non_media_treatments()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  [`build_input_data()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  : Build Meridian input data with a fluent builder
- [`coord_to_columns()`](https://roeh-marketing.github.io/meridianR/reference/coord_to_columns.md)
  : Map data columns to Meridian coordinates
- [`csv_loader()`](https://roeh-marketing.github.io/meridianR/reference/csv_loader.md)
  [`data_frame_loader()`](https://roeh-marketing.github.io/meridianR/reference/csv_loader.md)
  : Load Meridian input data from a CSV file or data frame
- [`load_input_data()`](https://roeh-marketing.github.io/meridianR/reference/load_input_data.md)
  : Realize input data from a loader

## Model specification & priors

- [`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md)
  : Configure a Meridian model
- [`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
  : Prior distributions for a Meridian model
- [`prior_lognormal()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  [`prior_normal()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  [`prior_halfnormal()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  [`prior_truncated_normal()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  [`prior_uniform()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  [`prior_beta()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  [`prior_deterministic()`](https://roeh-marketing.github.io/meridianR/reference/prior_constructors.md)
  : Prior distribution constructors
- [`as_tfd()`](https://roeh-marketing.github.io/meridianR/reference/as_tfd.md)
  : Convert a prior to a TensorFlow-Probability distribution
- [`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)
  : Meridian's prior fields and their defaults

## Fitting & serialization

- [`meridian_model()`](https://roeh-marketing.github.io/meridianR/reference/meridian_model.md)
  : Create a Meridian model
- [`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
  [`sample_posterior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md)
  : Draw from a Meridian model's prior and posterior
- [`fit(`*`<meridian_model>`*`)`](https://roeh-marketing.github.io/meridianR/reference/fit.meridian_model.md)
  : Fit a Meridian model
- [`summary(`*`<meridian_model>`*`)`](https://roeh-marketing.github.io/meridianR/reference/summary.meridian_model.md)
  : Summarize a fitted Meridian model
- [`save_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md)
  [`load_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md)
  : Save and load a Meridian model

## Prior exploration

Inspect priors and check what they imply before fitting.

- [`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md)
  : Prior densities
- [`plot_prior_density()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_density.md)
  : Plot prior densities
- [`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md)
  : Adstock decay weights
- [`hill_saturation()`](https://roeh-marketing.github.io/meridianR/reference/hill_saturation.md)
  : Hill saturation
- [`implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md)
  [`implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md)
  : Prior-implied adstock and Hill curves
- [`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md)
  [`plot_implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md)
  : Plot prior-implied adstock and Hill curves
- [`roi_prior_from_contribution()`](https://roeh-marketing.github.io/meridianR/reference/roi_prior_from_contribution.md)
  : ROI prior implied by a total media contribution prior
- [`prior_table()`](https://roeh-marketing.github.io/meridianR/reference/prior_table.md)
  : Inspect a Meridian prior or model's effective priors
- [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md)
  : Prior-implied ROI and contribution by channel
- [`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md)
  : Calculate the outcome-level prior distribution
- [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)
  : Plot the outcome-level prior predictive check
- [`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md)
  : Extract tidy draws from a Meridian model
- [`plot_prior_posterior()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_posterior.md)
  : Plot prior and posterior draws for model parameters
- [`run_prior_workbench()`](https://roeh-marketing.github.io/meridianR/reference/run_prior_workbench.md)
  : Launch the prior workbench

## Causal maps

Write down causal assumptions as a DAG and check which controls the
model should include.

- [`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
  [`check_controls()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
  : Causal maps for choosing MMM controls

## Configurations

Record prior scenarios, save them, and generate reproducible code.

- [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  : Model configurations
- [`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
  : Prior scenarios for a model configuration
- [`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
  [`read_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
  : Save and load model configurations
- [`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
  : Generate R code from a model configuration
- [`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md)
  : Build a model from a configuration

## Analysis

Tidy per-channel metrics and curves from a fitted model.

- [`analyzer()`](https://roeh-marketing.github.io/meridianR/reference/analyzer.md)
  : Create a Meridian analyzer
- [`summary_metrics()`](https://roeh-marketing.github.io/meridianR/reference/summary_metrics.md)
  : Channel-level summary metrics
- [`expected_vs_actual()`](https://roeh-marketing.github.io/meridianR/reference/expected_vs_actual.md)
  : Expected versus actual KPI over time
- [`response_curves()`](https://roeh-marketing.github.io/meridianR/reference/response_curves.md)
  : Response curves (incremental outcome versus spend)
- [`hill_curves()`](https://roeh-marketing.github.io/meridianR/reference/hill_curves.md)
  : Hill saturation curves
- [`adstock_decay()`](https://roeh-marketing.github.io/meridianR/reference/adstock_decay.md)
  : Adstock decay curves
- [`rhat_summary()`](https://roeh-marketing.github.io/meridianR/reference/rhat_summary.md)
  : Convergence diagnostics (R-hat) summary
- [`predictive_accuracy()`](https://roeh-marketing.github.io/meridianR/reference/predictive_accuracy.md)
  : Predictive accuracy metrics

## Full-funnel modeling

Two-stage models where a mediator such as branded search carries part of
upper-funnel media’s effect: configure both stages, picture compounded
carryover, and split ROI into indirect and remaining parts (Meridian \>=
2.2).

- [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
  : Full-funnel model configurations
- [`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md)
  : Paired scenarios for a full-funnel configuration
- [`implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)
  [`plot_implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)
  : Compounded carryover through a full funnel
- [`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  [`full_funnel_roi()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  [`full_funnel_incremental()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  : Full-funnel analysis of a two-stage Meridian model

## Plots & reports

ggplot2-native charts and Meridian’s HTML summary.

- [`autoplot(`*`<meridian_model>`*`)`](https://roeh-marketing.github.io/meridianR/reference/autoplot.meridian_model.md)
  [`plot(`*`<meridian_model>`*`)`](https://roeh-marketing.github.io/meridianR/reference/autoplot.meridian_model.md)
  : Plot a fitted Meridian model
- [`plot_model_fit()`](https://roeh-marketing.github.io/meridianR/reference/plot_model_fit.md)
  : Plot expected versus actual KPI over time
- [`plot_roi()`](https://roeh-marketing.github.io/meridianR/reference/plot_roi.md)
  : Plot return on investment by channel
- [`plot_contribution()`](https://roeh-marketing.github.io/meridianR/reference/plot_contribution.md)
  : Plot each channel's share of KPI contribution
- [`plot_response_curves()`](https://roeh-marketing.github.io/meridianR/reference/plot_response_curves.md)
  : Plot response curves (incremental outcome versus spend)
- [`plot_hill_curves()`](https://roeh-marketing.github.io/meridianR/reference/plot_hill_curves.md)
  : Plot Hill saturation curves
- [`plot_adstock_decay()`](https://roeh-marketing.github.io/meridianR/reference/plot_adstock_decay.md)
  : Plot adstock decay curves
- [`plot_rhat()`](https://roeh-marketing.github.io/meridianR/reference/plot_rhat.md)
  : Plot convergence diagnostics (max R-hat by parameter)
- [`model_report()`](https://roeh-marketing.github.io/meridianR/reference/model_report.md)
  : Write Meridian's HTML model-results summary

## Data

- [`sales`](https://roeh-marketing.github.io/meridianR/reference/sales.md)
  : Simulated weekly marketing-mix data
- [`funnel_sales`](https://roeh-marketing.github.io/meridianR/reference/funnel_sales.md)
  : Simulated weekly data for full-funnel modelling

## Reexports

- [`reexports`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`import`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`py_require`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`py_config`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`r_to_py`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`py_to_r`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`use_python`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`use_virtualenv`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`use_condaenv`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`fit`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  [`autoplot`](https://roeh-marketing.github.io/meridianR/reference/reexports.md)
  : Objects exported from other packages
