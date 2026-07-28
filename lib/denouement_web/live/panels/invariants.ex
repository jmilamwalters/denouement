defmodule DenouementWeb.Panels.Invariants do
  @moduledoc """
  Five assertions, legible from across a room.

  A violation names the invariant, the trade and the account or entry that broke
  it, because "something is wrong" is not a useful thing to read on a shared
  screen while somebody is asking you why.
  """

  use DenouementWeb, :html

  alias DenouementWeb.Panels

  attr :checks, :list, required: true

  def invariant_panel(assigns) do
    ~H"""
    <section class="flex min-h-0 flex-col rounded-lg border border-slate-800 bg-slate-900/40">
      <Panels.heading title="Invariants" subtitle="recomputed on every tick" />
      <div class="min-h-0 flex-1 space-y-2 overflow-y-auto p-3">
        <div :for={check <- @checks} class={check_class(check.status)}>
          <div class="flex items-start gap-2">
            <span class={mark_class(check.status)}>
              {if check.status == :ok, do: "✓", else: "✗"}
            </span>
            <div class="min-w-0">
              <p class="text-sm font-medium leading-tight">{check.label}</p>
              <p class="text-xs text-slate-500">catches: {check.catches}</p>
            </div>
          </div>
          <p :if={check.detail} class="mt-1.5 break-words font-mono text-xs text-rose-200">
            {check.detail}
          </p>
        </div>
      </div>
    </section>
    """
  end

  defp check_class(:ok), do: "rounded border border-emerald-900 bg-emerald-950/30 p-2"
  defp check_class(:violated), do: "rounded border border-rose-500 bg-rose-950/40 p-2"

  defp mark_class(:ok), do: "text-2xl font-bold leading-none text-emerald-400"
  defp mark_class(:violated), do: "text-2xl font-bold leading-none text-rose-400"
end
