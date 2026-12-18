package kr.fogexplorer.server.common;

import java.util.LinkedHashMap;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

/** 모든 오류를 명세서 7-2 모양으로 돌려준다. 컨트롤러는 예외를 직접 잡지 않는다. */
@RestControllerAdvice
public class ApiExceptionHandler {

  private static final Logger log = LoggerFactory.getLogger(ApiExceptionHandler.class);

  @ExceptionHandler(ApiException.class)
  ResponseEntity<Map<String, Object>> api(ApiException e) {
    ResponseEntity.BodyBuilder res = ResponseEntity.status(e.status());
    e.headers().forEach(res::header);
    return res.body(body(e.code(), e.getMessage()));
  }

  @ExceptionHandler(MethodArgumentNotValidException.class)
  ResponseEntity<Map<String, Object>> invalid(MethodArgumentNotValidException e) {
    Map<String, String> fields = new LinkedHashMap<>();
    for (FieldError f : e.getBindingResult().getFieldErrors()) {
      fields.putIfAbsent(f.getField(), f.getDefaultMessage());
    }
    Map<String, Object> body = body("VALIDATION_FAILED", "입력값을 확인해 주세요.");
    body.put("fields", fields);
    return ResponseEntity.badRequest().body(body);
  }

  @ExceptionHandler(HttpMessageNotReadableException.class)
  ResponseEntity<Map<String, Object>> unreadable() {
    return ResponseEntity.badRequest()
        .body(body("VALIDATION_FAILED", "요청 형식이 올바르지 않습니다."));
  }

  @ExceptionHandler(Exception.class)
  ResponseEntity<Map<String, Object>> unknown(Exception e) {
    // 없는 경로, 맞지 않는 메서드처럼 Spring MVC가 상태 코드를 정한 오류
    if (e instanceof ErrorResponse er) {
      HttpStatus status = HttpStatus.valueOf(er.getStatusCode().value());
      String code = status == HttpStatus.BAD_REQUEST ? "VALIDATION_FAILED" : status.name();
      return ResponseEntity.status(status).body(body(code, status.getReasonPhrase()));
    }
    log.error("처리하지 못한 서버 오류", e);
    return ResponseEntity.internalServerError()
        .body(body("INTERNAL_ERROR", "서버 오류가 발생했습니다."));
  }

  private static Map<String, Object> body(String code, String message) {
    Map<String, Object> body = new LinkedHashMap<>();
    body.put("code", code);
    body.put("message", message);
    return body;
  }
}
