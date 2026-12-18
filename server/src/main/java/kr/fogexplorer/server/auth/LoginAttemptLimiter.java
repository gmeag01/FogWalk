package kr.fogexplorer.server.auth;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.HashMap;
import java.util.Map;
import org.springframework.stereotype.Component;

/** 같은 아이디로 10분 안에 5번 틀리면 10분 잠근다(명세서 7-3). */
// shortcut: 서버 메모리에 둬서 재시작하면 풀리고 서버를 여러 대 두면 따로 센다, 시연 뒤 운영하면 DB로 옮긴다
@Component
class LoginAttemptLimiter {

  static final int MAX_FAILURES = 5;
  static final Duration WINDOW = Duration.ofMinutes(10);
  static final Duration LOCK = Duration.ofMinutes(10);
  // 실패한 아이디가 이만큼 쌓이면 끝난 기록을 비운다. 없는 아이디로 계속 틀려도 맵이 끝없이 크지 않게
  static final int SWEEP_AT = 10_000;

  private final Clock clock;
  private final Map<String, Deque<Instant>> failures = new HashMap<>();
  private final Map<String, Instant> lockedUntil = new HashMap<>();

  LoginAttemptLimiter(Clock clock) {
    this.clock = clock;
  }

  /** 잠겨 있으면 남은 초, 아니면 0. */
  synchronized long secondsLocked(String loginId) {
    Instant until = lockedUntil.get(loginId);
    Instant now = clock.instant();
    if (until == null || !now.isBefore(until)) {
      lockedUntil.remove(loginId);
      return 0;
    }
    return Math.max(1, Duration.between(now, until).toSeconds());
  }

  synchronized void recordFailure(String loginId) {
    Instant now = clock.instant();
    Instant cutoff = now.minus(WINDOW);
    if (failures.size() >= SWEEP_AT) {
      failures.values().removeIf(old -> !old.peekLast().isAfter(cutoff));
      lockedUntil.values().removeIf(until -> !now.isBefore(until));
    }
    Deque<Instant> q = failures.computeIfAbsent(loginId, k -> new ArrayDeque<>());
    while (!q.isEmpty() && !q.peekFirst().isAfter(cutoff)) {
      q.pollFirst();
    }
    q.addLast(now);
    if (q.size() >= MAX_FAILURES) {
      failures.remove(loginId);
      lockedUntil.put(loginId, now.plus(LOCK));
    }
  }

  synchronized void reset(String loginId) {
    failures.remove(loginId);
  }

  synchronized int trackedIds() {
    return failures.size();
  }
}
