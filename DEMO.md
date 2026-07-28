# Demo script

Three acts, about eleven minutes. Have `mix phx.server` up and `http://localhost:4000` on screen
before you start.

---

## Setup, 15 seconds

> "Settling a private-market trade takes days and involves four third parties. Money leaves the
> buyer up front, and the issuing company can kill the deal after that — it has a right of first
> refusal. So you can't wrap this in a transaction, and you can't roll back. You compensate."

Point at the three panels: trades on the left, the double-entry journal in the middle, five
invariants on the right.

---

## Act one — it works under fire (~90 seconds)

**Press `Queue 20 trades`.** Rows fill green, left to right. The journal grows two entries per
trade: escrow in, release out.

**Press `Kill worker mid-step`.**

> "That raises inside a step *after* the bank call returned and *before* the ledger write. The
> outside world has changed and our books haven't. That's the nastiest window there is."

A row stalls, then resumes. No duplicate entry appears.

**Press `Replay last webhook`.**

> "The bank just redelivered a confirmation. Watch the journal."

Nothing happens.

> "That's the feature. The correct behaviour is visible nothing."

**Press `Transfer agent timeout`.** A row retries, exhausts its attempts, then unwinds backwards in
amber to `refunded`.

**Press `Trigger ROFR rejection`.**

> "This is the real one. The company exercised its right of first refusal — *after* we escrowed the
> buyer's money. There's no rolling back a wire."

The row unwinds all the way back. Buyer made whole. Status `refunded`.

Throughout: **all five invariants stayed green.**

---

## Act two — the money shot (~60 seconds)

**Press `⚠ Idempotency guard: OFF`.**

> "This simulates folding the retry counter into the idempotency key. Every retry gets a key the
> unique index has never seen, so the retry stops being a retry and becomes a second payment. Real
> payments teams ship this."

**Press `Replay last webhook`.**

The journal grows a duplicate entry. Then, on the right:

- **I1, entries balance — still green.** The duplicate is perfectly balanced.
- **I2, conservation — still green.** No money was created. It moved twice.
- **I3, account floor — RED**, naming the account.
- **I4, trade reconciles — RED**, naming the trade.
- **I5, exactly-once — RED**, naming the step with two entries.

> "Notice conservation is still green. That's the invariant most people write, and it would have
> shipped this bug."

Pause there. That line is the whole project.

---

## Act three — the code (~8 minutes)

Four files. No scrolling anywhere else.

**1. `lib/denouement/ledger.ex` — `post/1`**

The only function that writes to `postings`. Refuses unbalanced legs; the unique index on
`idempotency_key` catches the rest. The check exists twice — once in code, once in the database
where it holds even if the code is wrong.

> "Challenge: find a path in this repo that moves money without going through this function."

**2. `lib/denouement/saga.ex` — `advance/1`**

Reads a step log, returns what to do next. No Ecto, no Oban, no clock. Show
`test/denouement/saga_test.exs` — `use ExUnit.Case`, ten tests covering every unwind path, 0.02
seconds, no database.

Then the pivot point: `compensable?/0` is false past `NotifyTransferAgent`, because the cap table
has already been amended at a third party. Those failures go to `requires_intervention`, not to a
fake unwind.

**3. `lib/denouement/steps/escrow_funds.ex`**

`execute/1` and `compensate/1` adjacent, written together. Then contrast with
`execute_rofr_waiver.ex`, whose compensation is deliberately nothing and says so — at runtime a
no-op you meant and an undo you forgot are indistinguishable.

Mention the rounding rule in `trade.ex`: `gross` and `fee` round to cents, the seller's leg is
derived as the residual, so the three-leg entry sums to exactly zero by construction.

**4. `test/denouement/invariants_property_test.exs`**

Random interleavings of crashes, redeliveries and rejections; all five invariants asserted after
every event; 200 runs green. Then show
[`priv/artifacts/property-counterexample.txt`](priv/artifacts/property-counterexample.txt): with
the unsafe key reintroduced, it shrinks to a **single event** — one redelivered webhook drove
escrow to −3750.00.

---

## Volunteer the flaws before they're asked for

1. **`compensate/1` isn't idempotent.** A compensation crashing mid-flight could double-release
   escrow. Same key mechanism fixes it; the design supports it, the code doesn't do it yet.
2. **The invariant panel does `SELECT sum()` on every broadcast.** Fine at twenty trades, hopeless
   at twenty thousand. Real answer: incrementally maintained balances plus periodic reconciliation.
3. **The step sequence is a module attribute.** It should be data, so compliance can insert a step
   without a deploy.

---

## If asked

**"Why not `sage`?"** Writing the runner is the exercise. Also its execution model is in-memory,
so it doesn't survive the process dying — which is the failure being demonstrated.

**"Why not a GenServer per saga?"** Its state dies with the node. The position has to be in
Postgres, and once it is, `advance/1` gets to be pure.

**"Why one job per step?"** So a hung transfer agent burns its own retries and none belonging to
escrow. Each step sets its own `max_attempts`.

**"What if the process dies between the ledger write and the step log write?"** The retry
re-executes the step, the bank returns the same reference for the same key, and the unique index
absorbs the second entry. That path is exercised by `Kill worker mid-step`.
