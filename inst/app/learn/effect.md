**Learn: effect size.** With the shape set, this step sets how big each channel's effect is. It comes after the shape because Meridian turns an ROI or contribution prior into a media coefficient *through* the carryover and saturation curves.

- Only one effect-size prior is active for paid media, chosen by the prior type: ROI (`roi_m`, Meridian's default), marginal ROI (`mroi_m`), contribution (`contribution_m`, a share of the KPI) or the raw coefficient (`beta_m`).
- For a non-revenue KPI such as conversions, ROI is KPI units per unit of spend. Meridian's default ROI prior is written for revenue, so Meridian replaces it; the panel on the right shows the replacement.
- A contribution prior is often the easiest to reason about: "TV drives 10 to 15% of conversions" becomes a Beta prior with mean a / (a + b).

Dotted lines mark the shares used to simulate `sales`: 11.6% for TV and 5.8% for Search.

In Stage 1 of a full-funnel model the KPI is the mediator (for example branded searches), so ROI there means mediator units per unit of spend and Meridian replaces its default ROI prior the same way.
