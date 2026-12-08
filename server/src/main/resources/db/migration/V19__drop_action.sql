-- 해보기(action) 기능을 뺀다. 저장한 해보기·제안 상태는 옮기지 않고 지운다(사람이 정함).
-- V10__action.sql이 만든 표 셋. 인덱스는 표와 함께 지워진다. 다른 표의 칸은 없다(reading_sessions에 해보기 칸을 더하지 않았다).
DROP TABLE action_sources;
DROP TABLE action_items;
DROP TABLE action_suggestion_states;
