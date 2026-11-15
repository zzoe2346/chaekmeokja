#!/bin/sh
# 지표용 DB 준비(SEO-95, docs/dev/ops.md "지표와 알림"). 여러 번 돌려도 같다.
# - 처음 볼륨을 만들 때 postgres 이미지가 /docker-entrypoint-initdb.d에서 한 번 돌린다.
# - 이미 있는 볼륨에는 사람이 한 번 돌린다: docker compose exec postgres sh /docker-entrypoint-initdb.d/10-monitoring.sh
#
# 만드는 것(앱 스키마가 아니라 운영용이라 Flyway 밖에 둔다. 앱 표는 건드리지 않는다)
# - pg_stat_statements 확장(느린 쿼리. 쿼리 글은 값이 $1로 바뀐 모양만 남는다)
# - 읽기 전용 역할 chaekmeokja_monitor(pg_monitor). postgres_exporter가 이 역할로 붙는다
# - monitoring 스키마의 집계 함수. 역할은 processing_jobs를 직접 읽지 못하고 개수·나이만 받는다
set -eu

psql -v ON_ERROR_STOP=1 -v monitor_password="${POSTGRES_MONITOR_PASSWORD:?POSTGRES_MONITOR_PASSWORD}" \
	--username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'SQL'
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

SELECT format('CREATE ROLE chaekmeokja_monitor LOGIN PASSWORD %L', :'monitor_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'chaekmeokja_monitor') \gexec
ALTER ROLE chaekmeokja_monitor WITH LOGIN PASSWORD :'monitor_password';
GRANT pg_monitor TO chaekmeokja_monitor;

CREATE SCHEMA IF NOT EXISTS monitoring;
REVOKE ALL ON SCHEMA monitoring FROM PUBLIC;
GRANT USAGE ON SCHEMA monitoring TO chaekmeokja_monitor;

-- 작업 큐(processing_jobs, 서버 Flyway V8·V11). 표는 서버가 뜬 뒤에 생기므로 plpgsql로 부를 때 읽는다
-- 상태별 개수. done도 세어 처리량(늘어난 수)을 본다
CREATE OR REPLACE FUNCTION monitoring.job_counts()
RETURNS TABLE (job_type text, status text, jobs bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
	IF to_regclass('public.processing_jobs') IS NULL THEN
		RETURN;
	END IF;
	RETURN QUERY SELECT j.job_type, j.status, count(*) FROM public.processing_jobs j GROUP BY j.job_type, j.status;
END $$;

-- 가장 오래 기다린 작업의 나이(초). 기다림 = 가져갈 수 있는데 아직 아무도 안 가져간 것:
-- queued는 run_after부터, 임대가 끝난 processing(워커가 죽음)은 locked_until부터. 없으면 0
CREATE OR REPLACE FUNCTION monitoring.job_oldest_waiting_seconds()
RETURNS double precision
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
	result double precision;
BEGIN
	IF to_regclass('public.processing_jobs') IS NULL THEN
		RETURN 0;
	END IF;
	SELECT coalesce(max(extract(epoch FROM now() - CASE j.status WHEN 'queued' THEN j.run_after ELSE j.locked_until END)), 0)
	INTO result
	FROM public.processing_jobs j
	WHERE (j.status = 'queued' AND j.run_after <= now())
	   OR (j.status = 'processing' AND j.locked_until <= now());
	RETURN result;
END $$;

-- 지난 1시간에 failed가 된 작업 수(작업 종류별)
CREATE OR REPLACE FUNCTION monitoring.job_failed_last_hour()
RETURNS TABLE (job_type text, jobs bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
	IF to_regclass('public.processing_jobs') IS NULL THEN
		RETURN;
	END IF;
	RETURN QUERY SELECT j.job_type, count(*) FROM public.processing_jobs j
		WHERE j.status = 'failed' AND j.updated_at > now() - interval '1 hour' GROUP BY j.job_type;
END $$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA monitoring FROM PUBLIC;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA monitoring TO chaekmeokja_monitor;
SQL
