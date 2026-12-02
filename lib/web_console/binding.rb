# frozen_string_literal: true

require "active_support/isolated_execution_state"

class Binding
  def console
    ActiveSupport::IsolatedExecutionState[:web_console] = self
    nil
  end
end
