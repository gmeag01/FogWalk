package kr.fogexplorer.server.auth;

import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Duration;
import kr.fogexplorer.server.ApiTestSupport;
import org.junit.jupiter.api.Test;

class AuthApiTest extends ApiTestSupport {

  private static final String PW = "walk2027!";

  @Test
  void signupReturnsUserWithoutTokens() throws Exception {
    String id = newLoginId();
    postJson("/api/auth/signup", creds(id, PW))
        .andExpect(status().isCreated())
        .andExpect(jsonPath("$.userId").isNumber())
        .andExpect(jsonPath("$.loginId").value(id))
        .andExpect(jsonPath("$.createdAt").value(matchesPattern("\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\dZ")))
        .andExpect(jsonPath("$.accessToken").doesNotExist());
  }

  @Test
  void signupRejectsBadValues() throws Exception {
    postJson("/api/auth/signup", creds("AB", "short"))
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
        .andExpect(jsonPath("$.fields.loginId").value("4~20자 영문 소문자·숫자·밑줄"))
        .andExpect(jsonPath("$.fields.password").exists());
    postJson("/api/auth/signup", creds(newLoginId(), "onlyletters"))
        .andExpect(jsonPath("$.fields.password").exists());
    // 32자지만 92바이트라 BCrypt 상한(72바이트)을 넘는다
    postJson("/api/auth/signup", creds(newLoginId(), "a1" + "가".repeat(30)))
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.fields.password").exists());
    postJson("/api/auth/signup", "{not json")
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));
  }

  @Test
  void signupRejectsTakenLoginId() throws Exception {
    String id = newLoginId();
    postJson("/api/auth/signup", creds(id, PW)).andExpect(status().isCreated());
    postJson("/api/auth/signup", creds(id, PW))
        .andExpect(status().isConflict())
        .andExpect(jsonPath("$.code").value("LOGIN_ID_TAKEN"));
  }

  @Test
  void loginReturnsTokens() throws Exception {
    String id = newLoginId();
    postJson("/api/auth/signup", creds(id, PW));
    postJson("/api/auth/login", creds(id, PW))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.accessToken").isString())
        .andExpect(jsonPath("$.accessTokenExpiresIn").value(1800))
        .andExpect(jsonPath("$.refreshToken").isString())
        .andExpect(jsonPath("$.refreshTokenExpiresIn").value(1209600))
        .andExpect(jsonPath("$.user.loginId").value(id));
  }

  @Test
  void loginFailsWithoutSayingWhichPartIsWrong() throws Exception {
    String id = newLoginId();
    postJson("/api/auth/signup", creds(id, PW));
    postJson("/api/auth/login", creds(id, "wrong2027!"))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    postJson("/api/auth/login", creds(newLoginId(), PW))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
  }

  @Test
  void fiveFailuresLockLoginForTenMinutes() throws Exception {
    String id = newLoginId();
    postJson("/api/auth/signup", creds(id, PW));
    for (int i = 0; i < 5; i++) {
      postJson("/api/auth/login", creds(id, "wrong2027!")).andExpect(status().isUnauthorized());
    }
    postJson("/api/auth/login", creds(id, PW))
        .andExpect(status().isTooManyRequests())
        .andExpect(jsonPath("$.code").value("TOO_MANY_ATTEMPTS"))
        .andExpect(header().string("Retry-After", "600"));
    clock.advance(Duration.ofMinutes(10));
    postJson("/api/auth/login", creds(id, PW)).andExpect(status().isOk());
  }

  @Test
  void tooLongLoginIdFailsWithoutBeingTracked() throws Exception {
    String id = "x".repeat(21);
    for (int i = 0; i < 6; i++) {
      postJson("/api/auth/login", creds(id, PW))
          .andExpect(status().isUnauthorized())
          .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    }
  }

  @Test
  void refreshRotatesTokenAndReuseRevokesAll() throws Exception {
    String first = read(signupAndLogin(newLoginId()), "$.refreshToken");
    String second =
        postJson("/api/auth/refresh", refresh(first))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.accessToken").isString())
            .andExpect(jsonPath("$.user").doesNotExist())
            .andReturn()
            .getResponse()
            .getContentAsString();
    String secondToken = read(second, "$.refreshToken");

    // 이미 바꾼 토큰을 다시 쓰면 탈취로 보고, 새 토큰까지 모두 폐기한다
    postJson("/api/auth/refresh", refresh(first))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("INVALID_REFRESH_TOKEN"));
    postJson("/api/auth/refresh", refresh(secondToken)).andExpect(status().isUnauthorized());
  }

  @Test
  void refreshFailsAfterFourteenDaysOrUnknownToken() throws Exception {
    String token = read(signupAndLogin(newLoginId()), "$.refreshToken");
    postJson("/api/auth/refresh", refresh("nope"))
        .andExpect(jsonPath("$.code").value("INVALID_REFRESH_TOKEN"));
    clock.advance(Duration.ofDays(14));
    postJson("/api/auth/refresh", refresh(token))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("INVALID_REFRESH_TOKEN"));
  }

  @Test
  void logoutRevokesRefreshTokenAndAlwaysReturns204() throws Exception {
    String token = read(signupAndLogin(newLoginId()), "$.refreshToken");
    postJson("/api/auth/logout", refresh(token)).andExpect(status().isNoContent());
    postJson("/api/auth/refresh", refresh(token)).andExpect(status().isUnauthorized());
    postJson("/api/auth/logout", refresh(token)).andExpect(status().isNoContent());
    postJson("/api/auth/logout", refresh("unknown")).andExpect(status().isNoContent());
  }

  @Test
  void protectedApiChecksAccessToken() throws Exception {
    mvc.perform(delete("/api/me"))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
    mvc.perform(delete("/api/me").header("Authorization", "Bearer garbage"))
        .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));

    String access = read(signupAndLogin(newLoginId()), "$.accessToken");
    clock.advance(Duration.ofMinutes(31));
    mvc.perform(delete("/api/me").header("Authorization", "Bearer " + access))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("TOKEN_EXPIRED"));
  }

  @Test
  void deleteMeRemovesAccount() throws Exception {
    String id = newLoginId();
    String login = signupAndLogin(id);
    String access = read(login, "$.accessToken");
    mvc.perform(delete("/api/me").header("Authorization", "Bearer " + access))
        .andExpect(status().isNoContent());

    postJson("/api/auth/login", creds(id, PW))
        .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    postJson("/api/auth/refresh", refresh(read(login, "$.refreshToken")))
        .andExpect(status().isUnauthorized());
    mvc.perform(delete("/api/me").header("Authorization", "Bearer " + access))
        .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
  }

  private static String refresh(String token) {
    return "{\"refreshToken\":\"" + token + "\"}";
  }
}
