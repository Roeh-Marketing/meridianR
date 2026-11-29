**Learn: saving scenarios.** A scenario is one candidate set of model options and priors. Save it under a name, change something, and save again under a new name to compare them. Some to try with `sales`:

- **Short carryover:** `alpha_m` Beta(1, 3).
- **Informed contribution:** prior type contribution, with `contribution_m` Beta(3, 20) for TV and Beta(2, 30) for Search.
- **Misleading contribution:** `contribution_m` Beta(2, 200), "media drives about 1% of conversions": tight and wrong.

Notes are saved with the scenario: record where the numbers came from.
