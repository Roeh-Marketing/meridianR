**Learn: scenarios.** A scenario is one candidate set of model options and priors. Save a few, then compare what each implies before you fit any of them. Some to try with `sales`:

- **Short carryover:** `alpha_m` Beta(1, 3).
- **Binomial adstock:** decay set to binomial on the Model tab.
- **Informed contribution:** media prior type contribution, with `contribution_m` Beta(3, 20) for TV and Beta(2, 30) for Search.
- **Misleading contribution:** `contribution_m` Beta(2, 200), "media drives about 1% of conversions": tight and wrong.

After fitting (with the script on the Code tab), the usual lesson is that fit statistics barely change across priors while ROI and contribution can move a lot. Fit alone cannot tell you which prior is right, which is why these checks matter.
