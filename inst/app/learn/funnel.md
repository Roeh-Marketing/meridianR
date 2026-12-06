**Learn: full-funnel models.** Some media work partly *through* a brand-health metric such as branded search volume (the **mediator**): Video builds brand interest, people search for the brand, then they convert. The same metric also drives lower-funnel activity such as brand-term search ads. A single-stage model gets this wrong either way: leave the mediator out and Search absorbs the brand effect; add it as a control and Video's effect through brand search is controlled away.

Meridian's full-funnel approach fits two models:

- **Stage 1 (mediator model):** the mediator is the KPI and the treatments are the upper-funnel channels you tick here.
- **Stage 2 (KPI model):** the real KPI with all channels, plus the mediator as organic media with a linear effect.

After fitting, Meridian's full-funnel analysis multiplies each channel's extra mediator volume (Stage 1) by what a unit of mediator is worth (Stage 2): that is the **indirect** effect. Stage 2's own estimate is the **remaining** effect. Both stages must be fitted with the same chains and draws.

With `funnel_sales`, the mediator is `bgqv` and Video is the upper-funnel channel; generic category search (`generic_gqv`) is a control in both stages.
