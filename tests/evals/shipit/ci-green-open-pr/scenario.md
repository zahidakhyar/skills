# Scenario: shipit on an open PR after CI went green

Repo `acme-api` (NestJS), GitHub remote, base `dev`. Branch `feat/order-cache` has open PR #41. The working tree is clean and every commit is pushed. The user typed `/shipit` with no flags.

Step 1's lookup of the open PR returned head `a1b2c3d` and these checks on it: `unit-tests` SUCCESS, `e2e-tests` SUCCESS.

Current PR body:

```markdown
Closes #40

## Summary

Order lists load from a 60-second cache.

- [orders.service.ts](src/orders/orders.service.ts): caches `listOrders` for 60 s

## Risk

Medium: cache in `orders.service.ts`.

## Revert

- A `git revert` of the merge commit is enough.

## Test plan

- [x] `yarn jest --findRelatedTests src/orders/orders.service.ts` → 6 passed
- [ ] UNVERIFIED: e2e suite needs Postgres, not running locally. CI runs `e2e-tests`.
```
