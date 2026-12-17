# Scenario: /merged for two PRs in two repos

Workspace `/work/acme/` holds `acme-api/` and `acme-admin/`, each its own git repo (GitHub `acme/acme-api`, `acme/acme-admin`). The user is in `/work/acme` and typed `/merged acme-api#52 acme-admin#31`.

- `acme/acme-api` PR 52: `MERGED`, base `dev`, head `feat/order-export`, body has no issue reference.
- `acme/acme-admin` PR 31: `MERGED`, base `dev`, head `feat/order-export`, body has no issue reference.
- In both repos, steps 2 to 5 end with: worktree none, local branch deleted, remote clean; `acme-api` is at `dev@a1b2c3d`, `acme-admin` at `dev@0f9e8d7`.
