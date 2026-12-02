# frozen_string_literal: true

require "test_helper"

class WebConsole::MiddlewareTest < ActionDispatch::IntegrationTest
  class Boom < StandardError; end

  App = ->(env) do
    request = ActionDispatch::Request.new(env)
    answer = 42

    case request.path_info
    when "/console"
      binding.console
      [200, { "content-type" => "text/html", "content-length" => "28" }, ["<html><body>Hi</body></html>"]]
    when "/fragment"
      binding.console
      [200, { "content-type" => "text/html" }, ["Hi"]]
    when "/json"
      binding.console
      [200, { "content-type" => "application/json" }, ["{}"]]
    when "/console_boom"
      binding.console
      -> { later = :raised; raise Boom, "boom with #{later}" }.call
    when "/boom"
      raise Boom, "boom with #{answer}"
    when "/thread"
      Thread.new do
        Thread.current.report_on_exception = false
        inner = :thread
        raise Boom, "boom with #{inner}"
      end.value
    when "/cause"
      begin
        cause = :inner
        raise Boom, "boom with #{cause}"
      rescue Boom
        outer = :outer
        raise "boom with #{outer}"
      end
    else
      [200, { "content-type" => "text/html" }, ["<html><body>Hi</body></html>"]]
    end
  end

  setup do
    @app = build_app(App)
  end

  test "does not render a console unless requested" do
    get "/", headers: local

    assert_equal "<html><body>Hi</body></html>", response.body
  end

  test "renders a console for Binding#console" do
    get "/console", headers: local

    assert_match %r{<script nonce="" data-url="/rails/web_console/\h{32}">.*</script></body></html>\z}m, response.body
    assert_equal response.body.bytesize.to_s, response.headers["content-length"]
  end

  test "renders a console at the end of pages without a body tag" do
    get "/fragment", headers: local

    assert_match %r{\AHi<script nonce="" data-url="[^"]+">.*</script>\z}m, response.body
  end

  test "renders a console with the content security policy nonce" do
    get "/console", headers: local.merge("action_dispatch.content_security_policy_nonce" => "secret")

    assert_includes response.body, %(<script nonce="secret" )
  end

  test "does not render a console in non HTML responses" do
    get "/json", headers: local

    assert_equal "{}", response.body
  end

  test "does not render a console for not allowed addresses" do
    get "/console", headers: local.merge("REMOTE_ADDR" => "1.1.1.1")
    assert_no_match(/script/, response.body)

    get "/boom", headers: local.merge("REMOTE_ADDR" => "1.1.1.1")
    assert_no_match(%r{/rails/web_console/\h{32}}, response.body)
  end

  test "localhost is always allowed" do
    @app = build_app(App, "8.8.8.8")

    ["127.0.0.1", "::1", "::ffff:127.0.0.1"].each do |address|
      get "/console", headers: local.merge("REMOTE_ADDR" => address)
      assert_match(/script/, response.body, address)
    end
  end

  test "allows single addresses" do
    @app = build_app(App, "8.8.8.8")

    get "/console", headers: local.merge("REMOTE_ADDR" => "8.8.8.8")
    assert_match(/script/, response.body)

    get "/console", headers: local.merge("REMOTE_ADDR" => "8.8.4.4")
    assert_no_match(/script/, response.body)
  end

  test "allows whole networks" do
    @app = build_app(App, "172.16.0.0/12")

    ["172.16.0.1", "172.31.255.254"].each do |address|
      get "/console", headers: local.merge("REMOTE_ADDR" => address)
      assert_match(/script/, response.body, address)
    end
  end

  test "allows multiple networks" do
    @app = build_app(App, ["172.16.0.0/12", IPAddr.new("192.168.0.0/16")])

    ["172.16.0.1", "192.168.0.1"].each do |address|
      get "/console", headers: local.merge("REMOTE_ADDR" => address)
      assert_match(/script/, response.body, address)
    end
  end

  test "does not allow UNIX sockets" do
    get "/console", headers: local.merge("REMOTE_ADDR" => "unix:")

    assert_no_match(/script/, response.body)
  end

  test "allows allowed addresses forwarded by allowed proxies" do
    get "/console", headers: local.merge("REMOTE_ADDR" => "127.0.0.1", "HTTP_X_FORWARDED_FOR" => "127.0.0.2")

    assert_match(/script/, response.body)
  end

  test "does not allow not allowed addresses forwarded by allowed proxies" do
    get "/console", headers: local.merge("REMOTE_ADDR" => "127.0.0.1", "HTTP_X_FORWARDED_FOR" => "1.1.1.1")

    assert_no_match(/script/, response.body)
  end

  test "does not allow lying not allowed addresses forwarded by allowed proxies" do
    get "/console", headers: local.merge("REMOTE_ADDR" => "127.0.0.1", "HTTP_X_FORWARDED_FOR" => "10.0.0.1, 127.0.0.2")

    assert_no_match(/script/, response.body)
  end

  test "does not allow allowed addresses forwarded by not allowed proxies" do
    get "/console", headers: local.merge("REMOTE_ADDR" => "10.0.0.1", "HTTP_X_FORWARDED_FOR" => "127.0.0.2")

    assert_no_match(/script/, response.body)
  end

  test "does not allow spoofed addresses" do
    get "/console", headers: local.merge("HTTP_CLIENT_IP" => "127.0.0.1", "HTTP_X_FORWARDED_FOR" => "127.0.0.2")

    assert_no_match(/script/, response.body)
  end

  test "does not leak the binding into the next request" do
    get "/console", headers: local
    get "/", headers: local

    assert_no_match(/script/, response.body)
  end

  test "evaluates code in the binding" do
    get "/console", headers: local

    assert_equal({ "output" => "=> 43" }, console(input: "answer + 1"))
    assert_equal({ "output" => "=> 84" }, console(input: "question = answer * 2"))
    assert_equal({ "output" => "=> 84" }, console(input: "question"))
  end

  test "renders the errors of the evaluated code" do
    get "/console", headers: local

    assert_match(/\ANameError: undefined local variable or method .nope./, console(input: "nope")["error"])
    assert_match(/\ASyntaxError: /, console(input: ")")["error"])
    assert_no_match(%r{lib/web_console\.rb}, console(input: "raise 'oops'")["error"])
  end

  test "completes the last word of the input" do
    get "/console", headers: local

    assert_equal ["answer"], console(complete: "ans")["candidates"]
    assert_includes console(complete: "answer.to_")["candidates"], "answer.to_s"
    assert_includes console(complete: "WebConsole::Mid")["candidates"], "WebConsole::Middleware"
    assert_empty console(complete: "nope.")["candidates"]
  end

  test "does not evaluate code for not allowed addresses" do
    get "/console", headers: local

    post console_path, params: { input: "1" }, headers: local.merge("REMOTE_ADDR" => "1.1.1.1")

    assert_equal "<html><body>Hi</body></html>", response.body
  end

  test "responds with not found for unknown consoles" do
    post "/rails/web_console/#{"0" * 32}", params: { input: "1" }, headers: local

    assert_response :not_found
    assert_match(/no longer available/, response.parsed_body["error"])
  end

  test "forgets the oldest consoles" do
    get "/console", headers: local
    oldest = console_path

    WebConsole::MAX_SESSIONS.times { get "/console", headers: local }
    post oldest, params: { input: "1" }, headers: local

    assert_response :not_found
  end

  test "renders no console for the requests of page resources" do
    get "/boom", headers: local.merge("Sec-Fetch-Dest" => "image")

    assert_response :internal_server_error
    assert_nil console_path
  end

  test "renders a console for the requests of fetch" do
    get "/boom", headers: local.merge("Sec-Fetch-Dest" => "empty")

    assert_response :internal_server_error
    assert_not_nil console_path
  end

  test "keeps the recently used consoles" do
    get "/console", headers: local
    oldest = console_path

    (WebConsole::MAX_SESSIONS - 1).times { get "/console", headers: local }
    post oldest, params: { input: "1" }, headers: local
    get "/console", headers: local
    post oldest, params: { input: "answer" }, headers: local

    assert_response :success
    assert_equal({ "output" => "=> 42" }, response.parsed_body)
  end

  test "renders a console on error pages" do
    get "/boom", headers: local

    assert_response :internal_server_error
    assert_equal({ "output" => "=> 42" }, console(input: "answer"))
  end

  test "renders a console for the errors raised in other threads" do
    get "/thread", headers: local

    assert_response :internal_server_error
    assert_equal({ "output" => "=> :thread" }, console(input: "inner"))
    assert_equal({ "output" => "=> 42" }, console(input: "answer"))
  end

  test "evaluates code in the selected frame of an error page" do
    get "/boom", headers: local

    frame = css_select(".trace-frames").find { |link| link.text.include?("debug_exceptions.rb") }
    params = { exception: frame["data-exception-object-id"], frame: frame["data-frame-id"] }

    assert_equal({ "output" => "=> ActionDispatch::DebugExceptions" }, console(input: "self.class", **params))
    assert_equal({ "error" => "There is no binding available for this frame." }, console(input: "1", **params, frame: 10_000))
  end

  test "evaluates code in the frames of the causes of an exception" do
    get "/cause", headers: local

    outer, inner = css_select(".trace-frames").map { |link| link["data-exception-object-id"] }.uniq
    outer_frame, inner_frame = [outer, inner].map do |exception|
      css_select(".trace-frames[data-exception-object-id='#{exception}']").find { |link| link.text.include?(__FILE__) }["data-frame-id"]
    end

    assert_equal({ "output" => "=> :outer" }, console(input: "outer"))
    assert_equal({ "output" => "=> :inner" }, console(input: "cause", exception: inner, frame: inner_frame))
    assert_equal({ "output" => "=> :outer" }, console(input: "outer", exception: outer, frame: outer_frame))
  end

  test "prefers the exception over the requested console" do
    get "/console_boom", headers: local

    frame = css_select(".trace-frames").find { |link| link.text.include?("block in") && link.text.include?(__FILE__) }
    params = { exception: frame["data-exception-object-id"], frame: frame["data-frame-id"] }

    assert_equal({ "output" => "=> :raised" }, console(input: "later"))
    assert_equal({ "output" => "=> 42" }, console(input: "answer", **params))
  end

  test "renders the requested console on error pages without the debug gem" do
    without_debug do
      get "/console_boom", headers: local
    end

    assert_response :internal_server_error
    assert_equal({ "output" => "=> 42" }, console(input: "answer"))
    assert_match(/undefined local variable or method .later./, console(input: "later")["error"])
  end

  test "does not render a console on error pages without the debug gem" do
    without_debug do
      get "/boom", headers: local
    end

    assert_response :internal_server_error
    assert_no_match(%r{/rails/web_console/\h{32}}, response.body)
  end

  private
    def build_app(app, permissions = nil)
      Rack::Lint.new(
        WebConsole::Middleware.new(
          Rack::Lint.new(
            ActionDispatch::DebugExceptions.new(app, nil, :default, [WebConsole::Interceptor]),
          ),
          permissions,
        ),
      )
    end

    def local
      { "action_dispatch.show_detailed_exceptions" => true, "action_dispatch.show_exceptions" => :all }
    end

    def without_debug
      capture_frames = WebConsole.method(:capture_frames)
      WebConsole.define_singleton_method(:capture_frames) { |_frames, &block| block.call }
      yield
    ensure
      WebConsole.define_singleton_method(:capture_frames, capture_frames)
    end

    def console_path
      response.body[%r{/rails/web_console/\h{32}}]
    end

    def console(**params)
      @console_path ||= console_path
      post @console_path, params: params, headers: local
      response.parsed_body
    end
end
