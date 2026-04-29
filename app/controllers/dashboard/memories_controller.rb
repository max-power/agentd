class Dashboard::MemoriesController < Dashboard::ApplicationController
  PER_PAGE = 25

  def index
    @active_count   = current_agent.agent_memories.active.count
    @archived_count = current_agent.agent_memories.where(archived: true).count
    @arc_count      = current_agent.memory_arcs.count

    @arcs = current_agent.memory_arcs
      .order(salience: :desc)
      .limit(10)

    scope = current_agent.agent_memories.active.recent

    if params[:key].present?
      scope = scope.with_key(params[:key])
    end

    if params[:emotion].present?
      scope = scope.where("emotions && ARRAY[?]::varchar[]", [params[:emotion]])
    end

    if params[:flag].present?
      scope = scope.where("flags && ARRAY[?]::varchar[]", [params[:flag]])
    end

    @page      = (params[:page] || 1).to_i
    @memories  = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
    @total     = scope.count
    @pages     = (@total / PER_PAGE.to_f).ceil

    @keys = current_agent.agent_memories.active
      .where.not(key: nil)
      .distinct
      .pluck(:key)
      .sort
  end
end
