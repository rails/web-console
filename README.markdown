<p align=right>
  <strong>Current version: 5.0.0</strong> | Documentation for:
  <a href=https://github.com/rails/web-console/tree/v1.0.4>v1.0.4</a>
  <a href=https://github.com/rails/web-console/tree/v2.2.1>v2.2.1</a>
  <a href=https://github.com/rails/web-console/tree/v3.7.0>v3.7.0</a>
  <a href=https://github.com/rails/web-console/tree/v4.3.0>v4.3.0</a>
</p>

# Web Console [![CI](https://github.com/rails/web-console/actions/workflows/ci.yml/badge.svg)](https://github.com/rails/web-console/actions/workflows/ci.yml)

_Web Console_ is a debugging tool for your Ruby on Rails applications.

- [Installation](#installation)
- [Usage](#usage)
- [Configuration](#configuration)
- [Upgrading from 4.x](#upgrading-from-4x)
- [FAQ](#faq)
- [Credits](#credits)

## Installation

Add the following to your `Gemfile`:

```ruby
group :development do
  gem "web-console"
end
```

## Usage

The web console renders an interactive Ruby console at the bottom of your
pages. The console evaluates code on the server, in the binding it was
requested for.

Call `binding.console` in a controller to get a console in the context of the
controller action:

```ruby
class PostsController < ApplicationController
  def new
    binding.console
    @post = Post.new
  end
end
```

Or call it in a view to get a console in the context of the view:

```erb
<% binding.console %>
```

Only one console is rendered per request. If `binding.console` is called more
than once, the console opens in the last binding.

### Error pages

When the [debug](https://github.com/ruby/debug) gem is in your bundle, a
console is also rendered on the Rails error pages. It evaluates code in the
frame the exception was raised from. Click on another frame in the trace to
evaluate code in that frame instead. The frames of the causes of the exception
are available too.

The `debug` gem is in the `Gemfile` of new Rails applications. Without it, the
error pages only get a console when the request called `binding.console`
before the exception was raised.

### Shortcuts

* <kbd>Enter</kbd> evaluates the input.
* <kbd>Tab</kbd> completes the method, variable or constant before the cursor.
* <kbd>↑</kbd> and <kbd>↓</kbd> navigate the history of the evaluated input.

## Configuration

_Web Console_ allows you to execute arbitrary code on the server. Therefore, be
very careful who you give access to.

### config.web_console.permissions

By default, only requests coming from the IPv4 and IPv6 localhosts are allowed.

`config.web_console.permissions` lets you control which IP addresses have
access to the console. You can allow single addresses or whole networks. Say
you want to share your console with `192.168.0.100`:

```ruby
Rails.application.configure do
  config.web_console.permissions = "192.168.0.100"
end
```

If you run your application in Docker, allow the network of the container:

```ruby
Rails.application.configure do
  config.web_console.permissions = "172.16.0.0/12"
end
```

You can allow multiple networks with an array of strings or `IPAddr` objects.
The IPv4 and IPv6 localhosts are always allowed.

## Upgrading from 4.x

* Replace the `console` calls with `binding.console`. `Kernel#console` is
  removed.
* Calling `binding.console` more than once in a request no longer raises
  `WebConsole::DoubleRenderError`. The console opens in the last binding.
* The consoles on the error pages need the `debug` gem. The `bindex` gem is no
  longer used.
* Remove the configuration options other than
  `config.web_console.permissions`. The `allowed_ips`, `whitelisted_ips`,
  `whiny_requests`, `template_paths`, `mount_point` and `development_only`
  options are removed with no replacements.
* The application aborts on boot outside of the development and test
  environments, and `config.web_console.development_only = false` no longer
  turns that off. Move the gem to the `development` group of your `Gemfile`.

## FAQ

### Why do I constantly get unavailable console errors?

All of the _Web Console_ sessions are stored in memory. If you happen to run on
a multi-process server (like Unicorn), you may encounter unavailable console
errors while the server is still running. This is because a request may hit a
different worker (process) that doesn't have the desired session in memory. To
avoid that, if you use such servers in development, configure them so they
serve requests only out of one process.

The sessions of the 8 most recently used consoles are kept in memory. To get a
new console, reload the page.

#### Passenger

Enable sticky sessions for [Passenger on Nginx] or [Passenger on Apache] to
prevent unavailable console errors.

### How to inspect local and instance variables?

The interactive console executes Ruby code. Invoking `instance_variables` and
`local_variables` will give you what you want.

### Why does the console only appear on error pages but not when I call it?

This can be happening if you are using `Rack::Deflater`. Be sure that
`WebConsole::Middleware` is used after `Rack::Deflater`. The easiest way to do
this is to insert `Rack::Deflater` as early as possible:

```ruby
Rails.application.configure do
  config.middleware.insert(0, Rack::Deflater)
end
```

Streamed responses don't get a console either.

### Why doesn't the console appear on the error pages?

Make sure that the `debug` gem is in your bundle. Without it, _Web Console_
cannot get the bindings of the frames of an exception.

### Why am I getting an undefined method `web_console`?

Make sure your configuration lives in `config/environments/development.rb`.

## Credits

* Shoutout to [Hailey Somerville] for [better_errors].
* Kudos to [John Mair] for [binding_of_caller] and [debug_inspector].
* Thanks to [Koichi Sasada] for [debug].
* Thanks to [Charles Oliver Nutter] for all the _JRuby_ feedback.
* Hugs and kisses to all of our [contributors]!

[better_errors]: https://github.com/BetterErrors/better_errors
[debug_inspector]: https://github.com/banister/debug_inspector
[binding_of_caller]: https://github.com/banister/binding_of_caller
[debug]: https://github.com/ruby/debug
[Hailey Somerville]: https://github.com/haileys
[John Mair]: https://github.com/banister
[Koichi Sasada]: https://github.com/ko1
[Charles Oliver Nutter]: https://github.com/headius
[contributors]: https://github.com/rails/web-console/graphs/contributors
[Passenger on Nginx]: https://www.phusionpassenger.com/library/config/nginx/reference/#passengerstickysessions
[Passenger on Apache]: https://www.phusionpassenger.com/library/config/apache/reference/#passengerstickysessions
