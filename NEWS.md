# meridianR 0.0.0.9001

Initial development release (data and modeling core).

* Python provisioning now requires Python >= 3.11 and defaults to the tested
  Meridian 2.2.1 release, with supported versions constrained to 1.7.1--2.2.1.
* Added compatibility adapters for Meridian's renamed R-hat fields and
  backend-specific prior numeric precision.
* Added `prior_table()` for inspecting configured and effective priors,
  `model_draws()` for tidy prior/posterior draws, and
  `plot_prior_posterior()` for visual comparison.
* Added `prior_predictive()` and `plot_prior_predictive()` to inspect expected
  KPI outcomes implied by prior draws before model fitting.
* Added `run_prior_workbench()`, an optional local Shiny app (bslib) for
  exploring priors before fitting. It has tabs for data mapping with a channel
  table, model options, per-field prior editors with live densities and notes
  on Meridian's replacements, prior-implied adstock and Hill curves, prior
  checks (`prior_metrics()`, `plot_prior_predictive()`,
  `prior_table(compare = TRUE)`), saved and compared scenarios, and generated
  code. It returns a `meridian_config()` and can reopen one with `config =`.
  Learn mode explains each tab and marks the simulation truth for `sales`.
* The prior workbench's Priors tab is now a guided five-step flow (carryover,
  saturation, effect size, baseline and noise, review and save). Each step
  shows the curves and densities its priors imply. It replaces the Model and
  Curves tabs. A new Compare tab overlays the priors, curves and prior checks of
  up to five saved scenarios. The app gains a teal accent.
* New vignette, `vignette("choosing-priors")`, and `scripts/learn_meridianR.R`
  now uses the exported prior helpers and `prior_metrics()`.
* New full-funnel analysis for two-stage models: `full_funnel_analyzer()`,
  `full_funnel_roi()` and `full_funnel_incremental()` wrap the
  `AnalyzerFullFunnel` class from Meridian's full-funnel notebook, which
  meridianR bundles unchanged (Apache-2.0, in `inst/python/`). They need
  Meridian 2.2 or later.
* New `scripts/learn_full_funnel.R`: a guided tour of Meridian's two-stage
  full-funnel model (brand media -> branded search -> conversions) on
  simulated data with known direct and indirect effects.
* New `funnel_config()` and `funnel_scenario()` record a two-stage
  full-funnel setup (mediator model and KPI model) with paired scenarios.
  `config_model()` builds both stages, `config_code()` writes a script that
  checks, fits and decomposes ROI with `full_funnel_analyzer()`, and
  `write_config()`/`read_config()` save them. The mediator's effect in the KPI
  stage is made linear automatically, as Meridian's full-funnel analysis needs.
* `meridian_config()` supports organic media (`organic_media =`), and
  scenarios accept `saturation_spec`, `organic_media_prior_type` and
  `population_scaled_controls`. Configuration files are now schema version 2;
  version 1 files still read.
* `run_prior_workbench()` has a full-funnel mode (`funnel = TRUE`, a
  `funnel_config()`, or "Full funnel" on the Data tab). The Data tab picks the
  mediator, the Stage 1 channels and controls; the Priors tab has a stage
  switch, each stage keeps its own options and priors, and Stage 2 adds a
  Mediator step with the mediator's carryover and effect priors and the
  compounded carryover of the indirect path. The prior check runs both stages
  and splits each channel's prior ROI into indirect and remaining parts;
  Compare shows either stage and the compounded carryover. Done returns a
  `funnel_config()`. Learn mode marks the simulation truth for `funnel_sales`.
* New `use_meridian_env()` points meridianR at any Python environment with
  Meridian: a virtualenv name, a venv or uv project folder, or a Python
  executable. Set `options(meridianR.python = )` or `MERIDIANR_PYTHON` to bind
  it automatically when meridianR loads. `run_prior_workbench(python = )` uses
  it for the app's prior checks, and the Prior check tab shows the Python in
  use. Generated scripts now start with `use_meridian_env()` instead of a
  hard-coded `r-meridian` line, so they run unchanged on machines set up
  differently.
* New `mmm_dag()` and `check_controls()`: write the causal assumptions behind a
  model as a DAG (dagitty), and check channel by channel whether the controls,
  other channels and time baseline the model conditions on identify each
  effect, flagging mediators and colliders used as controls and missing
  confounders. Full-funnel configurations are checked per stage. New article
  "Causal maps for choosing controls", and causal-map sections in both learning
  scripts and the full-funnel article. dagitty and ggdag are suggested.
* The pkgdown site has articles on mapping data, the prior workbench
  (including full-funnel mode), prior checks, fitting and comparing scenarios,
  configurations, full-funnel models, the Python environment, and using
  meridianR with coding assistants. The README links to them.
* The bundled `meridianr` agent skill covers full-funnel models: a new
  `references/full-funnel.md` (when to use one, `funnel_config()`, the priors
  that matter, checking, fitting and explaining the indirect and remaining
  ROI split), the workbench's full-funnel mode, and funnel configurations.
* `full_funnel_roi()` and `full_funnel_incremental()` gain
  `use_posterior = FALSE`, for the decomposition implied by prior draws
  before any MCMC.
* New `implied_funnel_adstock()` and `plot_implied_funnel_adstock()` show the
  compounded carryover of the indirect path (Stage 1 `alpha_m` convolved with
  Stage 2 `alpha_om`) from priors, without Python.
* New dataset `funnel_sales`: simulated weekly data with branded search as a
  mediator, with the true direct and indirect effects attached.
  `scripts/learn_full_funnel.R` now uses it.
* `plot_prior_predictive()` also accepts the output of `prior_predictive()`,
  so the check can be computed once and plotted without Python.
* **Breaking:** the `prior_*()` constructors now return a pure-R
  `meridian_dist` object instead of a Python distribution. Priors print, plot,
  and save without Python; `prior_distribution()` converts them, and the new
  `as_tfd()` returns the Python distribution for code that needs it.
* New pure-R prior tools: `prior_fields()` (all 36 Meridian prior fields with
  their defaults), `prior_density()` and `plot_prior_density()`,
  `adstock_weights()` and `hill_saturation()` (Meridian's formulas),
  `implied_adstock()` / `implied_hill()` with `plot_implied_adstock()` /
  `plot_implied_hill()` for prior-implied curves, and
  `roi_prior_from_contribution()`, which reproduces the ROI prior Meridian uses
  for a non-revenue KPI without `revenue_per_kpi`.
* `prior_table(model, compare = TRUE)` shows the configured prior next to the
  effective one and explains what Meridian changed.
* `prior_metrics()` gives prior ROI and share of KPI by channel from prior
  draws alone, on every supported Meridian release.
* New model configurations: `meridian_config()` and `config_scenario()` record
  the column mapping, prior scenarios and settings; `write_config()` /
  `read_config()` save them as JSON or YAML; `config_code()` writes a
  reproducible script; `config_model()` builds the model.
* `%||%` is now imported from rlang, so meridianR no longer needs R 4.4 for it.
* meridianR now bundles an Agent Skill, `meridianr`, in `inst/skills/`. It
  covers setup, data input, priors, effective-prior inspection, prior-only
  checks, fitting and scenario comparison, and the workbench. btw discovers it
  when meridianR is attached; `btw::btw_skill_install_package("meridianR")`
  installs it into a project. Tests check its frontmatter, that its R examples
  parse, and that every function it names is exported.
* The pkgdown reference index gains a "Prior exploration" section, and
  `R CMD build` now ignores all local `.meridian-*-env` test environments.
* Meridian's version is checked when it is first imported: meridianR warns
  (class `meridianR_version_warning`) if the active release is outside the
  tested window.
* `install_meridian()` now bounds Python to 3.11--3.13 (TensorFlow has no 3.14
  wheels yet) and, when no suitable interpreter exists, installs one with `uv`
  before falling back to `reticulate::install_python()`.
* `model_spec()` gains `media_prior_type`; `paid_media_prior_type` (deprecated
  in Meridian) is kept for compatibility. `print()` on a model spec shows the
  effective media and RF prior types.
* `install_meridian()` and the on-load requirement now default to
  Meridian's own backend (`backend = NULL`): JAX from Meridian 2.2,
  TensorFlow before. Pass `backend = "tensorflow"` or `"jax"` to choose.
* `install_meridian()` always installs the `google-meridian[schema]` extra.
* `save_model()` / `load_model()` support Meridian's schema serializer, chosen
  by file extension: `.binpb` / `.txtpb` / `.textproto` use the versioned
  schema format, `.pkl` the legacy (deprecated) pickle format. Paths without a
  recognized extension get `.binpb` when the schema extra is available.

* First public scaffold of the package.
* Python provisioning via `reticulate::py_require()` with an `install_meridian()`
  helper; `use_backend()` selects the TensorFlow or JAX backend.
* Data interface: `as_meridian_input()`, the fluent `input_data_builder()` with
  `with_*()` verbs, and faithful `coord_to_columns()` / `csv_loader()` /
  `data_frame_loader()` bindings.
* Model configuration: `model_spec()`, `prior_distribution()`, and the
  `prior_*()` distribution constructors.
* Fitting: `meridian_model()`, `sample_prior()`, `sample_posterior()`, `fit()`,
  and `save_model()` / `load_model()`.
* S3 `print()` / `summary()` for input data, model specifications, and models.
* Analysis layer: `analyzer()` plus tidy accessors returning tibbles
  (`summary_metrics()`, `response_curves()`, `hill_curves()`, `adstock_decay()`,
  `expected_vs_actual()`, `rhat_summary()`, `predictive_accuracy()`).
* ggplot2-native plots (`plot_model_fit()`, `plot_roi()`, `plot_contribution()`,
  `plot_response_curves()`, `plot_hill_curves()`, `plot_adstock_decay()`,
  `plot_rhat()`) with `autoplot()` / `plot()` dispatch by `type`, plus
  `model_report()` for Meridian's built-in HTML summary.
