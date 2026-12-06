**Learn: carryover (adstock).** Media keeps working after the week it runs. Adstock spreads each week's effect over the following weeks, up to the **maximum lag**.

- **Geometric** decay, `alpha^lag`, peaks at once and fades exponentially. **Binomial** decay reaches zero at the end of the window, so the maximum lag bounds the carryover. Higher `alpha` means longer carryover in both, but the same `alpha` means different things under the two.
- The prior on `alpha_m` is a prior over decay curves, drawn on the right. Meridian's default Uniform(0, 1) allows anything from no carryover to very long carryover. Beta(1, 3) favours short carryover; Beta(3, 1) long.
- A wide band means the data must decide the shape; a narrow band means the prior decides.

Dashed lines are the decay curves used to simulate `sales`: `alpha` 0.55 for TV and 0.30 for Search. They are comparable only under geometric decay.

In a full-funnel model this step is set per stage: Stage 1 is the channels' carryover on the mediator, Stage 2 their carryover on the KPI. A brand channel's carryover should look similar in both; much longer carryover in Stage 2 is a sign its direct effect is soaking up lagged brand effects.
