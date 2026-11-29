**Learn: data.** Meridian reads long-format data, with one row per geo and time period (or one row per period for national data).

- **KPI type decides what ROI means.** For a revenue KPI, ROI is revenue per unit of spend. For a non-revenue KPI such as conversions, without a revenue-per-KPI column, ROI is KPI units per unit of spend: about 0.02 conversions per dollar for `sales`. Meridian's default ROI prior is written for revenue, so it replaces that prior for non-revenue KPIs (the Priors tab shows how).
- **Channels.** Each row of the channel table pairs a label, an execution metric (impressions, clicks) and its spend column. Hill saturation works on the execution metric; ROI divides by spend.
- **Population** scales media and the KPI across geos. **Controls** are other drivers, such as price.
- `sales` is simulated, so the true effects are known: TV drives about 11.6% of conversions and Search about 5.8%. With learn mode on, the other tabs mark these values.
