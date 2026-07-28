defmodule Denouement.Ledger.Account do
  @moduledoc """
  A ledger account. The set is fixed and seeded; there is no CRUD.

  Postings are signed: positive is value into the account, negative is value
  out. `balance = opening_balance + Σ postings`.

  `opening_balance` exists because money enters this system from outside it. A
  buyer wires in the consideration before anything settles, and a wire has no
  counterparty inside a four-account ledger. Modelling it as an opening balance
  rather than as a posting keeps invariant I2 (Σ of all postings = 0) an
  unconditional truth instead of one with an exception carved out of it.

  `floor` is the balance an account may never fall below. Escrow floors at zero
  because you cannot release money you do not hold; buyer cash floors at zero
  because a buyer whose balance goes negative has been charged twice.
  """

  use Ecto.Schema

  @names ~w(buyer_cash seller_cash escrow platform_fees)

  schema "accounts" do
    field :name, :string
    field :type, Ecto.Enum, values: [:asset, :liability, :revenue]
    field :floor, :decimal
    field :opening_balance, :decimal

    timestamps(type: :utc_datetime_usec)
  end

  def names, do: @names
end
