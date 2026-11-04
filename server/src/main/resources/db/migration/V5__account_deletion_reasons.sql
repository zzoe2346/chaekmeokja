-- user: 계정 삭제 사유(SET-05). 사용자 ID 없이 남겨, 계정을 완전히 지운 뒤에도 남는다.
-- 칼럼은 docs/common/data-model.md ACCOUNT_DELETION_REASONS를 따른다.

CREATE TABLE account_deletion_reasons (
    id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code       text NOT NULL, -- not_using · missing_feature · privacy · hard_to_use · other
    text       text,          -- 기타 한 줄. 없으면 null
    deleted_on date NOT NULL  -- 지운 날(UTC). 시각까지 남기면 사용자 행과 맞춰 볼 수 있어 날짜만 둔다
);
