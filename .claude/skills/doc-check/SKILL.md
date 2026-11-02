---
name: doc-check
description: 작업 폴더 spec·공통 지침(데이터 모델, 에러 코드, 화면)·화면 시안 문서끼리 어긋나는 곳을 찾아 목록으로 보고한다. spec을 쓴 뒤나 개발 단계 사이에 쓴다. 문서를 고치지는 않는다.
argument-hint: "[범위: 작업 폴더나 기능 ID, 비우면 전체]"
context: fork
agent: doc-auditor
---

책먹자 문서의 일치를 점검한다. 범위: $ARGUMENTS (비어 있으면 `docs/` 전체).

`docs/CLAUDE.md`의 "한 사실은 한 곳에" 표를 기준으로, 같은 사실이 두 곳 이상에서 다르게 쓰인 곳과 한 곳에만 있어야 할 사실이 중복된 곳을 찾는다. 결과는 doc-auditor 에이전트의 보고 형식으로 돌려준다.
