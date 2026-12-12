# Every datetime column in this database is `timestamp with time zone` (the app has always stored timestamptz).
# Rails 7 supports that natively; this replaces the old NATIVE_DATABASE_TYPES monkey patch, which also broke
# db:schema:load (Rails appended precision to "TIMESTAMP(6) WITH TIME ZONE").
ActiveSupport.on_load(:active_record_postgresqladapter) do
  self.datetime_type = :timestamptz
end

# Rails 7's migration compatibility layer makes `t.datetime` in pre-7.0 migrations create plain `timestamp`
# (Rails 6.1's default). This app's old adapter patch made those same migrations create timestamptz, which is
# what production has. Keep replaying them faithfully so a database built by `db:migrate` matches production.
ActiveSupport.on_load(:active_record) do
  ActiveRecord::Migration::Compatibility::V6_1::PostgreSQLCompat.singleton_class.prepend(Module.new do
    def compatible_timestamp_type(type, _connection)
      type
    end
  end)
end
