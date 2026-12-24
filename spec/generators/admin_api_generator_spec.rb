# frozen_string_literal: true

require "spec_helper"
require "rails/generators"
require "pg_multitenant_schemas/rails/generators/admin_api_generator"

RSpec.describe PgMultitenantSchemas::Generators::AdminApiGenerator do
  it "defaults the mount path to admin" do
    expect(described_class.class_options[:mount_path].default).to eq("admin")
  end

  describe "generated controller code" do
    subject(:code) { described_class.new([], "mount_path" => "admin").send(:controller_code) }

    it "defines a namespaced, thin TenantsController" do
      expect(code).to include("module Admin")
      expect(code).to include("class TenantsController < ApplicationController")
    end

    it "delegates tenant lifecycle to the gem" do
      expect(code).to include("PgMultitenantSchemas::Migrator.create_tenant_with_schema")
      expect(code).to include("PgMultitenantSchemas.configuration.tenant_model")
    end

    it "ships a deny-by-default auth hook for the app to implement" do
      expect(code).to include("before_action :authenticate_admin!")
      expect(code).to include("def authenticate_admin!")
      expect(code).to include("head :forbidden unless current_admin")
      expect(code).to match(/def current_admin\s+nil\s+end/)
      expect(code.scan("Lifecycle.authorize(actor: current_admin)").size).to eq(2)
    end
  end

  describe "#namespace" do
    it "honors a custom mount path" do
      generator = described_class.new([], "mount_path" => "BackOffice")
      expect(generator.send(:namespace)).to eq("back_office")
    end
  end
end
