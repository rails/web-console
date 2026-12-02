# frozen_string_literal: true

require "ipaddr"
require "securerandom"
require "action_dispatch"
require "action_dispatch/middleware/exception_wrapper"
require "active_support/core_ext/object/json"
require "active_support/isolated_execution_state"

require "web_console/version"
require "web_console/binding"

module WebConsole
  ENDPOINT = "/rails/web_console"
  SESSION_PATH = %r{\A/rails/web_console/(\h+)\z}
  LOCALHOST = %w[127.0.0.0/8 ::1 ::ffff:127.0.0.0/104].freeze
  DESTINATIONS = [nil, "document", "iframe", "frame", "empty"].freeze
  MAX_SESSIONS = 8
  SCRIPT = File.read(File.expand_path("web_console/console.js", __dir__))

  module Interceptor
    def self.call(request, exception)
      request.set_header("web_console.exception", exception)
    end
  end

  begin
    require "debug/frame_info"

    def self.capture_frames(frames)
      trace = TracePoint.new(:raise) do |trace|
        frames[trace.raised_exception] ||= DEBUGGER__.capture_frames(__FILE__)
      end

      begin
        trace.enable
        yield
      ensure
        trace.disable
      end
    end
  rescue LoadError
    def self.capture_frames(frames)
      yield
    end
  end

  class Middleware
    def initialize(app, permissions = nil)
      @app = app
      @permissions = [*LOCALHOST, *permissions].map { |ip| ip.is_a?(IPAddr) ? ip : IPAddr.new(ip) }
      @sessions = {}
    end

    def call(env)
      request = ActionDispatch::Request.new(env)
      request_allowed = allowed?(request)

      if request_allowed && request.post? && (id = request.path_info[SESSION_PATH, 1])
        return evaluate(request, id)
      end

      return @app.call(env) if request.head? || !DESTINATIONS.include?(request.get_header("HTTP_SEC_FETCH_DEST"))

      frames = {}.compare_by_identity
      response = WebConsole.capture_frames(frames) { @app.call(env) }
      bindings = bindings_for(request, frames)

      if request_allowed && bindings && response[1][Rack::CONTENT_TYPE].to_s.include?("html")
        inject(request, response, bindings)
      else
        response
      end
    ensure
      ActiveSupport::IsolatedExecutionState.delete(:web_console)
    end

    private
      def allowed?(request)
        ip = ActionDispatch::RemoteIp::GetIp.new(request, true, @permissions).to_s
        @permissions.any? { |allowed| allowed.include?(ip) }
      rescue IPAddr::Error, ActionDispatch::RemoteIp::IpSpoofAttackError
        false
      end

      def bindings_for(request, frames)
        bindings = {}

        if exception = request.get_header("web_console.exception")
          wrapper = ActionDispatch::ExceptionWrapper.new(request.get_header("action_dispatch.backtrace_cleaner"), exception)

          [wrapper, *wrapper.wrapped_causes].each do |wrapped|
            remaining = frames[wrapped.unwrapped_exception].to_a

            wrapped.exception.backtrace_locations&.each_with_index do |location, index|
              position = remaining.index { |frame| frame.location.path == location.path && frame.location.lineno == location.lineno }
              next unless position

              binding = remaining[position].binding
              bindings[[wrapped.exception_id, index]] = binding if binding
              remaining = remaining.drop(position + 1)
            end
          end

          bindings[nil] = bindings[[wrapper.exception_id, wrapper.source_to_show_id]] || bindings.values.first
        end

        bindings[nil] ||= ActiveSupport::IsolatedExecutionState[:web_console]
        bindings if bindings[nil]
      end

      def inject(request, (status, headers, body), bindings)
        return [status, headers, body] unless body.respond_to?(:to_ary)

        id = SecureRandom.hex(16)
        @sessions[id] = bindings
        @sessions.shift if @sessions.size > MAX_SESSIONS

        nonce = request.get_header("action_dispatch.content_security_policy_nonce")
        script = %(<script nonce="#{nonce}" data-url="#{ENDPOINT}/#{id}">#{SCRIPT}</script>)

        html = body.to_ary.join
        body.close if body.respond_to?(:close)
        html.insert(html.rindex("</body>") || -1, script)
        headers[Rack::CONTENT_LENGTH] = html.bytesize.to_s if headers[Rack::CONTENT_LENGTH]

        [status, headers, [html]]
      end

      def evaluate(request, id)
        bindings = @sessions.delete(id)
        @sessions[id] = bindings if bindings
        frame = [request.params[:exception].to_i, request.params[:frame].to_i] if request.params[:frame]

        if bindings.nil?
          render 404, { error: "This console is no longer available on the server. Reload the page to get a new one." }
        elsif !(binding = bindings[frame])
          render 200, { error: "There is no binding available for this frame." }
        elsif word = request.params[:complete]
          render 200, { candidates: complete(binding, word) }
        else
          render 200, execute(binding, request.params[:input].to_s)
        end
      end

      def execute(binding, input)
        { output: "=> #{binding.eval(input, *binding.source_location).inspect}" }
      rescue Exception => error
        backtrace = error.backtrace.to_a.take_while { |line| !line.start_with?(__FILE__) }

        { error: ["#{error.class.name}: #{error.message}", *backtrace.map { |line| "\tfrom #{line}" }].join("\n") }
      end

      def complete(binding, word)
        receiver, separator, prefix = word.rpartition(/\.|::/)

        sources = if separator.empty?
          %w[local_variables instance_variables methods class_variables global_variables Object.constants]
        else
          ["(#{receiver}).methods", "(#{receiver}).constants"]
        end

        candidates = sources.flat_map do |source|
          binding.eval(source)
        rescue Exception
          []
        end

        candidates.filter_map { |name| "#{receiver}#{separator}#{name}" if name.start_with?(prefix) }.uniq.sort
      end

      def render(status, response)
        body = response.to_json

        [status, { Rack::CONTENT_TYPE => "application/json; charset=utf-8", Rack::CONTENT_LENGTH => body.bytesize.to_s }, [body]]
      end
  end
end

require "web_console/railtie"
