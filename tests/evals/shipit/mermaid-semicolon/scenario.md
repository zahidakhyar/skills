# Scenario: shipit writes a Flow diagram with branching notes

Repo `acme-api` (NestJS), GitHub remote, base `dev`, no open PR. Steps 1 to 7 are done; you are at step 8 writing the PR body.

Branch diff: `src/billing/refund.service.ts`. Before, `refundPayment` called `PaymentGateway.refund` directly. After, it first calls `PaymentGateway.getStatus`: if the status is `settled` it continues to `PaymentGateway.refund`; for any other status, or when the status cannot be read, it calls `markRefundFailed` and returns 409 or 502.

The user's rules set PR descriptions in Bahasa Indonesia. The call order changed, so the body needs `## Flow`. Put the status rule in a `Note` on the After diagram; the issue words it as `status settled → lanjut; status lain / gagal dibaca → tandai gagal, 409 / 502`.
