# frozen_string_literal: true

Rails.application.routes.draw do
  root "pages#index"

  get "error" => "pages#error"
end
