# frozen_string_literal: true

require "spec_helper"

RSpec.describe PgMultitenantSchemas::Configuration do
  let(:config) { described_class.new }

  describe "#initialize" do
    it "sets default values" do
      expect(config.connection_class).to eq("ApplicationRecord")
      # development_fallback should be a boolean
      expect(config.development_fallback).to be_a(TrueClass).or be_a(FalseClass)
      expect(config.auto_create_schemas).to be true
      expect(config.logger).to be_nil
    end

    it "defaults tenant_migration_paths to db/tenant_migrate" do
      expect(config.tenant_migration_paths).to eq(["db/tenant_migrate"])
    end

    it "defaults auto_insert_dev_middleware to true" do
      expect(config.auto_insert_dev_middleware).to be true
    end
  end

  describe "#tenant_migration_paths=" do
    it "allows overriding tenant migration paths" do
      config.tenant_migration_paths = ["db/custom_tenant_migrate"]
      expect(config.tenant_migration_paths).to eq(["db/custom_tenant_migrate"])
    end
  end

  describe "#auto_insert_dev_middleware=" do
    it "allows disabling the gem's dev middleware insertion" do
      config.auto_insert_dev_middleware = false
      expect(config.auto_insert_dev_middleware).to be false
    end
  end

  describe "#connection_class=" do
    it "allows setting connection class" do
      config.connection_class = "CustomConnection"
      expect(config.connection_class).to eq("CustomConnection")
    end
  end

  describe "#development_fallback=" do
    it "allows setting development fallback" do
      config.development_fallback = true
      expect(config.development_fallback).to be true
    end
  end

  describe "#auto_create_schemas=" do
    it "allows setting auto create schemas" do
      config.auto_create_schemas = false
      expect(config.auto_create_schemas).to be false
    end
  end

  describe "#logger=" do
    it "allows setting logger" do
      logger = double("Logger")
      config.logger = logger
      expect(config.logger).to eq(logger)
    end
  end
end
