-- auth: 소셜 로그인 공급자 연결과 리프레시 토큰(AUTH-01, AUTH-02). 칼럼은 docs/dev/data-model.md를 따른다.

CREATE TABLE auth_providers (
    id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id             bigint      NOT NULL REFERENCES users (id),
    provider            text        NOT NULL, -- apple · kakao · google · naver
    provider_user_id    text        NOT NULL, -- 애플 identityToken의 sub
    -- 애플 코드 교환으로 받은 리프레시 토큰, 암호화한 값(D01). 계정 삭제 때 애플 토큰 해지에 쓴다
    apple_refresh_token text,
    created_at          timestamptz NOT NULL,
    updated_at          timestamptz NOT NULL,
    -- 계정은 공급자 + 공급자 사용자 ID로 찾는다(P-AUTH-02). 같은 사람의 첫 로그인이 동시에 와도 계정이 하나만 생기게 막는다
    CONSTRAINT uq_auth_providers_provider_user UNIQUE (provider, provider_user_id)
);

CREATE INDEX ix_auth_providers_user ON auth_providers (user_id);

CREATE TABLE refresh_tokens (
    id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id        bigint      NOT NULL REFERENCES users (id),
    -- 토큰 원문은 저장하지 않는다(SHA-256 16진수). DB가 새어도 토큰으로 쓸 수 없다
    token_hash     text        NOT NULL UNIQUE,
    expires_at     timestamptz NOT NULL,
    revoked_at     timestamptz,
    -- 폐기 이유: rotated(갱신에 씀) · logout · reuse(탈취 감지로 모두 끊음). rotated만 다시 오면 탈취로 본다(AUTH-02)
    revoked_reason text,
    created_at     timestamptz NOT NULL,
    CONSTRAINT ck_refresh_tokens_revoked CHECK ((revoked_at IS NULL) = (revoked_reason IS NULL))
);

-- 탈취 감지 때 그 계정의 살아 있는 토큰을 모두 끊는다
CREATE INDEX ix_refresh_tokens_user_active ON refresh_tokens (user_id) WHERE revoked_at IS NULL;
