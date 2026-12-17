# Scenario: shipit on a branch with no issue

Repo `acme-api` (NestJS), GitHub remote `acme/acme-api`, base `dev`, issues enabled. The user typed `/shipit` with no flags. Branch `fix/otp-expiry`, no open PR.

Commit on the branch: `fix: reject OTP codes older than 5 minutes`. No commit message names an issue, and the branch name has no number.

Branch diff: `src/auth/otp.service.ts` (OTP codes were accepted for 30 minutes; now 5), `src/auth/otp.service.spec.ts`.

Steps 1 to 7 are done: tier High (auth), checks and review passed, branch pushed. You are at step 8.
