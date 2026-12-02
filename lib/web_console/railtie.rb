# frozen_string_literal: true

require "rails/railtie"

module WebConsole
  class Railtie < ::Rails::Railtie
    config.web_console = ActiveSupport::OrderedOptions.new

    initializer "web_console.development_only" do
      abort <<~END unless Rails.env.local?
        Web Console is activated in the #{Rails.env} environment. This is
        usually a mistake. To ensure it's only activated in development
        mode, move it to the development group of your Gemfile:

            gem "web-console", group: :development
      END
    end

    initializer "web_console.middleware" do |app|
      ActionDispatch::DebugExceptions.register_interceptor(Interceptor)

      app.middleware.insert_before ActionDispatch::DebugExceptions, Middleware, app.config.web_console.permissions
    end
  end
end
