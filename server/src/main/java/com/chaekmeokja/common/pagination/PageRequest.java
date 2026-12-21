package com.chaekmeokja.common.pagination;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.util.Map;

/**
 * 목록 요청의 {@code ?cursor&limit}.
 *
 * @param cursor 첫 페이지면 {@code null}
 * @param limit 1~{@code page-max-limit}
 */
public record PageRequest(Cursor cursor, int limit) {

    /**
     * 쿼리 값 그대로 받아 검사한다. {@code limit}이 없으면 {@code page-default-limit}.
     *
     * @throws BusinessException {@code limit}이 숫자가 아니거나 범위 밖이면 422 VALIDATION_FAILED(맞추어 주지 않는다),
     * 커서를 풀 수 없으면 400 BAD_REQUEST
     */
    public static PageRequest of(String cursor, String limit, PolicyProperties policies) {
        return new PageRequest(cursor == null ? null : Cursor.decode(cursor), limit(limit, policies));
    }

    private static int limit(String value, PolicyProperties policies) {
        if (value == null) {
            return policies.pageDefaultLimit();
        }
        int max = policies.pageMaxLimit();
        try {
            int limit = Integer.parseInt(value);
            if (limit >= 1 && limit <= max) {
                return limit;
            }
        } catch (NumberFormatException e) {
            // 아래에서 같은 안내를 준다
        }
        throw new BusinessException(
                ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("limit", "limit은 1부터 " + max + "까지 보낼 수 있어요")));
    }

    /** 다음 페이지가 있는지 알려고 하나 더 읽는 개수 */
    public int fetchSize() {
        return limit + 1;
    }
}
