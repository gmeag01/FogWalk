package kr.fogexplorer.server.auth;

import io.jsonwebtoken.ExpiredJwtException;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import javax.crypto.SecretKey;
import kr.fogexplorer.server.common.ApiException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

/** access token(JWT HS256, {@code sub}에 사용자 id)을 만들고 검사한다. 명세서 7-3. */
@Component
public class JwtService {

  private final SecretKey key;
  private final Duration ttl;
  private final Clock clock;

  JwtService(
      @Value("${app.jwt.secret}") String secret,
      @Value("${app.jwt.access-token-minutes}") long minutes,
      Clock clock) {
    // 32바이트보다 짧은 시크릿은 여기서 WeakKeyException으로 서버 시작을 막는다
    this.key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
    this.ttl = Duration.ofMinutes(minutes);
    this.clock = clock;
  }

  Duration ttl() {
    return ttl;
  }

  String issue(long userId) {
    Instant now = clock.instant();
    return Jwts.builder()
        .subject(Long.toString(userId))
        .issuedAt(Date.from(now))
        .expiration(Date.from(now.plus(ttl)))
        .signWith(key, Jwts.SIG.HS256)
        .compact();
  }

  /** 토큰의 사용자 id. 만료면 TOKEN_EXPIRED, 그 밖의 문제는 UNAUTHORIZED. */
  long verify(String token) {
    try {
      String sub =
          Jwts.parser()
              .verifyWith(key)
              .clock(() -> Date.from(clock.instant()))
              .build()
              .parseSignedClaims(token)
              .getPayload()
              .getSubject();
      return Long.parseLong(sub);
    } catch (ExpiredJwtException e) {
      throw new ApiException(HttpStatus.UNAUTHORIZED, "TOKEN_EXPIRED", "로그인이 만료되었습니다.");
    } catch (JwtException | IllegalArgumentException e) {
      throw AuthInterceptor.unauthorized();
    }
  }
}
