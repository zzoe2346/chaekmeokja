package com.chaekmeokja.common.error;

import jakarta.servlet.RequestDispatcher;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.boot.webmvc.error.ErrorController;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.RequestMapping;

/**
 * DispatcherServlet 밖에서 난 오류(서블릿 필터, 보안 방화벽이 거절한 {@code //} 같은 경로)도 {@code { code, message, details }}로 준다.
 * Boot 기본 {@code BasicErrorController}의 {@code { timestamp, status, error, path }}를 대신한다.
 * <p>
 * {@code @RestController}가 아닌 이유: ApiPathConfig가 {@code @RestController}에 {@code /v1}을 붙이는데, 서블릿 컨테이너는 {@code /error}로 보낸다.
 */
@Controller
class ApiErrorController implements ErrorController {

    @RequestMapping("${server.error.path:/error}")
    ResponseEntity<ErrorResponse> error(HttpServletRequest request) {
        Object status = request.getAttribute(RequestDispatcher.ERROR_STATUS_CODE);
        ErrorCode code = GlobalExceptionHandler.fromStatus(status instanceof Integer s ? s : 500);
        return ResponseEntity.status(code.status()).body(ErrorResponse.of(code));
    }
}
