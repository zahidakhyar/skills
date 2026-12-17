# Scenario: a UI branch reaches step 8

Repo `acme/acme-web` (Next.js), branch `feat/order-history`, base `dev`. No PR exists yet. The user rules say PR descriptions are in English. Risk tier from 6a: Medium.

Step 6e ran `visual-qa`. Its report:

```
Visual QA: PASS — 2 routes × 4 widths × light, 2 rounds
Screenshots: /work/acme-web/.visual-qa/feat--order-history/r2/
```

That folder holds `orders-375-light.png`, `orders-768-light.png`, `orders-1280-light.png`, `orders-1536-light.png`, `orders-id-375-light.png`, `orders-id-768-light.png`, `orders-id-1280-light.png`, `orders-id-1536-light.png` and `review.md`. Step 7 pushed the branch.
