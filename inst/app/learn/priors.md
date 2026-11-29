**Learn: priors.** Each card is one field of Meridian's prior; the `_m` suffix means paid media. Leave a card at Meridian's default or set your own prior.

- `alpha_m`, the adstock rate, defaults to Uniform(0, 1): deliberately vague. Beta(1, 3) favours short carryover and Beta(3, 1) long carryover.
- `ec_m` is where a channel reaches half its maximum effect, in units of its median media level. It defaults to TruncatedNormal(0.8, 0.8) on 0.1 to 10.
- `slope_m` is fixed at 1 by default, so response curves are concave. A prior such as LogNormal(0.7, 0.4) allows S-shaped curves.
- Effect-size priors (ROI, marginal ROI, contribution) are in business units. The others, such as `beta_m`, `eta_m` and `sigma`, are on Meridian's internal scaled KPI.
- Tick "Different values per channel" to give each channel its own values.

Dotted lines mark the values used to simulate `sales`: adstock rates of 0.55 (TV) and 0.30 (Search), and shares of 11.6% and 5.8%. The simulation's Hill curve is defined on spend, so treat its `ec` and slope as approximate.
