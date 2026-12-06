package com.chaekmeokja.review.application;

/**
 * AI 추천 받기의 응답.
 *
 * @param recommendation 지금 추천 상태({@code pending}·{@code done}, {@link ReviewView.Recommendation})
 */
public record RecommendationView(String recommendation) {
}
