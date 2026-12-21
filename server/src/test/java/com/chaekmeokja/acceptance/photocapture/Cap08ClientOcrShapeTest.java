package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.box;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.boxOf;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.firstLine;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.firstWord;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.line;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.lineOfWords;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.round3;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.valid;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.withLines;
import static com.chaekmeokja.acceptance.photocapture.ClientOcrBodies.word;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * CAP-08 사용자가 보낸 기기 OCR 결과는 정해진 모양일 때만 저장된다. {@code POST /sessions/{sessionId}/photos}의
 * {@code clientOcr} .
 * <p>
 * 어기면 {@code 422 VALIDATION_FAILED}, {@code details.fields.clientOcr}, 사진 행 없음. 사진 행과 저장된 {@code client_ocr}는
 * 읽는 API가 없어 DB로 본다({@link PhotoRows}). 같은 세션에 같은 {@code shotOrder}는 409라, 보낼 때마다 새 {@code shotOrder}를 쓴다.
 */
class Cap08ClientOcrShapeTest extends AcceptanceTest {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    @Autowired
    private DataSource dataSource;

    private PhotoRows rows;

    private TestUser user;

    private String sessionId;

    private int shotOrder;

    @BeforeEach
    void openSession() {
        rows = new PhotoRows(dataSource);
        user = signUp();
        sessionId = SessionRequests.startWithNewBook(user);
        shotOrder = 0;
    }

    @Test
    @DisplayName(
            "CAP-08 V1 줄 2개·단어 상자가 있는 올바른 version 1 → 201, page_images.client_ocr가 받은 객체와 같음 / clientOcr: null·칸 없음 → 201, client_ocr null (대조: 같은 본문에서 version만 2 → 422)")
    void validVersionOneIsStoredAsReceived() {
        Map<String, Object> clientOcr = valid();
        expectAccepted(clientOcr, "줄 2개 version 1");

        // 대조군: 201이 검사를 지나서 받은 것이지 아무 객체나 받아서가 아니다
        Map<String, Object> versionTwo = valid();
        versionTwo.put("version", 2);
        expectRejected(versionTwo, "대조 version 2");

        Map<String, Object> withNull = PhotoRequests.body(++shotOrder, 812345);
        withNull.put("clientOcr", null);
        JsonNode nullRegistered = expectJson(PhotoRequests.register(user, sessionId, withNull), 201);
        assertThat(rows.clientOcr(nullRegistered.get("photoId").asString()).isNull())
                .as("clientOcr: null")
                .isTrue();

        Map<String, Object> withoutField = PhotoRequests.body(++shotOrder, 812345);
        withoutField.remove("clientOcr");
        JsonNode absentRegistered = expectJson(PhotoRequests.register(user, sessionId, withoutField), 201);
        assertThat(rows.clientOcr(absentRegistered.get("photoId").asString()).isNull())
                .as("clientOcr 칸 없음")
                .isTrue();

        assertThat(rows.countOfUser(user.id())).isEqualTo(3);
    }

    @Test
    @DisplayName(
            "CAP-08 V2 version 2, version 없음, { engine: vision, text: … } 옛 모양 → 각각 422 VALIDATION_FAILED, details.fields.clientOcr, 사진 행 없음 / 같은 본문에 version: 1 모양 → 201")
    void unknownVersionAndOldShapeAreRejected() {
        Map<String, Object> versionTwo = valid();
        versionTwo.put("version", 2);
        expectRejected(versionTwo, "version 2");

        Map<String, Object> noVersion = valid();
        noVersion.remove("version");
        expectRejected(noVersion, "version 없음");

        Map<String, Object> oldShape = new LinkedHashMap<>();
        oldShape.put("engine", "vision");
        oldShape.put("text", "우리는 매일 많은 글을 읽는다.");
        expectRejected(oldShape, "옛 모양");

        expectAccepted(valid(), "version 1");
    }

    @Test
    @DisplayName(
            "CAP-08 V3 상자 x: -0.01, w: 0, x: 0.6·w: 0.5(합 1.1), y 문자열 → 각각 422 VALIDATION_FAILED, details.fields.clientOcr, 사진 행 없음 / x: 0·w: 1, x: 0.5·w: 0.5005(오차 안) → 201")
    void boxesMustStayInsideTheImage() {
        // 줄 상자와 단어 상자 둘 다 같은 규칙이다(lines[].box, words[].box)
        expectRejected(withLineBox(Map.of("x", -0.01)), "줄 상자 x -0.01");
        expectRejected(withWordBox(Map.of("x", -0.01)), "단어 상자 x -0.01");
        expectRejected(withLineBox(Map.of("w", 0)), "줄 상자 w 0");
        expectRejected(withWordBox(Map.of("w", 0)), "단어 상자 w 0");
        expectRejected(withLineBox(Map.of("x", 0.6, "w", 0.5)), "줄 상자 x 0.6 + w 0.5");
        expectRejected(withWordBox(Map.of("x", 0.6, "w", 0.5)), "단어 상자 x 0.6 + w 0.5");
        expectRejected(withLineBox(Map.of("y", "0.12")), "줄 상자 y 문자열");
        expectRejected(withWordBox(Map.of("y", "0.12")), "단어 상자 y 문자열");

        expectAccepted(withLineBox(Map.of("x", 0, "w", 1)), "줄 상자 x 0, w 1");
        expectAccepted(withWordBox(Map.of("x", 0, "w", 1)), "단어 상자 x 0, w 1");
        expectAccepted(withLineBox(Map.of("x", 0.5, "w", 0.5005)), "줄 상자 x 0.5, w 0.5005");
        expectAccepted(withWordBox(Map.of("x", 0.5, "w", 0.5005)), "단어 상자 x 0.5, w 0.5005");
    }

    @Test
    @DisplayName(
            "CAP-08 V4 줄 301개 → 422 VALIDATION_FAILED, details.fields.clientOcr, 사진 행 없음 / 300개 → 201. 한 줄에 단어 121개 → 같은 422 / 120개 → 201. 줄 글 501자 → 같은 422 / 500자 → 201")
    void countAndLengthLimits() {
        expectRejected(withLines(lines(301)), "줄 301개");
        expectAccepted(withLines(lines(300)), "줄 300개");

        expectRejected(withLines(new ArrayList<>(List.of(lineOfWords(121, "가", 0.1)))), "단어 121개");
        expectAccepted(withLines(new ArrayList<>(List.of(lineOfWords(120, "가", 0.1)))), "단어 120개");

        // 한글 한 글자를 1자로 센다(바이트로 세면 500자도 1500바이트다)
        expectRejected(withLines(new ArrayList<>(List.of(singleWordLine("가".repeat(501))))), "줄 글 501자");
        expectAccepted(withLines(new ArrayList<>(List.of(singleWordLine("가".repeat(500))))), "줄 글 500자");
    }

    @Test
    @DisplayName(
            "CAP-08 V5 줄 글 공백만, confidence 1.5, words 빈 배열, 단어 글에 공백, imageWidth 0, imageHeight 10001, engine 빈 문자열·41자 → 각각 422 VALIDATION_FAILED, details.fields.clientOcr, 사진 행 없음 / 고친 값, imageHeight 10000, engine 40자, lines: [] → 201")
    void fieldRules() {
        Map<String, Object> blankText = valid();
        firstLine(blankText).put("text", "   ");
        expectRejected(blankText, "줄 글 공백만");

        Map<String, Object> highConfidence = valid();
        firstLine(highConfidence).put("confidence", 1.5);
        expectRejected(highConfidence, "confidence 1.5");

        Map<String, Object> noWords = valid();
        firstLine(noWords).put("words", new ArrayList<>());
        expectRejected(noWords, "words 빈 배열");

        Map<String, Object> spacedWord = valid();
        firstWord(spacedWord).put("text", "우리 는");
        expectRejected(spacedWord, "단어 글에 공백");

        Map<String, Object> zeroWidth = valid();
        zeroWidth.put("imageWidth", 0);
        expectRejected(zeroWidth, "imageWidth 0");

        Map<String, Object> tallImage = valid();
        tallImage.put("imageHeight", 10001);
        expectRejected(tallImage, "imageHeight 10001");

        Map<String, Object> emptyEngine = valid();
        emptyEngine.put("engine", "");
        expectRejected(emptyEngine, "engine 빈 문자열");

        Map<String, Object> longEngine = valid();
        longEngine.put("engine", "e".repeat(41));
        expectRejected(longEngine, "engine 41자");

        expectAccepted(valid(), "고친 값");

        Map<String, Object> maxHeight = valid();
        maxHeight.put("imageHeight", 10000);
        expectAccepted(maxHeight, "imageHeight 10000");

        Map<String, Object> engine40 = valid();
        engine40.put("engine", "e".repeat(40));
        expectAccepted(engine40, "engine 40자");

        expectAccepted(withLines(new ArrayList<>()), "lines: []");
    }

    @Test
    @DisplayName(
            "CAP-08 V6 모양은 맞지만 직렬화 256KB 초과 → 422 VALIDATION_FAILED, details.fields.clientOcr, 사진 행 없음 / 256KB 이하 → 201 (대조: 256KB 이하라도 version 2 → 422)")
    void serializedSizeLimit() {
        // 256KB = 262144바이트. 줄 수·단어 수·줄 글자 수 상한 안에서 크기만 넘긴다
        Map<String, Object> over = ClientOcrBodies.ofSerializedBytes(256 * 1024 + 1);
        Map<String, Object> atLimit = ClientOcrBodies.ofSerializedBytes(256 * 1024);
        assertThat(ClientOcrBodies.serializedBytes(over)).isEqualTo(262145);
        assertThat(ClientOcrBodies.serializedBytes(atLimit)).isEqualTo(262144);

        expectRejected(over, "262145바이트");

        // 대조군: 큰 본문도 크기만이 아니라 모양을 검사한다
        Map<String, Object> atLimitVersionTwo = ClientOcrBodies.ofSerializedBytes(256 * 1024);
        atLimitVersionTwo.put("version", 2);
        expectRejected(atLimitVersionTwo, "262144바이트 version 2");

        expectAccepted(atLimit, "262144바이트");
    }

    /** 등록이 422 VALIDATION_FAILED, details.fields.clientOcr로 막히고 사진 행이 늘지 않는다 */
    private void expectRejected(Map<String, Object> clientOcr, String label) {
        long before = rows.countOfUser(user.id());
        Map<String, Object> body = PhotoRequests.body(++shotOrder, 812345);
        body.put("clientOcr", clientOcr);

        JsonNode error = expectError(PhotoRequests.register(user, sessionId, body), 422, "VALIDATION_FAILED");

        assertThat(error.path("details").path("fields").has("clientOcr"))
                .as(label + ": details.fields.clientOcr")
                .isTrue();
        assertThat(rows.countOfUser(user.id())).as(label + ": 사진 행").isEqualTo(before);
    }

    /** 등록이 201이고 저장된 client_ocr가 보낸 객체와 같다 */
    private void expectAccepted(Map<String, Object> clientOcr, String label) {
        long before = rows.countOfUser(user.id());
        Map<String, Object> body = PhotoRequests.body(++shotOrder, 812345);
        body.put("clientOcr", clientOcr);

        JsonNode registered = expectJson(PhotoRequests.register(user, sessionId, body), 201);

        assertThat(rows.countOfUser(user.id())).as(label + ": 사진 행").isEqualTo(before + 1);
        assertThat(rows.clientOcr(registered.get("photoId").asString()))
                .as(label + ": 저장된 client_ocr")
                .isEqualTo(JSON.valueToTree(clientOcr));
    }

    /** 첫 줄 상자의 칸을 바꾼 올바른 본문 */
    private static Map<String, Object> withLineBox(Map<String, Object> changes) {
        Map<String, Object> ocr = valid();
        boxOf(firstLine(ocr)).putAll(changes);
        return ocr;
    }

    /** 첫 단어 상자의 칸을 바꾼 올바른 본문 */
    private static Map<String, Object> withWordBox(Map<String, Object> changes) {
        Map<String, Object> ocr = valid();
        boxOf(firstWord(ocr)).putAll(changes);
        return ocr;
    }

    /** 단어 하나짜리 줄 {@code count}개. 위에서 아래로 0.003 간격 */
    private static List<Map<String, Object>> lines(int count) {
        List<Map<String, Object>> lines = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            double y = round3(i * 0.003);
            lines.add(line(
                    "문장", box(0.1, y, 0.2, 0.002), new ArrayList<>(List.of(word("문장", box(0.1, y, 0.2, 0.002))))));
        }
        return lines;
    }

    /** 공백 없는 글 하나가 곧 단어 하나인 줄 */
    private static Map<String, Object> singleWordLine(String text) {
        return line(text, box(0.05, 0.1, 0.9, 0.03), new ArrayList<>(List.of(word(text, box(0.05, 0.1, 0.9, 0.03)))));
    }
}
