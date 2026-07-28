defmodule Mix.Tasks.Demo.Reset do
  @moduledoc """
  Wipes demo state so the next run starts from an empty book.

  Truncates `trades`, `journal_entries`, `postings`, and `oban_jobs`. Leaves
  the four seeded `accounts` rows alone — they are fixed configuration, not
  demo state, and every balance derives from postings anyway, so removing the
  postings already zeroes them out.

      mix demo.reset
  """

  use Mix.Task

  @shortdoc "Clears trades, journal entries, postings, and Oban jobs"

  @tables ~w(postings journal_entries trades oban_jobs)

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    Ecto.Adapters.SQL.query!(
      Denouement.Repo,
      "TRUNCATE TABLE #{Enum.join(@tables, ", ")} RESTART IDENTITY"
    )

    Mix.shell().info("Cleared #{Enum.join(@tables, ", ")}.")
  end
end
