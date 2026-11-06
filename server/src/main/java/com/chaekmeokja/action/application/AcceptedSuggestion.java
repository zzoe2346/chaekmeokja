package com.chaekmeokja.action.application;

/**
 * finish에서 고른 제안 하나.
 *
 * @param suggestionId 제안 ID(ac_…)
 * @param content 고친 문구. 없으면 제안 문구 그대로
 */
public record AcceptedSuggestion(String suggestionId, String content) {
}
