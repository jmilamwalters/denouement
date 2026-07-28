defmodule Denouement.Trade do
  @moduledoc """
  A share transfer in flight, plus the money math every step and invariant
  agrees on.

  `step_log` is append-only. The saga's position is derived from it, which is
  what lets `Denouement.Saga.advance/1` be a pure function over one struct and
  what lets a crashed worker resume from Postgres rather than from memory.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @statuses [:pending, :in_flight, :compensating, :settled, :refunded, :requires_intervention]
  @terminal [:settled, :refunded, :requires_intervention]

  schema "trades" do
    field :buyer_id, :string
    field :seller_id, :string
    field :company, :string
    field :shares, :integer
    field :price, :decimal
    field :fee_bps, :integer
    field :status, Ecto.Enum, values: @statuses, default: :pending
    field :step_log, {:array, :map}, default: []

    timestamps(type: :utc_datetime_usec)
  end

  def terminal_statuses, do: @terminal

  def terminal?(%__MODULE__{status: status}), do: status in @terminal

  def changeset(trade, attrs) do
    trade
    |> cast(attrs, [:buyer_id, :seller_id, :company, :shares, :price, :fee_bps, :status])
    |> validate_required([:buyer_id, :seller_id, :company, :shares, :price, :fee_bps])
    |> validate_number(:shares, greater_than: 0)
    |> validate_number(:fee_bps, greater_than_or_equal_to: 0)
  end

  @doc """
  Total consideration, rounded to cents. This is what leaves the buyer and what
  sits in escrow, so it must round once, here, and never be recomputed loosely.
  """
  def gross(%__MODULE__{shares: shares, price: price}) do
    price
    |> Decimal.mult(shares)
    |> Decimal.round(2, :half_even)
  end

  @doc """
  Platform fee. Basis points are a count, not money: carry full precision
  through the division and round exactly once, with banker's rounding stated
  explicitly rather than left to a default.
  """
  def fee(%__MODULE__{fee_bps: fee_bps} = trade) do
    trade
    |> gross()
    |> Decimal.mult(fee_bps)
    |> Decimal.div(10_000)
    |> Decimal.round(2, :half_even)
  end

  @doc """
  The seller's proceeds, derived as the residual rather than rounded on its own.

  Rounding gross and fee independently and hoping the three legs balance is the
  bug. Subtracting one rounded number from another guarantees the entry sums to
  exactly zero, which is what invariant I1 asserts.
  """
  def net_to_seller(%__MODULE__{} = trade), do: Decimal.sub(gross(trade), fee(trade))
end
