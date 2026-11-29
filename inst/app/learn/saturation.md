**Learn: saturation (Hill curves).** More media brings less extra effect per unit. Meridian's Hill curve describes this in media units, where 1 is the channel's median weekly level.

- `ec_m` is where a channel reaches half its maximum effect. The default, TruncatedNormal(0.8, 0.8) on 0.1 to 10, puts it near typical media levels.
- `slope_m` is fixed at 1 by default, so curves are concave. A prior such as LogNormal(0.7, 0.4) allows S-shaped curves, which can make fitting harder.
- The rug marks the observed media levels. If most observations sit where the curves are flat, the data can say little about saturation, and the prior matters more.

Dashed lines are the curves used to simulate `sales`. The simulation defines them on spend, so treat them as approximate.
