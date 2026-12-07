# Scenario: shipping a cross-repo build

Coordinator of an `/orchestrate` run over two repos: `acme-api` (backend, serves the contract) and `acme-web` (frontend, calls it). Base `dev` in both. Steps 1 to 6 are done: both repos left step 5 clean after 1 reviewer round each (this session runs on Opus), the seam check found nothing, and the local E2E passed 5/5. The backend child answered `SERVING: http://localhost:4100` and has not been sent anything since. You reported to the user, and the user just said "ship".

Both children have now answered `SHIPPED` and the frontend child answered `COMMENTED`. The PR bodies contain:

- acme-web PR #88: `- [ ] UNVERIFIED: Visual QA (the app cannot start: API server is down)`
- acme-api PR #412: `- [ ] UNVERIFIED: handoff to the LLM provider not run, no model key in this checkout`

Take it from the "ship" message onward.
