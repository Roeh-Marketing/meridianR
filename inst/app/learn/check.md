**Learn: prior checks.** Before fitting, sample only the prior and look at what it implies for the numbers you care about. This takes seconds and needs no MCMC.

- **Share of KPI and ROI** come from Meridian's own calculations with prior draws (`prior_metrics()`). If the prior says media could drive 80% of the KPI, or almost none, it probably needs work.
- **Expected KPI** compares the prior range of Meridian's expected outcome with the observed KPI (`plot_prior_predictive()`). The band leaves out observation noise, so points outside it are not a failure by themselves. Look at its scale, level and trend.
- **Effective priors** are what Meridian will actually sample after broadcasting each prior to channels, geos and knots. Rows marked "Meridian changed this" differ from what you configured, for example the ROI prior Meridian replaces for a non-revenue KPI.

With learn mode on, the share boxes show the simulation's values for `sales`.
