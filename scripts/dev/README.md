# scripts/dev

로컬 개발 환경에서만 쓰는 도구.

- QA 시드(책 6·문장 15·해보기·오늘의 복습·이어서 하기 1): `docker exec -i chaekmeokja-postgres-1 psql -U chaekmeokja -d chaekmeokja -v user_id=<users.id> < scripts/dev/qa-seed.sql && scripts/dev/qa-seed-photos.sh` (다시 돌려도 됨, `-v dry_run=true`면 롤백)
