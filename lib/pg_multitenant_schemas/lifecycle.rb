# frozen_string_literal: true

require "active_support/notifications"

module PgMultitenantSchemas
  # Guards the operations that create or destroy a tenant.
  #
  # Creating and dropping schemas is denied unless it runs inside {authorize}
  # with somebody responsible for it. An endpoint that forgot its authentication
  # has nobody to name (`current_admin` is nil), so it fails closed instead of
  # creating or deleting customers.
  #
  # It protects against missing or broken authentication in the host app, not
  # against code that already runs inside it: whoever can run Ruby in the process
  # can also call {authorize}. See docs/security.md for the database side.
  #
  # @example In a controller
  #   PgMultitenantSchemas::Lifecycle.authorize(actor: current_admin) do
  #     PgMultitenantSchemas::Migrator.setup_tenant("acme")
  #   end
  module Lifecycle
    ACTOR_KEY = :pg_multitenant_lifecycle_actor
    MAX_NAME_BYTES = 63 # PostgreSQL silently truncates longer names
    NAME_FORMAT = /\A[a-z0-9_][a-z0-9_-]*\z/i
    SYSTEM_SCHEMAS = %w[public information_schema].freeze

    class << self
      # Allows tenant lifecycle operations during the block.
      #
      # @param actor [Object] who is responsible: a record or a label for a service
      # @raise [UnauthorizedLifecycleError] if there is no actor
      def authorize(actor:)
        label = label_for(actor)
        deny!(:authorize, nil) if label.blank?

        previous = Thread.current[ACTOR_KEY]
        Thread.current[ACTOR_KEY] = label
        begin
          yield
        ensure
          Thread.current[ACTOR_KEY] = previous
        end
      end

      # @return [String, nil] label of who is responsible for the current block
      def actor
        Thread.current[ACTOR_KEY]
      end

      # @raise [UnauthorizedLifecycleError] outside of {authorize}
      def require_actor!(operation, schema_name = nil)
        deny!(operation, schema_name) if actor.nil?
      end

      # Checks actor and name, runs the operation and leaves a trace of it.
      def perform(operation, schema_name)
        require_actor!(operation, schema_name)
        validate_name!(operation, schema_name)

        result = yield
        publish(operation, schema_name)
        result
      end

      private

      def label_for(actor)
        return actor.to_s if actor.nil? || actor.is_a?(String) || actor.is_a?(Symbol)

        actor.respond_to?(:id) ? "#{actor.class.name}##{actor.id}" : actor.class.name
      end

      def validate_name!(operation, schema_name)
        name = schema_name.to_s
        valid = name.match?(NAME_FORMAT) && name.bytesize <= MAX_NAME_BYTES
        raise InvalidSchemaNameError, "Invalid schema name: #{name.inspect}" unless valid
        return unless protected_name?(name) || (operation == :create && reserved_name?(name))

        raise ProtectedSchemaError, "Schema '#{name}' cannot be used as a tenant"
      end

      def protected_name?(name)
        name = name.downcase
        SYSTEM_SCHEMAS.include?(name) || name.start_with?("pg_") ||
          name == PgMultitenantSchemas.configuration.default_schema.to_s.downcase
      end

      # Subdomains that never resolve to a tenant cannot name one either.
      def reserved_name?(name)
        PgMultitenantSchemas.configuration.excluded_subdomains.include?(name.downcase)
      end

      def deny!(operation, schema_name)
        publish(:denied, schema_name, attempted: operation)
        raise UnauthorizedLifecycleError,
              "Tenant operation '#{operation}' needs PgMultitenantSchemas::Lifecycle.authorize(actor: ...)"
      end

      def publish(operation, schema_name, extra = {})
        payload = { schema: schema_name, actor: actor, **extra }
        ActiveSupport::Notifications.instrument("#{operation}.pg_multitenant_schemas", payload)

        details = payload.compact.map { |key, value| "#{key}=#{value.to_s.inspect}" }.join(" ")
        logger&.public_send(operation == :denied ? :warn : :info, "PgMultitenantSchemas: #{operation} #{details}")
      end

      def logger
        PgMultitenantSchemas.configuration.logger || (if defined?(::Rails) && ::Rails.respond_to?(:logger)
                                                        ::Rails.logger
                                                      end)
      end
    end
  end
end
