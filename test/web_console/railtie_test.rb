# frozen_string_literal: true

require "test_helper"

class WebConsole::RailtieTest < ActiveSupport::TestCase
  test "inserts the middleware before ActionDispatch::DebugExceptions" do
    middleware = Rails.application.middleware.middlewares
    index = middleware.index { |m| m.klass == WebConsole::Middleware }

    assert_equal ActionDispatch::DebugExceptions, middleware[index + 1].klass
    assert_equal ["172.16.0.0/12"], middleware[index].args
  end

  test "registers the interceptor of ActionDispatch::DebugExceptions" do
    assert_includes ActionDispatch::DebugExceptions.interceptors, WebConsole::Interceptor
  end
end
