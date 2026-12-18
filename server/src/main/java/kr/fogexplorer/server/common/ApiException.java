package kr.fogexplorer.server.common;

import java.util.Map;
import org.springframework.http.HttpStatus;

/** 명세서 7-2의 오류 응답({@code code}, {@code message})으로 바뀌는 예외. */
public class ApiException extends RuntimeException {

  private final HttpStatus status;
  private final String code;
  private final Map<String, String> headers;

  public ApiException(HttpStatus status, String code, String message) {
    this(status, code, message, Map.of());
  }

  public ApiException(
      HttpStatus status, String code, String message, Map<String, String> headers) {
    super(message);
    this.status = status;
    this.code = code;
    this.headers = headers;
  }

  public HttpStatus status() {
    return status;
  }

  public String code() {
    return code;
  }

  public Map<String, String> headers() {
    return headers;
  }
}
