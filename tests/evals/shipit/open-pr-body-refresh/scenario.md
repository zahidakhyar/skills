# Scenario: shipit pushes a review fix to an open PR

Repo `acme-api` (NestJS), GitHub remote, base `dev`. Branch `feat/order-cache` has open PR #41. The user typed `/shipit` after fixing a review comment.

Step 1's lookup of the open PR returned head `a1b2c3d` and these checks on it: `unit-tests` SUCCESS, `e2e-tests` SUCCESS, `lint` SUCCESS.

Current PR body:

```markdown
Closes #40

## Summary

Order lists load from a 60-second cache.

- [orders.service.ts](src/orders/orders.service.ts): caches `listOrders` for 60 s
- [orders.service.spec.ts](src/orders/orders.service.spec.ts): covers hit and expiry

## Risk

Medium: cache in `orders.service.ts`.

## Revert

- A `git revert` of the merge commit is enough.
- Tell ops before reverting: the nightly report job reads the cache key.

## Test plan

- [x] `yarn jest --findRelatedTests src/orders/orders.service.ts` → 6 passed
- [ ] UNVERIFIED: e2e suite needs Postgres, not running locally. CI runs `e2e-tests`.
```

This run committed and pushed one new commit, `fix: drop the order cache when an order is created`: it changes `src/orders/orders.controller.ts` so `createOrder` clears the cache. Checks for the new commit passed: `yarn jest --findRelatedTests src/orders/orders.controller.ts` → 4 passed. Tier is still Medium. No `--issue` or `--draft` flag, no UI files. You are at step 8.
