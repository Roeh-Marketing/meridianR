**Learn: model options.**

- **Media effect prior.** Only one family of effect-size priors is active for paid media: `roi_m`, `mroi_m`, `contribution_m` or `beta_m`. For a non-revenue KPI, a contribution prior is often the easiest to reason about: "TV drives 10 to 15% of conversions" becomes a Beta prior on TV's share of the KPI.
- **Adstock** spreads each period's media effect over the following periods. Geometric decay, `alpha^lag`, peaks at once and fades exponentially. Binomial decay reaches zero at the end of the window, so `max_lag` bounds the carryover. In both, higher `alpha` means longer carryover, but the same `alpha` means different things under the two.
- **Saturation before adstock** changes the order of the two transformations. Meridian applies adstock first by default.
- **Knots** shape the time-varying baseline. Meridian's default for geo models is one knot per period (104 for `sales`). That is very flexible and slow to converge, so try 10.
