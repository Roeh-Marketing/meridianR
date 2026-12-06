**Learn: the mediator in Stage 2.** Stage 2 treats the mediator as organic media, with no saturation curve, so "KPI per unit of mediator" is one number to chain with Stage 1. This step sets its two priors:

- **Carryover (`alpha_om`):** how long a week's extra brand searches keep converting. The plot shows what this does to the *indirect* path: a Stage 1 channel's effect carries over twice, so the compounded curve is later and longer than either stage alone.
- **Effect (`contribution_om`):** the share of the KPI the mediator drives. Meridian's default, Beta(1, 99), says about 1%. Brand search is usually a major driver; with that default Stage 2 credits it with almost nothing and the indirect effect vanishes. A wide prior centred on a realistic share, such as Beta(3, 7) (90% interval about 9% to 56%), lets the data decide. Base it on brand studies or past models.

In learn mode with `funnel_sales`, dotted lines mark the simulation: `alpha_om` 0.3 and a 27% share.
