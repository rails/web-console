# frozen_string_literal: true

require "test_helper"

class WebConsole::IntegrationTest < ActionDispatch::IntegrationTest
  setup do
    @app = Rails.application
  end

  test "renders a console requested by a controller" do
    get "/"

    assert_response :ok
    assert_equal({ "output" => "=> 42" }, console(input: "answer"))
  end

  test "renders a console for the permitted addresses" do
    get "/", headers: { "REMOTE_ADDR" => "172.16.0.1" }
    assert_match console_url, response.body

    get "/", headers: { "REMOTE_ADDR" => "1.1.1.1" }
    assert_no_match console_url, response.body
  end

  test "renders a console on error pages" do
    get "/error"

    assert_response :internal_server_error
    assert_equal({ "output" => "=> 42" }, console(input: "answer"))
  end

  private
    def console_url
      %r{/rails/web_console/\h{32}}
    end

    def console(**params)
      post response.body[console_url], params: params
      response.parsed_body
    end
end
