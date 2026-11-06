package com.chaekmeokja.action.application;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * LLM 응답 검증(spec "LLM 입력과 검증", P-ACT-01·03). 맞지 않는 제안은 버린다. 근거는 준 번호 안에서만 받는다.
 */
final class SuggestionRules {

	private static final Pattern NUMBER = Pattern.compile("S([1-9][0-9]*)");

	private static final int SOURCES_MAX = 3;

	private SuggestionRules() {
	}

	/**
	 * @param sentenceCount LLM에 준 문장 수
	 * @param count 받을 제안 수 상한. 넘는 것은 뒤를 버린다
	 * @param contentMax 문구 최대 글자 수
	 * @return 쓸 만한 제안. 근거는 문장 위치(0부터), 세션의 문장 순서
	 */
	static List<Valid> validate(List<SuggestedAction> suggested, int sentenceCount, int count, int contentMax) {
		List<Valid> valid = new ArrayList<>();
		if (suggested == null) {
			return valid;
		}
		for (SuggestedAction s : suggested) {
			if (valid.size() >= count) {
				break;
			}
			if (s == null || s.content() == null || s.sources() == null) {
				continue;
			}
			String content = s.content().strip();
			if (content.isEmpty() || content.codePointCount(0, content.length()) > contentMax) {
				continue;
			}
			List<Integer> positions = positions(s.sources(), sentenceCount);
			if (positions == null) {
				continue;
			}
			valid.add(new Valid(content, positions));
		}
		return valid;
	}

	/** 근거 번호를 위치로. 1~3개, 서로 다름, 준 번호 안이 아니면 {@code null} */
	private static List<Integer> positions(List<String> sources, int sentenceCount) {
		if (sources.isEmpty() || sources.size() > SOURCES_MAX) {
			return null;
		}
		Set<Integer> seen = new HashSet<>();
		for (String source : sources) {
			if (source == null) {
				return null;
			}
			Matcher m = NUMBER.matcher(source.strip());
			if (!m.matches()) {
				return null;
			}
			int position;
			try {
				position = Integer.parseInt(m.group(1)) - 1;
			}
			catch (NumberFormatException e) {
				return null;
			}
			if (position >= sentenceCount || !seen.add(position)) {
				return null;
			}
		}
		return seen.stream().sorted().toList();
	}

	/**
	 * @param positions 근거 문장 위치(0부터), 오름차순
	 */
	record Valid(String content, List<Integer> positions) {
	}

}
