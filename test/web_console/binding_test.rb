# frozen_string_literal: true

require "test_helper"

class WebConsole::BindingTest < ActiveSupport::TestCase
  teardown do
    ActiveSupport::IsolatedExecutionState.delete(:web_console)
  end

  test "console requests a console in the binding" do
    current = binding

    assert_nil current.console
    assert_same current, ActiveSupport::IsolatedExecutionState[:web_console]
  end

  test "console requests a console in the last binding" do
    first, last = binding, binding
    first.console
    last.console

    assert_same last, ActiveSupport::IsolatedExecutionState[:web_console]
  end

  test "Kernel#console is no longer defined" do
    assert_not Kernel.private_method_defined?(:console)
    assert_not Kernel.method_defined?(:console)
  end
end
