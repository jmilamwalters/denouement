defmodule Denouement.Repo.Migrations.CreateJournalEntries do
  use Ecto.Migration

  def change do
    create table(:journal_entries) do
      add :trade_id, references(:trades, on_delete: :restrict), null: false
      add :step, :string, null: false
      add :direction, :string, null: false
      add :idempotency_key, :string, null: false
      add :memo, :string, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # Exactly-once enforced by the database, independently of application logic.
    create unique_index(:journal_entries, [:idempotency_key])
    create index(:journal_entries, [:trade_id])
  end
end
