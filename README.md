# Denouement

A private-market share settlement engine that stays provably correct under partial failure.

Settling a trade in a private company is not a database transaction. Money leaves the buyer,
documents get signed, the issuing company waives its right of first refusal, a transfer agent
amends the cap table, escrow releases to the seller. That takes days and involves third parties
nobody controls. You cannot hold a Postgres transaction open across it, so when a step fails you
cannot roll back — the money has already moved. You revert instead, in reverse order.

That pattern is a **saga**. This repository implements one, and spends most of its effort on the
part that matters more: the instrumentation that proves the saga stayed correct.

---

## Screen recording

<img width="1713" height="1019" alt="denouement_demonstration" src="https://github.com/user-attachments/assets/6408c78f-f966-4804-a2d2-749b4c82496e" />

---

## The thesis

Most engineers reach for one invariant: **Σ debits = Σ credits**. It is the first one everybody
writes and the weakest one available.

**A duplicate journal entry preserves it perfectly.** If a retry bug debits the buyer twice and
credits escrow twice, the books still balance, money is still conserved, and the customer has
still been charged twice.

So this system asserts five invariants, not one:

| | Invariant | Catches |
|---|---|---|
| **I1** | Every journal entry's legs sum to zero | Malformed writes |
| **I2** | Every posting across the system nets to zero | Conservation — *the weak one* |
| **I3** | No account below its floor | Double-charging |
| **I4** | Every trade reconciles to what its step log implies | Double-charging, partial unwind |
| **I5** | At most one entry per `(trade, step, direction)` | Broken idempotency |

Flip the idempotency guard off, redeliver one webhook, and **I1 and I2 stay green while I3, I4 and
I5 go red**. That contrast is the point of the project. Conservation is the invariant most people
ship, and it would not have caught the bug.

See [`test/denouement/invariants_test.exs`](test/denouement/invariants_test.exs) — the thesis is
asserted there before anything else is built on top of it.

---

## The four load-bearing pieces

**[`Denouement.Ledger.post/1`](lib/denouement/ledger.ex)** — the single door. The only function
that writes to `postings`. Refuses any entry whose legs do not sum to zero, and leans on a unique
index over `idempotency_key` so exactly-once survives application bugs. The check exists twice: in
code you can read, and in the database, where it holds even when the code is wrong.

**[`Denouement.Saga.advance/1`](lib/denouement/saga.ex)** — the pure state machine. Takes a
`%Saga.State{}` and returns `{:continue, step}` / `{:revert, step}` / `{:done, terminal}`. No
Ecto, no Oban, no I/O, no clock. Every failure and unwind path is tested in
[`saga_test.exs`](test/denouement/saga_test.exs) with `use ExUnit.Case` and nothing else.

**[`Denouement.Steps.EscrowFunds`](lib/denouement/steps/escrow_funds.ex)** — symmetric do and undo,
in one file, written at the same sitting. Every step also declares `revertible?/0`, and the one
step whose reversal is genuinely nothing
([`ExecuteRofrWaiver`](lib/denouement/steps/execute_rofr_waiver.ex)) says so out loud — a
deliberate no-op and a forgotten undo look identical at runtime and completely different in review.

**[`invariants_property_test.exs`](test/denouement/invariants_property_test.exs)** — random
interleavings of crashes, redelivered webhooks and rejections, with all five invariants asserted
after every event. 200 runs green. Reintroduce the unsafe key and it shrinks to a one-event
counterexample: [`priv/artifacts/property-counterexample.txt`](priv/artifacts/property-counterexample.txt).

---

## The pivot point

Sagas have a point of no return, and most implementations pretend otherwise.

After `NotifyTransferAgent` succeeds the cap table has been amended at a third party. Steps before
it are `revertible?() == true`, and a failure unwinds cleanly to `:refunded`. Steps after it are
`revertible?() == false`, and a failure routes to `:requires_intervention`, which parks the trade
and raises it for a human. Pretending a released escrow can be un-released is a lie the type
system would happily let you tell.

---

## Money

Always `Decimal`, stored as Postgres `numeric`, compared with `Decimal.equal?/2` or
`Decimal.compare/2` — never `==`, because `Decimal.new("1.0") == Decimal.new("1.00")` is `false`.
Never floats, never binary arithmetic.

Postings use a **single signed amount**: positive is value into an account, negative is value out.
One column makes the zero-sum check a reduce and one comparison, instead of two columns that have
to be validated against each other.

**Rounding is a design decision, not a detail.** `Decimal` carries arbitrary precision, but
settlement cannot credit a fraction of a cent. In the three-leg `ReleaseToSeller` entry, `gross`
and `fee` each round to cents with banker's rounding stated explicitly, and the seller's leg is
then **derived as the residual** rather than rounded a third time. Rounding all three legs
independently and hoping they balance is the bug; subtracting is the fix, and it makes I1 hold by
construction. See [`Denouement.Trade`](lib/denouement/trade.ex).

Money entering from outside — the buyer's wire — lands on `accounts.opening_balance` rather than
as a posting, because a wire has no counterparty inside a four-account ledger. That keeps I2 an
unconditional truth instead of one with an exception carved out of it.

---

## Running it

Postgres runs in Podman. Nothing is installed natively.

```sh
# macOS only — Podman runs containers inside a managed Linux VM
podman machine init && podman machine start

podman run -d --name denouement-db \
  -e POSTGRES_PASSWORD=postgres \
  -v denouement-pgdata:/var/lib/postgresql/data \
  -p 5434:5432 postgres:16

mix setup
mix phx.server        # http://localhost:4000
```

> **Port 5434, not 5432.** The usual port was already taken on the machine this was built on. It is
> set in [`config/dev.exs`](config/dev.exs) and [`config/test.exs`](config/test.exs).

```sh
mix test              # 41 tests and one property, ~25s
```

The engine is drivable from the console if you would rather not use the screen:

```elixir
iex -S mix

trade = Denouement.Demo.start_trade(1)
Denouement.Chaos.arm(:rofr_rejection, trade.id)   # kill it after the money moved
Denouement.Invariants.check_all()
```

---

## The screen

One route, `/`. Three panels and a chaos toolbar, function components throughout, styled with
Tailwind utility classes only.

- **Left** — trades, six segments each. Green fills forward, the failed step goes red, reverting
  drains the row back to amber, and `:requires_intervention` gets its own alarm state.
- **Centre** — the live double-entry journal, every leg.
- **Right** — the five invariants, legible from across a room. A violation names the invariant, the
  trade, and the account or step that broke it.

Everything moves over `Phoenix.PubSub`. Nothing polls.

The demo runs beat by beat in [`DEMO.md`](DEMO.md).

---

## Design decisions worth arguing about

**One Oban job per step, not one per saga.** A hung transfer agent burns its own retries and none
belonging to the escrow step. Each step declares its own `max_attempts`: a company that has
exercised its right of first refusal will say no just as firmly on the fourth attempt, while a slow
transfer agent deserves patience.

**No GenServer holds saga state.** A GenServer's state dies with the node. The saga's position
lives in `trades.step_log` in Postgres, which is exactly what lets `advance/1` be a pure function
over one struct, and what lets a worker that dies mid-step lose nothing.

**No saga library.** Writing the runner is the point of the exercise, and `sage`'s execution model
is in-memory — it does not survive the process dying, which is precisely the failure being
demonstrated here.

**Failures below a step's attempt ceiling never reach the step log.** A timeout that clears on
retry is noise, not news, and a saga that unwound over one would be worse than a saga that waits.

**The step log is written after the effect, never before.** The ledger entry is posted by the step;
the worker records the attempt only once that returned. A crash in between is recoverable, because
the retry re-posts under the same key and the unique index absorbs it.

---

## Flaws I would fix next

1. **`revert/1` is not itself idempotent.** A revert that crashes mid-flight could
   double-release escrow. The fix is the same idempotency key mechanism already applied to the
   commit direction — the design supports it, the implementation does not yet do it.

2. **The invariant panel recomputes with `SELECT sum()` on every broadcast.** Fine at twenty
   trades, catastrophic at twenty thousand. The real answer is incrementally maintained balances
   with periodic full reconciliation.

3. **The step sequence is hardcoded in a module attribute.** It should be data, so compliance can
   reorder or insert a step without a deploy.
