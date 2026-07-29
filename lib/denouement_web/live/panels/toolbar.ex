defmodule DenouementWeb.Panels.Toolbar do
  @moduledoc "The chaos controls. The guard toggle is styled as the hazard it is."

  use DenouementWeb, :html

  attr :guard_disabled, :boolean, required: true
  attr :note, :string, default: nil

  def toolbar(assigns) do
    ~H"""
    <div class="flex flex-wrap items-center gap-2 rounded-lg border border-slate-800 bg-slate-900/60 p-3">
      <h1 class="mr-3 text-sm font-semibold uppercase tracking-[0.2em] text-slate-400">
        Denouement
      </h1>

      <.control event="queue_trades" label="Queue 1 trade" value={1} />
      <%!-- <.control event="queue_trades" label="Queue 20 trades" value={20} /> --%>
      <.control event="kill_worker" label="Kill worker mid-step" />
      <.control event="replay_webhook" label="Duplicate escrow webhook" />
      <.control event="rofr_rejection" label="Trigger ROFR rejection" />
      <.control event="transfer_agent_timeout" label="Transfer agent timeout" />

      <button phx-click="toggle_guard" class={"#{base()} #{guard_class(@guard_disabled)}"}>
        {if @guard_disabled, do: "⚠ Idempotency guard: OFF", else: "Idempotency guard: ON"}
      </button>

      <span :if={@note} class="ml-auto text-xs text-slate-400">{@note}</span>
    </div>
    """
  end

  attr :event, :string, required: true
  attr :label, :string, required: true
  attr :value, :any, default: nil

  defp control(assigns) do
    ~H"""
    <button
      phx-click={@event}
      phx-value-count={@value}
      class={"#{base()} border-slate-600 hover:bg-slate-800"}
    >
      {@label}
    </button>
    """
  end

  defp base, do: "rounded border px-3 py-1.5 text-xs font-medium transition-colors"

  defp guard_class(true), do: "border-rose-500 bg-rose-600/30 text-rose-200 animate-pulse"
  defp guard_class(false), do: "border-emerald-700 bg-emerald-900/40 text-emerald-200"
end
