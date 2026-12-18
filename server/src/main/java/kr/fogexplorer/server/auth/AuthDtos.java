package kr.fogexplorer.server.auth;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.time.Instant;

/** 명세서 7-3 요청·응답 본문. */
final class AuthDtos {

  private AuthDtos() {}

  static final String LOGIN_ID_RULE = "4~20자 영문 소문자·숫자·밑줄";
  static final String PASSWORD_RULE = "8~64자 영문·숫자·기호, 영문과 숫자를 각각 하나 이상 포함";

  record SignupRequest(
      @NotNull(message = LOGIN_ID_RULE) @Pattern(regexp = "^[a-z0-9_]{4,20}$", message = LOGIN_ID_RULE)
          String loginId,
      @NotNull(message = PASSWORD_RULE)
          // BCrypt는 72바이트까지만 받으므로 한 글자가 1바이트인 ASCII만 받는다(64자 ≤ 72바이트)
          @Pattern(regexp = "^(?=.*[A-Za-z])(?=.*[0-9])[!-~]{8,64}$", message = PASSWORD_RULE)
          String password) {}

  record SignupResponse(long userId, String loginId, Instant createdAt) {}

  record LoginRequest(String loginId, String password) {}

  record RefreshRequest(String refreshToken) {}

  record UserSummary(long userId, String loginId) {}

  record LoginResponse(
      String accessToken,
      long accessTokenExpiresIn,
      String refreshToken,
      long refreshTokenExpiresIn,
      UserSummary user) {}

  record TokenResponse(
      String accessToken,
      long accessTokenExpiresIn,
      String refreshToken,
      long refreshTokenExpiresIn) {}
}
