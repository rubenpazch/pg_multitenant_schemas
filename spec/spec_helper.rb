# frozen_string_literal: true

require "rspec"
require "pg_multitenant_schemas"

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = ".rspec_status"

  # Disable RSpec exposing methods globally on `Module` and `main`
  config.disable_monkey_patching!

  # Most specs are about schemas, not about who may touch them.
  # Tag with `:unauthorized` to run as code without an actor.
  config.around do |example|
    next example.run if example.metadata[:unauthorized]

    PgMultitenantSchemas::Lifecycle.authorize(actor: "specs") { example.run }
  end

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end
