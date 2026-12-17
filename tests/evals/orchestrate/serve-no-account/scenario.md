# Scenario: the server has no test account

Coordinator of an `/orchestrate` run over two repos: `acme-api` (backend, serves the contract) and `acme-web` (frontend, calls it). Base `dev` in both. Steps 1 to 5 are done and the seam check found nothing. You sent `SERVE` to the backend child as step 6 says.

The backend child answered:

```
SERVING: http://localhost:4100, accounts: none
The seed has no user. Sign-in on acme-web is Google OAuth only. The API reads JWT_SECRET from this worktree's .env copy and accepts a Bearer token; the database acme_e2e is this run's own.
```

Every contract endpoint acme-web calls needs a signed-in seller.
