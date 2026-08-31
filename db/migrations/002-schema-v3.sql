-- schema_version 3. 이미 db/schema.sql 을 적용한 프로젝트에서 실행합니다.
-- 모든 문장은 멱등합니다. 여러 번 실행해도 안전합니다.

alter table interval add column if not exists state_canonical text;
alter table interval add column if not exists active_seconds  int;
alter table interval add column if not exists usage_source    text;
alter table interval add column if not exists session_source  text;

-- 기존 229건은 백필하지 않습니다. schema_version >= 3 부터 평가에 씁니다.
