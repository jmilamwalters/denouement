defmodule Denouement.Ledger.JournalEntry do
  @moduledoc """
  One double-entry journal entry: a memo plus N legs that sum to zero.

  `idempotency_key` carries a unique index. Two attempts at the same logical
  operation collide there, so exactly-once survives application bugs.
  """

  use Ecto.Schema

  alias Denouement.Ledger.Posting

  schema "journal_entries" do
    field :trade_id, :id
    field :step, :string
    field :direction, Ecto.Enum, values: [:execute, :compensate]
    field :idempotency_key, :string
    field :memo, :string

    has_many :postings, Posting

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
