# frozen_string_literal: true

require "spec_helper"

RSpec.describe PgMultitenantSchemas::Lifecycle do
  let(:switcher) { PgMultitenantSchemas::SchemaSwitcher }
  let(:conn) { double("connection", execute: nil) }

  before { allow(switcher).to receive(:connection).and_return(conn) }

  def events(name)
    seen = []
    subscription = ActiveSupport::Notifications.subscribe("#{name}.pg_multitenant_schemas") { |*, payload| seen << payload }
    yield
    seen
  ensure
    ActiveSupport::Notifications.unsubscribe(subscription)
  end

  describe "without an actor", :unauthorized do
    it "denies creating and dropping schemas, without touching the database" do
      expect { switcher.create_schema("acme") }.to raise_error(PgMultitenantSchemas::UnauthorizedLifecycleError)
      expect { switcher.drop_schema("acme") }.to raise_error(PgMultitenantSchemas::UnauthorizedLifecycleError)
      expect(conn).not_to have_received(:execute)
    end

    it "denies every other way to reach them" do
      context = PgMultitenantSchemas::Context
      migrator = PgMultitenantSchemas::Migrator
      allow(switcher).to receive_messages(schema_exists?: false, current_schema: "public")
      stub_const("Tenant", Class.new { def self.create!(*) = raise("the registry was touched") })

      [
        -> { context.create_tenant_schema("acme") },
        -> { context.drop_tenant_schema("acme") },
        -> { migrator.setup_tenant("acme", verbose: false) },
        -> { migrator.create_tenant_with_schema({ subdomain: "acme" }, verbose: false) },
        -> { migrator.rollback_tenant("acme", verbose: false) }
      ].each { |call| expect(&call).to raise_error(PgMultitenantSchemas::UnauthorizedLifecycleError) }
    end

    it "does not accept a missing administrator as actor" do
      [nil, "", " "].each do |nobody|
        expect { described_class.authorize(actor: nobody) { switcher.create_schema("acme") } }
          .to raise_error(PgMultitenantSchemas::UnauthorizedLifecycleError)
      end
    end

    it "reports the attempt" do
      seen = events("denied") do
        switcher.drop_schema("acme")
      rescue PgMultitenantSchemas::UnauthorizedLifecycleError
        nil
      end

      expect(seen).to eq([{ schema: "acme", actor: nil, attempted: :drop }])
    end

    it "ends with the block, even when it fails" do
      described_class.authorize(actor: "ops") { raise "boom" }
    rescue RuntimeError
      expect(described_class.actor).to be_nil
    end

    it "does not reach other threads" do
      described_class.authorize(actor: "ops") do
        expect(Thread.new { described_class.actor }.value).to be_nil
      end
    end
  end

  describe "with an actor" do
    it "runs the operation and tells who did it, without personal data" do
      admin = Struct.new(:id, :email).new(7, "ana@example.com")
      stub_const("AdminUser", admin.class)

      seen = events("create") { described_class.authorize(actor: admin) { switcher.create_schema("acme") } }

      expect(seen).to eq([{ schema: "acme", actor: "AdminUser#7" }])
    end

    it "never drops system schemas" do
      %w[public PUBLIC information_schema pg_catalog pg_toast].each do |name|
        expect { switcher.drop_schema(name) }.to raise_error(PgMultitenantSchemas::ProtectedSchemaError), name
      end
    end

    it "does not create tenants with reserved subdomains, but can clean up old ones" do
      expect { switcher.create_schema("admin") }.to raise_error(PgMultitenantSchemas::ProtectedSchemaError)
      expect { switcher.drop_schema("admin") }.not_to raise_error
    end

    it "rejects names that PostgreSQL would cut or that carry SQL" do
      ["a" * 64, 'x"; DROP SCHEMA public; --', "a b", "-a", "acme\n"].each do |name|
        expect { switcher.create_schema(name) }.to raise_error(PgMultitenantSchemas::InvalidSchemaNameError), name
      end
    end
  end
end
