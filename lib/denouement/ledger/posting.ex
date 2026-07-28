defmodule Denouement.Ledger.Posting do
  @moduledoc """
  One leg of a journal entry. `amount` is signed: debits positive, credits
  negative. A single signed column makes the zero-sum check a reduce and one
  comparison, rather than two columns that must be validated against each other.
  """

  use Ecto.Schema

  alias Denouement.Ledger.Account
  alias Denouement.Ledger.JournalEntry

  schema "postings" do
    belongs_to :journal_entry, JournalEntry
    belongs_to :account, Account
    field :amount, :decimal

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
