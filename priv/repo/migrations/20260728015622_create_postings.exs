defmodule Denouement.Repo.Migrations.CreatePostings do
  use Ecto.Migration

  def change do
    create table(:postings) do
      add :journal_entry_id, references(:journal_entries, on_delete: :restrict), null: false
      add :account_id, references(:accounts, on_delete: :restrict), null: false
      add :amount, :numeric, precision: 20, scale: 2, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:postings, [:journal_entry_id])
    create index(:postings, [:account_id])
  end
end
