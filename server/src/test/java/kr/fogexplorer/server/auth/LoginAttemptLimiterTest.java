package kr.fogexplorer.server.auth;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import kr.fogexplorer.server.MutableClock;
import org.junit.jupiter.api.Test;

class LoginAttemptLimiterTest {

  @Test
  void dropsExpiredFailuresOnceManyIdsPileUp() {
    MutableClock clock = new MutableClock();
    LoginAttemptLimiter limiter = new LoginAttemptLimiter(clock);
    for (int i = 0; i < LoginAttemptLimiter.SWEEP_AT; i++) {
      limiter.recordFailure("ghost_" + i);
    }
    clock.advance(LoginAttemptLimiter.WINDOW.plus(Duration.ofSeconds(1)));
    limiter.recordFailure("fresh");
    assertThat(limiter.trackedIds()).isEqualTo(1);
  }
}
