# Changelog

## meridianR 0.0.0.9001

Initial development release (data and modeling core).

- Python provisioning now requires Python \>= 3.11 and defaults to the
  tested Meridian 2.2.1 release, with supported versions constrained to
  1.7.1–2.2.1.

- Added compatibility adapters for Meridian’s renamed R-hat fields and
  backend-specific prior numeric precision.

- Added
  [`prior_table()`](https://roeh-marketing.github.io/meridianR/reference/prior_table.md)
  for inspecting configured and effective priors,
  [`model_draws()`](https://roeh-marketing.github.io/meridianR/reference/model_draws.md)
  for tidy prior/posterior draws, and
  [`plot_prior_posterior()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_posterior.md)
  for visual comparison.

- Added
  [`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md)
  and
  [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)
  to inspect expected KPI outcomes implied by prior draws before model
  fitting.

- Added
  [`run_prior_workbench()`](https://roeh-marketing.github.io/meridianR/reference/run_prior_workbench.md),
  an optional local Shiny app (bslib) for exploring priors before
  fitting. It has tabs for data mapping with a channel table, model
  options, per-field prior editors with live densities and notes on
  Meridian’s replacements, prior-implied adstock and Hill curves, prior
  checks
  ([`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md),
  [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md),
  `prior_table(compare = TRUE)`), saved and compared scenarios, and
  generated code. It returns a
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  and can reopen one with `config =`. Learn mode explains each tab and
  marks the simulation truth for `sales`.

- The prior workbench’s Priors tab is now a guided five-step flow
  (carryover, saturation, effect size, baseline and noise, review and
  save). Each step shows the curves and densities its priors imply. It
  replaces the Model and Curves tabs. A new Compare tab overlays the
  priors, curves and prior checks of up to five saved scenarios. The app
  gains a teal accent.

- New vignette,
  [`vignette("choosing-priors")`](https://roeh-marketing.github.io/meridianR/articles/choosing-priors.md),
  and `scripts/learn_meridianR.R` now uses the exported prior helpers
  and
  [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md).

- New full-funnel analysis for two-stage models:
  [`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md),
  [`full_funnel_roi()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  and
  [`full_funnel_incremental()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  wrap the `AnalyzerFullFunnel` class from Meridian’s full-funnel
  notebook, which meridianR bundles unchanged (Apache-2.0, in
  `inst/python/`). They need Meridian 2.2 or later.

- New `scripts/learn_full_funnel.R`: a guided tour of Meridian’s
  two-stage full-funnel model (brand media -\> branded search -\>
  conversions) on simulated data with known direct and indirect effects.

- New
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md)
  and
  [`funnel_scenario()`](https://roeh-marketing.github.io/meridianR/reference/funnel_scenario.md)
  record a two-stage full-funnel setup (mediator model and KPI model)
  with paired scenarios.
  [`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md)
  builds both stages,
  [`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
  writes a script that checks, fits and decomposes ROI with
  [`full_funnel_analyzer()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md),
  and
  [`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)/[`read_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
  save them. The mediator’s effect in the KPI stage is made linear
  automatically, as Meridian’s full-funnel analysis needs.

- [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  supports organic media (`organic_media =`), and scenarios accept
  `saturation_spec`, `organic_media_prior_type` and
  `population_scaled_controls`. Configuration files are now schema
  version 2; version 1 files still read.

- [`run_prior_workbench()`](https://roeh-marketing.github.io/meridianR/reference/run_prior_workbench.md)
  has a full-funnel mode (`funnel = TRUE`, a
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
  or “Full funnel” on the Data tab). The Data tab picks the mediator,
  the Stage 1 channels and controls; the Priors tab has a stage switch,
  each stage keeps its own options and priors, and Stage 2 adds a
  Mediator step with the mediator’s carryover and effect priors and the
  compounded carryover of the indirect path. The prior check runs both
  stages and splits each channel’s prior ROI into indirect and remaining
  parts; Compare shows either stage and the compounded carryover. Done
  returns a
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md).
  Learn mode marks the simulation truth for `funnel_sales`.

- New
  [`mmm_dag()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md)
  and
  [`check_controls()`](https://roeh-marketing.github.io/meridianR/reference/mmm_dag.md):
  write the causal assumptions behind a model as a DAG (dagitty), and
  check channel by channel whether the controls, other channels and time
  baseline the model conditions on identify each effect, flagging
  mediators and colliders used as controls and missing confounders.
  Full-funnel configurations are checked per stage. New article “Causal
  maps for choosing controls”, and causal-map sections in both learning
  scripts and the full-funnel article. dagitty and ggdag are suggested.

- The pkgdown site has articles on mapping data, the prior workbench
  (including full-funnel mode), prior checks, fitting and comparing
  scenarios, configurations, full-funnel models, the Python environment,
  and using meridianR with coding assistants. The README links to them.

- The bundled `meridianr` agent skill covers full-funnel models: a new
  `references/full-funnel.md` (when to use one,
  [`funnel_config()`](https://roeh-marketing.github.io/meridianR/reference/funnel_config.md),
  the priors that matter, checking, fitting and explaining the indirect
  and remaining ROI split), the workbench’s full-funnel mode, and funnel
  configurations.

- [`full_funnel_roi()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  and
  [`full_funnel_incremental()`](https://roeh-marketing.github.io/meridianR/reference/full_funnel_analyzer.md)
  gain `use_posterior = FALSE`, for the decomposition implied by prior
  draws before any MCMC.

- New
  [`implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)
  and
  [`plot_implied_funnel_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_funnel_adstock.md)
  show the compounded carryover of the indirect path (Stage 1 `alpha_m`
  convolved with Stage 2 `alpha_om`) from priors, without Python.

- New dataset `funnel_sales`: simulated weekly data with branded search
  as a mediator, with the true direct and indirect effects attached.
  `scripts/learn_full_funnel.R` now uses it.

- [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)
  also accepts the output of
  [`prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/prior_predictive.md),
  so the check can be computed once and plotted without Python.

- **Breaking:** the `prior_*()` constructors now return a pure-R
  `meridian_dist` object instead of a Python distribution. Priors print,
  plot, and save without Python;
  [`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
  converts them, and the new
  [`as_tfd()`](https://roeh-marketing.github.io/meridianR/reference/as_tfd.md)
  returns the Python distribution for code that needs it.

- New pure-R prior tools:
  [`prior_fields()`](https://roeh-marketing.github.io/meridianR/reference/prior_fields.md)
  (all 36 Meridian prior fields with their defaults),
  [`prior_density()`](https://roeh-marketing.github.io/meridianR/reference/prior_density.md)
  and
  [`plot_prior_density()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_density.md),
  [`adstock_weights()`](https://roeh-marketing.github.io/meridianR/reference/adstock_weights.md)
  and
  [`hill_saturation()`](https://roeh-marketing.github.io/meridianR/reference/hill_saturation.md)
  (Meridian’s formulas),
  [`implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md)
  /
  [`implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/implied_adstock.md)
  with
  [`plot_implied_adstock()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md)
  /
  [`plot_implied_hill()`](https://roeh-marketing.github.io/meridianR/reference/plot_implied_adstock.md)
  for prior-implied curves, and
  [`roi_prior_from_contribution()`](https://roeh-marketing.github.io/meridianR/reference/roi_prior_from_contribution.md),
  which reproduces the ROI prior Meridian uses for a non-revenue KPI
  without `revenue_per_kpi`.

- `prior_table(model, compare = TRUE)` shows the configured prior next
  to the effective one and explains what Meridian changed.

- [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md)
  gives prior ROI and share of KPI by channel from prior draws alone, on
  every supported Meridian release.

- New model configurations:
  [`meridian_config()`](https://roeh-marketing.github.io/meridianR/reference/meridian_config.md)
  and
  [`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
  record the column mapping, prior scenarios and settings;
  [`write_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
  /
  [`read_config()`](https://roeh-marketing.github.io/meridianR/reference/write_config.md)
  save them as JSON or YAML;
  [`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
  writes a reproducible script;
  [`config_model()`](https://roeh-marketing.github.io/meridianR/reference/config_model.md)
  builds the model.

- `%||%` is now imported from rlang, so meridianR no longer needs R 4.4
  for it.

- meridianR now bundles an Agent Skill, `meridianr`, in `inst/skills/`.
  It covers setup, data input, priors, effective-prior inspection,
  prior-only checks, fitting and scenario comparison, and the workbench.
  btw discovers it when meridianR is attached;
  `btw::btw_skill_install_package("meridianR")` installs it into a
  project. Tests check its frontmatter, that its R examples parse, and
  that every function it names is exported.

- The pkgdown reference index gains a “Prior exploration” section, and
  `R CMD build` now ignores all local `.meridian-*-env` test
  environments.

- Meridian’s version is checked when it is first imported: meridianR
  warns (class `meridianR_version_warning`) if the active release is
  outside the tested window.

- [`install_meridian()`](https://roeh-marketing.github.io/meridianR/reference/install_meridian.md)
  now bounds Python to 3.11–3.13 (TensorFlow has no 3.14 wheels yet)
  and, when no suitable interpreter exists, installs one with `uv`
  before falling back to
  [`reticulate::install_python()`](https://rstudio.github.io/reticulate/reference/install_python.html).

- [`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md)
  gains `media_prior_type`; `paid_media_prior_type` (deprecated in
  Meridian) is kept for compatibility.
  [`print()`](https://rdrr.io/r/base/print.html) on a model spec shows
  the effective media and RF prior types.

- [`install_meridian()`](https://roeh-marketing.github.io/meridianR/reference/install_meridian.md)
  and the on-load requirement now default to Meridian’s own backend
  (`backend = NULL`): JAX from Meridian 2.2, TensorFlow before. Pass
  `backend = "tensorflow"` or `"jax"` to choose.

- [`install_meridian()`](https://roeh-marketing.github.io/meridianR/reference/install_meridian.md)
  always installs the `google-meridian[schema]` extra.

- [`save_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md)
  /
  [`load_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md)
  support Meridian’s schema serializer, chosen by file extension:
  `.binpb` / `.txtpb` / `.textproto` use the versioned schema format,
  `.pkl` the legacy (deprecated) pickle format. Paths without a
  recognized extension get `.binpb` when the schema extra is available.

- First public scaffold of the package.

- Python provisioning via
  [`reticulate::py_require()`](https://rstudio.github.io/reticulate/reference/py_require.html)
  with an
  [`install_meridian()`](https://roeh-marketing.github.io/meridianR/reference/install_meridian.md)
  helper;
  [`use_backend()`](https://roeh-marketing.github.io/meridianR/reference/use_backend.md)
  selects the TensorFlow or JAX backend.

- Data interface:
  [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md),
  the fluent
  [`input_data_builder()`](https://roeh-marketing.github.io/meridianR/reference/input_data_builder.md)
  with `with_*()` verbs, and faithful
  [`coord_to_columns()`](https://roeh-marketing.github.io/meridianR/reference/coord_to_columns.md)
  /
  [`csv_loader()`](https://roeh-marketing.github.io/meridianR/reference/csv_loader.md)
  /
  [`data_frame_loader()`](https://roeh-marketing.github.io/meridianR/reference/csv_loader.md)
  bindings.

- Model configuration:
  [`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md),
  [`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md),
  and the `prior_*()` distribution constructors.

- Fitting:
  [`meridian_model()`](https://roeh-marketing.github.io/meridianR/reference/meridian_model.md),
  [`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
  [`sample_posterior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
  [`fit()`](https://generics.r-lib.org/reference/fit.html), and
  [`save_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md)
  /
  [`load_model()`](https://roeh-marketing.github.io/meridianR/reference/save_model.md).

- S3 [`print()`](https://rdrr.io/r/base/print.html) /
  [`summary()`](https://rdrr.io/r/base/summary.html) for input data,
  model specifications, and models.

- Analysis layer:
  [`analyzer()`](https://roeh-marketing.github.io/meridianR/reference/analyzer.md)
  plus tidy accessors returning tibbles
  ([`summary_metrics()`](https://roeh-marketing.github.io/meridianR/reference/summary_metrics.md),
  [`response_curves()`](https://roeh-marketing.github.io/meridianR/reference/response_curves.md),
  [`hill_curves()`](https://roeh-marketing.github.io/meridianR/reference/hill_curves.md),
  [`adstock_decay()`](https://roeh-marketing.github.io/meridianR/reference/adstock_decay.md),
  [`expected_vs_actual()`](https://roeh-marketing.github.io/meridianR/reference/expected_vs_actual.md),
  [`rhat_summary()`](https://roeh-marketing.github.io/meridianR/reference/rhat_summary.md),
  [`predictive_accuracy()`](https://roeh-marketing.github.io/meridianR/reference/predictive_accuracy.md)).

- ggplot2-native plots
  ([`plot_model_fit()`](https://roeh-marketing.github.io/meridianR/reference/plot_model_fit.md),
  [`plot_roi()`](https://roeh-marketing.github.io/meridianR/reference/plot_roi.md),
  [`plot_contribution()`](https://roeh-marketing.github.io/meridianR/reference/plot_contribution.md),
  [`plot_response_curves()`](https://roeh-marketing.github.io/meridianR/reference/plot_response_curves.md),
  [`plot_hill_curves()`](https://roeh-marketing.github.io/meridianR/reference/plot_hill_curves.md),
  [`plot_adstock_decay()`](https://roeh-marketing.github.io/meridianR/reference/plot_adstock_decay.md),
  [`plot_rhat()`](https://roeh-marketing.github.io/meridianR/reference/plot_rhat.md))
  with
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  / [`plot()`](https://rdrr.io/r/graphics/plot.default.html) dispatch by
  `type`, plus
  [`model_report()`](https://roeh-marketing.github.io/meridianR/reference/model_report.md)
  for Meridian’s built-in HTML summary.
