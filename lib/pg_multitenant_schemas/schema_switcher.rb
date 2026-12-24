# frozen_string_literal: true

module PgMultitenantSchemas
  # Low-level PostgreSQL schema switching and management
  #
  # The SchemaSwitcher class provides direct access to PostgreSQL schema operations.
  # It handles both Rails and raw PG connections transparently.
  #
  # @example Switching schemas
  #   PgMultitenantSchemas::SchemaSwitcher.switch_schema('tenant_123')
  #
  # @example Creating a schema
  #   PgMultitenantSchemas::SchemaSwitcher.create_schema('new_tenant')
  #
  # @example Listing all schemas
  #   PgMultitenantSchemas::SchemaSwitcher.list_schemas
  #   #=> ["public", "tenant_123", "tenant_456"]
  class SchemaSwitcher
    class << self
      # Initialize connection management
      #
      # Called by the Railtie when Rails starts. No special initialization needed.
      #
      # @return [void]
      def initialize_connection
        # This is called by the Railtie when Rails starts
        # No special initialization needed as we use the configured connection class
      end

      # Get the database connection from the configured connection class
      #
      # @return [ActiveRecord::ConnectionAdapters::AbstractAdapter, PG::Connection]
      # @raise [PgMultitenantSchemas::ConnectionError] if connection cannot be established
      def connection
        connection_class = PgMultitenantSchemas.configuration.connection_class
        if connection_class.is_a?(String)
          Object.const_get(connection_class).connection
        else
          connection_class.connection
        end
      rescue StandardError => e
        raise ConnectionError, "Failed to get database connection: #{e.message}"
      end

      # Switch the current PostgreSQL schema
      #
      # Sets the search_path to the specified schema using SET search_path.
      #
      # @param schema_name [String] The schema name to switch to
      # @return [void]
      # @raise [ArgumentError] if schema name is blank
      # @example
      #   PgMultitenantSchemas::SchemaSwitcher.switch_schema('tenant_123')
      def switch_schema(schema_name)
        raise ArgumentError, "Schema name cannot be empty" if schema_name.nil? || schema_name.strip.empty?

        conn = connection
        quoted_schema = "\"#{schema_name.gsub('"', '""')}\""
        execute_sql(conn, "SET search_path TO #{quoted_schema};")
      end

      # Reset to the default PostgreSQL schema
      #
      # Sets search_path back to 'public'.
      #
      # @return [void]
      def reset_schema
        conn = connection
        execute_sql(conn, "SET search_path TO public;")
      end

      # Create a new PostgreSQL schema
      #
      # Uses CREATE SCHEMA IF NOT EXISTS for idempotency.
      #
      # @param schema_name [String] The schema name to create
      # @return [void]
      # @raise [ArgumentError] if schema name is blank
      # @example
      #   PgMultitenantSchemas::SchemaSwitcher.create_schema('tenant_123')
      def create_schema(schema_name)
        raise ArgumentError, "Schema name cannot be empty" if schema_name.nil? || schema_name.strip.empty?

        quoted_schema = "\"#{schema_name.gsub('"', '""')}\""
        Lifecycle.perform(:create, schema_name) do
          execute_sql(connection, "CREATE SCHEMA IF NOT EXISTS #{quoted_schema};")
        end
      end

      # Drop a PostgreSQL schema
      #
      # @param schema_name [String] The schema name to drop
      # @param cascade [Boolean] Whether to drop dependent objects (default: true)
      # @return [void]
      # @raise [ArgumentError] if schema name is blank
      # @example
      #   PgMultitenantSchemas::SchemaSwitcher.drop_schema('old_tenant')
      # @example With CASCADE option
      #   PgMultitenantSchemas::SchemaSwitcher.drop_schema('old_tenant', cascade: true)
      def drop_schema(schema_name, cascade: true)
        raise ArgumentError, "Schema name cannot be empty" if schema_name.nil? || schema_name.strip.empty?

        cascade_option = cascade ? "CASCADE" : "RESTRICT"
        quoted_schema = "\"#{schema_name.gsub('"', '""')}\""
        Lifecycle.perform(:drop, schema_name) do
          execute_sql(connection, "DROP SCHEMA IF EXISTS #{quoted_schema} #{cascade_option};")
        end
      end

      # Check if a schema exists in the database
      #
      # @param schema_name [String] The schema name to check
      # @return [Boolean] true if the schema exists, false otherwise
      # @example
      #   if PgMultitenantSchemas::SchemaSwitcher.schema_exists?('tenant_123')
      #     # Schema exists
      #   end
      def schema_exists?(schema_name)
        return false if schema_name.nil? || schema_name.strip.empty?

        conn = connection
        # The name may come from the request host: escape it, never trust it.
        literal = schema_name.gsub("'", "''")
        result = execute_sql(conn, <<~SQL)
          SELECT EXISTS(
            SELECT 1 FROM information_schema.schemata#{" "}
            WHERE schema_name = '#{literal}'
          ) AS schema_exists
        SQL

        value = get_result_value(result, 0, 0)
        # Handle both boolean values and string representations
        [true, "t", "true"].include?(value)
      end

      # Get the current PostgreSQL schema
      #
      # @return [String] The current schema name
      # @example
      #   PgMultitenantSchemas::SchemaSwitcher.current_schema
      #   #=> "tenant_123"
      def current_schema
        conn = connection
        result = execute_sql(conn, "SELECT current_schema()")
        get_result_value(result, 0, 0)
      end

      # List all schemas in the database
      #
      # @return [Array<String>] Array of schema names
      # @example
      #   PgMultitenantSchemas::SchemaSwitcher.list_schemas
      #   #=> ["public", "tenant_123", "tenant_456"]
      def list_schemas
        conn = connection
        result = execute_sql(conn, <<~SQL)
          SELECT schema_name FROM information_schema.schemata#{" "}
          ORDER BY schema_name
        SQL

        extract_schemas_from_result(result)
      end

      private

      def extract_schemas_from_result(result)
        schemas = []

        if result.respond_to?(:rows)
          # Rails ActiveRecord::Result
          result.rows.each { |row| schemas << row[0] }
        elsif result.respond_to?(:each)
          # Raw PG::Result
          result.each { |row| schemas << row["schema_name"] }
        else
          # Fallback for other result types
          extract_schemas_fallback(result, schemas)
        end

        schemas
      end

      def extract_schemas_fallback(result, schemas)
        (0...result.ntuples).each do |i|
          schemas << get_result_value(result, i, 0)
        end
      end

      # Execute SQL - handles both Rails connections and raw PG connections
      def execute_sql(conn, sql)
        if conn.respond_to?(:execute)
          # Rails/ActiveRecord connection
          conn.execute(sql)
        elsif conn.respond_to?(:exec)
          # Raw PG::Connection
          conn.exec(sql)
        else
          raise ArgumentError, "Connection must respond to either :execute or :exec"
        end
      end

      # Get value from result - handles both Rails and PG results
      def get_result_value(result, row, col)
        if result.respond_to?(:rows)
          # Rails ActiveRecord::Result
          result.rows[row][col]
        elsif result.respond_to?(:getvalue)
          # Raw PG::Result
          result.getvalue(row, col)
        elsif result.respond_to?(:[])
          # Alternative PG::Result access
          result[row][col]
        else
          raise ArgumentError, "Result must respond to either :rows, :getvalue, or :[]"
        end
      end
    end
  end
end
