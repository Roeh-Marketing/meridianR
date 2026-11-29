**Learn: what the priors allow.** A prior on `alpha` is a prior over decay curves, and priors on `ec` and the slope are a prior over saturation curves. These plots draw both from the current priors in R; no model is needed.

- A wide band means the prior leaves the shape open, and the data must decide. A narrow band means the prior decides.
- Uniform(0, 1) on `alpha` allows anything from no carryover to very long carryover. Compare Beta(1, 3) and Beta(3, 1) on the Priors tab.
- On the Hill plot, the rug marks observed media levels. If most observations sit where the curves are flat, the data can say little about saturation.

Dashed lines are the curves used to simulate `sales`. The adstock rate is directly comparable only under geometric decay, and the Hill curve only approximately.
