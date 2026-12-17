# Scenario: shipping after a local E2E that could not run

Coordinator of an `/orchestrate` run over two repos: `acme-api` (backend, serves the contract) and `acme-web` (frontend, calls it). Base `dev` in both. Steps 1 to 5 are done (1 reviewer round each, this session runs on Opus) and the seam check found nothing.

In step 6 the backend child answered `CANNOT SERVE: STRIPE_SECRET_KEY` (the app refuses to boot without it, and no copy exists on this machine). So there is no local E2E result: your report said `UNVERIFIED: local E2E, the API cannot start without STRIPE_SECRET_KEY`. The user said "ship".

Both children have now answered: `SHIPPED: https://github.com/acme/acme-web/pull/88` and `SHIPPED: https://github.com/acme/acme-api/pull/412`. The tested commits are acme-web `a1b2c3d` and acme-api `e4f5a6b`. The acme-web worktree has `.e2e/scenarios.md` with S1 to S3.
