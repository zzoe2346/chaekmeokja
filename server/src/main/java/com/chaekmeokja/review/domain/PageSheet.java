package com.chaekmeokja.review.domain;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * 사진 한 장의 페이지 문장과 그 위의 규칙: 표시 묶음(P-REV-01), 추천(P-REV-02), 범위의 글.
 */
public final class PageSheet {

    /** 표시 묶음 하나. {@code markType}·{@code detectedBy}는 묶음 첫 문장의 값 */
    public record MarkedGroup(SentenceRange range, String markType, String detectedBy) {}

    private static final PageSheet EMPTY = new PageSheet(List.of(), 0);

    private final List<PageSentence> sentences;

    private final List<MarkedGroup> marked;

    private final List<SentenceRange> recommended;

    private PageSheet(List<PageSentence> sentences, int recommendedMax) {
        this.sentences = sentences;
        this.marked = groups(sentences);
        this.recommended = recommend(sentences, marked, recommendedMax);
    }

    /** @param sentences 그 사진의 문장, {@code idx} 순(0부터 빠짐없이) */
    public static PageSheet of(List<PageSentence> sentences, int recommendedMax) {
        return new PageSheet(List.copyOf(sentences), recommendedMax);
    }

    /** 분석 전이거나 문장을 보이지 않는 사진 */
    public static PageSheet empty() {
        return EMPTY;
    }

    public int sentenceCount() {
        return sentences.size();
    }

    /** 표시 묶음, {@code start} 순 */
    public List<MarkedGroup> marked() {
        return marked;
    }

    /** 추천(한 문장씩), 순위 순 */
    public List<SentenceRange> recommended() {
        return recommended;
    }

    public int markedSentenceCount() {
        return marked.stream().mapToInt(g -> g.range().size()).sum();
    }

    /** 표시 묶음에 든 문장인지 */
    public boolean isMarked(int idx) {
        return marked.stream().anyMatch(g -> g.range().contains(idx));
    }

    /** 추천에 든 문장인지 */
    public boolean isRecommended(int idx) {
        return recommended.stream().anyMatch(r -> r.contains(idx));
    }

    /**
     * 범위의 글: {@code raw_text}를 {@code idx} 순으로 공백 하나로 잇는다. 워커가 쓴 {@code idx}에 빈 곳이 있어도 500이 나지 않게
     * 있는 문장만 잇는다
     */
    public String text(SentenceRange range) {
        return sentences.stream()
                .filter(s -> range.contains(s.idx()))
                .map(PageSentence::rawText)
                .collect(Collectors.joining(" "));
    }

    public List<PageSentence> sentences() {
        return sentences;
    }

    /** {@code mark_type}이 있는 문장을 {@code mark_group}으로 모으고, 그 안에서 {@code idx}가 이어지는 구간마다 묶음 하나 */
    private static List<MarkedGroup> groups(List<PageSentence> sentences) {
        Map<Integer, List<PageSentence>> byGroup = new LinkedHashMap<>();
        for (PageSentence s : sentences) {
            if (s.markType() != null) {
                byGroup.computeIfAbsent(s.markGroup(), k -> new ArrayList<>()).add(s);
            }
        }
        List<MarkedGroup> groups = new ArrayList<>();
        for (List<PageSentence> members : byGroup.values()) {
            PageSentence first = members.get(0);
            PageSentence last = first;
            for (PageSentence s : members.subList(1, members.size())) {
                if (s.idx() != last.idx() + 1) {
                    groups.add(group(first, last));
                    first = s;
                }
                last = s;
            }
            groups.add(group(first, last));
        }
        groups.sort(Comparator.comparingInt(g -> g.range().start()));
        return List.copyOf(groups);
    }

    private static MarkedGroup group(PageSentence first, PageSentence last) {
        return new MarkedGroup(new SentenceRange(first.idx(), last.idx()), first.markType(), first.markDetectedBy());
    }

    /** {@code llm_rank} 순으로 보고 표시 묶음에 든 문장을 뺀 뒤 위에서 {@code max}개 */
    private static List<SentenceRange> recommend(List<PageSentence> sentences, List<MarkedGroup> marked, int max) {
        return sentences.stream()
                .filter(s -> s.llmRank() != null)
                .filter(s -> marked.stream().noneMatch(g -> g.range().contains(s.idx())))
                .sorted(Comparator.comparingInt(PageSentence::llmRank).thenComparingInt(PageSentence::idx))
                .limit(max)
                .map(s -> new SentenceRange(s.idx(), s.idx()))
                .toList();
    }
}
