# frozen_string_literal: true

require_relative "boot"

require "rails"
require "action_controller/railtie"
require "web_console"

module Dummy
  class Application < Rails::Application
    config.load_defaults Rails::VERSION::STRING.to_f

    config.eager_load = false
    config.consider_all_requests_local = true
    config.logger = ActiveSupport::Logger.new(Rails.env.test? ? nil : $stdout)

    config.web_console.permissions = "172.16.0.0/12"
  end
end
