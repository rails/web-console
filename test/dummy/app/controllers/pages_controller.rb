# frozen_string_literal: true

class PagesController < ActionController::Base
  def index
    answer = 42
    binding.console
  end

  def error
    answer = 42
    raise "Error with #{answer}"
  end
end
