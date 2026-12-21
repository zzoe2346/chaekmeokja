package com.chaekmeokja.common.openapi;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/**
 * 저장소의 OpenAPI 파일이 서버 코드로 만든 문서와 같은지 본다.
 * <p>
 * 환경 변수 {@code OPENAPI_WRITE=true}면 파일을 서버 문서로 덮어쓰고, 아니면 바이트만 비교한다(Gradle
 * {@code -D}는 테스트 JVM에 가지 않는다). 테스트 작업 폴더는 {@code server/}다.
 */
class OpenApiExportTest extends OpenApiDocs {

    static final Path FILE = Path.of("openapi.yaml");

    static final String REGENERATE = "OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun";

    @TempDir
    Path temp;

    @Test
    @DisplayName("API-04 V16 서버가 만든 문서와 server/openapi.yaml → 바이트가 같다 / 대조: 한 줄 바꾼 사본 → 실패하고 메시지에 다시 만드는 명령")
    void fileMatchesServerDocument() throws IOException {
        byte[] doc = yamlDoc();

        compareOrWrite(doc, FILE, writeRequested(System.getenv()));
        assertThat(Files.readAllBytes(FILE)).isEqualTo(doc);

        Path changed = temp.resolve("openapi.yaml");
        Files.write(changed, withOneLineChanged(Files.readAllBytes(FILE)));
        assertThatThrownBy(() -> compareOrWrite(doc, changed, false))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining(REGENERATE);
    }

    @Test
    @DisplayName(
            "API-04 V19 OPENAPI_WRITE=true면 파일이 서버 문서로 덮어써진다 / 대조: 플래그 없으면 파일은 그대로(실패만), .claude/rules/server.md에 같은 명령")
    void writeFlagOverwritesTheFile() throws IOException {
        byte[] doc = yamlDoc();
        byte[] stale = withOneLineChanged(doc);

        assertThat(writeRequested(Map.of("OPENAPI_WRITE", "true"))).isTrue();
        assertThat(writeRequested(Map.of())).isFalse();

        Path written = temp.resolve("written.yaml");
        Files.write(written, stale);
        compareOrWrite(doc, written, writeRequested(Map.of("OPENAPI_WRITE", "true")));
        assertThat(Files.readAllBytes(written)).isEqualTo(doc);

        Path untouched = temp.resolve("untouched.yaml");
        Files.write(untouched, stale);
        assertThatThrownBy(() -> compareOrWrite(doc, untouched, writeRequested(Map.of())))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining(REGENERATE);
        assertThat(Files.readAllBytes(untouched)).isEqualTo(stale);

        String serverGuide = Files.readString(Path.of("../.claude/rules/server.md"));
        assertThat(serverGuide).contains("OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun");
    }

    static boolean writeRequested(Map<String, String> environment) {
        return "true".equals(environment.get("OPENAPI_WRITE"));
    }

    /** write면 파일을 문서로 덮어쓰고, 아니면 바이트를 비교해 다르거나 없으면 다시 만드는 명령을 대며 실패한다 */
    static void compareOrWrite(byte[] doc, Path file, boolean write) {
        try {
            if (write) {
                Files.createDirectories(file.toAbsolutePath().getParent());
                Files.write(file, doc);
                return;
            }
            if (!Files.exists(file)) {
                throw new AssertionError(file + "이 없다. 다시 만들려면 server/에서: " + REGENERATE);
            }
            if (!Arrays.equals(Files.readAllBytes(file), doc)) {
                throw new AssertionError(file + "이 서버 코드로 만든 문서와 다르다. 다시 만들려면 server/에서: " + REGENERATE);
            }
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** 첫 줄 끝에 글자 하나를 더한 사본 */
    private static byte[] withOneLineChanged(byte[] yaml) {
        String text = new String(yaml, StandardCharsets.UTF_8);
        int end = text.indexOf('\n');
        String changed = end < 0 ? text + "#" : text.substring(0, end) + " #" + text.substring(end);
        return changed.getBytes(StandardCharsets.UTF_8);
    }
}
