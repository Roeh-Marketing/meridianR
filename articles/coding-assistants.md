# Using meridianR with coding assistants

meridianR ships an [Agent Skill](https://agentskills.io) named
`meridianr`. A skill is a folder of instructions and reference notes
that a coding assistant loads when a task calls for it. This one teaches
assistants such as Claude Code to work with meridianR the way this
documentation does.

## What the skill teaches

- **Building models with exported functions.** Mapping data with
  [`as_meridian_input()`](https://roeh-marketing.github.io/meridianR/reference/as_meridian_input.md),
  setting priors with
  [`prior_distribution()`](https://roeh-marketing.github.io/meridianR/reference/prior_distribution.md)
  and the `prior_*()` constructors, and choosing
  [`model_spec()`](https://roeh-marketing.github.io/meridianR/reference/model_spec.md)
  options. Assistants are told never to call `meridianR:::` internals,
  and to use the `meridian` module handle only for things meridianR does
  not wrap.
- **Binding Python first**, and restarting R rather than retrying when
  the wrong interpreter started.
- **Inspecting priors**: the configured priors, and the effective priors
  Meridian will actually sample (`prior_table(compare = TRUE)`).
- **Prior-only checks before MCMC**
  ([`sample_prior()`](https://roeh-marketing.github.io/meridianR/reference/sample_prior.md),
  [`prior_metrics()`](https://roeh-marketing.github.io/meridianR/reference/prior_metrics.md),
  [`plot_prior_predictive()`](https://roeh-marketing.github.io/meridianR/reference/plot_prior_predictive.md)),
  and describing the outcome interval correctly: it represents
  uncertainty in the expected outcome across prior parameter draws and
  excludes observation-level likelihood noise. It is not a forecast
  interval or a posterior predictive check.
- **Minding units**: ROI, mROI and contribution priors are in business
  units, most other priors are on Meridian’s internal scaled KPI, and
  Hill `ec` is in channel-median media units.
- **Turning a reviewed configuration into a script.** Given a
  `meridian_config` from the [prior
  workbench](https://roeh-marketing.github.io/meridianR/articles/prior-workbench.md)
  or a saved YAML file, the assistant uses
  [`config_code()`](https://roeh-marketing.github.io/meridianR/reference/config_code.md)
  rather than retyping the calls, and adds scenarios with
  [`config_scenario()`](https://roeh-marketing.github.io/meridianR/reference/config_scenario.md)
  when you describe a change in words.

## Installing the skill

[btw](https://posit-dev.github.io/btw/) finds the skill automatically in
any session where meridianR is attached.

To install it into a project for Claude Code or another assistant:

``` r

btw::btw_skill_install_package("meridianR", scope = ".claude/skills")
```

The skill’s files live in the installed package:

``` r

system.file("skills", "meridianr", package = "meridianR")
```

`SKILL.md` holds the rules and a map of the reference notes in
`references/`: setup, data input, priors, inspecting priors, prior
checks, curves, the workbench, fitting and comparing, and configuration
to code. They are short and readable on their own.

## Keeping it in step with the package

The skill matches the installed version of meridianR, so reinstall it
after upgrading the package. The package tests check that every function
the skill names is still exported, so it won’t send an assistant to a
function that no longer exists.

## Prompts to try

With the skill installed, a few requests that exercise it:

- “Map the `sales` data with TV and Search as paid media and price as a
  control, then run prior checks with a contribution prior of 10 to 15%
  for TV.”
- “Read `mmm-config.yml`, confirm the channel mapping, and write the
  script for the selected scenario.”
- “Explain this prior predictive plot to a marketing manager.”
- “Fit the three scenarios in my configuration and compare ROI and share
  of KPI.”
