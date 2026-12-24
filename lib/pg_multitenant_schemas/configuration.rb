# frozen_string_literal: true

# PgMultitenantSchemas provides PostgreSQL schema-based multitenancy functionality.
module PgMultitenantSchemas
  # Configuration class for PgMultitenantSchemas gem settings.
  # Manages tenant resolution, schema switching behavior, and Rails integration options.
  class Configuration
    attr_accessor :tenant_model_class, :default_schema, :development_fallback,
                  :excluded_subdomains, :common_tlds, :auto_create_schemas,
                  :connection_class, :logger, :tenant_migration_paths,
                  :auto_insert_dev_middleware

    def initialize
      @tenant_model_class = "Tenant"
      @default_schema = "public"
      # Enable development fallback with cookie support by default in development
      @development_fallback = false
      begin
        @development_fallback = ::Rails.env&.development? == true if defined?(::Rails)
      rescue StandardError
        # If Rails is not available, keep default
      end
      @excluded_subdomains = %w[www api admin mail ftp blog support help docs staging]
      @common_tlds = %w[com org net edu gov mil int co uk ca au de fr jp cn dev test]
      @auto_create_schemas = true
      @connection_class = "ApplicationRecord"
      @logger = defined?(::Rails) && ::Rails.respond_to?(:logger) ? ::Rails.logger : nil
      # Migration paths run inside each tenant schema (kept separate from db/migrate,
      # which holds shared/public tables like the tenants registry).
      @tenant_migration_paths = ["db/tenant_migrate"]
      # When false, the gem does not insert its own cookie/session/flash middleware
      # in development (use when the host app already manages session middleware).
      @auto_insert_dev_middleware = true
    end

    def tenant_model
      @tenant_model ||= tenant_model_class.constantize
    end
  end

  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration) if block_given?
    end
  end
end
