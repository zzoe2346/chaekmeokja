package archfixture;

import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * ArchitectureRulesTest의 규칙이 실제로 어긴 코드를 잡는지 보는 견본. 일부러 규칙을 어긴다.
 * {@code com.chaekmeokja} 밖 패키지라 스프링 컴포넌트 스캔·JPA 엔티티 스캔에 들어가지 않고, 규칙이 보는 MAIN에도 없다.
 */
@SuppressWarnings("unused")
public final class ArchRuleFixtures {

    private ArchRuleFixtures() {}

    @RestController
    @RequestMapping("/v1/books")
    public static class VersionedClassController {

        @GetMapping("/{id}")
        public String get() {
            return "";
        }
    }

    @RestController
    @RequestMapping("/books")
    public static class VersionedMethodController {

        @GetMapping(path = {"/x", "/v1/y"})
        public String get() {
            return "";
        }
    }

    @RestController
    @RequestMapping("/shelves")
    public static class GoodController {

        @GetMapping("/{id}")
        public ShelfResponse get() {
            return new ShelfResponse("x", List.of());
        }
    }

    public record ShelfResponse(String id, List<String> titles) {}

    @Entity
    public static class ShelfEntity {

        @Id
        Long id;
    }

    @RestController
    @RequestMapping("/entity-direct")
    public static class EntityReturningController {

        @GetMapping
        public ShelfEntity get() {
            return new ShelfEntity();
        }
    }

    public record WrappingResponse(List<ShelfEntity> shelves) {}

    @RestController
    @RequestMapping("/entity-wrapped")
    public static class EntityWrappingController {

        @GetMapping
        public List<WrappingResponse> get() {
            return List.of();
        }
    }

    @Transactional
    public static class TransactionalOutsideApplication {}

    public static class TransactionalMethodOutsideApplication {

        @Transactional
        public void save() {}
    }

    public static class CallsInstantNow {

        Instant now() {
            return Instant.now();
        }
    }

    public static class MakesSystemClock {

        Clock clock() {
            return Clock.systemUTC();
        }
    }

    public static class UsesInjectedClock {

        Instant now(Clock clock) {
            return clock.instant();
        }
    }
}
