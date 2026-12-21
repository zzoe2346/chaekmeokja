package com.chaekmeokja.review.domain;

import com.chaekmeokja.review.domain.PageSheet.MarkedGroup;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

/**
 * 사진 한 장의 확정 규칙. 무엇을 {@code confirmed}·{@code dismissed}로 남길지 정한다.
 */
public final class ConfirmRules {

    /**
     * 남길 한 줄. {@code range}가 {@code null}이면 직접 입력이다.
     *
     * @param markType {@code highlighter}·{@code underline}·{@code none}·{@code manual}
     * @param detectedBy {@code opencv}·{@code llm}·{@code user}
     */
    public record Row(SentenceRange range, String text, String markType, String detectedBy, boolean confirmed) {

        public int sentenceCount() {
            return range == null ? 1 : range.size();
        }
    }

    /** 임시 저장 내용. 없으면 {@code null}을 넘긴다 */
    public record Choice(List<SentenceRange> selections, List<String> manualTexts, boolean skipped) {}

    private ConfirmRules() {}

    /**
     * 확정한 줄을 먼저({@code start} 순, 직접 입력은 그 뒤 입력 순), 그다음 고르지 않은 줄이다.
     *
     * @param choice 임시 저장, 없으면 {@code null}(표시 묶음 그대로 확정, A안 기본값)
     */
    public static List<Row> rows(PageSheet sheet, Choice choice) {
        List<Row> rows = new ArrayList<>();
        if (choice == null) {
            sheet.marked().forEach(g -> rows.add(marked(sheet, g.range(), g, true)));
            sheet.recommended().forEach(r -> rows.add(recommended(sheet, r, false)));
            return rows;
        }
        if (choice.skipped()) {
            sheet.marked().forEach(g -> rows.add(marked(sheet, g.range(), g, false)));
            sheet.recommended().forEach(r -> rows.add(recommended(sheet, r, false)));
            return rows;
        }
        List<SentenceRange> selections = choice.selections().stream()
                .sorted(Comparator.comparingInt(SentenceRange::start))
                .toList();
        for (SentenceRange s : selections) {
            rows.add(chosen(sheet, s));
        }
        for (String text : choice.manualTexts()) {
            rows.add(new Row(null, text, "manual", "user", true));
        }
        for (MarkedGroup g : sheet.marked()) {
            untouched(g.range(), selections).forEach(r -> rows.add(marked(sheet, r, g, false)));
        }
        for (SentenceRange r : sheet.recommended()) {
            if (selections.stream().noneMatch(s -> s.contains(r.start()))) {
                rows.add(recommended(sheet, r, false));
            }
        }
        return rows;
    }

    /** 고른 범위의 꼬리표: 표시 묶음 안이면 그 묶음, 한 문장 추천이면 {@code none·llm}, 그 밖은 {@code none·user} */
    private static Row chosen(PageSheet sheet, SentenceRange s) {
        for (MarkedGroup g : sheet.marked()) {
            if (s.within(g.range())) {
                return marked(sheet, s, g, true);
            }
        }
        if (s.size() == 1 && sheet.isRecommended(s.start())) {
            return recommended(sheet, s, true);
        }
        return new Row(s, sheet.text(s), "none", "user", true);
    }

    /** 묶음 안에서 어느 선택에도 닿지 않은 이어진 구간들 */
    private static List<SentenceRange> untouched(SentenceRange group, List<SentenceRange> selections) {
        List<SentenceRange> runs = new ArrayList<>();
        Integer runStart = null;
        for (int i = group.start(); i <= group.end(); i++) {
            int idx = i;
            boolean touched = selections.stream().anyMatch(s -> s.contains(idx));
            if (!touched && runStart == null) {
                runStart = i;
            }
            if (touched && runStart != null) {
                runs.add(new SentenceRange(runStart, i - 1));
                runStart = null;
            }
        }
        if (runStart != null) {
            runs.add(new SentenceRange(runStart, group.end()));
        }
        return runs;
    }

    private static Row marked(PageSheet sheet, SentenceRange range, MarkedGroup g, boolean confirmed) {
        return new Row(range, sheet.text(range), g.markType(), g.detectedBy(), confirmed);
    }

    private static Row recommended(PageSheet sheet, SentenceRange range, boolean confirmed) {
        return new Row(range, sheet.text(range), "none", "llm", confirmed);
    }
}
