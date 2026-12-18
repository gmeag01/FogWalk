package kr.fogexplorer.server.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Map;
import kr.fogexplorer.server.auth.AuthDtos.LoginResponse;
import kr.fogexplorer.server.auth.AuthDtos.SignupResponse;
import kr.fogexplorer.server.auth.AuthDtos.TokenResponse;
import kr.fogexplorer.server.auth.AuthDtos.UserSummary;
import kr.fogexplorer.server.common.ApiException;
import kr.fogexplorer.server.user.User;
import kr.fogexplorer.server.user.UserRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** 가입, 로그인, 토큰 재발급, 로그아웃. 명세서 7-3. */
@Service
public class AuthService {

  private static final BCryptPasswordEncoder ENCODER = new BCryptPasswordEncoder(10);
  // 없는 아이디도 비밀번호 검사 시간을 같게 해 아이디가 있는지 드러나지 않게 한다
  private static final String DUMMY_HASH = ENCODER.encode("dummy-password-0");
  private static final SecureRandom RANDOM = new SecureRandom();
  private static final int MAX_LOGIN_ID_LENGTH = 20; // AuthDtos의 아이디 규칙, users.login_id 길이

  private final UserRepository users;
  private final RefreshTokenRepository refreshTokens;
  private final JwtService jwt;
  private final LoginAttemptLimiter limiter;
  private final Clock clock;
  private final Duration refreshTtl;

  AuthService(
      UserRepository users,
      RefreshTokenRepository refreshTokens,
      JwtService jwt,
      LoginAttemptLimiter limiter,
      Clock clock,
      @Value("${app.jwt.refresh-token-days}") long refreshDays) {
    this.users = users;
    this.refreshTokens = refreshTokens;
    this.jwt = jwt;
    this.limiter = limiter;
    this.clock = clock;
    this.refreshTtl = Duration.ofDays(refreshDays);
  }

  @Transactional
  public SignupResponse signup(String loginId, String password) {
    if (users.existsByLoginId(loginId)) {
      throw loginIdTaken();
    }
    try {
      User user =
          users.saveAndFlush(
              new User(
                  loginId, ENCODER.encode(password), clock.instant().truncatedTo(ChronoUnit.SECONDS)));
      return new SignupResponse(user.getId(), user.getLoginId(), user.getCreatedAt());
    } catch (DataIntegrityViolationException e) {
      throw loginIdTaken(); // 같은 아이디로 동시에 가입한 경우
    }
  }

  @Transactional
  public LoginResponse login(String loginId, String password) {
    String id = loginId == null ? "" : loginId;
    // 가입 규칙보다 긴 아이디는 있을 수 없다. 잠금 기록에 넣지 않아 메모리를 지킨다
    if (id.length() > MAX_LOGIN_ID_LENGTH) {
      throw invalidCredentials();
    }
    long locked = limiter.secondsLocked(id);
    if (locked > 0) {
      throw new ApiException(
          HttpStatus.TOO_MANY_REQUESTS,
          "TOO_MANY_ATTEMPTS",
          "로그인 실패가 많아 잠시 잠겼습니다. 잠시 뒤 다시 시도해 주세요.",
          Map.of("Retry-After", Long.toString(locked)));
    }
    User user = users.findByLoginId(id).orElse(null);
    String pw = password == null ? "" : password;
    boolean ok = ENCODER.matches(pw, user == null ? DUMMY_HASH : user.getPasswordHash());
    if (user == null || !ok) {
      limiter.recordFailure(id);
      throw invalidCredentials();
    }
    limiter.reset(id);
    TokenResponse t = issue(user);
    return new LoginResponse(
        t.accessToken(),
        t.accessTokenExpiresIn(),
        t.refreshToken(),
        t.refreshTokenExpiresIn(),
        new UserSummary(user.getId(), user.getLoginId()));
  }

  // 폐기된 토큰 재사용 시 전체 폐기를 커밋해야 하므로 401을 던져도 되돌리지 않는다
  @Transactional(noRollbackFor = ApiException.class)
  public TokenResponse refresh(String refreshToken) {
    RefreshToken saved =
        refreshTokens.findByTokenHash(hash(refreshToken)).orElseThrow(AuthService::invalidRefresh);
    Instant now = clock.instant();
    if (saved.isRevoked()) {
      // 이미 바꾼 토큰이 다시 왔으면 탈취로 보고 그 사용자의 토큰을 모두 폐기한다
      refreshTokens.revokeAllByUserId(saved.getUser().getId(), now);
      throw invalidRefresh();
    }
    if (!now.isBefore(saved.getExpiresAt())) {
      throw invalidRefresh();
    }
    saved.revoke(now);
    return issue(saved.getUser());
  }

  @Transactional
  public void logout(String refreshToken) {
    refreshTokens
        .findByTokenHash(hash(refreshToken))
        .filter(t -> !t.isRevoked())
        .ifPresent(t -> t.revoke(clock.instant()));
  }

  private TokenResponse issue(User user) {
    byte[] raw = new byte[32];
    RANDOM.nextBytes(raw);
    String refresh = Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
    Instant now = clock.instant();
    refreshTokens.save(new RefreshToken(user, hash(refresh), now.plus(refreshTtl), now));
    return new TokenResponse(
        jwt.issue(user.getId()), jwt.ttl().toSeconds(), refresh, refreshTtl.toSeconds());
  }

  static String hash(String token) {
    try {
      byte[] digest =
          MessageDigest.getInstance("SHA-256")
              .digest((token == null ? "" : token).getBytes(StandardCharsets.UTF_8));
      return HexFormat.of().formatHex(digest);
    } catch (NoSuchAlgorithmException e) {
      throw new IllegalStateException(e);
    }
  }

  private static ApiException loginIdTaken() {
    return new ApiException(HttpStatus.CONFLICT, "LOGIN_ID_TAKEN", "이미 사용 중인 아이디입니다.");
  }

  private static ApiException invalidCredentials() {
    return new ApiException(
        HttpStatus.UNAUTHORIZED, "INVALID_CREDENTIALS", "아이디 또는 비밀번호가 틀렸습니다.");
  }

  private static ApiException invalidRefresh() {
    return new ApiException(
        HttpStatus.UNAUTHORIZED, "INVALID_REFRESH_TOKEN", "다시 로그인해 주세요.");
  }
}
