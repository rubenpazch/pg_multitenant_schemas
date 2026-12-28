# frozen_string_literal: true

module PgMultitenantSchemas
  # Exception classes
  class Error < StandardError; end
  class ConnectionError < Error; end
  class SchemaExists < Error; end
  class SchemaNotFound < Error; end
  class ConfigurationError < Error; end
  class TenantNotFound < Error; end

  # Raised when a tenant would be created or dropped with nobody responsible
  # @see PgMultitenantSchemas::Lifecycle.authorize
  class UnauthorizedLifecycleError < Error; end

  # Raised when a name cannot be a PostgreSQL schema for a tenant
  class InvalidSchemaNameError < Error; end

  # Raised when the name belongs to the system or is reserved
  class ProtectedSchemaError < Error; end
end
