# Build context: a checkout of expense-mysql-v1 (scripts/build-push.sh).
# Only ships the migrations. The chart's initdb script (ConfigMap mounted at
# /docker-entrypoint-initdb.d/) creates the users and applies them on an empty
# volume, recording each one in schema_migrations exactly like migrate.sh does.
FROM mysql:8.4.13

COPY migrate.sh /opt/expense-mysql/migrate.sh
COPY migrations /opt/expense-mysql/migrations
COPY seed /opt/expense-mysql/seed
