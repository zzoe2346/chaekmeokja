# 0034. 문장 임베딩 모델을 Voyage `voyage-4-lite`(1024차원)로 바꾼다

- 상태: 채택
- 날짜: 2026-11-15
- Linear: SEO-87
- 대체: [0025](0025-embedding-voyage.md)의 모델 항목. 나머지(칼럼, 보내는 것, 키)는 0025 그대로다.

## 맥락

- 0025는 `voyage-3.5-lite`를 골랐고, 근거에 "무료 한도로 MVP가 충분하다"를 적었다.
- Voyage [가격 페이지](https://docs.voyageai.com/docs/pricing)(2026-11-15 확인)에서 `voyage-3.5-lite`는 "Older models"이고 무료 토큰이 없다. 0025의 그 근거가 더는 맞지 않는다.
- 같은 페이지에서 `voyage-4-lite`는 100만 토큰에 $0.02로 값이 같고, 계정마다 무료 2억 토큰을 준다.
- 운영 데이터는 아직 없다. 다시 임베딩할 문장이 없다.

## 결정

- 워커 `WORKER_EMBED_MODEL` 기본값을 `voyage-4-lite`로 한다.
- 칼럼은 그대로 `highlights.embedding vector(1024)`다. [임베딩 문서](https://docs.voyageai.com/docs/embeddings)에서 `voyage-4-lite`의 기본 차원은 1024다. 마이그레이션은 없다.
- 워커는 Batch API를 쓰지 않는다. 무료 토큰은 Batch API에 적용되지 않는다.

## 근거

| 후보 | 장점 | 단점 |
| --- | --- | --- |
| **`voyage-4-lite`** (고름) | 무료 2억 토큰. 값이 같다. 1024차원이라 칼럼이 그대로다 | 무료 토큰의 사용 기한이 공식 문서에 없다 |
| `voyage-3.5-lite` 그대로 | 바꿀 것이 없다 | "Older models"이고 무료 토큰이 없다 |

- 연관 문장 검색은 같은 모델로 만든 벡터끼리만 비교한다(`HighlightRepository`의 `c.embedding_model = t.embedding_model`). 옛 벡터가 남아도 결과가 섞이지 않는다.
- 4 시리즈 임베딩은 서로 호환된다. 나중에 4 시리즈 안에서 옮기면 다시 임베딩하지 않아도 된다(공식 문서 기준).

## 대가와 재검토 조건

- 결제 수단이 없는 계정은 3 RPM / 10K TPM으로 묶인다. 결제 수단을 둘지는 운영 전에 사람이 정한다.
- 무료 토큰이 끝나거나 기한이 드러나면 비용을 다시 본다.
- 0025의 품질 확인(한국어 문장 짝)과 `bge-m3`로 옮길 조건은 그대로 둔다.
