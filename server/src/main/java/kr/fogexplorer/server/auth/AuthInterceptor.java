package kr.fogexplorer.server.auth;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import kr.fogexplorer.server.common.ApiException;
import kr.fogexplorer.server.user.UserRepository;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

/** {@code Authorization: Bearer <access token>}을 검사하고 사용자 id를 요청 속성에 넣는다. */
@Component
public class AuthInterceptor implements HandlerInterceptor {

  public static final String USER_ID = "userId";

  private final JwtService jwt;
  private final UserRepository users;

  AuthInterceptor(JwtService jwt, UserRepository users) {
    this.jwt = jwt;
    this.users = users;
  }

  static ApiException unauthorized() {
    return new ApiException(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "로그인이 필요합니다.");
  }

  @Override
  public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object handler) {
    String header = req.getHeader(HttpHeaders.AUTHORIZATION);
    if (header == null || !header.startsWith("Bearer ")) {
      throw unauthorized();
    }
    long userId = jwt.verify(header.substring("Bearer ".length()));
    // 탈퇴한 사용자의 아직 안 끝난 access token을 막는다
    if (!users.existsById(userId)) {
      throw unauthorized();
    }
    req.setAttribute(USER_ID, userId);
    return true;
  }
}
