package com.chaekmeokja.common.pagination;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.nio.charset.StandardCharsets;
import java.util.Base64;

/**
 * 목록의 다음 페이지를 가리키는 커서: 마지막 항목의 (정렬 값, public_id). 앱에는 base64url로 감싼 불투명 문자열로 나간다.
 * 내부 bigint는 넣지 않는다. DB PK는 밖으로 내보내지 않는다.
 *
 * @param value 정렬 값(예: 시각의 ISO 문자열). 해석은 그 목록을 가진 모듈이 한다
 * @param id 마지막 항목의 public_id. 정렬 값이 같을 때 순서를 정한다
 */
public record Cursor(String value, String id) {

    /** 정렬 값과 public_id 사이. 두 값 모두에 없는 글자다 */
    private static final char SEPARATOR = '\n';

    private static final Base64.Encoder ENCODER = Base64.getUrlEncoder().withoutPadding();

    private static final Base64.Decoder DECODER = Base64.getUrlDecoder();

    public String encode() {
        return ENCODER.encodeToString((value + SEPARATOR + id).getBytes(StandardCharsets.UTF_8));
    }

    /** @throws BusinessException 풀 수 없으면 400 BAD_REQUEST(앱은 받은 커서를 그대로 돌려줄 뿐이라 틀리면 앱 버그다) */
    public static Cursor decode(String encoded) {
        try {
            String raw = new String(DECODER.decode(encoded), StandardCharsets.UTF_8);
            int at = raw.indexOf(SEPARATOR);
            if (at > 0 && at < raw.length() - 1 && raw.indexOf(SEPARATOR, at + 1) < 0) {
                return new Cursor(raw.substring(0, at), raw.substring(at + 1));
            }
        } catch (IllegalArgumentException e) {
            // 아래에서 같은 에러를 준다
        }
        throw invalid();
    }

    /** 커서는 풀렸지만 정렬 값을 해석하지 못했을 때도 같은 에러를 준다 */
    public static BusinessException invalid() {
        return new BusinessException(ErrorCode.BAD_REQUEST);
    }
}
