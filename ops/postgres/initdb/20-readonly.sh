#!/bin/sh
# 사람이 DataGrip 같은 도구로 운영 DB를 조회할 때 쓰는 역할(SEO-107, ADR 0036, docs/dev/ops.md "DB 조회"). 여러 번 돌려도 같다.
# - 처음 볼륨을 만들 때 postgres 이미지가 /docker-entrypoint-initdb.d에서 한 번 돌린다.
# - 이미 있는 볼륨에는 한 번 돌린다: docker compose exec postgres sh /docker-entrypoint-initdb.d/20-readonly.sh
# - POSTGRES_READONLY_PASSWORD가 비면 아무것도 하지 않는다(조회 도구를 쓰지 않는 환경).
#
# 만드는 것(운영용이라 Flyway 밖에 둔다)
# - 역할 chaekmeokja_readonly. pg_read_all_data라 Flyway가 나중에 만드는 표도 따로 GRANT 없이 읽는다
# - 쓰기 권한은 주지 않는다. 실수로 고치는 일을 한 번 더 막으려고 트랜잭션도 기본 read only로 둔다
set -eu

if [ -z "${POSTGRES_READONLY_PASSWORD:-}" ]; then
	echo "POSTGRES_READONLY_PASSWORD가 비어 chaekmeokja_readonly를 만들지 않음"
	exit 0
fi

psql -v ON_ERROR_STOP=1 -v readonly_password="$POSTGRES_READONLY_PASSWORD" \
	--username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'SQL'
SELECT format('CREATE ROLE chaekmeokja_readonly LOGIN PASSWORD %L', :'readonly_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'chaekmeokja_readonly') \gexec
ALTER ROLE chaekmeokja_readonly WITH LOGIN PASSWORD :'readonly_password';
ALTER ROLE chaekmeokja_readonly SET default_transaction_read_only = on;
GRANT pg_read_all_data TO chaekmeokja_readonly;
SQL
