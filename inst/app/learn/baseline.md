**Learn: baseline and noise (optional).** These settings shape everything that isn't paid media.

- **Knots** shape the time-varying baseline. Meridian's default for geo models is one knot per period (104 for `sales`): very flexible and slow to converge. Try 10 for a smoother baseline.
- `eta_m` is how much a channel's effect varies between geos, and `sigma` is the residual noise. Both are on Meridian's internal scaled KPI. The defaults are usually fine; set them only with a reason.
- Separate noise per geo helps when geos differ a lot in size or volatility.
