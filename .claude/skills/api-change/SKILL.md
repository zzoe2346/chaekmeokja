---
name: api-change
description: API 계약(요청·응답 필드, 에러 코드, 상태 값, 엔드포인트)을 바꿀 때 승인부터 기획 문서, API 문서, 서버, iOS까지 빠짐없이 바꾼다.
argument-hint: "<엔드포인트나 바꿀 내용>"
disable-model-invocation: true
---

# /api-change $ARGUMENTS

API 계약은 서버와 iOS의 약속이라, 한쪽만 바뀌면 앱이 깨진다. 이 순서를 지킨다.

## 1. 변경안을 보여 주고 승인받기 (구현 전에 반드시)

- 무엇을 왜 바꾸는지, 관련 기능 ID.
- 바뀌는 모양: 바뀌기 전과 후의 JSON, 에러 코드, 상태 값.
- **호환성**: 이미 나간 앱이 있다면 깨지는가? 필드 추가는 대개 안전하고, 이름 바꾸기·삭제·의미 변경·필수로 바꾸기는 깨진다. 깨지면 대안(새 필드 추가 후 옛 필드 유지, `minSupportedVersion` 올리기)을 함께 낸다.
- 승인 전에는 아무 파일도 고치지 않는다.

## 2. 문서 (한 커밋 안에서)

1. `docs/product/features/<기능>.md`: 동작이 바뀌면 완료 기준
2. `docs/dev/api/<기능>.md`: 요청·응답 예시와 설명
3. `docs/dev/api/conventions.md`: 에러 코드 표, 상태 값, 엔드포인트 표, `/app-config` 정책 값 중 해당하는 것
4. `docs/dev/data-model.md`: 테이블이 바뀌면
5. `docs/product/screens.md`: 화면별 API 칸이 바뀌면

## 3. 코드

- 서버: DTO, `ErrorCode`, 테스트(바뀐 계약을 확인하는 테스트를 먼저).
- OpenAPI 파일이 생긴 뒤라면 다시 만들어 함께 커밋한다.
- iOS: 코드가 있으면 클라이언트 모델과 그 필드를 쓰는 화면. 이 세션에서 빌드할 수 없으면 그렇다고 적는다.

## 4. 확인과 보고

- `grep`으로 옛 필드 이름·에러 코드가 남은 곳이 없는지 본다(문서와 코드 모두).
- PR 설명의 "API 변경" 절에 바뀌기 전과 후를 표로 적는다.
